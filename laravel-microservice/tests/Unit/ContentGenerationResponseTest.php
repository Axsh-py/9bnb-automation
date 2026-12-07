<?php

namespace Tests\Unit;

use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\ValidateContentDraftResponse;
use PHPUnit\Framework\TestCase;

class ContentGenerationResponseTest extends TestCase
{
    private function input(bool $property = true): GenerationInput
    {
        $facts = $property ? [
            ['path' => 'title', 'value' => 'Casa Sol'],
            ['path' => 'bedrooms', 'value' => '3'],
            ['path' => 'amenities.0', 'value' => 'Private pool'],
            ['path' => 'features.0', 'value' => 'Shaded terrace'],
        ] : [];

        return new GenerationInput([
            'request_id' => 1,
            'request_kind' => $property ? 'property' : 'opportunity',
            'destination' => ['id' => 8, 'name' => 'Example Destination', 'location_type' => 'city', 'city' => 'Example Destination', 'region' => 'Region', 'country' => 'Mexico', 'country_code' => 'MX'],
            'locale' => 'en', 'action' => 'create', 'content_type' => 'article', 'generation_mode' => 'full_draft',
            'property' => $property ? ['snapshot_id' => 2, 'source_system' => 'fixture', 'source_property_id' => 'p-1', 'facts' => $facts] : null,
            'opportunity' => $property ? null : ['id' => 4, 'action' => 'create', 'content_type' => 'article', 'target_existing_content_id' => null, 'priority' => 'medium', 'reason_code' => 'meaningful_new_surface', 'subject_fingerprint' => str_repeat('a', 64)],
            'claims' => [['evidence_claim_id' => 11, 'statement' => 'A verified cultural venue opened in the destination in 2026.', 'category' => 'opening', 'event_date' => '2026-09-01', 'classification' => 'new_meaningful']],
            'policy_id' => 1, 'policy_fingerprint' => str_repeat('b', 64),
            'policy' => ['limits' => ['title' => 140, 'excerpt' => 320, 'heading' => 160, 'paragraph' => 1800, 'sections' => 10, 'paragraphs_per_section' => 4, 'min_words' => 40, 'max_words' => 1800]],
        ]);
    }

    private function valid(bool $property = true): array
    {
        $text = $property
            ? 'Casa Sol is a 3 bedroom property with a Private pool and a Shaded terrace. These supplied property facts describe the stay without adding unsupported claims, distances, prices, rankings, or local recommendations.'
            : 'A verified cultural venue opened in the destination in 2026. This draft stays limited to that verified development and does not infer opening hours, prices, distances, rankings, or other local recommendations.';
        $ground = $property ? ['evidence_claim_ids' => [], 'property_fact_paths' => ['title', 'bedrooms', 'amenities.0', 'features.0']] : ['evidence_claim_ids' => [11], 'property_fact_paths' => []];

        return [
            'title' => $property ? 'A grounded look at Casa Sol' : 'A verified destination development',
            'excerpt' => $property ? 'A factual overview of Casa Sol based only on supplied property details.' : 'A factual overview based only on one verified destination development.',
            'sections' => [
                ['heading' => 'Overview', 'paragraphs' => [array_merge(['text' => $text], $ground)]],
                ['heading' => 'What the verified information supports', 'paragraphs' => [array_merge(['text' => $text], $ground)]],
            ],
        ];
    }

    public function test_accepts_grounded_property_draft(): void
    {
        $result = (new ValidateContentDraftResponse)->handle(json_encode($this->valid(), JSON_THROW_ON_ERROR), $this->input());
        $this->assertSame('A grounded look at Casa Sol', $result['title']);
    }

    public function test_accepts_grounded_opportunity_draft(): void
    {
        $result = (new ValidateContentDraftResponse)->handle(json_encode($this->valid(false), JSON_THROW_ON_ERROR), $this->input(false));
        $this->assertCount(2, $result['sections']);
    }

    public function test_rejects_unknown_evidence_claim(): void
    {
        $draft = $this->valid(false);
        $draft['sections'][0]['paragraphs'][0]['evidence_claim_ids'] = [999];
        $this->expectException(ContentGenerationUnavailable::class);
        (new ValidateContentDraftResponse)->handle(json_encode($draft, JSON_THROW_ON_ERROR), $this->input(false));
    }

    public function test_rejects_invented_number_not_present_in_grounding(): void
    {
        $draft = $this->valid();
        $draft['sections'][0]['paragraphs'][0]['text'] .= ' It is 5 minutes from the beach.';
        $this->expectException(ContentGenerationUnavailable::class);
        (new ValidateContentDraftResponse)->handle(json_encode($draft, JSON_THROW_ON_ERROR), $this->input());
    }

    public function test_rejects_urls_and_markdown_links(): void
    {
        $draft = $this->valid();
        $draft['sections'][0]['paragraphs'][0]['text'] .= ' Visit https://example.com now.';
        $this->expectException(ContentGenerationUnavailable::class);
        (new ValidateContentDraftResponse)->handle(json_encode($draft, JSON_THROW_ON_ERROR), $this->input());
    }

    public function test_rejects_unreferenced_property_fact(): void
    {
        $draft = $this->valid();
        $draft['sections'][0]['paragraphs'][0]['property_fact_paths'] = ['amenities.99'];
        $this->expectException(ContentGenerationUnavailable::class);
        (new ValidateContentDraftResponse)->handle(json_encode($draft, JSON_THROW_ON_ERROR), $this->input());
    }

    public function test_rejects_duplicate_headings(): void
    {
        $draft = $this->valid();
        $draft['sections'][1]['heading'] = ' overview ';
        $this->expectException(ContentGenerationUnavailable::class);
        (new ValidateContentDraftResponse)->handle(json_encode($draft, JSON_THROW_ON_ERROR), $this->input());
    }

    public function test_rejects_html_and_unsupported_numbers_in_headings(): void
    {
        foreach (['<img src=x onerror=alert(1)>', 'A 5 bedroom stay'] as $heading) {
            $draft = $this->valid();
            $draft['sections'][0]['heading'] = $heading;
            try {
                (new ValidateContentDraftResponse)->handle(json_encode($draft), $this->input());
                $this->fail('Unsafe heading accepted.');
            } catch (ContentGenerationUnavailable) {
                $this->assertTrue(true);
            }
        }
    }

    public function test_rejects_numeric_keyed_objects_in_place_of_arrays(): void
    {
        $draft = $this->valid();
        $draft['sections'] = (object) $draft['sections'];
        $this->expectException(ContentGenerationUnavailable::class);
        (new ValidateContentDraftResponse)->handle(json_encode($draft), $this->input());
    }

    public function test_exact_decimal_measurement_can_be_written_without_trailing_zero(): void
    {
        $payload = $this->input()->payload;
        $payload['property']['facts'][1]['value'] = '3.0';
        $this->assertSame($this->valid(), (new ValidateContentDraftResponse)->handle(json_encode($this->valid()), new GenerationInput($payload)));
    }

    public function test_english_price_grouping_preserves_exact_grounded_numeric_value(): void
    {
        $payload = $this->input()->payload;
        $payload['property']['facts'][] = ['path' => 'nightly_price', 'value' => '5500.00'];
        foreach (['5500', '5500.00', '5,500', '5,500.00'] as $price) {
            $draft = $this->valid();
            $draft['sections'][0]['paragraphs'][0]['text'] .= " The recorded nightly rate is {$price}.";
            $draft['sections'][0]['paragraphs'][0]['property_fact_paths'][] = 'nightly_price';
            $this->assertSame($draft, (new ValidateContentDraftResponse)->handle(json_encode($draft), new GenerationInput($payload)));
        }
    }

    public function test_changed_and_malformed_prices_are_still_rejected_with_safe_diagnostics(): void
    {
        $payload = $this->input()->payload;
        $payload['property']['facts'][] = ['path' => 'nightly_price', 'value' => '5500.00'];
        foreach (['5,500.01', '55,000', '5,50', '5.500'] as $price) {
            $draft = $this->valid();
            $draft['sections'][0]['paragraphs'][0]['text'] .= " The recorded nightly rate is {$price}.";
            $draft['sections'][0]['paragraphs'][0]['property_fact_paths'][] = 'nightly_price';
            try {
                (new ValidateContentDraftResponse)->handle(json_encode($draft), new GenerationInput($payload));
                $this->fail('Different or malformed price accepted.');
            } catch (ContentGenerationUnavailable $error) {
                $this->assertSame('grounding_failed', $error->reason);
                $this->assertSame('unsupported_number', $error->validationRule);
                $this->assertSame('sections.0.paragraphs.0', $error->validationPath);
                $this->assertSame('grounding_failed', $error->getMessage());
            }
        }
    }

    public function test_english_grouping_is_not_assumed_for_other_locales_or_unlinked_price(): void
    {
        foreach (['locale', 'missing_grounding'] as $case) {
            $payload = $this->input()->payload;
            $payload['property']['facts'][] = ['path' => 'nightly_price', 'value' => '5500.00'];
            $draft = $this->valid();
            $draft['sections'][0]['paragraphs'][0]['text'] .= ' The recorded nightly rate is 5,500.00.';
            if ($case === 'locale') {
                $payload['locale'] = 'es';
                $draft['sections'][0]['paragraphs'][0]['property_fact_paths'][] = 'nightly_price';
            }
            try {
                (new ValidateContentDraftResponse)->handle(json_encode($draft), new GenerationInput($payload));
                $this->fail('Unsupported locale or unlinked price accepted.');
            } catch (ContentGenerationUnavailable $error) {
                $this->assertSame('unsupported_number', $error->validationRule);
            }
        }
    }

    public function test_wire_schema_only_enumerates_exact_available_claims_and_property_paths(): void
    {
        $schema = ValidateContentDraftResponse::schema($this->input());
        $paragraph = $schema['properties']['sections']['items']['properties']['paragraphs']['items']['properties'];
        $this->assertSame([11], $paragraph['evidence_claim_ids']['items']['enum']);
        $this->assertSame(['title', 'bedrooms', 'amenities.0', 'features.0'], $paragraph['property_fact_paths']['items']['enum']);
    }

    public function test_diagnostics_discard_arbitrary_provider_text(): void
    {
        $error = new ContentGenerationUnavailable('grounding_failed', validationRule: 'untrusted provider text', validationPath: 'untrusted provider text');
        $this->assertNull($error->validationRule);
        $this->assertNull($error->validationPath);
        $this->assertSame('grounding_failed', $error->getMessage());
    }

    public function test_word_count_diagnostic_counts_only_paragraph_text_and_preserves_rejection(): void
    {
        $payload = $this->input()->payload;
        $payload['policy']['limits']['min_words'] = 1000;
        $draft = $this->valid();
        try {
            (new ValidateContentDraftResponse)->handle(json_encode($draft), new GenerationInput($payload));
            $this->fail('Thin content accepted.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('thin_content', $error->reason);
            $this->assertSame('word_count', $error->validationRule);
            $this->assertSame('body', $error->validationPath);
            $this->assertSame(64, $error->observedWords);
            $this->assertSame('thin_content', $error->getMessage());
            $this->assertSame($draft, $error->rejectedDraft());
            $this->assertStringNotContainsString($draft['title'], json_encode($error));
            $this->assertStringNotContainsString($draft['sections'][0]['paragraphs'][0]['text'], json_encode($error));
        }
        $error = new ContentGenerationUnavailable('grounding_failed', validationRule: 'word_count', observedWords: 42);
        $this->assertNull($error->observedWords);
        $this->assertNull((new ContentGenerationUnavailable('thin_content', validationRule: 'word_count', observedWords: 100001))->observedWords);
        $this->assertNull((new ContentGenerationUnavailable('grounding_failed', validationRule: 'word_count', rejectedDraft: $draft))->rejectedDraft());
    }
}
