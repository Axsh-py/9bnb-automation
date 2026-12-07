<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\LocalGuidePolicy;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class EditorialWritingPolicyTest extends TestCase
{
    use UsesResearchTestSchema;

    public static function versions(): array
    {
        return ['V4' => [SharedEditorialWritingPolicy::VERSION], 'V4.1' => [SharedEditorialWritingPolicy::REFINED_VERSION]];
    }

    #[DataProvider('versions')]
    public function test_editorial_policy_requires_explicit_activation_and_preserves_the_old_policy_and_safety_limits(string $version): void
    {
        $recorder = app(RecordContentGenerationPolicy::class);
        $legacy = $recorder->handle(LocalGuidePolicy::apply(config('content_generation.policy')));
        $before = $legacy->getAttributes();
        $next = SharedEditorialWritingPolicy::apply($legacy->policy, $version);
        $this->assertSame($legacy->id, DB::table('content_generation_policy_state')->value('policy_id'));
        foreach (['semantic_grounding', 'local_guide', 'limits', 'property_only_limits', 'max_failures', 'retry_seconds', 'lease_seconds'] as $key) {
            $this->assertEquals($legacy->policy[$key], $next[$key]);
        }
        $this->assertFalse(SharedEditorialWritingPolicy::enabled($legacy->policy));
        $this->assertTrue(SharedEditorialWritingPolicy::enabled($next));
        $activated = $recorder->handle($next);
        $this->assertSame($version, $activated->version);
        $this->assertNotSame($legacy->fingerprint, $activated->fingerprint);
        $this->assertSame($activated->id, $recorder->handle($next)->id);
        $this->assertSame($before, $legacy->fresh()->getAttributes());
        $this->assertDatabaseCount('content_generation_policies', 2);
        $this->assertDatabaseCount('content_generation_requests', 0);
        $this->assertDatabaseCount('content_drafts', 0);
        $this->assertSame(1, DB::selectOne('SELECT `editorial_writing_policy_valid`(CAST(? AS JSON)) AS `valid`', [json_encode($next)])->valid);
    }

    #[DataProvider('versions')]
    public function test_unversioned_or_changed_editorial_instructions_are_rejected_by_writer_and_database(string $version): void
    {
        $base = SharedEditorialWritingPolicy::apply(config('content_generation.policy'), $version);
        $invalid = [];
        $invalid[] = array_replace($base, ['version' => LocalGuidePolicy::VERSION]);
        $invalid[] = array_diff_key($base, ['editorial_writing' => true]);
        $invalid[] = array_replace($base, ['editorial_writing' => ['version' => 'hospitality-editorial-v1', 'prompt_sha256' => str_repeat('0', 64)]]);
        $invalid[] = array_replace($base, ['semantic_grounding' => ['version' => 'weaker-verifier']]);
        $invalid[] = array_replace($base, ['version' => $version === SharedEditorialWritingPolicy::VERSION ? SharedEditorialWritingPolicy::REFINED_VERSION : SharedEditorialWritingPolicy::VERSION]);
        foreach ($invalid as $policy) {
            try {
                SharedEditorialWritingPolicy::enabled($policy);
                $this->fail('Mismatched editorial behavior was accepted.');
            } catch (ContentGenerationUnavailable $error) {
                $this->assertSame('generator_configuration', $error->reason);
            }
            try {
                app(RecordContentGenerationPolicy::class)->handle($policy);
                $this->fail('Mismatched editorial policy was persisted.');
            } catch (QueryException $error) {
                $this->assertStringContainsString('editorial writing requires its exact versioned prompt', $error->getMessage());
            }
        }
        $this->assertDatabaseCount('content_generation_policies', 0);
        $this->assertDatabaseCount('content_generation_policy_state', 0);
    }

    #[DataProvider('versions')]
    public function test_policy_versions_remain_immutable_after_activation(string $version): void
    {
        $policy = app(RecordContentGenerationPolicy::class)->handle(SharedEditorialWritingPolicy::apply(config('content_generation.policy'), $version));
        $this->expectException(QueryException::class);
        DB::transaction(fn () => DB::table('content_generation_policies')->where('id', $policy->id)->update(['version' => 'overwritten']));
    }
}
