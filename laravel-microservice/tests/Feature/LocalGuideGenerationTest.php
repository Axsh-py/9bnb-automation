<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\PropertyContentStatus;
use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\LocalGuidePolicy;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\DestinationIntelligence\FindDestinationsDueForResearch;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Domain\ResearchEvidence\ExtractLocalEvidence;
use App\Domain\ResearchEvidence\ResearchSourceContent;
use App\Jobs\GenerateClaimedContentDraft;
use App\Models\ContentDraft;
use App\Models\ContentGenerationInput;
use App\Models\PropertySnapshot;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\URL;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\LocalGuideFixtures;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class LocalGuideGenerationTest extends TestCase
{
    use ContentOpportunityFixtures;
    use LocalGuideFixtures;
    use UsesResearchTestSchema;

    public function test_rich_local_guide_has_frozen_citations_verified_links_and_unpublished_review_state(): void
    {
        $this->fakeLocalEvidence([]);
        $item = $this->localItem();
        $this->app->instance(ExtractLocalEvidence::class, new class($item) implements ExtractLocalEvidence
        {
            public function __construct(private array $template) {}

            public function handle(ResearchSourceContent $source, array $geography, ?float $deadline = null): array
            {
                $suffix = str_ends_with($source->url->value, '/0') ? 'North' : 'South';
                $items = [];
                foreach (['restaurant', 'cafe', 'museum', 'park'] as $category) {
                    $name = ucfirst($category).' '.$suffix;
                    $description = $name.' in Puebla contains a permanent display of regional crafts. The collection includes pottery, woven textiles, carved wooden objects, decorative tiles, painted vessels, metal ornaments, ceremonial clothing, historic photographs, illustrated maps, household utensils, and locally made furniture. The central gallery presents traditional techniques used by craftspeople from the region. Its exhibits describe the materials used in pottery production, the preparation of clay, the development of decorative patterns, the use of different pigments, and the history of textile weaving. The courtyard contains a separate collection of stone carvings and inscriptions.';
                    $items[] = array_replace($this->template, ['name' => $name, 'category' => $category, 'description' => $description]);
                }

                return ['status' => 'completed', 'items' => $items, 'version' => 'verified-local-evidence-v1'];
            }
        });
        $f = $this->finalizedResearch(2);
        $this->activate();
        $property = $this->property($f->destination_id);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->assertCount(8, $owned->input->payload['local_guide']['items']);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                $facts = array_column($input->payload['property']['facts'], 'value', 'path');
                $sections = [['heading' => 'About the property', 'paragraphs' => [['text' => $facts['description'].' The house has '.$facts['bedrooms'].' bedrooms.',
                    'property_fact_paths' => ['description', 'bedrooms'], 'evidence_claim_ids' => [], 'local_evidence_ids' => []]]]];
                foreach ($input->payload['local_guide']['items'] as $item) {
                    $sections[] = ['heading' => $item['name'], 'paragraphs' => [['text' => $item['description'], 'property_fact_paths' => [],
                        'evidence_claim_ids' => [], 'local_evidence_ids' => [$item['local_evidence_id']]]]];
                }

                $sections[] = ['heading' => 'Places in the wider area', 'paragraphs' => [['text' => 'The restaurants, cafes, museums and parks are in Puebla.',
                    'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => array_column($input->payload['local_guide']['items'], 'local_evidence_id')]]];

                return ['title' => 'Local places in Puebla', 'excerpt' => 'Explore documented places in the wider Puebla area.', 'sections' => $sections];
            }
        });
        $this->assertTrue(app(EvaluateContentGeneration::class)->execute($owned));
        $draft = ContentDraft::where('request_id', $request->id)->sole();
        $this->assertGreaterThanOrEqual(700, $draft->word_count);
        $this->assertSame('needs_review', $draft->review_status);
        $this->assertSame('not_published', $draft->publication_status);
        $this->assertSame(16, DB::table('content_draft_local_groundings')->count());
        $this->assertStringContainsString('[Verified source](https://puebla.gob.mx/news/', $draft->body_markdown);
        $units = json_decode(DB::table('content_semantic_candidates')->sole()->scoped_units, true);
        $this->assertCount(1, $units[2]['cited_sources']);
        $this->assertSame('local_evidence', $units[2]['cited_sources'][0]['kind']);
        $this->assertArrayNotHasKey('latitude', $units[2]['cited_sources'][0]['value']);
        $this->assertNull(app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow));
        $this->assertSame(1, ContentDraft::count());
        $before = $draft->getAttributes();
        $updated = app(StorePropertySnapshot::class)->handle(array_replace($property->attributesToArray(), ['bedrooms' => 4,
            'source_updated_at' => $this->researchNow->toIso8601String()]), $property->destination_id);
        $revision = app(RequestAutomaticPropertyDraft::class)->handle($updated->id, 'en', $this->researchNow);
        $next = app(ClaimContentGeneration::class)->handle($revision->id, $this->researchNow);
        $this->assertTrue(app(EvaluateContentGeneration::class)->execute(app(EvaluateContentGeneration::class)->begin($next->id, $next->ownership_token, $this->researchNow)));
        $this->assertSame($before, $draft->fresh()->getAttributes());
        $this->assertSame(2, ContentDraft::count());
        $this->assertStringContainsString('4 bedrooms', ContentDraft::orderByDesc('id')->first()->body_markdown);
        $this->assertSame(0, ContentDraft::where('publication_status', '<>', 'not_published')->count());
        foreach (['destination_local_evidence', 'content_draft_local_groundings'] as $table) {
            try {
                DB::transaction(fn () => DB::table($table)->delete());
                $this->fail('Local provenance was mutable.');
            } catch (QueryException $error) {
                $this->assertStringContainsString('immutable content audit', $error->getMessage());
            }
        }
        $detail = app(PropertyContentStatus::class)->detail($updated->public_id, $draft->id);
        $this->assertSame(8, $detail['local_guide']['verified_count']);
        $this->assertSame($draft->id, $detail['draft']['id']);
        $this->assertNotEmpty($detail['local_guide']['paragraph_links']);
        $this->assertStringNotContainsString('latitude', json_encode($detail['local_guide']));
        $url = URL::temporarySignedRoute('content-studio.show', now()->addHour(), ['draft' => $draft->id], absolute: false);
        $this->assertSame(2, $detail['local_guide']['source_count']);
        $link = $detail['local_guide']['paragraph_links'][1][0][0];
        $this->assertSame('puebla.gob.mx', $link['name']);
        $this->assertSame('Government source', $link['source_type']);
        $this->assertNull($link['supports'][0]['locate_url']);
        $this->assertSame('Patio Restaurant in Puebla serves regional dishes in its dining room.', $link['supports'][0]['excerpts'][0]);
        $grouped = $detail['local_guide']['paragraph_links'][9][0];
        $this->assertCount(2, $grouped);
        $this->assertCount(4, $grouped[0]['supports']);
        $this->assertCount(4, $grouped[1]['supports']);
        $this->assertNotSame($grouped[0]['url'], $grouped[1]['url']);
        $this->assertSame(8, count(array_unique(array_merge(array_column($grouped[0]['supports'], 'local_evidence_id'), array_column($grouped[1]['supports'], 'local_evidence_id')))));
        $this->get($url)->assertOk()->assertSee('Supporting passage:')->assertSee('Government source')->assertSee('rel="noopener noreferrer"', false);
    }

    public function test_v3_without_local_evidence_keeps_short_property_drafts_working(): void
    {
        $f = $this->finalizedResearch(0);
        $this->activate();
        $property = $this->property($f->destination_id);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                return ['title' => 'Casa Patio in Puebla', 'excerpt' => 'Property details for Casa Patio, a house in Puebla.', 'sections' => [[
                    'heading' => 'Property details', 'paragraphs' => [['text' => collect($input->payload['property']['facts'])->firstWhere('path', 'description')['value'],
                        'property_fact_paths' => ['description'], 'evidence_claim_ids' => [], 'local_evidence_ids' => []]],
                ]]];
            }
        });
        $engine = app(EvaluateContentGeneration::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->assertSame([], $owned->input->payload['local_guide']['items']);
        $this->assertSame('unavailable', $owned->input->payload['local_guide']['status']);
        $this->assertTrue($engine->execute($owned));
        $draft = ContentDraft::sole();
        $this->assertLessThan(220, $draft->word_count);
        $this->assertStringNotContainsString('https://', $draft->body_markdown);
        $this->assertSame('not_published', $draft->publication_status);
    }

    public function test_database_rejects_substituted_local_sources_geography_and_distance(): void
    {
        $this->fakeLocalEvidence([$this->localItem()]);
        $f = $this->finalizedResearch(1);
        $this->activate();
        $property = $this->property($f->destination_id);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $mutation = null;
        ContentGenerationInput::creating(function (ContentGenerationInput $input) use (&$mutation) {
            if ($mutation !== null) {
                $payload = $input->payload;
                $payload['local_guide']['items'][0][$mutation[0]] = $mutation[1];
                $input->payload = $payload;
            }
        });
        foreach ([['source_url', 'https://unrelated.example/guessed'], ['destination_id', 999999], ['distance_meters', 100]] as $change) {
            $mutation = $change;
            try {
                app(EvaluateContentGeneration::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
                $this->fail('Substituted local evidence entered the frozen manifest.');
            } catch (QueryException $error) {
                $this->assertStringContainsString('local guide must match fresh finalized evidence and exact property distance', $error->getMessage());
            }
            $this->assertSame(0, ContentGenerationInput::count());
        }
        $mutation = null;
        $this->assertNotNull(app(EvaluateContentGeneration::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow));
    }

    public function test_dated_events_are_not_evergreen_recommendations_and_original_evidence_is_preserved(): void
    {
        $this->fakeLocalEvidence([
            $this->localItem(['name' => 'Feria del Maiz', 'category' => 'activity', 'description' => 'Feria gastronómica celebrada el 27 de septiembre con comida y música.']),
            $this->localItem(['name' => 'Future concert', 'category' => 'activity', 'description' => 'A concert scheduled for December 31 with a local orchestra.']),
            $this->localItem(['name' => 'Calendar event', 'category' => 'activity', 'description' => 'An event scheduled for 2026-10-01 at the cultural centre.']),
            $this->localItem(['name' => 'Festival without its dates', 'category' => 'activity', 'description' => 'A festival at the cultural centre.', 'excerpts' => ['Festival del 25 al 27 de septiembre.']]),
            $this->localItem(['name' => 'Permanent walking tour', 'category' => 'activity', 'description' => 'A walking tour along Calle 5 de Mayo with departures every Monday at 10:00.']),
            $this->localItem(['name' => 'Historic museum', 'category' => 'museum', 'description' => 'The museum opened on May 5, 1980 and contains regional pottery.']),
        ]);
        $finalization = $this->finalizedResearch(1);
        $this->activate();
        $property = $this->property($finalization->destination_id);

        $items = json_decode(DB::selectOne('SELECT local_guide_catalogue(?,?) AS items', [$property->id, $this->researchNow])->items, true);
        $this->assertEqualsCanonicalizing(['Permanent walking tour', 'Historic museum'], array_column($items, 'name'));
        $this->assertDatabaseCount('destination_local_evidence', 6);
        $this->assertDatabaseHas('destination_local_evidence', ['name' => 'Feria del Maiz']);
        $this->assertDatabaseHas('destination_local_evidence', ['name' => 'Future concert']);
    }

    public function test_dated_events_cannot_crowd_permanent_places_out_of_category_limits(): void
    {
        $this->fakeLocalEvidence([]);
        $template = $this->localItem();
        $this->app->instance(ExtractLocalEvidence::class, new class($template) implements ExtractLocalEvidence
        {
            public function __construct(private array $template) {}

            public function handle(ResearchSourceContent $source, array $geography, ?float $deadline = null): array
            {
                $dated = str_ends_with($source->url->value, '/0');
                $items = [];
                for ($index = 1; $index <= 6; $index++) {
                    $items[] = array_replace($this->template, ['name' => ($dated ? 'Calendar festival ' : 'Permanent museum ').$index,
                        'category' => $dated ? 'activity' : 'museum',
                        'description' => $dated ? 'A festival on October 1 with music and food.' : 'A permanent museum displaying regional pottery and textiles.']);
                }

                return ['status' => 'completed', 'items' => $items, 'version' => 'verified-local-evidence-v1'];
            }
        });
        $finalization = $this->finalizedResearch(2);
        $this->activate();
        $property = $this->property($finalization->destination_id);

        $items = json_decode(DB::selectOne('SELECT local_guide_catalogue(?,?) AS items', [$property->id, $this->researchNow])->items, true);
        $this->assertCount(6, $items);
        $this->assertSame(['museum'], array_values(array_unique(array_column($items, 'category'))));
        $this->assertDatabaseCount('destination_local_evidence', 12);
    }

    protected function activate(): void
    {
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full', 'content_generation.policy.enabled' => true,
            'content_generation.policy.create_locale' => 'en', 'property_ingestion.source_system' => '9bnb_main_website']);
        app(RecordContentGenerationPolicy::class)->handle(LocalGuidePolicy::apply(config('content_generation.policy')));
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
    }

    public function test_new_property_demands_reusable_research_once_and_outage_allows_bounded_fallback(): void
    {
        $f = $this->finalizedResearch(0);
        $this->activate();
        config(['local_guide.enabled' => true]);
        $property = $this->property($f->destination_id);
        $at = $this->researchNow->addSecond();
        $automatic = app(RequestAutomaticPropertyDraft::class);
        $this->assertNull($automatic->handle($property->id, 'en', $at));
        $this->assertNull($automatic->handle($property->id, 'en', $at));
        $this->assertSame(1, DB::table('content_local_research_demands')->count());
        $this->assertTrue(app(FindDestinationsDueForResearch::class)->query($at)->where('destination_id', $property->destination_id)->exists());
        $this->assertNotNull($automatic->handle($property->id, 'en', $at->addMinutes(45)));
        $this->assertSame(1, DB::table('content_generation_requests')->count());
    }

    public function test_semantic_rejection_uses_normal_retry_budget_and_preserves_attempt_audit(): void
    {
        $f = $this->finalizedResearch(0);
        $this->activate();
        $property = $this->property($f->destination_id);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow);
        $response = ['title' => 'Casa Patio in Puebla', 'excerpt' => 'Property details for Casa Patio, a house in Puebla.', 'sections' => [[
            'heading' => 'Property details', 'paragraphs' => [['text' => $property->description.' It is ideal for families.',
                'property_fact_paths' => ['description'], 'evidence_claim_ids' => [], 'local_evidence_ids' => []]],
        ]]];
        $this->mock(GenerateContentDraft::class)->shouldReceive('handle')->times(3)->andReturn($response);
        $this->app->instance(SemanticGroundingVerifier::class, new class implements SemanticGroundingVerifier
        {
            public function verify(array $units, array $policy): array
            {
                return array_map(fn ($unit) => ['verdict' => 'rejected', 'category' => 'unsupported_suitability',
                    'spans' => [['start' => 0, 'length' => 1, 'category' => 'unsupported_suitability']]], $units);
            }
        });
        $at = $this->researchNow;
        for ($failure = 1; $failure <= 3; $failure++) {
            $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $at);
            $this->travelTo($at);
            (new GenerateClaimedContentDraft($evaluation->id, $evaluation->ownership_token))->handle(app(EvaluateContentGeneration::class));
            $evaluation->refresh();
            $this->assertSame($failure, $evaluation->failure_count);
            $this->assertSame($failure === 3 ? 'exhausted' : 'retry_wait', $evaluation->status);
            $this->assertSame('grounding_failed', $evaluation->reason_code);
            if ($failure < 3) {
                $this->assertSame(900, (int) $at->diffInSeconds($evaluation->retry_at));
                $at = $evaluation->retry_at;
            }
        }
        $this->assertSame(0, ContentDraft::count());
        $this->assertSame(3, DB::table('content_semantic_decisions')->where('verdict', 'rejected')->count());
        $this->assertNull(app(ClaimContentGeneration::class)->handle($request->id, $at->addDay()));
    }

    private function property(int $destination): PropertySnapshot
    {
        return app(StorePropertySnapshot::class)->handle([
            'source_system' => '9bnb_main_website', 'source_property_id' => 'guide-property', 'title' => 'Casa Patio', 'property_type' => 'House',
            'property_status' => 'listed', 'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'bedrooms' => 3, 'bathrooms' => 2, 'guest_capacity' => 6, 'amenities' => ['Kitchen', 'Patio', 'Garden'],
            'description' => 'Casa Patio is a house in Puebla with a kitchen, a dining room, a living room, a patio, and a garden. The kitchen contains a stove, an oven, a refrigerator, a sink, cupboards, and a preparation counter. The dining room contains a wooden table and dining chairs. The living room contains a sofa, armchairs, a coffee table, bookshelves, lamps, and framed prints. The patio contains outdoor chairs and a table. The garden contains trees, shrubs, potted plants, stone paths, flower beds, and a small ornamental pond. The house also has bedrooms, bathrooms, storage cupboards, and a laundry room.',
            'source_updated_at' => $this->researchNow->subHour()->toIso8601String(),
        ], $destination);
    }
}
