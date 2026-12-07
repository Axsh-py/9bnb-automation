<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;

class EditorialCompositionPolicyTest extends EditorialWritingPolicyTest
{
    public static function versions(): array
    {
        return ['V4.2' => [EditorialCompositionPolicy::VERSION]];
    }

    public function test_new_composition_policy_preserves_the_exact_semantic_policy_and_prior_prompt_fingerprint(): void
    {
        $old = SharedEditorialWritingPolicy::apply(config('content_generation.policy'), SharedEditorialWritingPolicy::REFINED_VERSION);
        $next = SharedEditorialWritingPolicy::apply($old, EditorialCompositionPolicy::VERSION);
        $this->assertSame($old['semantic_grounding'], $next['semantic_grounding']);
        $this->assertSame('feb9e71177e72ae035459db9a4215c3a14b8a9ea1f05b3bd8e278f81dc68f012', $old['editorial_writing']['prompt_sha256']);
        $this->assertFalse(EditorialCompositionPolicy::enabled($old));
        $this->assertTrue(EditorialCompositionPolicy::enabled($next));
        $this->assertLessThan(270, $next['editorial_composition']['writer_timeout_seconds'] * 2 + 120);
        $this->assertDatabaseCount('content_generation_policy_state', 0);
        $this->assertDatabaseCount('content_drafts', 0);
    }

    public function test_forged_or_unbounded_composition_configuration_is_rejected_in_php_and_database(): void
    {
        $base = SharedEditorialWritingPolicy::apply(config('content_generation.policy'), EditorialCompositionPolicy::VERSION);
        $invalid = [];
        foreach (['max_rewrites' => 2, 'writer_timeout_seconds' => 120, 'plan_version' => 'untrusted', 'quality_version' => 'disabled', 'prompt_sha256' => str_repeat('0', 64)] as $key => $value) {
            $item = $base;
            $item['editorial_composition'][$key] = $value;
            $invalid[] = $item;
        }
        $invalid[] = array_diff_key($base, ['editorial_composition' => true]);
        $old = SharedEditorialWritingPolicy::apply($base, SharedEditorialWritingPolicy::REFINED_VERSION);
        $old['editorial_composition'] = $base['editorial_composition'];
        $invalid[] = $old;
        foreach ($invalid as $policy) {
            try {
                EditorialCompositionPolicy::enabled($policy);
                $this->fail('Invalid composition policy was accepted.');
            } catch (ContentGenerationUnavailable $error) {
                $this->assertSame('generator_configuration', $error->reason);
            }
            try {
                app(RecordContentGenerationPolicy::class)->handle($policy);
                $this->fail('Invalid composition policy reached storage.');
            } catch (QueryException $error) {
                $this->assertStringContainsString('editorial writing requires its exact versioned prompt', $error->getMessage());
            }
        }
        $this->assertDatabaseCount('content_generation_policies', 0);
        $this->assertDatabaseCount('content_generation_requests', 0);
    }

    public function test_zero_rewrites_can_be_pinned_without_altering_the_validation_contract(): void
    {
        $policy = SharedEditorialWritingPolicy::apply(config('content_generation.policy'), EditorialCompositionPolicy::VERSION);
        $policy['editorial_composition'] = EditorialCompositionPolicy::definition(0);
        $row = app(RecordContentGenerationPolicy::class)->handle($policy);

        $this->assertTrue(EditorialCompositionPolicy::enabled($row->policy));
        $this->assertSame(0, $row->policy['editorial_composition']['max_rewrites']);
        $this->assertSame(1, DB::selectOne('SELECT `editorial_writing_policy_valid`(CAST(? AS JSON)) AS `valid`', [json_encode($row->policy)])->valid);
        $this->assertDatabaseCount('content_drafts', 0);
    }
}
