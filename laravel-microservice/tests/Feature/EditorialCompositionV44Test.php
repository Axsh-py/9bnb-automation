<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\ReviewEditorialQuality;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use Tests\Support\EditorialCompositionFixtures;
use Tests\TestCase;

class EditorialCompositionV44Test extends TestCase
{
    use EditorialCompositionFixtures;

    public function test_v42_and_v43_contracts_remain_frozen_while_v44_is_independent(): void
    {
        $v42 = SharedEditorialWritingPolicy::definition(
            EditorialCompositionPolicy::VERSION
        );

        $v43 = SharedEditorialWritingPolicy::definition(
            EditorialCompositionPolicy::COMPACT_VERSION
        );

        $v44 = SharedEditorialWritingPolicy::definition(
            EditorialCompositionPolicy::GROUNDED_VERSION
        );

        $composition44 = EditorialCompositionPolicy::definition(
            1,
            EditorialCompositionPolicy::GROUNDED_VERSION
        );

        $this->assertSame(
            '9974c4480eb2e8d0469a34a6efa69fc6bc9b1092ca6975df312c3379230a393a',
            $v42['prompt_sha256']
        );

        $this->assertSame($v42, $v43);

        $this->assertSame(
            'hospitality-editorial-v1.3',
            $v44['version']
        );

        $this->assertSame(
            '95571d3636bf7f1297959f3a6750a573e822c8d74278cfbc6342e8aae8ade08a',
            $v44['prompt_sha256']
        );

        $this->assertNotSame(
            $v43['prompt_sha256'],
            $v44['prompt_sha256']
        );

        $this->assertSame(
            'editorial-composition-v3',
            $composition44['version']
        );

        $this->assertSame(
            'explicit-findings-v2',
            $composition44['quality_version']
        );

        $this->assertSame(
            'identity-location-v2',
            $composition44['semantic_scope_version']
        );

        $this->assertSame(
            'fact-allocation-v2',
            $composition44['plan_version']
        );

        $this->assertSame(
            120,
            $composition44['writer_timeout_seconds']
        );
    }

    public function test_v44_adds_grounding_refinement_without_changing_v43_instructions(): void
    {
        $payload43 = $this->compositionInput()->payload;

        $payload43['policy'] =
            SharedEditorialWritingPolicy::apply(
                $payload43['policy'],
                EditorialCompositionPolicy::COMPACT_VERSION
            );

        $payload44 = $this->compositionInput()->payload;

        $payload44['policy'] =
            SharedEditorialWritingPolicy::apply(
                $payload44['policy'],
                EditorialCompositionPolicy::GROUNDED_VERSION
            );

        $instructions43 =
            SharedEditorialWritingPolicy::instructions(
                new GenerationInput($payload43)
            );

        $instructions44 =
            SharedEditorialWritingPolicy::instructions(
                new GenerationInput($payload44)
            );

        $this->assertStringNotContainsString(
            'EDITORIAL GROUNDING 1.3:',
            $instructions43
        );

        $this->assertStringContainsString(
            'EDITORIAL GROUNDING 1.3:',
            $instructions44
        );

        $this->assertStringContainsString(
            'distance_meters is the sole authority',
            $instructions44
        );
    }

    public function test_attempt64_style_null_distance_proximity_is_v44_only_finding(): void
    {
        $article = $this->cleanComposition();

        $paragraph =& $article['sections'][1]['paragraphs'][0];

        $localId = $paragraph['local_evidence_ids'][0] ?? null;

        $this->assertNotNull($localId);

        $payload43 = $this->compositionInput()->payload;
        $name = null;

        foreach ($payload43['local_guide']['items'] as &$item) {
            if (($item['local_evidence_id'] ?? null) === $localId) {
                $item['distance_meters'] = null;
                $name = $item['name'];
                break;
            }
        }
        unset($item);

        $this->assertNotNull($name);

        $paragraph['text'] =
            $name
            .' is near the property, while the remainder of this paragraph '
            .'retains only an intentionally simple local-guide statement.';

        $payload44 = $payload43;

        $payload43['policy'] =
            SharedEditorialWritingPolicy::apply(
                $payload43['policy'],
                EditorialCompositionPolicy::COMPACT_VERSION
            );

        $payload44['policy'] =
            SharedEditorialWritingPolicy::apply(
                $payload44['policy'],
                EditorialCompositionPolicy::GROUNDED_VERSION
            );

        $review43 =
            app(ReviewEditorialQuality::class)->handle(
                $article,
                new GenerationInput($payload43)
            );

        $review44 =
            app(ReviewEditorialQuality::class)->handle(
                $article,
                new GenerationInput($payload44)
            );

        $codes43 = array_column($review43['findings'], 'code');
        $codes44 = array_column($review44['findings'], 'code');

        $this->assertNotContains(
            'unsupported_proximity_wording',
            $codes43
        );

        $this->assertContains(
            'unsupported_proximity_wording',
            $codes44
        );

        $finding = collect($review44['findings'])->first(
            fn (array $finding) =>
                ($finding['code'] ?? null) ===
                'unsupported_proximity_wording'
        );

        $this->assertSame(
            'sections.1.paragraphs.0',
            $finding['path'] ?? null
        );
    }

    public function test_v44_does_not_flag_same_null_distance_item_without_proximity_language(): void
    {
        $article = $this->cleanComposition();

        $paragraph =& $article['sections'][1]['paragraphs'][0];

        $localId = $paragraph['local_evidence_ids'][0] ?? null;
        $this->assertNotNull($localId);

        $payload = $this->compositionInput()->payload;
        $name = null;

        foreach ($payload['local_guide']['items'] as &$item) {
            if (($item['local_evidence_id'] ?? null) === $localId) {
                $item['distance_meters'] = null;
                $name = $item['name'];
                break;
            }
        }
        unset($item);

        $this->assertNotNull($name);

        $paragraph['text'] =
            $name
            .' appears in the local guide with a distinct cited detail '
            .'and no statement about distance from the property.';

        $payload['policy'] =
            SharedEditorialWritingPolicy::apply(
                $payload['policy'],
                EditorialCompositionPolicy::GROUNDED_VERSION
            );

        $review =
            app(ReviewEditorialQuality::class)->handle(
                $article,
                new GenerationInput($payload)
            );

        $this->assertNotContains(
            'unsupported_proximity_wording',
            array_column($review['findings'], 'code')
        );
    }

    public function test_v44_does_not_treat_a_real_server_distance_as_null_distance(): void
    {
        $article = $this->cleanComposition();

        $paragraph =& $article['sections'][1]['paragraphs'][0];

        $localId = $paragraph['local_evidence_ids'][0] ?? null;
        $this->assertNotNull($localId);

        $payload = $this->compositionInput()->payload;
        $name = null;

        foreach ($payload['local_guide']['items'] as &$item) {
            if (($item['local_evidence_id'] ?? null) === $localId) {
                $item['distance_meters'] = 1250;
                $name = $item['name'];
                break;
            }
        }
        unset($item);

        $this->assertNotNull($name);

        $paragraph['text'] =
            $name
            .' is recorded at a server-computed straight-line distance '
            .'of 1,250 meters from the property.';

        $payload['policy'] =
            SharedEditorialWritingPolicy::apply(
                $payload['policy'],
                EditorialCompositionPolicy::GROUNDED_VERSION
            );

        $review =
            app(ReviewEditorialQuality::class)->handle(
                $article,
                new GenerationInput($payload)
            );

        $this->assertNotContains(
            'unsupported_proximity_wording',
            array_column($review['findings'], 'code')
        );
    }
}