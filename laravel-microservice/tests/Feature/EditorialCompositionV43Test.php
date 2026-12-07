<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\BuildEditorialPlan;
use App\Domain\ContentGeneration\ComposeContentDraft;
use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use Illuminate\Support\Facades\Http;
use Tests\Support\EditorialCompositionFixtures;
use Tests\TestCase;

class EditorialCompositionV43Test extends TestCase
{
    use EditorialCompositionFixtures;

    public function test_v42_definition_remains_frozen(): void
    {
        $definition = EditorialCompositionPolicy::definition();

        $this->assertSame(
            'content-generation-v4.2-editorial-composition',
            EditorialCompositionPolicy::VERSION
        );
        $this->assertSame('editorial-composition-v1', $definition['version']);
        $this->assertSame(1, $definition['max_rewrites']);
        $this->assertSame(60, $definition['writer_timeout_seconds']);
        $this->assertSame('fact-allocation-v1', $definition['plan_version']);
        $this->assertSame(
            'explicit-findings-v1',
            $definition['quality_version']
        );
        $this->assertSame(
            'fff388b858db2ec5099a72d9f960b97da92201576fb8b1f6aee0d6ab4f6d6d26',
            $definition['prompt_sha256']
        );
    }

    public function test_v43_has_its_own_immutable_composition_contract(): void
    {
        $definition = EditorialCompositionPolicy::definition(
            1,
            EditorialCompositionPolicy::COMPACT_VERSION
        );

        $this->assertSame(
            'content-generation-v4.3-editorial-composition',
            EditorialCompositionPolicy::COMPACT_VERSION
        );
        $this->assertSame('editorial-composition-v2', $definition['version']);
        $this->assertSame(1, $definition['max_rewrites']);
        $this->assertSame(120, $definition['writer_timeout_seconds']);
        $this->assertSame('fact-allocation-v2', $definition['plan_version']);
        $this->assertSame(
            'explicit-findings-v1',
            $definition['quality_version']
        );
        $this->assertSame(
            hash('sha256', EditorialCompositionPolicy::PROMPT),
            $definition['prompt_sha256']
        );
    }

    public function test_v43_preserves_the_exact_v42_writing_contract(): void
    {
        $v42 = SharedEditorialWritingPolicy::definition(
            EditorialCompositionPolicy::VERSION
        );

        $v43 = SharedEditorialWritingPolicy::definition(
            EditorialCompositionPolicy::COMPACT_VERSION
        );

        $this->assertSame('hospitality-editorial-v1.2', $v42['version']);
        $this->assertSame(
            '9974c4480eb2e8d0469a34a6efa69fc6bc9b1092ca6975df312c3379230a393a',
            $v42['prompt_sha256']
        );
        $this->assertSame($v42, $v43);

        $payload = $this->compositionInput()->payload;

        $policy = SharedEditorialWritingPolicy::apply(
            $payload['policy'],
            EditorialCompositionPolicy::COMPACT_VERSION
        );

        $this->assertSame(
            EditorialCompositionPolicy::COMPACT_VERSION,
            $policy['version']
        );
        $this->assertSame(
            'editorial-composition-v2',
            $policy['editorial_composition']['version']
        );
        $this->assertTrue(
            SharedEditorialWritingPolicy::enabled($policy)
        );
        $this->assertTrue(
            EditorialCompositionPolicy::enabled($policy)
        );
    }

    public function test_v43_writer_plan_is_compact_without_mutating_the_full_plan_or_input(): void
    {
        $input = $this->compositionInput();
        $before = $input->json();

        $planner = app(BuildEditorialPlan::class);

        $full = $planner->handle($input);
        $compact = $planner->writerPlan($input);

        $this->assertSame('fact-allocation-v1', $full['version']);
        $this->assertSame('fact-allocation-v2', $compact['version']);

        $this->assertCount(
            count($full['fact_usage']),
            $compact['fact_usage']
        );

        foreach ($compact['fact_usage'] as $allocatedTo) {
            $this->assertIsString($allocatedTo);
        }

        $this->assertNotEmpty($full['venue_points']);
        $this->assertNotEmpty($compact['venue_points']);

        $this->assertSame(
            [
                'evidence_id',
                'visitor_relevance',
            ],
            array_keys($compact['venue_points'][0])
        );

        $this->assertArrayHasKey(
            'entity',
            $full['venue_points'][0]
        );
        $this->assertArrayHasKey(
            'section_purpose',
            $full['venue_points'][0]
        );
        $this->assertArrayHasKey(
            'facts_to_use',
            $full['venue_points'][0]
        );
        $this->assertArrayHasKey(
            'facts_already_used_elsewhere',
            $full['venue_points'][0]
        );
        $this->assertArrayHasKey(
            'later_use',
            $full['venue_points'][0]
        );

        $fullJson = json_encode(
            $full,
            JSON_THROW_ON_ERROR |
            JSON_UNESCAPED_SLASHES |
            JSON_UNESCAPED_UNICODE
        );

        $compactJson = json_encode(
            $compact,
            JSON_THROW_ON_ERROR |
            JSON_UNESCAPED_SLASHES |
            JSON_UNESCAPED_UNICODE
        );

        $this->assertLessThan(
            strlen($fullJson),
            strlen($compactJson)
        );

        $this->assertSame($before, $input->json());
        $this->assertArrayNotHasKey(
            'editorial_plan',
            $input->payload
        );
    }

    public function test_v42_and_v43_route_to_their_versioned_writer_plans(): void
    {
        $this->configureProvider();

        $planVersions = [];

        Http::fake([
            AnthropicDestinationResearchProvider::ENDPOINT =>
                function ($request) use (&$planVersions) {
                    $sent = json_decode(
                        $request['messages'][0]['content'],
                        true,
                        512,
                        JSON_THROW_ON_ERROR
                    );

                    $planVersions[] =
                        $sent['editorial_plan']['version'] ?? null;

                    return Http::response(
                        $this->providerMessage(
                            $this->cleanComposition()
                        )
                    );
                },
        ]);

        app(ComposeContentDraft::class)->handle(
            $this->compositionInput()
        );

        $payload = $this->compositionInput()->payload;

        $payload['policy'] =
            SharedEditorialWritingPolicy::apply(
                $payload['policy'],
                EditorialCompositionPolicy::COMPACT_VERSION
            );

        app(ComposeContentDraft::class)->handle(
            new GenerationInput($payload)
        );

        $this->assertSame(
            [
                'fact-allocation-v1',
                'fact-allocation-v2',
            ],
            $planVersions
        );

        Http::assertSentCount(2);
    }

    public function test_forged_v43_composition_contract_is_rejected(): void
    {
        $payload = $this->compositionInput()->payload;

        $policy = SharedEditorialWritingPolicy::apply(
            $payload['policy'],
            EditorialCompositionPolicy::COMPACT_VERSION
        );

        $policy['editorial_composition']['writer_timeout_seconds'] = 60;

        try {
            EditorialCompositionPolicy::enabled($policy);
            $this->fail('Forged V4.3 timeout was accepted.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame(
                'generator_configuration',
                $error->reason
            );
        }
    }

    private function configureProvider(): void
    {
        config([
            'content_generation.enabled' => true,
            'destination_research.maintenance' => false,
            'destination_research.anthropic.api_key' =>
                'fixture-composition-v43-key',
        ]);
    }
}