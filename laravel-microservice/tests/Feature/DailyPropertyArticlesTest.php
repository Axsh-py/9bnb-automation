<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\PropertyContentStatus;
use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\ContentGeneration\DispatchContentGeneration;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\FinishContentGenerationAttempt;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\LocalGuidePolicy;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\DestinationIntelligence\DetermineDestinationResearchWindow;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Jobs\GenerateClaimedContentDraft;
use App\Models\ContentDraft;
use App\Models\ContentGenerationRequest;
use App\Models\ContentStudioAccount;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use Symfony\Component\Process\Process;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\LocalGuideFixtures;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class DailyPropertyArticlesTest extends TestCase
{
    use ContentOpportunityFixtures;
    use LocalGuideFixtures;
    use UsesResearchTestSchema;

    public function test_daily_reservation_is_idempotent_and_does_not_change_research_or_block_the_property_guide(): void
    {
        $property = $this->property();
        $before = DB::table('destination_research_states')->where('destination_id', $property->destination_id)->sole();
        $articles = app(DailyPropertyArticles::class);

        $this->assertSame(1, $articles->dispatch($this->researchNow));
        $this->assertSame(0, $articles->dispatch($this->researchNow));
        $this->assertNull($articles->reserve($property->id, $this->researchNow->addMinutes(5)));
        $request = ContentGenerationRequest::where('request_kind', 'property_topic')->sole();

        $this->assertNull($request->property_source_id);
        $this->assertSame($property->id, $request->property_snapshot_id);
        $this->assertDatabaseHas('content_article_days', ['request_id' => $request->id, 'status' => 'requested']);
        $this->assertSame((array) $before, (array) DB::table('destination_research_states')->where('destination_id', $property->destination_id)->sole());
        $this->assertSame($this->researchNow->addDays(3)->toIso8601String(), app(DetermineDestinationResearchWindow::class)->nextResearchAt($this->researchNow)->toIso8601String());
        $this->assertNotNull(app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow));
    }

    public function test_saved_topic_article_has_exact_sources_and_does_not_replace_the_property_guide(): void
    {
        $property = $this->property();
        $this->fakeWriter();
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);

        $this->assertTrue($engine->execute($owned));
        $draft = ContentDraft::where('request_id', $request->id)->sole();
        $this->assertSame('not_published', $draft->publication_status);
        $this->assertSame('needs_review', $draft->review_status);
        $this->assertGreaterThanOrEqual(320, $draft->word_count);
        $this->assertStringContainsString('[Verified source]', $draft->body_markdown);
        $this->assertSame('food_and_dining', $owned->input->payload['article_topic']['theme']);
        $this->assertCount(4, $owned->input->payload['local_guide']['items']);
        $this->assertNull(app(PropertyContentStatus::class)->listing()['data'][0]['latest_draft_id']);
        $this->assertDatabaseHas('content_semantic_decisions', ['verdict' => 'passed']);
        $this->assertSame(4, DB::table('content_draft_local_groundings')->where('draft_id', $draft->id)->count());
    }

    public function test_next_day_selects_a_different_topic_and_never_backfills_missed_days(): void
    {
        $property = $this->property();
        $this->fakeWriter();
        $articles = app(DailyPropertyArticles::class);
        $first = $articles->reserve($property->id, $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($first->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $this->assertTrue($engine->execute($engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow)));
        $later = $this->researchNow->addDays(2);
        $this->travelTo($later);

        $second = $articles->reserve($property->id, $later);

        $this->assertNotNull($second);
        $this->assertDatabaseHas('content_article_topics', ['request_id' => $second->id, 'theme' => 'museums_and_culture']);
        $this->assertSame(2, DB::table('content_article_days')->count());
        $this->assertDatabaseMissing('content_article_days', ['scheduled_date' => $this->researchNow->addDay()->setTimezone('America/Mexico_City')->toDateString()]);
        $topics = DB::table('content_article_topics')->orderBy('request_id')->get();
        $this->assertSame([], array_intersect(json_decode($topics[0]->entity_keys, true), json_decode($topics[1]->entity_keys, true)));
    }

    public function test_automatic_retry_freezes_its_own_failed_fact_checks_and_still_requires_a_new_semantic_pass(): void
    {
        $property = $this->property();
        $this->fakeWriter();
        $this->app->instance(SemanticGroundingVerifier::class, new class implements SemanticGroundingVerifier
        {
            public function verify(array $units, array $policy): array
            {
                $decisions = array_fill(0, count($units), ['verdict' => 'passed', 'category' => null, 'spans' => []]);
                $decisions[0] = ['verdict' => 'rejected', 'category' => 'unsupported_description',
                    'spans' => [['start' => 0, 'length' => 3, 'category' => 'unsupported_description']]];

                return $decisions;
            }
        });
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->assertArrayNotHasKey('article_retry_feedback', $owned->input->payload);
        try {
            $engine->execute($owned);
            $this->fail('The semantic rejection was ignored.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('grounding_failed', $error->reason);
            app(FinishContentGenerationAttempt::class)->fail($evaluation->id, $evaluation->ownership_token, $this->researchNow, $error->reason);
        }
        $this->assertSame(0, ContentDraft::where('request_id', $request->id)->count());
        $later = $this->researchNow->addMinutes(20);
        $this->travelTo($later);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $later);
        $this->fakeWriter();
        $engine = app(EvaluateContentGeneration::class);
        $retry = $engine->begin($evaluation->id, $evaluation->ownership_token, $later);
        $feedback = $retry->input->payload['article_retry_feedback'];
        $this->assertSame($owned->attemptId, $feedback['source_attempt_id']);
        $this->assertSame('previous_semantic_failure', $feedback['findings'][1]['code']);
        $this->assertSame('sections.0.paragraphs.0', $feedback['findings'][1]['path']);
        $this->assertNotEmpty($feedback['findings'][1]['rejected_text']);
        $this->assertSame($owned->input->payload['local_guide'], $retry->input->payload['local_guide']);
        $this->assertEqualsCanonicalizing(['city', 'country', 'property_type', 'title'], array_column($feedback['identity_citation_reminder']['facts'], 'path'));
        app(FinishContentGenerationAttempt::class)->fail($evaluation->id, $evaluation->ownership_token, $later, 'generator_invalid_response');
        $lastAt = $later->addMinutes(20);
        $this->travelTo($lastAt);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $lastAt);
        $last = $engine->begin($evaluation->id, $evaluation->ownership_token, $lastAt);
        $this->assertSame($retry->attemptId, $last->input->payload['article_retry_feedback']['source_attempt_id']);
        $this->assertSame($owned->attemptId, $last->input->payload['article_retry_feedback']['semantic_source_attempt_id']);
        $this->assertTrue($engine->execute($last));
        $this->assertSame(1, ContentDraft::where('request_id', $request->id)->count());
        $this->assertDatabaseHas('content_semantic_decisions', ['verdict' => 'rejected']);
        $this->assertDatabaseHas('content_semantic_decisions', ['verdict' => 'passed']);
    }

    public function test_missing_and_expired_evidence_do_not_start_paid_generation(): void
    {
        $property = $this->property(false);
        $articles = app(DailyPropertyArticles::class);
        $this->assertNull($articles->reserve($property->id, $this->researchNow));
        $this->assertDatabaseHas('content_article_days', ['reason' => 'fresh_verified_evidence_unavailable']);
        $this->assertSame(0, ContentGenerationRequest::count());

        $propertyWithSources = $this->property(true, 'fresh-property');
        $later = $this->researchNow->addDays(8);
        $this->travelTo($later);
        $this->assertNull($articles->reserve($propertyWithSources->id, $later));
        $this->assertDatabaseHas('content_article_days', ['property_snapshot_id' => $propertyWithSources->id, 'reason' => 'fresh_verified_evidence_unavailable']);
        $this->assertSame(0, ContentGenerationRequest::count());
    }

    public function test_feature_flag_daily_budget_and_in_flight_work_bound_generation(): void
    {
        $property = $this->property();
        $articles = app(DailyPropertyArticles::class);
        config(['property_articles.enabled' => false]);
        $this->assertSame(0, $articles->dispatch($this->researchNow));
        $this->assertSame(0, DB::table('content_article_days')->count());
        config(['property_articles.enabled' => true, 'property_articles.daily_limit' => 1]);
        $first = $articles->reserve($property->id, $this->researchNow);
        $other = $this->property(true, 'other-property');
        $this->assertNull($articles->reserve($other->id, $this->researchNow));
        $this->assertDatabaseHas('content_article_days', ['property_snapshot_id' => $other->id, 'reason' => 'daily_budget_reached']);
        $tomorrow = $this->researchNow->addDay();
        $this->travelTo($tomorrow);
        $this->assertNull($articles->reserve($property->id, $tomorrow));
        $this->assertDatabaseHas('content_article_days', ['property_snapshot_id' => $property->id, 'reason' => 'previous_article_processing']);
        $this->assertSame(1, ContentGenerationRequest::count());
        $this->assertNotNull($first);
    }

    public function test_scheduler_dispatches_existing_daily_request_once_and_keeps_retry_limits(): void
    {
        $property = $this->property();
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        Queue::fake([GenerateClaimedContentDraft::class]);
        // Isolate the dispatcher from initial guide seeding without a fake SQL query.
        config(['local_guide.upgrade_existing' => false]);
        app(DispatchContentGeneration::class)->handle($this->researchNow);
        app(DispatchContentGeneration::class)->handle($this->researchNow);
        $evaluation = DB::table('content_generation_evaluations')->where('request_id', $request->id)->sole();
        Queue::assertPushed(GenerateClaimedContentDraft::class, fn ($job) => $job->evaluationId === $evaluation->id);
        Queue::assertPushed(GenerateClaimedContentDraft::class, 1);

        for ($failure = 1; $failure <= 3; $failure++) {
            app(FinishContentGenerationAttempt::class)->fail($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now(), 'grounding_failed');
            $evaluation = DB::table('content_generation_evaluations')->where('id', $evaluation->id)->sole();
            if ($failure < 3) {
                $this->travelTo(CarbonImmutable::parse($evaluation->retry_at));
                $evaluation = app(ClaimContentGeneration::class)->handle($request->id, CarbonImmutable::now());
            }
        }
        $this->assertSame('exhausted', $evaluation->status);
        $this->assertSame(3, $evaluation->failure_count);
        $this->assertNull(app(ClaimContentGeneration::class)->handle($request->id, CarbonImmutable::now()->addDay()));
        $this->assertSame(0, ContentDraft::count());
    }

    public function test_property_changes_fence_stale_topic_generation(): void
    {
        $property = $this->property();
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        app(StorePropertySnapshot::class)->handle(array_replace($property->attributesToArray(), ['bedrooms' => 5,
            'source_updated_at' => $this->researchNow->addMinute()->toIso8601String()]), $property->destination_id);
        $this->mock(GenerateContentDraft::class)->shouldNotReceive('handle');

        $this->assertNull(app(EvaluateContentGeneration::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow));
        $this->assertSame('stale', $evaluation->fresh()->status);
        $this->assertSame(0, ContentDraft::count());
    }

    public function test_unbound_requests_and_topic_tampering_are_rejected_by_the_database(): void
    {
        $property = $this->property();
        try {
            DB::transaction(fn () => ContentGenerationRequest::create(['request_kind' => 'property_topic', 'destination_id' => $property->destination_id,
                'property_snapshot_id' => $property->id, 'locale' => 'en', 'action' => 'create', 'content_type' => 'article', 'generation_mode' => 'full_draft']));
            $this->fail('Unbound daily request was accepted.');
        } catch (\PDOException $error) {
            $this->assertStringContainsString('atomic topic', $error->getMessage());
        }
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        try {
            DB::transaction(fn () => DB::table('content_article_topics')->where('request_id', $request->id)->update(['claims' => '[]']));
            $this->fail('Immutable topic could be updated.');
        } catch (QueryException) {
            $this->assertSame(1, DB::table('content_article_topics')->count());
        }
    }

    public function test_history_requires_login_and_shows_real_content_without_dispatching_work(): void
    {
        $this->get('/content-studio/articles')->assertRedirect('/login');
        $property = $this->property();
        $this->fakeWriter();
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $this->assertTrue($engine->execute($engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow)));
        $draft = ContentDraft::where('request_id', $request->id)->sole();
        $account = ContentStudioAccount::create(['name' => 'Article viewer', 'email' => 'article-viewer@example.test', 'password' => 'Fixture-article-password-41', 'can_review' => false]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-article-password-41'])->assertRedirect('/content-studio/dashboard');
        $before = ContentGenerationRequest::count();
        Queue::fake();
        Http::preventStrayRequests();

        $this->get('/content-studio/articles')->assertOk()->assertSee($draft->title)->assertSee('Ready for review')->assertSee('Read full article')
            ->assertHeader('X-Robots-Tag', 'noindex, nofollow, noarchive');
        $this->get('/content-studio/website-preview/'.$draft->id)->assertOk()->assertSee($draft->title);
        $this->getJson('/content-studio/articles?from=invalid')->assertUnprocessable();
        $this->assertSame($before, ContentGenerationRequest::count());
        Queue::assertNothingPushed();
    }

    public function test_two_scheduler_processes_reserve_only_one_paid_article(): void
    {
        $property = $this->property();
        $arguments = [PHP_BINARY, base_path('tests/Support/daily_property_article_worker.php'), $this->researchSchema,
            (string) $property->id, $this->researchNow->toIso8601String()];
        $workers = [new Process($arguments, base_path()), new Process($arguments, base_path())];
        foreach ($workers as $worker) {
            $worker->setTimeout(90)->start();
        }
        $results = [];
        foreach ($workers as $worker) {
            $worker->wait();
            $this->assertSame(0, $worker->getExitCode(), $worker->getErrorOutput().$worker->getOutput());
            $results[] = trim($worker->getOutput());
        }
        sort($results);
        $this->assertSame(['not_reserved', 'reserved'], $results);
        $this->assertSame(1, DB::table('content_article_days')->count());
        $this->assertSame(1, DB::table('content_article_topics')->count());
        $this->assertSame(1, ContentGenerationRequest::count());
    }

    public function test_news_requires_finalized_meaningful_dated_claims_and_stops_using_old_events(): void
    {
        $baseline = $this->property();
        $catalogue = fn (int $id, CarbonImmutable $at): array => json_decode(DB::selectOne(
            'SELECT `property_article_claims`(?, app_timestamp(?)) AS `claims`', [$id, $at->toIso8601String()]
        )->claims, true, 32, JSON_THROW_ON_ERROR);
        $this->assertSame([], $catalogue($baseline->id, $this->researchNow));

        $finalization = $this->distinctMeaningfulFinalization();
        $property = app(StorePropertySnapshot::class)->handle(['source_system' => '9bnb_main_website',
            'source_property_id' => 'news-property', 'title' => 'News property', 'property_type' => 'House',
            'property_status' => 'listed', 'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'source_updated_at' => $this->researchNow->subHour()->toIso8601String()], $finalization->destination_id);

        $claims = $catalogue($property->id, $this->researchNow);
        $this->assertCount(3, $claims);
        $this->assertSame(['new_meaningful'], array_values(array_unique(array_column($claims, 'classification'))));
        $this->assertSame([$this->sourceDate()], array_values(array_unique(array_column($claims, 'event_date'))));
        $this->assertSame([], $catalogue($property->id, $this->researchNow->addDays(4)));
        $this->assertSame([], $catalogue($property->id, $this->researchNow->addDays(8)));
    }

    public function test_a_thin_theme_waits_for_more_research_instead_of_spending_on_a_padded_article(): void
    {
        $items = array_slice($this->items(), 4);
        foreach ($items as &$item) {
            $item['description'] = implode(' ', array_slice(explode(' ', $item['description']), 0, 85));
        }
        unset($item);
        $property = $this->property(identity: 'thin-topic', items: $items);

        $this->assertNull(app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow));
        $this->assertSame(0, ContentGenerationRequest::count());
        $this->assertDatabaseHas('content_article_days', ['property_snapshot_id' => $property->id, 'reason' => 'insufficient_topic_detail']);
    }

    public function test_legacy_calendar_rows_do_not_create_an_extra_article_day_during_the_timezone_switch(): void
    {
        $this->researchNow = $this->researchNow->addDay()->setTime(20, 30);
        $this->travelTo($this->researchNow);
        $property = $this->property(false);
        DB::table('content_article_days')->insert(['source_system' => $property->source_system, 'source_property_id' => $property->source_property_id,
            'property_snapshot_id' => $property->id, 'scheduled_date' => $this->researchNow->addDay()->toDateString(), 'timezone' => 'Asia/Dubai',
            'status' => 'waiting_evidence', 'reason' => 'checking_evidence', 'checked_at' => $this->researchNow,
            'next_check_at' => $this->researchNow, 'created_at' => $this->researchNow]);

        $this->assertSame(0, app(DailyPropertyArticles::class)->dispatch($this->researchNow));
        $this->assertNull(app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow));
        $this->assertDatabaseCount('content_article_days', 1);
        $this->assertDatabaseCount('content_generation_requests', 0);
    }

    private function property(bool $withEvidence = true, string $identity = 'daily-property', ?array $items = null): PropertySnapshot
    {
        $this->fakeLocalEvidence($withEvidence ? ($items ?? $this->items()) : []);
        $finalization = $this->finalizedResearch($withEvidence ? 1 : 0);
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full', 'content_generation.policy.enabled' => true,
            'content_generation.policy.create_locale' => 'en', 'property_ingestion.source_system' => '9bnb_main_website',
            'property_articles.enabled' => true, 'property_articles.daily_hour' => 0, 'destination_research.maintenance' => false,
            'timely_research.destinations.puebla' => ['timezone' => 'America/Mexico_City']]);
        app(RecordContentGenerationPolicy::class)->handle(LocalGuidePolicy::apply(config('content_generation.policy')));

        return app(StorePropertySnapshot::class)->handle(['source_system' => '9bnb_main_website', 'source_property_id' => $identity,
            'title' => 'Casa Patio', 'property_type' => 'House', 'property_status' => 'listed', 'city' => 'Puebla',
            'country' => 'Mexico', 'country_code' => 'MX', 'bedrooms' => 3, 'bathrooms' => 2, 'guest_capacity' => 6,
            'description' => 'A house in Puebla with a kitchen and a patio.',
            'source_updated_at' => $this->researchNow->subHour()->toIso8601String()], $finalization->destination_id);
    }

    private function items(): array
    {
        $descriptions = [
            ['Mercado Cocina', 'restaurant', 'Mercado Cocina in Puebla serves regional dishes in a dining room arranged around a tiled courtyard. Its menu includes mole poblano, rice, beans, corn tortillas and vegetables. The kitchen prepares sauces using dried chiles and ground spices. Wooden tables stand beneath a covered arcade, with ceramic plates displayed along the walls. A separate counter holds baskets of bread and jars of preserved fruit. The menu describes each sauce and lists the ingredients used for its preparation. Clay cooking vessels are displayed beside photographs showing the preparation of regional dishes. The courtyard contains potted herbs used by the kitchen.'],
            ['Patio Azul', 'restaurant', 'Patio Azul in Puebla occupies a restored house with a central dining hall and a stone fountain. The restaurant serves soups, roasted vegetables, chicken dishes and handmade tortillas. Its bread is prepared in a brick oven beside the kitchen. A collection of painted tiles covers the entrance walls, while woven baskets hang above the serving counter. The dining hall contains wooden benches, tables and shelves holding locally made pottery. The kitchen offers a separate menu of desserts made with fruit and milk. A printed menu describes the house recipes and the traditional techniques used to prepare the different sauces.'],
            ['Cafe Cedro', 'cafe', 'Cafe Cedro in Puebla serves coffee prepared using filtered and espresso methods. The drinks menu includes black coffee, coffee with milk, chocolate and herbal infusions. Pastries are displayed in a glass cabinet beside the counter, with bread, biscuits and cakes among the options. The room contains wooden chairs, reading tables and shelves with books about regional art. Photographs of coffee plants and harvesting tools hang along one wall. The counter holds jars of roasted beans and a manual grinder. A separate board explains the preparation methods used for each drink and identifies the beans used by the cafe.'],
            ['Cafe Bronce', 'cafe', 'Cafe Bronce in Puebla combines a coffee counter with an exhibition of ceramic cups. Drinks include espresso, filtered coffee, chocolate and tea. The food menu lists sandwiches, baked bread and fruit preserves. Visitors can see a collection of cups made using different glazing techniques, with labels identifying their materials. A long wooden table occupies the centre of the room, and smaller tables stand alongside the windows. Prints depicting the city hang above the seating area. The counter displays pastries and jars of ground coffee. Printed cards describe the ceramic collection and the different methods used to shape and fire the cups.'],
            ['Museo Arcilla', 'museum', 'Museo Arcilla in Puebla displays pottery and ceramic vessels. The collection includes decorated bowls, tiles, plates and jars. Labels describe clay preparation and firing techniques. Historical photographs show regional workshops and tools used by potters. A gallery presents carved wooden moulds and glazed objects alongside diagrams explaining how their decorative patterns were made.'],
            ['Museo Tela', 'museum', 'Museo Tela in Puebla displays woven textiles and historic clothing. The galleries contain looms, thread samples, embroidered cloths and ceremonial garments. Exhibits describe weaving methods and the use of natural dyes. Photographs show textile workshops, while display cases contain tools and illustrated examples of decorative stitches. A separate room presents maps of regional textile production.'],
        ];

        $descriptions[4][2] .= ' The building contains a central courtyard with stone benches and display panels. One section follows the production of ceramic vessels from raw clay to the finished glaze. Another presents examples of painted decoration, comparing the tools and materials used to create lines, shapes and colours on the surfaces of the objects.';
        $descriptions[5][2] .= ' The collection also includes notebooks containing drawings of textile patterns. Display panels explain the relationship between thread, fabric and embroidery. A wooden loom stands beside samples of finished cloth, while a separate cabinet holds needles, spindles and small tools used by weavers. Descriptions accompany each group of objects in the gallery.';

        return array_map(fn ($row) => $this->localItem(['name' => $row[0], 'category' => $row[1], 'description' => $row[2]]), $descriptions);
    }

    private function fakeWriter(): void
    {
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                return ['title' => $input->payload['article_topic']['title_hint'], 'excerpt' => 'Food, menus and distinct dining spaces in Puebla.',
                    'sections' => array_map(fn ($item) => ['heading' => $item['name'], 'paragraphs' => [['text' => $item['description'],
                        'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => [$item['local_evidence_id']]]]], $input->payload['local_guide']['items'])];
            }
        });
    }
}
