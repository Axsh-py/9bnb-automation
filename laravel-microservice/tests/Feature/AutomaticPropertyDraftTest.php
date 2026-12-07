<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\DetectDraftSimilarity;
use App\Domain\ContentGeneration\DispatchContentGeneration;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\FinishContentGenerationAttempt;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Models\ContentDraft;
use App\Models\ContentGenerationEvaluation;
use App\Models\ContentGenerationRequest;
use App\Models\Destination;
use App\Models\PropertySnapshot;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\URL;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class AutomaticPropertyDraftTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    private function activate(): int
    {
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $finalization = $this->finalizedResearch(0);
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full',
            'content_generation.policy.enabled' => true, 'content_generation.policy.create_locale' => 'en',
            'content_generation.policy.limits.min_words' => 40, 'property_ingestion.source_system' => '9bnb_main_website']);
        app(RecordContentGenerationPolicy::class)->handle(config('content_generation.policy'));
        Bus::fake();

        return $finalization->destination_id;
    }

    private function property(int $destination, string $id = 'real-property', array $changes = []): PropertySnapshot
    {
        return app(StorePropertySnapshot::class)->handle(array_replace([
            'source_system' => '9bnb_main_website', 'source_property_id' => $id,
            'title' => 'Casa Patio', 'description' => 'A country house with a kitchen and patio.',
            'property_type' => 'House', 'listing_type' => 'entire', 'property_status' => 'listed',
            'bedrooms' => 3, 'bathrooms' => 2, 'guest_capacity' => 6,
            'city' => 'Puebla', 'region' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'currency' => 'MXN', 'nightly_price' => 2500, 'amenities' => ['Kitchen', 'Patio'],
            'source_updated_at' => $this->researchNow->subHour()->toIso8601String(),
        ], $changes), $destination);
    }

    private function saveDraft(ContentGenerationRequest $request): ContentDraft
    {
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                $facts = collect($input->payload['property']['facts'])->pluck('value', 'path');

                return ['title' => 'A stay at Casa Patio', 'excerpt' => 'A house with a kitchen and patio.', 'sections' => [
                    ['heading' => 'The house', 'paragraphs' => [['text' => 'Casa Patio is a house with '.$facts['bedrooms'].' bedrooms and a kitchen. The supplied room count helps guests compare the house with their accommodation needs. These are property details for planning a stay, without making assumptions about activities or attractions outside the house.',
                        'property_fact_paths' => ['title', 'property_type', 'bedrooms', 'amenities.0'], 'evidence_claim_ids' => []]]],
                    ['heading' => 'Outdoor space', 'paragraphs' => [['text' => 'A patio is listed among the property amenities. Guests considering the house can take that outdoor space into account alongside their own preferences. The description also presents a country house, giving readers another piece of recorded context when considering the accommodation.',
                        'property_fact_paths' => ['description', 'amenities.1'], 'evidence_claim_ids' => []]]],
                ]];
            }
        });
        $evaluation = ContentGenerationEvaluation::where('request_id', $request->id)->first()
            ?? app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->assertNotNull($owned);
        $this->assertSame('property-facts-v1', $owned->input->payload['property_editorial']['seo']['method']);
        $this->assertTrue($engine->execute($owned));

        return ContentDraft::where('request_id', $request->id)->sole();
    }

    public function test_full_scope_is_bounded_and_seeds_each_real_property_once(): void
    {
        $destination = $this->activate();
        $this->property($destination, 'real-a');
        $this->property($destination, 'real-b');
        $this->property($destination, 'real-a__demo_nogoogle');
        $this->property($destination, 'unlisted', ['property_status' => 'unlisted']);
        $this->property($destination, 'foreign', ['source_system' => 'untrusted-cms']);
        config(['content_generation.policy.dispatch_limit' => 1]);
        $dispatcher = app(DispatchContentGeneration::class);
        $this->assertSame(1, $dispatcher->handle($this->researchNow));
        $this->assertSame(1, ContentGenerationRequest::count());
        $dispatcher->handle($this->researchNow);
        $dispatcher->handle($this->researchNow);
        $this->assertSame(2, ContentGenerationRequest::count());
        $this->assertSame(2, DB::table('content_property_draft_contexts')->count());
        $this->assertSame(['real-a', 'real-b'], ContentGenerationRequest::orderBy('id')->pluck('property_source_id')->all());
        $this->assertSame(1, ContentGenerationEvaluation::where('status', 'running')->count());
    }

    public function test_a_busy_destination_does_not_starve_requests_for_other_destinations(): void
    {
        $busy = $this->activate();
        $other = $this->finalizedResearch(1)->destination_id;
        $this->property($busy, 'busy-a');
        $this->property($busy, 'busy-b');
        $this->property($other, 'other-c', ['city' => 'Cholula', 'region' => 'Puebla']);
        config(['content_generation.policy.dispatch_limit' => 1]);
        $dispatcher = app(DispatchContentGeneration::class);
        $this->assertSame(1, $dispatcher->handle($this->researchNow));
        $this->assertSame($busy, ContentGenerationEvaluation::where('status', 'running')->sole()->destination_id);

        // busy-b is seeded first and is older than other-c, but its destination already has a live evaluation:
        // it is skipped instead of taking the only slot in every batch until busy-a finishes.
        $this->assertSame(0, $dispatcher->handle($this->researchNow));
        $this->assertSame(1, $dispatcher->handle($this->researchNow));

        $running = ContentGenerationEvaluation::where('status', 'running')->pluck('destination_id')->sort()->values()->all();
        $this->assertSame(collect([$busy, $other])->sort()->values()->all(), $running);
    }

    public function test_changed_property_creates_an_unpublished_child_and_preserves_parent(): void
    {
        $destination = $this->activate();
        $first = $this->property($destination);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($first->id, 'en', $this->researchNow);
        $draft = $this->saveDraft($request);
        $before = $draft->getAttributes();
        $second = $this->property($destination, 'real-property', ['bedrooms' => 4, 'source_updated_at' => $this->researchNow->toIso8601String()]);
        $revision = app(RequestAutomaticPropertyDraft::class)->handle($second->id, 'en', $this->researchNow);
        $this->assertNotNull($revision);
        $this->assertSame($draft->id, DB::table('content_property_draft_contexts')->where('request_id', $revision->id)->value('parent_draft_id'));
        $this->assertSame(1.0, app(DetectDraftSimilarity::class)->maxSimilarity($destination, $draft->body_markdown));
        $this->assertSame(0.0, app(DetectDraftSimilarity::class)->maxSimilarity($destination, $draft->body_markdown, $revision->id));
        $updated = $this->saveDraft($revision);
        $this->assertNotSame($draft->id, $updated->id);
        $this->assertSame('not_published', $updated->publication_status);
        $this->assertSame('needs_review', $updated->review_status);
        $this->assertStringContainsString('4 bedrooms', $updated->body_markdown);
        $this->assertSame($before, $draft->fresh()->getAttributes());
        $this->assertNull(app(RequestAutomaticPropertyDraft::class)->handle($second->id, 'en', $this->researchNow));
        $url = URL::temporarySignedRoute('content-studio.show', now()->addHour(), ['draft' => $updated->id], absolute: false);
        $this->get($url)->assertOk()->assertSee('Casa Patio in Puebla | 9bnb')->assertSee('Not published');
    }

    public function test_image_only_or_source_timestamp_changes_do_not_regenerate_article(): void
    {
        $destination = $this->activate();
        $first = $this->property($destination);
        $draft = $this->saveDraft(app(RequestAutomaticPropertyDraft::class)->handle($first->id, 'en', $this->researchNow));
        $second = $this->property($destination, 'real-property', ['images' => ['https://9bnb.com/property-images/patio.jpg'], 'source_updated_at' => $this->researchNow->toIso8601String()]);
        $this->assertNotSame($first->id, $second->id);
        $this->assertNull(app(RequestAutomaticPropertyDraft::class)->handle($second->id, 'en', $this->researchNow));
        $this->assertSame(1, ContentGenerationRequest::count());
        $url = URL::temporarySignedRoute('content-studio.show', now()->addHour(), ['draft' => $draft->id], absolute: false);
        $this->get($url)->assertOk()->assertSee('https://9bnb.com/property-images/patio.jpg')->assertSee('data-property-photo');
    }

    public function test_reverting_facts_creates_a_revision_against_the_latest_draft(): void
    {
        $destination = $this->activate();
        $automatic = app(RequestAutomaticPropertyDraft::class);
        $first = $this->property($destination);
        $original = $this->saveDraft($automatic->handle($first->id, 'en', $this->researchNow));
        $changed = $this->property($destination, 'real-property', ['bedrooms' => 4, 'source_updated_at' => $this->researchNow->toIso8601String()]);
        $latest = $this->saveDraft($automatic->handle($changed->id, 'en', $this->researchNow));

        $reverted = $this->property($destination, 'real-property', ['source_updated_at' => $this->researchNow->addSecond()->toIso8601String()]);
        $request = $automatic->handle($reverted->id, 'en', $this->researchNow);

        $this->assertNotNull($request);
        $context = DB::table('content_property_draft_contexts')->where('request_id', $request->id)->sole();
        $this->assertSame($latest->id, $context->parent_draft_id);
        $this->assertSame(DB::table('content_property_draft_contexts')->where('request_id', $original->request_id)->value('facts_hash'), $context->facts_hash);
        $this->assertSame(2, ContentDraft::count());
        $this->assertSame(3, ContentGenerationRequest::count());
        $this->assertNull($automatic->handle($reverted->id, 'en', $this->researchNow));
    }

    public function test_stale_snapshot_output_is_discarded_without_provider_call(): void
    {
        $destination = $this->activate();
        $first = $this->property($destination);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($first->id, 'en', $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->property($destination, 'real-property', ['bedrooms' => 4, 'source_updated_at' => $this->researchNow->toIso8601String()]);
        $this->assertFalse($engine->execute($owned));
        $this->assertSame('stale', $evaluation->fresh()->status);
        $this->assertSame(0, ContentDraft::count());
    }

    public function test_context_and_metadata_cannot_be_rewritten_in_sql(): void
    {
        $destination = $this->activate();
        $property = $this->property($destination);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow);
        $this->expectException(QueryException::class);
        DB::table('content_property_draft_contexts')->where('request_id', $request->id)->update(['seo' => '{}']);
    }

    public function test_unresearched_destination_and_unreviewed_locale_wait_without_generation(): void
    {
        $destination = $this->activate();
        $property = $this->property($destination);
        $this->assertNull(app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'es', $this->researchNow));
        $other = Destination::create(['canonical_key' => 'mx/puebla/new-city', 'name' => 'New City', 'slug' => 'new-city',
            'location_type' => 'city', 'city' => 'New City', 'region' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX']);
        $unresearched = $this->property($other->id, 'new-city-property');
        $this->assertNull(app(RequestAutomaticPropertyDraft::class)->handle($unresearched->id, 'en', $this->researchNow));
        $this->assertSame(0, ContentGenerationRequest::count());
    }

    public function test_exhausted_budget_is_not_reopened_by_automatic_scans(): void
    {
        $destination = $this->activate();
        $property = $this->property($destination);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow);
        $at = $this->researchNow;
        for ($attempt = 1; $attempt <= 3; $attempt++) {
            $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $at);
            $this->assertNotNull($evaluation);
            app(FinishContentGenerationAttempt::class)->fail($evaluation->id, $evaluation->ownership_token, $at, 'thin_content');
            $at = $at->addMinutes(16);
        }
        $before = $evaluation->fresh()->getAttributes();
        app(DispatchContentGeneration::class)->handle($at);
        $this->assertSame('exhausted', $evaluation->fresh()->status);
        $this->assertSame($before, $evaluation->fresh()->getAttributes());
        $this->assertSame(1, ContentGenerationRequest::count());
    }

    public function test_inactive_destination_discards_already_claimed_work(): void
    {
        $destination = $this->activate();
        $property = $this->property($destination);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        Destination::whereKey($destination)->update(['status' => 'inactive']);
        $this->assertNull(app(EvaluateContentGeneration::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow));
        $this->assertSame('stale', $evaluation->fresh()->status);
        $this->assertSame(0, ContentDraft::count());
    }

    public function test_database_rejects_a_revision_that_omits_its_existing_parent(): void
    {
        $destination = $this->activate();
        $property = $this->property($destination);
        $this->saveDraft(app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow));
        $changed = $this->property($destination, 'real-property', ['bedrooms' => 4, 'source_updated_at' => $this->researchNow->toIso8601String()]);
        $request = ContentGenerationRequest::create(['request_kind' => 'property', 'destination_id' => $destination,
            'property_snapshot_id' => $changed->id, 'property_source_system' => $changed->source_system,
            'property_source_id' => $changed->source_property_id, 'locale' => 'en', 'action' => 'create',
            'content_type' => 'article', 'generation_mode' => 'full_draft', 'created_at' => $this->researchNow]);
        $finalization = DB::table('destination_research_finalizations')->where('destination_id', $destination)->value('id');
        $this->expectException(QueryException::class);
        DB::insert('INSERT INTO content_property_draft_contexts (request_id,research_finalization_id,parent_draft_id,facts_hash,seo) VALUES (?,?,NULL,automation_property_facts_hash(?),automation_property_seo(?))',
            [$request->id, $finalization, $changed->id, $changed->id]);
    }
}
