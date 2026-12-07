<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\PropertyContentStatus;
use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\PersistContentDraft;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Models\ContentDraft;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\EditorialCompositionFixtures;
use Tests\Support\LocalGuideFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class EditorialCompositionPersistenceTest extends TestCase
{
    use ContentOpportunityFixtures;
    use EditorialCompositionFixtures;
    use LocalGuideFixtures;
    use UsesResearchTestSchema;

    private function owned(bool $local = false, string $version = EditorialCompositionPolicy::VERSION): array
    {
        if ($local) {
            $this->fakeLocalEvidence(array_map(fn ($item) => $this->localItem(array_intersect_key($item, array_flip(['name', 'category', 'description']))), $this->compositionInput()->payload['local_guide']['items']));
        }
        $destination = $this->finalizedResearch($local ? 1 : 0)->destination_id;
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full', 'content_generation.policy.enabled' => true,
            'content_generation.policy.create_locale' => 'en', 'content_generation.policy.limits.min_words' => 80,
            'property_ingestion.source_system' => '9bnb_main_website', 'destination_research.maintenance' => false,
            'destination_research.anthropic.api_key' => 'fixture-composition-key']);
        $policy = SharedEditorialWritingPolicy::apply(config('content_generation.policy'), $version);
        app(RecordContentGenerationPolicy::class)->handle($policy);
        $description = 'A tiled entrance hall leads to a living room with wooden chairs and a dining table. The shelves hold ceramic bowls and glass vases. Framed photographs hang on the walls above the chairs. A separate cupboard contains plates and cups. The living room has a tiled floor and a wooden door. Along the entrance hall, a second shelf holds books about pottery and weaving. The apartment also has a covered terrace with a table and chairs.';
        $property = app(StorePropertySnapshot::class)->handle(['source_system' => '9bnb_main_website', 'source_property_id' => 'composition-fixture',
            'title' => 'Casa Nopal', 'description' => $description, 'property_type' => 'Apartment', 'listing_type' => 'entire', 'property_status' => 'listed',
            'bedrooms' => 3, 'bathrooms' => 2, 'guest_capacity' => 6, 'city' => 'Puebla', 'region' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'amenities' => ['Kitchen', 'Wifi', 'TV', 'Free parking on premises', 'Washer', 'Balcony', 'Pool']], $destination);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $owned = app(EvaluateContentGeneration::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $amenityPaths = collect($owned->input->payload['property']['facts'])->whereIn('value', ['Kitchen', 'Wifi', 'TV', 'Free parking on premises'])->pluck('path')->all();
        $clean = ['title' => 'Casa Nopal in Puebla', 'excerpt' => 'Casa Nopal is an apartment in Puebla, Mexico.', 'sections' => [
            ['heading' => 'About the stay', 'paragraphs' => [$this->paragraph('With three bedrooms and two bathrooms, the apartment has room for up to six guests.', ['bedrooms', 'bathrooms', 'guest_capacity'])]],
            ['heading' => 'The space', 'paragraphs' => [$this->paragraph($description, ['description'])]],
            ['heading' => 'Amenities and everyday essentials', 'paragraphs' => [$this->paragraph('Prepare meals in the kitchen, use Wifi for internet connectivity, or watch television. Free parking on the premises is included.', $amenityPaths)]],
        ]];
        $bad = $clean;
        $bad['sections'][2]['paragraphs'][0]['text'] = 'The apartment includes a kitchen, Wifi, a TV and free parking on premises.';

        return [$owned, $bad, $clean, $property];
    }

    /** The provider's verdicts are fixtures; no test claims to execute a live semantic model. */
    private function fakePipeline(array $bad, array $clean, ?array $rejection = null): object
    {
        $calls = (object) ['writers' => 0, 'semantic' => 0, 'seen' => []];
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function ($request) use ($bad, $clean, $rejection, $calls) {
            $sent = json_decode($request['messages'][0]['content'], true);
            if (isset($sent['cited_sources'])) {
                $this->assertSame(2, $calls->writers);
                $this->assertArrayNotHasKey('editorial_plan', $sent);
                $this->assertArrayNotHasKey('editorial_review', $sent);
                $this->assertArrayNotHasKey('thinking', $request->data());
                $this->assertStringNotContainsString('EDITORIAL COMPOSITION', $request['system']);
                $calls->semantic++;
                $calls->seen[] = $sent;
                $reject = $rejection !== null && str_contains($sent['text'], $rejection['span']);

                return Http::response($this->providerMessage(['supported' => ! $reject, 'unsupported' => $reject ? [$rejection] : []]));
            }
            $calls->writers++;

            return Http::response($this->providerMessage($calls->writers === 1 ? $bad : $clean));
        }]);

        return $calls;
    }

    public static function compositionVersions(): array
    {
        return ['original' => [EditorialCompositionPolicy::VERSION], 'developed' => [EditorialCompositionPolicy::DEVELOPED_VERSION]];
    }

    #[DataProvider('compositionVersions')]
    public function test_semantic_validation_runs_after_rewrite_and_only_final_checked_copy_persists_unpublished(string $version): void
    {
        [$owned, $bad, $clean] = $this->owned(version: $version);
        Queue::fake();
        $calls = $this->fakePipeline($bad, $clean);

        $this->assertTrue(app(EvaluateContentGeneration::class)->execute($owned));

        $draft = ContentDraft::sole();
        $candidate = DB::table('content_semantic_candidates')->sole();
        $checked = json_decode($candidate->response, true);
        $this->assertSame($clean['sections'][2]['paragraphs'][0]['text'], $checked['sections'][2]['paragraphs'][0]['text']);
        $this->assertSame($owned->inputHash, $candidate->input_hash);
        $this->assertGreaterThan(0, $calls->semantic);
        $this->assertSame('passed', DB::table('content_semantic_decisions')->sole()->verdict);
        $this->assertSame('needs_review', $draft->review_status);
        $this->assertSame('not_published', $draft->publication_status);
        $this->assertLessThan(220, $draft->word_count);
        $this->assertFalse(app(PropertyContentStatus::class)->listing()['publishing_enabled']);
        $this->assertDatabaseCount('content_drafts', 1);
        Queue::assertNothingPushed();
    }

    public static function unsupportedClaims(): array
    {
        return ['suitability' => ['Ideal for families.', 'unsupported_suitability'],
            'atmosphere' => ['Enjoy a peaceful evening.', 'unsupported_description'],
            'proximity' => ['The apartment is close to the historic centre.', 'unsupported_location'],
            'functional hint is not an automatic pass' => ['You can prepare meals in the kitchen.', 'insufficient_evidence']];
    }

    public function test_correcting_a_short_response_still_requires_independent_semantic_approval(): void
    {
        [$owned, $bad, $clean] = $this->owned(version: EditorialCompositionPolicy::DEVELOPED_VERSION);
        $bad['sections'] = [$clean['sections'][0]];
        $clean['sections'][2]['paragraphs'][0]['text'] .= ' Ideal for families.';
        Queue::fake();
        Http::preventStrayRequests();
        $calls = $this->fakePipeline($bad, $clean, ['span' => 'Ideal for families.', 'category' => 'unsupported_suitability']);

        try {
            app(EvaluateContentGeneration::class)->execute($owned);
            $this->fail('Correcting length bypassed semantic validation.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('semantic_unsupported', $error->validationRule);
        }

        $this->assertSame(2, $calls->writers);
        $this->assertGreaterThan(0, $calls->semantic);
        $this->assertSame('rejected', DB::table('content_semantic_decisions')->sole()->verdict);
        $this->assertDatabaseCount('content_drafts', 0);
        Queue::assertNothingPushed();
    }

    #[DataProvider('unsupportedClaims')]
    public function test_semantic_rejection_of_rewritten_prose_blocks_all_draft_persistence(string $span, string $category): void
    {
        [$owned, $bad, $clean] = $this->owned();
        $clean['sections'][2]['paragraphs'][0]['text'] .= ' '.$span;
        Queue::fake();
        $calls = $this->fakePipeline($bad, $clean, ['span' => $span, 'category' => $category]);
        try {
            app(EvaluateContentGeneration::class)->execute($owned);
            $this->fail('Semantically rejected prose was persisted.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('semantic_unsupported', $error->validationRule);
        }
        $this->assertSame(2, $calls->writers);
        $this->assertSame('rejected', DB::table('content_semantic_decisions')->sole()->verdict);
        $this->assertDatabaseCount('content_drafts', 0);
        Queue::assertNothingPushed();
    }

    public function test_persistent_editorial_failure_never_reaches_semantic_validation_or_storage(): void
    {
        [$owned, $bad] = $this->owned();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->providerMessage($bad))]);
        try {
            app(EvaluateContentGeneration::class)->execute($owned);
            $this->fail('Poor prose persisted.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('editorial_quality', $error->validationRule);
        }
        Http::assertSentCount(2);
        $this->assertDatabaseCount('content_semantic_candidates', 0);
        $this->assertDatabaseCount('content_drafts', 0);
    }

    public function test_direct_persistence_cannot_bypass_the_editorial_gate(): void
    {
        [$owned, $bad] = $this->owned();
        try {
            app(PersistContentDraft::class)->handle($owned, $bad, $this->researchNow);
            $this->fail('Direct persistence bypassed editorial validation.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('editorial_quality', $error->validationRule);
        }
        Http::assertNothingSent();
        $this->assertDatabaseCount('content_drafts', 0);
    }

    #[DataProvider('compositionVersions')]
    public function test_local_visitor_relevance_and_name_only_plan_retain_exact_frozen_citations_after_rewrite(string $version): void
    {
        [$owned] = $this->owned(local: true, version: $version);
        $this->assertCount(4, $owned->input->payload['local_guide']['items']);
        $ids = array_column($owned->input->payload['local_guide']['items'], 'local_evidence_id', 'name');
        $oldNames = array_column($this->compositionInput()->payload['local_guide']['items'], 'name', 'local_evidence_id');
        $amenities = collect($owned->input->payload['property']['facts'])->whereIn('value', ['Kitchen', 'Wifi', 'TV', 'Free parking on premises'])->pluck('path')->all();
        $remap = function (array $article) use ($ids, $oldNames, $amenities): array {
            foreach ($article['sections'] as &$section) {
                foreach ($section['paragraphs'] as &$paragraph) {
                    $paragraph['local_evidence_ids'] = array_map(fn ($id) => $ids[$oldNames[$id]], $paragraph['local_evidence_ids']);
                    if (in_array('amenities.0', $paragraph['property_fact_paths'], true)) {
                        $paragraph['property_fact_paths'] = $amenities;
                    }
                }
                unset($paragraph);
            }
            unset($section);

            return $article;
        };
        $bad = $remap($this->repetitiveComposition());
        $clean = $remap($this->cleanComposition());
        $calls = $this->fakePipeline($bad, $clean);
        $this->assertTrue(app(EvaluateContentGeneration::class)->execute($owned));
        $this->assertGreaterThan(0, $calls->semantic);
        $actual = DB::table('content_draft_local_groundings')->distinct()->orderBy('local_evidence_id')->pluck('local_evidence_id')->all();
        $expected = array_values($ids);
        sort($expected);
        $this->assertSame($expected, $actual);
        $this->assertSame('not_published', ContentDraft::sole()->publication_status);
        $this->assertSame('passed', DB::table('content_semantic_decisions')->sole()->verdict);
    }

    public function test_previous_draft_and_semantic_records_remain_immutable(): void
    {
        [$owned, $bad, $clean] = $this->owned();
        $this->fakePipeline($bad, $clean);
        $this->assertTrue(app(EvaluateContentGeneration::class)->execute($owned));
        $draft = ContentDraft::sole();
        $before = $draft->getAttributes();
        foreach (['content_drafts' => ['title' => 'Overwritten'], 'content_semantic_decisions' => ['verdict' => 'rejected']] as $table => $changes) {
            try {
                DB::transaction(fn () => DB::table($table)->update($changes));
                $this->fail('Historical record was mutable.');
            } catch (QueryException $error) {
                $this->assertStringContainsString('immutable', $error->getMessage());
            }
        }
        $this->assertSame($before, $draft->fresh()->getAttributes());
    }

    public static function functionalCopy(): array
    {
        return ['kitchen' => ['Kitchen', 'The kitchen gives guests the option to prepare meals.'],
            'wifi' => ['Wifi', 'For internet connectivity, there is a Wifi connection.'], 'television' => ['TV', 'A TV is available for watching television.'],
            'washer' => ['Washer', 'A washer is available for washing laundry.'], 'balcony' => ['Balcony', 'The balcony provides outdoor space at the property.'],
            'pool' => ['Pool', 'The pool provides a place for swimming at the property.'], 'parking' => ['Free parking on premises', 'Free parking on the premises is included.']];
    }

    #[DataProvider('functionalCopy')]
    public function test_functional_candidate_still_requires_provider_pass_on_original_feature_source(string $feature, string $text): void
    {
        [$owned, $bad, $clean] = $this->owned();
        $fact = collect($owned->input->payload['property']['facts'])->firstWhere('value', $feature);
        $clean['sections'][2]['paragraphs'][0] = $this->paragraph($text, [$fact['path']]);
        $calls = $this->fakePipeline($bad, $clean);
        $this->assertTrue(app(EvaluateContentGeneration::class)->execute($owned));
        $unit = collect($calls->seen)->firstWhere('text', $text);
        $this->assertCount(1, $unit['cited_sources']);
        $this->assertSame($feature, $unit['cited_sources'][0]['value']);
        $this->assertArrayNotHasKey('normalized_meaning', $unit['cited_sources'][0]);
        $this->assertSame('not_published', ContentDraft::sole()->publication_status);
    }
}
