<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\PropertyContentStatus;
use App\Domain\ContentAutomation\ReviewPropertyDraft;
use App\Domain\ContentGeneration\ArticleOptionAdvisor;
use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\LocalGuidePolicy;
use App\Domain\ContentGeneration\PropertyArticleTopicPlanner;
use App\Domain\ContentGeneration\PublicContentArticle;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\LocalContentResearch\DailyTimelyResearch;
use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Domain\LocalContentResearch\TimelyResearchProvider;
use App\Domain\LocalContentResearch\TimelySourceRegistry;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Domain\ResearchEvidence\EvidenceVerificationUnavailable;
use App\Domain\ResearchEvidence\FetchResearchSource;
use App\Domain\ResearchEvidence\ResearchSourceContent;
use App\Domain\ResearchEvidence\TimelyEvidenceContract;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Infrastructure\Anthropic\AnthropicTimelyResearchProvider;
use App\Infrastructure\Anthropic\TimelyAnthropicRequest;
use App\Jobs\ProcessArticleOptionAdvice;
use App\Jobs\ProcessTimelyResearch;
use App\Models\ContentDraft;
use App\Models\ContentStudioAccount;
use App\Models\Destination;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use Laravel\Horizon\Contracts\MasterSupervisorRepository;
use Symfony\Component\Console\Output\BufferedOutput;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\LocalGuideFixtures;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class TimelyResearchTest extends TestCase
{
    use ContentOpportunityFixtures;
    use LocalGuideFixtures;
    use UsesResearchTestSchema;

    public function test_daily_city_research_is_shared_idempotent_and_preserves_existing_research_dates(): void
    {
        $property = $this->property();
        app(StorePropertySnapshot::class)->handle(['source_system' => '9bnb_main_website', 'source_property_id' => 'second-stay',
            'title' => 'Second Puebla Stay', 'property_status' => 'listed', 'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'source_updated_at' => $this->researchNow->toIso8601String()], $property->destination_id);
        $before = (array) DB::table('destination_research_states')->where('destination_id', $property->destination_id)->sole();
        Queue::fake([ProcessTimelyResearch::class]);
        $engine = app(DailyTimelyResearch::class);

        config(['timely_research.destination_ids' => [-1]]);
        $this->assertSame(0, $engine->dispatch($this->researchNow));
        $this->assertSame(0, DB::table('destination_timely_runs')->count());
        config(['timely_research.destination_ids' => []]);
        $this->assertSame(2, $engine->dispatch($this->researchNow));
        $this->assertSame(0, $engine->dispatch($this->researchNow));
        Queue::assertPushed(ProcessTimelyResearch::class, 2);
        $this->assertSame(1, DB::table('destination_timely_runs')->count());
        $this->assertSame($before, (array) DB::table('destination_research_states')->where('destination_id', $property->destination_id)->sole());
        $this->assertSame(0, DB::table('content_generation_requests')->count());
    }

    public function test_verified_events_become_a_grounded_unpublished_article_with_exact_links_and_expire_in_preview(): void
    {
        $property = $this->property();
        $this->runPage();
        $this->assertCount(2, $this->catalogue($property));
        $this->assertSame('[]', DB::selectOne('SELECT `local_guide_catalogue`(?, app_timestamp(?)) AS `items`', [$property->id, $this->researchNow->toIso8601String()])->items);
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                return ['title' => 'Upcoming cultural events in Puebla', 'excerpt' => 'The announced cultural programme and printmaking event in Puebla, Mexico.',
                    'sections' => array_map(fn ($item) => ['heading' => $item['name'], 'paragraphs' => [
                        ['text' => $item['description'], 'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => [$item['local_evidence_id']]],
                    ]], $input->payload['local_guide']['items'])];
            }
        });
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $this->assertNotNull($request);
        $this->assertDatabaseHas('content_article_topics', ['request_id' => $request->id, 'theme' => 'upcoming_events']);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $this->assertTrue($engine->execute($engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow)));
        $draft = ContentDraft::where('request_id', $request->id)->sole();
        $this->assertSame('not_published', $draft->publication_status);
        $article = app(PublicContentArticle::class)->forDraft($draft);
        $this->assertSame('https://puebla.gob.mx/events', $article['sources'][0]['url']);
        $this->assertStringContainsString('last checked', $article['timely_notice']);

        $this->travelTo($this->researchNow->addDays(10));
        $this->assertSame([], $this->catalogue($property));
        $this->assertStringContainsString('Archived schedule', app(PublicContentArticle::class)->forDraft($draft)['timely_notice']);
        $this->assertSame($draft->body_markdown, $draft->fresh()->body_markdown);
        $this->assertStringContainsString('Editorial hold', app(PublicContentArticle::class)->forDraft($draft)['quality_notice']);
        $this->expectException(\InvalidArgumentException::class);
        $this->expectExceptionMessage('editorial source or duplicate-place hold');
        app(ReviewPropertyDraft::class)->handle($draft->id,
            '00000000-0000-0000-0000-000000000000', 'approved', '', '00000000-0000-0000-0000-000000000001');
    }

    public function test_duplicate_queue_delivery_and_wrong_owner_cannot_repeat_a_paid_call(): void
    {
        $this->property();
        $this->mock(FetchResearchSource::class)->shouldReceive('handle')->once()->andReturnUsing(function (PublicWebSourceUrl $url): ResearchSourceContent {
            $active = DB::table('destination_timely_tasks')->where('kind', 'page')->sole();
            $this->assertFalse(app(DailyTimelyResearch::class)->execute($active->id, $active->ownership_token));

            return $this->source($url);
        });
        $engine = app(DailyTimelyResearch::class);
        Queue::fake([ProcessTimelyResearch::class]);
        $engine->dispatch($this->researchNow);
        Queue::assertPushed(ProcessTimelyResearch::class, 2);
        $task = DB::table('destination_timely_tasks')->where('kind', 'page')->sole();
        $this->assertFalse($engine->execute($task->id, '00000000-0000-0000-0000-000000000000'));
        $this->assertTrue($engine->execute($task->id, $task->ownership_token));
        $this->assertFalse($engine->execute($task->id, $task->ownership_token));
        $this->assertSame(1, DB::table('destination_timely_checks')->count());
    }

    public function test_cancellation_on_a_second_official_source_suppresses_the_same_event(): void
    {
        $property = $this->property();
        $this->runPage();
        $engine = app(DailyTimelyResearch::class);
        $run = DB::table('destination_timely_runs')->sole();
        $id = DB::table('destination_timely_tasks')->insertGetId(['run_id' => $run->id, 'kind' => 'page',
            'url' => 'https://puebla.gob.mx/cancellation', 'status' => 'pending', 'created_at' => $this->researchNow]);
        $this->fakeEvidence('cancelled', true);
        $token = $engine->claim($id, $this->researchNow);
        $this->assertTrue(app(DailyTimelyResearch::class)->execute($id, $token));
        $this->assertSame([], $this->catalogue($property));
        $this->assertSame(4, DB::table('destination_local_evidence')->whereNotNull('timely_check_id')->count());

        // A later fetch of the unchanged announcement is not proof of reinstatement.
        $this->travelTo($this->researchNow->addDay());
        $this->fakeEvidence();
        $this->runNewDayPage();
        $this->assertSame([], $this->catalogue($property));
    }

    public function test_failed_recheck_and_attempt_budget_never_resurrect_old_verified_facts_or_backfill_days(): void
    {
        $property = $this->property();
        $this->runPage();
        $this->travelTo($this->researchNow->addDay());
        $this->mock(FetchResearchSource::class)->shouldReceive('handle')->twice()->andThrow(new EvidenceVerificationUnavailable('provider_rate_limited', 3600));
        $engine = app(DailyTimelyResearch::class);
        Queue::fake([ProcessTimelyResearch::class]);
        $engine->dispatch(CarbonImmutable::now());
        Queue::assertPushed(ProcessTimelyResearch::class);
        $task = DB::table('destination_timely_tasks')->where('kind', 'page')->orderByDesc('id')->first();
        $this->assertFalse($engine->execute($task->id, $task->ownership_token));
        $this->assertSame([], $this->catalogue($property));
        $this->travelTo(CarbonImmutable::now()->addMinutes(31));
        $this->assertNull($engine->claim($task->id, CarbonImmutable::now()));
        $this->assertDatabaseHas('destination_timely_tasks', ['id' => $task->id, 'reason' => 'provider_rate_limited']);
        $this->travelTo(CarbonImmutable::now()->addMinutes(30));
        $token = $engine->claim($task->id, CarbonImmutable::now());
        $this->assertNotNull($token);
        $this->assertFalse($engine->execute($task->id, $token));
        $this->assertDatabaseHas('destination_timely_tasks', ['id' => $task->id, 'status' => 'failed', 'attempts' => 2]);
        $this->assertNull($engine->claim($task->id, CarbonImmutable::now()->addHour()));
        $this->travelTo($this->researchNow->addDays(4));
        $engine->dispatch(CarbonImmutable::now());
        $this->assertSame(3, DB::table('destination_timely_runs')->count());
        $this->assertDatabaseMissing('destination_timely_runs', ['scheduled_date' => $this->researchNow->addDays(2)->setTimezone('America/Mexico_City')->toDateString()]);
    }

    public function test_registry_rejects_fake_hosts_foreign_city_scope_http_and_untrusted_prose_urls(): void
    {
        $registry = app(TimelySourceRegistry::class);
        $scope = config('timely_research.destinations.guadalajara') + ['city' => 'Guadalajara'];
        foreach (['https://fiestasdeoctubre.jalisco.gob.mx.evil.com/x', 'https://evil.com/x', 'http://fiestasdeoctubre.jalisco.gob.mx/x',
            'https://fiestasdeoctubre.jalisco.gob.mx@evil.com/x', 'https://fiestasdeoctubre.jalisco.gob.mx/x#fragment'] as $url) {
            $this->assertNull($registry->authority($url, $scope));
        }
        $this->assertNull($registry->forDestination((object) ['country_code' => 'ES', 'city' => 'Guadalajara']));
        $this->assertNull($registry->forDestination((object) ['country_code' => 'MX', 'city' => 'Guadalajara', 'region' => 'Zacatecas']));
        config(['destination_research.maintenance' => false, 'destination_research.anthropic.api_key' => 'fixture-secret',
            'destination_research.anthropic.model' => 'claude-sonnet-5', 'destination_research.anthropic.workspace_id' => null]);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response([
            'type' => 'message', 'role' => 'assistant', 'model' => 'claude-sonnet-5', 'stop_reason' => 'end_turn', 'content' => [
                ['type' => 'server_tool_use', 'id' => 'srvtoolu_actual1', 'name' => 'web_search'],
                ['type' => 'web_search_tool_result', 'tool_use_id' => 'srvtoolu_actual1', 'content' => [
                    ['type' => 'web_search_result', 'url' => 'https://fiestasdeoctubre.jalisco.gob.mx/'],
                    ['type' => 'web_search_result', 'url' => 'https://evil.com/news'],
                ]],
                ['type' => 'text', 'text' => 'Recommended: https://fiestasdeoctubre.jalisco.gob.mx/invented'],
            ],
        ])]);
        $urls = app(AnthropicTimelyResearchProvider::class)->discover($scope, $this->researchNow);
        $this->assertSame(['https://fiestasdeoctubre.jalisco.gob.mx/'], $urls);
        Http::assertSent(fn ($r) => $r['tools'][0]['allowed_domains'] === array_keys($scope['hosts']) && $r['tools'][0]['max_uses'] === 2);
        Http::assertSentCount(1);
    }

    public function test_truncated_search_summary_keeps_only_complete_server_results_and_rejects_unmatched_calls(): void
    {
        $this->property();
        config(['destination_research.anthropic.api_key' => 'fixture-secret', 'destination_research.anthropic.model' => 'claude-sonnet-5',
            'destination_research.anthropic.workspace_id' => null]);
        $scope = app(TimelySourceRegistry::class)->forDestination(Destination::where('city', 'Puebla')->sole());
        $message = ['type' => 'message', 'role' => 'assistant', 'model' => 'claude-sonnet-5', 'stop_reason' => 'max_tokens', 'content' => [
            ['type' => 'server_tool_use', 'id' => 'srvtoolu_search1', 'name' => 'web_search'],
            ['type' => 'web_search_tool_result', 'tool_use_id' => 'srvtoolu_search1', 'content' => [
                ['type' => 'web_search_result', 'url' => 'https://puebla.gob.mx/events'],
            ]], ['type' => 'text', 'text' => 'Unfinished prose https://puebla.gob.mx/invented'],
        ]];
        $incomplete = $message;
        $incomplete['content'][] = ['type' => 'server_tool_use', 'id' => 'srvtoolu_unfinished', 'name' => 'web_search'];
        Http::preventStrayRequests();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::sequence()->push($message)->push($incomplete)]);
        $this->assertSame(['https://puebla.gob.mx/events'], app(AnthropicTimelyResearchProvider::class)->discover($scope, $this->researchNow));
        try {
            app(AnthropicTimelyResearchProvider::class)->discover($scope, $this->researchNow);
            $this->fail('An incomplete server search was accepted');
        } catch (\RuntimeException $error) {
            $this->assertSame('discovery_provenance_missing', $error->getMessage());
        }
        Http::assertSentCount(2);
    }

    public function test_missing_explicit_year_and_invalid_dates_are_rejected_before_verification(): void
    {
        $this->property();
        $scope = app(TimelySourceRegistry::class)->forDestination(Destination::where('city', 'Puebla')->sole());
        $raw = $this->rawItems();
        $source = $this->source(new PublicWebSourceUrl('https://puebla.gob.mx/events'));
        foreach (['starts_on' => '2026-02-30', 'ends_on' => '1900-01-01'] as $field => $value) {
            $bad = $raw;
            $bad[0][$field] = $value;
            try {
                app(TimelyEvidenceContract::class)->bind(['items' => $bad], $source, $scope, $this->researchNow);
                $this->fail('Invalid calendar accepted');
            } catch (\InvalidArgumentException) {
                $this->addToAssertionCount(1);
            }
        }
        $undated = new ResearchSourceContent($source->url, 'anthropic_web_fetch', "Puebla, Puebla, Mexico\nOctober festival", 'Festival', $this->researchNow);
        $raw[0]['date_chunk_ids'] = [1];
        $raw[0]['excerpt_chunk_ids'] = [1];
        $this->expectException(\InvalidArgumentException::class);
        app(TimelyEvidenceContract::class)->bind(['items' => [$raw[0]]], $undated, $scope, $this->researchNow);
    }

    public function test_source_extraction_requires_a_separate_matching_verification_response(): void
    {
        $this->property();
        $scope = app(TimelySourceRegistry::class)->forDestination(Destination::where('city', 'Puebla')->sole());
        $message = fn (array $data) => ['type' => 'message', 'role' => 'assistant', 'model' => config('destination_research.anthropic.model'),
            'stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => json_encode($data, JSON_THROW_ON_ERROR)]]];
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::sequence()
            ->push($message(['items' => $this->rawItems()]))->push($message(['supported' => [false, false]]))]);

        $this->assertSame([], app(AnthropicTimelyResearchProvider::class)->extract($this->source(new PublicWebSourceUrl('https://puebla.gob.mx/events')), $scope, $this->researchNow));
        Http::assertSentCount(2);
        Http::assertSent(fn ($request) => $request['system'] === AnthropicTimelyResearchProvider::VERIFY
            && count(json_decode($request['messages'][0]['content'], true)['items']) === 2);
    }

    public function test_recent_news_requires_a_real_publication_date_and_a_future_event_can_have_an_old_announcement(): void
    {
        $this->property();
        $scope = app(TimelySourceRegistry::class)->forDestination(Destination::where('city', 'Puebla')->sole());
        $source = $this->source(new PublicWebSourceUrl('https://puebla.gob.mx/events'));
        $raw = $this->rawItems();
        $raw[0]['published_on'] = $this->researchNow->subMonths(2)->toDateString();
        $events = app(TimelyEvidenceContract::class)->bind(['items' => [$raw[0]]], $source, $scope, $this->researchNow);
        $this->assertCount(1, $events);
        $raw[0]['kind'] = 'news';
        $raw[0]['starts_on'] = $raw[0]['ends_on'] = null;
        $this->expectException(\InvalidArgumentException::class);
        app(TimelyEvidenceContract::class)->bind(['items' => [$raw[0]]], $source, $scope, $this->researchNow);
    }

    public function test_provider_failure_records_only_the_http_status_without_response_text_or_credentials(): void
    {
        $this->property();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(
            ['error' => ['message' => 'private provider diagnostic '.config('destination_research.anthropic.api_key')]], 429)]);
        try {
            app(TimelyAnthropicRequest::class)->send('fixture prompt', ['fixture' => true]);
            $this->fail('Provider failure was accepted');
        } catch (\RuntimeException $error) {
            $this->assertSame('timely_provider_http_429', $error->getMessage());
            $this->assertNull($error->getPrevious());
        }
        Http::assertSentCount(1);
    }

    public function test_event_matching_handles_observed_source_name_variants_without_merging_other_dates_or_venues(): void
    {
        $this->property();
        $a = ['kind' => 'event', 'name' => 'Def Leppard & Extreme – 2026 Fall Tour', 'venue' => 'Autodroma Queretaro',
            'starts_on' => '2026-10-17', 'ends_on' => '2026-10-17', 'timezone' => 'America/Mexico_City', 'identity' => str_repeat('a', 64)];
        $b = [...$a, 'name' => 'Def Leppard en concierto', 'venue' => 'Autódromo de Querétaro', 'identity' => str_repeat('b', 64)];
        $matches = fn ($left, $right) => DB::selectOne('SELECT `timely_same_event`(CAST(? AS JSON), CAST(? AS JSON)) AS `same`',
            [json_encode($left, JSON_THROW_ON_ERROR), json_encode($right, JSON_THROW_ON_ERROR)])->same;
        $this->assertSame(1, $matches($a, $b));
        $this->assertSame(0, $matches($a, [...$b, 'starts_on' => '2026-10-18', 'ends_on' => '2026-10-18']));
        $this->assertSame(0, $matches($a, [...$b, 'venue' => 'Arena VFG']));
        $this->assertSame(0, $matches($a, [...$b, 'name' => 'Other Rock Band']));
        $this->assertSame(0, $matches($a, [...$b, 'kind' => 'news']));
    }

    public function test_source_variants_share_topic_identity_and_are_not_reused_as_a_new_article(): void
    {
        $property = $this->property();
        $this->runPage();
        $original = array_column($this->catalogue($property), 'identity_key');
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $this->assertNotNull($request);
        $run = DB::table('destination_timely_runs')->sole();
        $id = DB::table('destination_timely_tasks')->insertGetId(['run_id' => $run->id, 'kind' => 'page',
            'url' => 'https://puebla.gob.mx/other-announcement', 'status' => 'pending', 'created_at' => $this->researchNow]);
        $this->fakeEvidence('scheduled', true);
        $engine = app(DailyTimelyResearch::class);
        $this->assertTrue($engine->execute($id, $engine->claim($id, $this->researchNow)));
        $this->assertCount(4, $this->catalogue($property));
        $this->assertEqualsCanonicalizing($original, array_values(array_unique(array_column($this->catalogue($property), 'identity_key'))));
        $selection = app(PropertyArticleTopicPlanner::class)->select($property, $this->researchNow);
        $this->assertNull($selection['topic']);
        $this->assertSame('topics_already_covered', $selection['reason']);
    }

    public function test_local_calendar_expiry_does_not_follow_dubai_or_utc_midnight(): void
    {
        $property = $this->property();
        $this->runPage();
        $eventDate = $this->rawItems()[0]['ends_on'];
        $before = CarbonImmutable::parse($eventDate.' 23:59:59', 'America/Mexico_City');
        // Source freshness and calendar expiry are separate: verify the SQL date predicate with a same-day source.
        $this->travelTo($before);
        $this->runNewDayPage();
        $this->assertCount(2, $this->catalogue($property));
        $this->travelTo($before->addSecond());
        $this->assertSame([], $this->catalogue($property));
    }

    public function test_events_page_requires_login_and_reading_it_never_dispatches_work(): void
    {
        $this->property();
        $this->mock(FetchResearchSource::class)->shouldReceive('handle')->once()->andReturnUsing(function (PublicWebSourceUrl $url): ResearchSourceContent {
            $source = $this->source($url);

            return new ResearchSourceContent($url, 'anthropic_web_fetch', $source->text, '<script>alert("source")</script>', $source->fetchedAt);
        });
        $this->runPage();
        $this->get('/content-studio/events')->assertRedirect('/login');
        $account = ContentStudioAccount::create(['name' => 'Research viewer', 'email' => 'timely@example.test',
            'password' => 'Fixture-timely-password-41', 'can_review' => false]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-timely-password-41'])->assertRedirect('/content-studio/dashboard');
        Queue::fake();
        $before = DB::table('destination_timely_tasks')->count();
        $this->get('/content-studio/events')->assertOk()->assertSee('Local news — by date found')->assertSee('Events — by date found')->assertSee('Puebla cultural programme')->assertSee('Supporting source excerpts')
            ->assertDontSee('<script>alert("source")</script>', false)->assertSee('&lt;script&gt;', false);
        $this->getJson('/content-studio/events')->assertOk()->assertJsonPath('events.0.url', 'https://puebla.gob.mx/events')
            ->assertJsonCount(1, 'history')
            ->assertJsonCount(1, 'coverage')->assertJsonPath('coverage.0.property', 'Casa Patio')
            ->assertJsonPath('coverage.0.verified_items_this_week', 2)->assertJsonPath('coverage.0.section_ready', false);
        Queue::assertNothingPushed();
        $this->assertSame($before, DB::table('destination_timely_tasks')->count());
    }

    public function test_evidence_cannot_be_forged_without_an_owned_verified_source_check(): void
    {
        $this->property();
        $this->runPage();
        $row = (array) DB::table('destination_local_evidence')->whereNotNull('timely_check_id')->first();
        unset($row['id']);
        $row['timely_item_index'] = 5;
        $row['description'] = 'An invented event without evidence';
        $this->expectException(QueryException::class);
        DB::table('destination_local_evidence')->insert($row);
    }

    public function test_homepage_can_only_discover_observed_approved_detail_links_and_cannot_become_fact_evidence(): void
    {
        $property = $this->property();
        config(['timely_research.destinations.puebla.seeds' => ['https://puebla.gob.mx/']]);
        $text = '[Event](/events) [Duplicate](https://puebla.gob.mx/events) [Fake](https://puebla.gob.mx.evil.test/events)'.
            ' <a href="cancellation">Notice</a> [Directory](/transparency) https://puebla.gob.mx/other-announcement';
        $this->mock(FetchResearchSource::class)->shouldReceive('handle')->once()->andReturnUsing(fn ($url) => new ResearchSourceContent($url, 'anthropic_web_fetch', $text, 'Official portal', CarbonImmutable::now()));
        $this->mock(TimelyResearchProvider::class)->shouldNotReceive('extract');
        $this->runPage();
        $this->assertSame([], $this->catalogue($property));
        $this->assertSame('[]', DB::table('destination_timely_checks')->sole()->items);
        $this->assertSame(['https://puebla.gob.mx/cancellation', 'https://puebla.gob.mx/events'],
            DB::table('destination_timely_tasks')->where('status', 'pending')->orderBy('url')->pluck('url')->all());
        $scope = DB::table('destination_timely_runs')->sole()->scope;
        foreach (['https://puebla.gob.mx/' => false, 'https://puebla.gob.mx/events' => true,
            'https://puebla.gob.mx.evil.test/events' => false, 'https://puebla.gob.mx/events#fragment' => false] as $url => $expected) {
            $this->assertSame((int) $expected, DB::selectOne('SELECT `timely_primary_page`(?, CAST(? AS JSON)) AS `allowed`', [$url, $scope])->allowed);
        }
    }

    public function test_state_wide_or_different_city_excerpts_cannot_qualify_for_a_property_location(): void
    {
        $this->property();
        $registry = app(TimelySourceRegistry::class);
        $scope = $registry->forDestination(Destination::where('city', 'Puebla')->sole());
        $wrong = new ResearchSourceContent(new PublicWebSourceUrl('https://puebla.gob.mx/events'), 'anthropic_web_fetch',
            str_replace('Puebla, Puebla, Mexico', 'Nuevo León, Mexico', $this->source(new PublicWebSourceUrl('https://puebla.gob.mx/events'))->text),
            'Official programme', $this->researchNow);
        $this->assertSame([], app(TimelyEvidenceContract::class)->bind(['items' => $this->rawItems()], $wrong, $scope, $this->researchNow));
        foreach ([['monterrey', 'Nuevo León, Mexico', false], ['monterrey', 'Monterrey, Nuevo León', true],
            ['guadalajara', 'Salón Bellaterra en Zapopan, Jalisco', true], ['guadalajara', 'Puerto Vallarta, Jalisco', false],
            ['mexico city', 'Ciudad de México', true], ['el marques', 'Autódromo Querétaro', true],
            ['tepatitlan de morelos', 'Capilla de Guadalupe, Jalisco', true], ['cancun', 'Tulum, Quintana Roo', false]] as [$city, $excerpt, $expected]) {
            $scope = ['registry_key' => $city];
            $this->assertSame($expected, $registry->matchesLocality($excerpt, $scope));
            $this->assertSame((int) $expected, DB::selectOne('SELECT `timely_locality_matches`(?, CAST(? AS JSON)) AS `matches`', [$excerpt, json_encode($scope, JSON_THROW_ON_ERROR)])->matches);
        }
    }

    public function test_source_policy_refresh_is_bounded_and_preserves_previous_daily_history(): void
    {
        $this->property();
        config(['timely_research.destination_limit' => 1]);
        Queue::fake([ProcessTimelyResearch::class]);
        $engine = app(DailyTimelyResearch::class);
        $engine->dispatch($this->researchNow);
        $original = (array) DB::table('destination_timely_runs')->sole();
        config(['timely_research.destinations.puebla.seeds' => ['https://puebla.gob.mx/cancellation']]);
        $this->assertSame(2, $engine->dispatch($this->researchNow));
        $this->assertSame(0, $engine->dispatch($this->researchNow));
        $this->assertSame([1, 2], DB::table('destination_timely_runs')->orderBy('id')->pluck('revision')->all());
        $this->assertSame($original, (array) DB::table('destination_timely_runs')->where('id', $original['id'])->sole());
        config(['timely_research.destinations.puebla.seeds' => ['https://puebla.gob.mx/other-announcement']]);
        $this->assertSame(0, $engine->dispatch($this->researchNow));
        $this->assertSame(2, DB::table('destination_timely_runs')->count());
        $this->travelTo($this->researchNow->addDay());
        $engine->dispatch(CarbonImmutable::now());
        $this->assertSame(3, DB::table('destination_timely_runs')->count());
        $this->assertSame(1, DB::table('destination_timely_runs')->orderByDesc('id')->value('revision'));
    }

    public function test_weekly_catalogue_includes_ongoing_and_seven_day_boundary_but_not_eight_days_ahead(): void
    {
        $property = $this->property();
        $today = $this->researchNow->setTimezone('America/Mexico_City')->startOfDay();
        $raw = [];
        foreach ([-2, 0, 7, 8] as $offset) {
            $item = $this->rawItems()[0];
            $item['name'] .= ' '.$offset;
            $item['starts_on'] = $today->addDays($offset)->toDateString();
            $item['ends_on'] = $today->addDays(max(0, $offset))->toDateString();
            $raw[] = $item;
        }
        $text = "Puebla, Puebla, Mexico\n".implode(' ', array_column($raw, 'starts_on'))."\n".$raw[0]['description'];
        $this->mock(FetchResearchSource::class)->shouldReceive('handle')->once()->andReturnUsing(fn ($url) => new ResearchSourceContent($url, 'anthropic_web_fetch', $text, 'Puebla programme', CarbonImmutable::now()));
        $this->mock(TimelyResearchProvider::class)->shouldReceive('extract')->once()->andReturnUsing(fn ($source, $scope, $now) => app(TimelyEvidenceContract::class)->bind(['items' => $raw], $source, $scope, $now));
        $this->runPage();
        $this->assertSame(['Puebla cultural programme -2', 'Puebla cultural programme 0', 'Puebla cultural programme 7'], array_column($this->catalogue($property), 'name'));
        $this->travelTo($this->researchNow->addDay());
        $this->assertSame(['Puebla cultural programme 7', 'Puebla cultural programme 8'], array_column($this->catalogue($property), 'name'));
    }

    public function test_expired_scheduled_events_are_filtered_before_verification_but_cancellation_history_is_preserved(): void
    {
        $this->property();
        $scope = app(TimelySourceRegistry::class)->forDestination(Destination::where('city', 'Puebla')->sole());
        $raw = $this->rawItems()[0];
        $raw['starts_on'] = $raw['ends_on'] = $this->researchNow->setTimezone('America/Mexico_City')->subDay()->toDateString();
        $source = new ResearchSourceContent(new PublicWebSourceUrl('https://puebla.gob.mx/events'), 'anthropic_web_fetch',
            "Puebla, Puebla, Mexico\n".$raw['starts_on']."\n".$raw['description'], 'Expired Puebla programme', $this->researchNow);
        $contract = app(TimelyEvidenceContract::class);

        $this->assertSame([], $contract->bind(['items' => [$raw]], $source, $scope, $this->researchNow));
        $raw['status'] = 'cancelled';
        $this->assertSame('cancelled', $contract->bind(['items' => [$raw]], $source, $scope, $this->researchNow)[0]['status']);
    }

    public function test_daily_research_and_articles_wait_for_each_mexican_city_clock(): void
    {
        config(['timely_research.enabled' => true, 'timely_research.daily_hour' => 8, 'timely_research.destination_ids' => [],
            'property_articles.enabled' => true, 'property_articles.daily_hour' => 9, 'content_generation.enabled' => true,
            'content_generation.scope' => 'full', 'destination_research.maintenance' => false, 'property_ingestion.source_system' => '9bnb_main_website']);
        Queue::fake();
        Http::preventStrayRequests();
        foreach (['Cancún', 'Monterrey', 'Tijuana'] as $index => $city) {
            $destination = Destination::create(['canonical_key' => 'mx/time-test/'.$index, 'name' => $city, 'slug' => 'time-test-'.$index,
                'city' => $city, 'country' => 'Mexico', 'country_code' => 'MX', 'location_type' => 'city', 'status' => 'active']);
            app(StorePropertySnapshot::class)->handle(['source_system' => '9bnb_main_website', 'source_property_id' => 'time-test-'.$index,
                'title' => $city.' stay', 'property_status' => 'listed', 'city' => $city, 'country' => 'Mexico', 'country_code' => 'MX',
                'source_updated_at' => $this->researchNow->toIso8601String()], $destination->id);
        }
        $morning = $this->researchNow->addDay()->setTime(13, 30);
        $engine = app(DailyTimelyResearch::class);
        $engine->dispatch($morning);
        $this->assertSame(['Cancún'], DB::table('destination_timely_runs as r')->join('destinations as d', 'd.id', '=', 'r.destination_id')->pluck('d.city')->all());
        $engine->dispatch($morning->addHour());
        $this->assertSame(['Cancún', 'Monterrey'], DB::table('destination_timely_runs as r')->join('destinations as d', 'd.id', '=', 'r.destination_id')->orderBy('r.id')->pluck('d.city')->all());
        // Tijuana follows US daylight saving, so derive its local morning instead of a fixed UTC offset.
        $tijuana = fn (string $time) => CarbonImmutable::parse($morning->toDateString().' '.$time, 'America/Tijuana')->utc();
        $engine->dispatch($tijuana('08:30'));
        $this->assertDatabaseCount('destination_timely_runs', 3);
        Queue::assertPushed(ProcessTimelyResearch::class);

        app(DailyPropertyArticles::class)->dispatch($morning->addHour());
        $this->assertDatabaseCount('content_article_days', 1);
        $this->assertDatabaseHas('content_article_days', ['timezone' => 'America/Cancun', 'scheduled_date' => $morning->toDateString()]);
        app(DailyPropertyArticles::class)->dispatch($morning->addHours(2));
        $this->assertDatabaseCount('content_article_days', 2);
        $this->assertDatabaseHas('content_article_days', ['timezone' => 'America/Monterrey']);
        app(DailyPropertyArticles::class)->dispatch($tijuana('09:30'));
        $this->assertDatabaseCount('content_article_days', 3);
        $this->assertDatabaseHas('content_article_days', ['timezone' => 'America/Tijuana']);
        $projection = app(PropertyContentStatus::class)->listing();
        $this->assertSame(['America/Cancun', 'America/Monterrey', 'America/Tijuana'], array_column(array_column($projection['data'], 'destination'), 'timezone'));
        Http::assertNothingSent();
    }

    public function test_legacy_work_already_scheduled_for_tomorrow_is_preserved_without_backfilling_a_paid_day(): void
    {
        $this->researchNow = $this->researchNow->addDay()->setTime(20, 30);
        $this->travelTo($this->researchNow);
        $property = $this->property();
        Queue::fake();
        $scope = app(TimelySourceRegistry::class)->forDestination(Destination::findOrFail($property->destination_id));
        $run = DB::table('destination_timely_runs')->insertGetId(['destination_id' => $property->destination_id,
            'scheduled_date' => $this->researchNow->addDay()->toDateString(), 'scope' => json_encode($scope), 'revision' => 1, 'created_at' => $this->researchNow]);
        $task = DB::table('destination_timely_tasks')->insertGetId(['run_id' => $run, 'kind' => 'discovery', 'url' => '', 'status' => 'pending', 'created_at' => $this->researchNow]);

        $this->assertSame(0, app(DailyTimelyResearch::class)->dispatch($this->researchNow));
        $this->assertNull(app(DailyTimelyResearch::class)->claim($task, $this->researchNow));
        $this->assertDatabaseCount('destination_timely_runs', 1);
        $this->assertDatabaseHas('destination_timely_tasks', ['id' => $task, 'status' => 'pending', 'attempts' => 0]);
        Queue::assertNothingPushed();
    }

    public function test_tasks_survive_foreign_midnight_and_expire_only_on_the_destination_day(): void
    {
        $this->researchNow = $this->researchNow->addDay()->setTime(20, 30);
        $this->travelTo($this->researchNow);
        $this->property();
        $this->runPage();
        $this->assertDatabaseHas('destination_timely_runs', ['scheduled_date' => $this->researchNow->toDateString()]);
        $task = DB::table('destination_timely_tasks')->where('kind', 'discovery')->sole();
        config(['timely_research.daily_hour' => 8]);
        $late = $this->researchNow->addDay()->setTime(5, 55);
        $engine = app(DailyTimelyResearch::class);
        $this->assertSame(1, $engine->dispatch($late));
        $this->assertDatabaseCount('destination_timely_runs', 1);
        $this->assertDatabaseHas('destination_timely_tasks', ['id' => $task->id, 'status' => 'running', 'attempts' => 2]);
        $this->assertSame(0, $engine->dispatch($late->addMinutes(10)));
        $this->assertDatabaseHas('destination_timely_tasks', ['id' => $task->id, 'status' => 'failed', 'reason' => 'scheduled_day_expired']);
    }

    public function test_failed_primary_pages_use_only_observed_approved_fallbacks_with_a_hard_run_budget(): void
    {
        $this->property();
        config(['timely_research.source_limit' => 2, 'timely_research.destinations.puebla.primary_paths' => ['puebla.gob.mx' => ['^/events$', '^/event-[0-9]+$']]]);
        $urls = array_map(fn ($n) => 'https://puebla.gob.mx/event-'.$n, range(1, 6));
        $this->mock(TimelyResearchProvider::class)->shouldReceive('discover')->once()->andReturn([...$urls, 'https://puebla.gob.mx.evil.test/event-1']);
        $this->mock(FetchResearchSource::class)->shouldReceive('handle')->times(4)->andReturnUsing(
            fn ($url) => new ResearchSourceContent($url, 'anthropic_web_fetch', null, null, null, 'unsupported', 'unsupported_format'));
        Queue::fake([ProcessTimelyResearch::class]);
        $engine = app(DailyTimelyResearch::class);
        $engine->dispatch($this->researchNow);
        $discovery = DB::table('destination_timely_tasks')->where('kind', 'discovery')->sole();
        $this->assertTrue($engine->execute($discovery->id, $discovery->ownership_token));
        $this->assertDatabaseCount('destination_timely_candidates', 6);
        $this->assertSame(2, DB::table('destination_timely_tasks')->where('kind', 'page')->count());
        for ($i = 0; $i < 4; $i++) {
            $task = DB::table('destination_timely_tasks')->where('kind', 'page')->whereIn('status', ['pending', 'running'])->orderBy('id')->first();
            $this->assertNotNull($task);
            $token = $task->ownership_token ?? $engine->claim($task->id, $this->researchNow);
            $this->assertFalse($engine->execute($task->id, $token));
            $this->assertNull($engine->claim($task->id, $this->researchNow->addHour()));
        }
        $this->assertSame(4, DB::table('destination_timely_tasks')->where('kind', 'page')->count());
        $this->assertSame(4, DB::table('destination_timely_tasks')->where('status', 'failed')->where('attempts', 1)->count());
        $this->assertSame(0, DB::table('destination_timely_tasks')->where('url', 'like', '%evil%')->count());
        $this->assertSame(0, $engine->dispatch($this->researchNow));
        $candidate = DB::table('destination_timely_candidates')->first();
        $this->expectException(QueryException::class);
        DB::table('destination_timely_candidates')->where('id', $candidate->id)->update(['url' => 'https://puebla.gob.mx/event-99']);
    }

    public function test_complete_short_announcement_is_generated_without_padding_to_two_hundred_source_words(): void
    {
        $property = $this->property();
        $raw = $this->rawItems()[0];
        $raw['description'] = implode(' ', array_slice(explode(' ', $raw['description']), 0, 55)).'.';
        $raw['excerpt_chunk_ids'] = [2, 3];
        $this->mock(TimelyResearchProvider::class)->shouldReceive('extract')->once()->andReturnUsing(
            fn ($source, $scope, $now) => app(TimelyEvidenceContract::class)->bind(['items' => [$raw]], $source, $scope, $now));
        $this->runPage();
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->mock(GenerateContentDraft::class)->shouldReceive('handle')->once()->andReturnUsing(fn ($input) => [
            'title' => 'A cultural programme in Puebla', 'excerpt' => 'Pottery and textiles at City Cultural Hall.',
            'sections' => [['heading' => 'The cultural programme', 'paragraphs' => [[
                'text' => $raw['description'], 'property_fact_paths' => [], 'evidence_claim_ids' => [],
                'local_evidence_ids' => [$input->payload['local_guide']['items'][0]['local_evidence_id']],
            ]]]],
        ]);
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $this->assertNotNull($request);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $this->assertTrue($engine->execute($engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow)));
        $draft = ContentDraft::where('request_id', $request->id)->sole();
        $this->assertGreaterThanOrEqual(50, $draft->word_count);
        $this->assertLessThan(150, $draft->word_count);
        $this->assertSame('not_published', $draft->publication_status);
    }

    public function test_production_audit_reports_missing_days_without_backfilling_or_generating(): void
    {
        $this->property();
        Queue::fake();
        Http::preventStrayRequests();
        $this->mock(MasterSupervisorRepository::class)->shouldReceive('all')->once()->andReturn([(object) ['status' => 'running']]);
        $output = new BufferedOutput;
        $this->assertSame(1, Artisan::call('content:production-audit', ['--days' => 2], $output));
        $report = json_decode($output->fetch(), true, 32, JSON_THROW_ON_ERROR);
        $this->assertTrue($report['read_only']);
        $this->assertSame('no_record', $report['properties'][0]['days'][1]['article_check']);
        $this->assertDatabaseCount('content_article_days', 0);
        $this->assertDatabaseCount('destination_timely_runs', 0);
        $this->assertDatabaseCount('content_drafts', 0);
        Queue::assertNothingPushed();
        Http::assertNothingSent();
    }

    public function test_stale_provider_cached_page_is_retried_without_paid_extraction_or_a_failed_job(): void
    {
        $this->property();
        $this->mock(FetchResearchSource::class)->shouldReceive('handle')->once()->andReturnUsing(function (PublicWebSourceUrl $url): ResearchSourceContent {
            $source = $this->source($url);

            return new ResearchSourceContent($url, 'anthropic_web_fetch', $source->text, $source->title, CarbonImmutable::now()->subHours(37));
        });
        $this->mock(TimelyResearchProvider::class)->shouldReceive('extract')->never();
        $engine = app(DailyTimelyResearch::class);
        Queue::fake([ProcessTimelyResearch::class]);
        $engine->dispatch(CarbonImmutable::now());
        $task = DB::table('destination_timely_tasks')->where('kind', 'page')->sole();

        $this->assertFalse($engine->execute($task->id, $task->ownership_token));

        $this->assertDatabaseHas('destination_timely_tasks', ['id' => $task->id, 'status' => 'pending', 'attempts' => 1, 'reason' => 'source_stale']);
        $this->assertDatabaseHas('destination_timely_checks', ['task_id' => $task->id, 'status' => 'unavailable', 'items' => $this->castAsJson([])]);
        $this->assertDatabaseCount('destination_local_evidence', 0);
    }

    public function test_news_links_are_ordered_newest_first_without_reading_digits_inside_headlines(): void
    {
        $this->assertSame([
            'https://elmarques.gob.mx/2026/10/19/nueva-ruta/', 'https://elmarques.gob.mx/2026/10/14/vive-en-familia-2026/', 'https://elmarques.gob.mx/2026/09/30/otra/',
        ], DailyTimelyResearch::newestFirst([
            'https://elmarques.gob.mx/2026/10/14/vive-en-familia-2026/', 'https://elmarques.gob.mx/2026/09/30/otra/', 'https://elmarques.gob.mx/2026/10/19/nueva-ruta/',
        ]));
        $this->assertSame(['https://tepatitlan.gob.mx/comunicacion/nota.php?idNota=72063', 'https://tepatitlan.gob.mx/comunicacion/nota.php?idNota=71841'],
            DailyTimelyResearch::newestFirst(['https://tepatitlan.gob.mx/comunicacion/nota.php?idNota=71841', 'https://tepatitlan.gob.mx/comunicacion/nota.php?idNota=72063']));
        $this->assertSame(['https://cancun.gob.mx/cancun/noticias/leer/4349', 'https://cancun.gob.mx/cancun/noticias/leer/3656'],
            DailyTimelyResearch::newestFirst(['https://cancun.gob.mx/cancun/noticias/leer/3656', 'https://cancun.gob.mx/cancun/noticias/leer/4349']));
        // Slugs with a year keep the listing's own order.
        $this->assertSame(['https://www.monterrey.gob.mx/noticias/a/', 'https://www.monterrey.gob.mx/noticias/experiencia-oscura-2026/'],
            DailyTimelyResearch::newestFirst(['https://www.monterrey.gob.mx/noticias/a/', 'https://www.monterrey.gob.mx/noticias/experiencia-oscura-2026/']));
    }

    public function test_official_news_is_searched_separately_on_its_own_domain_and_adds_only_three_newest_articles(): void
    {
        $this->property();
        $puebla = config('timely_research.destinations.puebla');
        $puebla['primary_paths']['puebla.gob.mx'][] = '^/news/[0-9]+$';
        $puebla['news_seeds'] = ['https://puebla.gob.mx/news'];
        config(['timely_research.destinations.puebla' => $puebla]);
        $this->mock(FetchResearchSource::class)->shouldReceive('handle')->never();
        $this->app->instance(TimelyResearchProvider::class, new class implements TimelyResearchProvider
        {
            public ?string $host = null;

            public function discover(array $scope, CarbonImmutable $now, ?string $newsHost = null): array
            {
                $this->host = $newsHost;

                return [...array_map(fn ($id) => "https://puebla.gob.mx/news/{$id}", [102, 105, 101, 104, 103]), 'https://puebla.gob.mx/news', 'https://elsewhere.example/news/999'];
            }

            public function extract(ResearchSourceContent $source, array $scope, CarbonImmutable $now): array
            {
                return [];
            }
        });
        Queue::fake([ProcessTimelyResearch::class]);

        app(DailyTimelyResearch::class)->dispatch(CarbonImmutable::now());

        $listing = DB::table('destination_timely_tasks')->where('url', 'https://puebla.gob.mx/news')->sole();
        $this->assertSame('page', $listing->kind);
        $this->assertDatabaseHas('destination_timely_tasks', ['kind' => 'page', 'url' => 'https://puebla.gob.mx/events']);
        $this->assertTrue(app(DailyTimelyResearch::class)->execute($listing->id, $listing->ownership_token));
        $this->assertSame('puebla.gob.mx', app(TimelyResearchProvider::class)->host);
        // Only reviewed article pages from the news search, newest three; no listing page check is recorded.
        $this->assertSame(['https://puebla.gob.mx/news/103', 'https://puebla.gob.mx/news/104', 'https://puebla.gob.mx/news/105'],
            DB::table('destination_timely_tasks')->where('url', 'like', 'https://puebla.gob.mx/news/%')->orderBy('url')->pluck('url')->all());
        $this->assertDatabaseMissing('destination_timely_checks', ['task_id' => $listing->id]);
        $this->assertDatabaseHas('destination_timely_tasks', ['id' => $listing->id, 'status' => 'completed']);
    }

    public function test_editor_chooses_one_verified_topic_option_before_any_article_is_written(): void
    {
        $property = $this->property();
        config(['property_articles.admin_choice' => true]);
        $this->runPage();

        $this->assertNull(app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow));

        $option = DB::table('content_article_options')->sole();
        $this->assertSame('proposed', $option->status);
        $this->assertSame('upcoming_events', $option->theme);
        $this->assertSame('https://puebla.gob.mx/events', json_decode($option->explanation, true)['items'][0]['source_url']);
        $this->assertDatabaseHas('content_article_days', ['status' => 'waiting_generation', 'reason' => 'awaiting_admin_choice', 'request_id' => null]);
        $this->assertDatabaseMissing('content_generation_requests', ['request_kind' => 'property_topic']);
        $choose = '/content-studio/properties/'.$property->public_id.'/article-options/choose';
        $viewer = ContentStudioAccount::create(['name' => 'Viewer', 'email' => 'option-viewer@example.test', 'password' => 'Fixture-viewer-password-41', 'can_review' => false]);
        $this->post('/login', ['email' => $viewer->email, 'password' => 'Fixture-viewer-password-41'])->assertRedirect('/content-studio/dashboard');
        $this->postJson($choose, ['option_id' => $option->id])->assertForbidden();
        $this->post('/logout');
        $editor = ContentStudioAccount::create(['name' => 'Editor', 'email' => 'option-editor@example.test', 'password' => 'Fixture-editor-password-41', 'can_review' => true]);
        $this->post('/login', ['email' => $editor->email, 'password' => 'Fixture-editor-password-41'])->assertRedirect('/content-studio/dashboard');
        Queue::fake();
        $this->getJson('/content-studio/properties/'.$property->public_id)->assertOk()
            ->assertJsonPath('data.daily.days.0.options.0.can_choose', true);
        $this->getJson('/content-studio/review-data')->assertOk()->assertJsonStructure(['health' => ['status', 'checked_at', 'issues', 'cities']])->assertJsonCount(1, 'choose')
            ->assertJsonPath('choose.0.property_id', $property->public_id)->assertJsonPath('choose.0.links.choose', $choose)
            ->assertJsonCount(0, 'review')->assertJsonCount(0, 'idle');

        $this->postJson($choose, ['option_id' => $option->id])->assertOk()
            ->assertJsonPath('data.daily.days.0.options.0.status', 'chosen')
            ->assertJsonPath('data.daily.days.0.article_status', 'requested');

        $this->assertDatabaseHas('content_article_topics', ['theme' => 'upcoming_events', 'topic_key' => trim($option->topic_key)]);
        $this->assertSame(1, DB::table('content_generation_requests')->where('request_kind', 'property_topic')->count());
        $this->postJson($choose, ['option_id' => $option->id])->assertStatus(409);
        $this->getJson('/content-studio/review-data')->assertOk()->assertJsonCount(0, 'choose');
    }

    public function test_unanswered_editor_choice_falls_back_to_automatic_selection(): void
    {
        $property = $this->property();
        config(['property_articles.admin_choice' => true, 'property_articles.admin_choice_timeout_hours' => 6]);
        $this->runPage();
        $articles = app(DailyPropertyArticles::class);

        $this->assertNull($articles->reserve($property->id, $this->researchNow));
        $this->assertSame('proposed', DB::table('content_article_options')->sole()->status);
        // Still inside the choice window: nothing is written or paid for.
        $this->assertNull($articles->reserve($property->id, $this->researchNow->addHours(5)));
        $this->assertDatabaseMissing('content_generation_requests', ['request_kind' => 'property_topic']);

        // Nobody chose: the bot selects the supported topic itself and writes an unpublished draft request.
        $request = $articles->reserve($property->id, $this->researchNow->addHours(6)->addMinute());

        $this->assertNotNull($request);
        $this->assertSame('property_topic', $request->request_kind);
        $this->assertDatabaseHas('content_article_topics', ['request_id' => $request->id, 'theme' => 'upcoming_events']);
        $this->assertDatabaseHas('content_article_days', ['request_id' => $request->id, 'status' => 'requested']);
    }

    public function test_ai_advice_compares_options_once_and_is_shown_to_the_editor(): void
    {
        $property = $this->property();
        config(['property_articles.admin_choice' => true, 'property_articles.ai_advice' => true]);
        $this->runPage();
        app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $this->fakeAdvice([
            'recommended_position' => 1, 'recommendation' => 'Option 1 is timely and every fact comes from the official Puebla programme page.',
            'options' => [['position' => 1, 'headline' => 'Cultural events coming up in Puebla', 'strengths' => 'Dated events from an official source.',
                'cautions' => 'Citywide events are not necessarily close to the stay.']]]);
        Queue::fake([ProcessArticleOptionAdvice::class]);

        $this->assertSame(1, app(ArticleOptionAdvisor::class)->dispatch(CarbonImmutable::now()));

        $job = Queue::pushed(ProcessArticleOptionAdvice::class)->sole();
        $this->assertTrue(app(ArticleOptionAdvisor::class)->execute($job->adviceId, $job->ownershipToken));
        $this->assertFalse(app(ArticleOptionAdvisor::class)->execute($job->adviceId, $job->ownershipToken));
        $this->assertSame(0, app(ArticleOptionAdvisor::class)->dispatch(CarbonImmutable::now()));
        Http::assertSentCount(1);
        $editor = ContentStudioAccount::create(['name' => 'Editor', 'email' => 'advice-editor@example.test', 'password' => 'Fixture-editor-password-41', 'can_review' => true]);
        $this->post('/login', ['email' => $editor->email, 'password' => 'Fixture-editor-password-41'])->assertRedirect('/content-studio/dashboard');
        $this->getJson('/content-studio/properties/'.$property->public_id)->assertOk()
            ->assertJsonPath('data.daily.days.0.advice.recommended_position', 1)
            ->assertJsonPath('data.daily.days.0.advice.current', true)
            ->assertJsonPath('data.daily.days.0.advice.options.1.headline', 'Cultural events coming up in Puebla')
            ->assertJsonPath('data.daily.days.0.options.0.insights.official_sources', 1);
        $this->assertDatabaseMissing('content_generation_requests', ['request_kind' => 'property_topic']);
    }

    public function test_ai_advice_with_a_number_missing_from_the_evidence_is_rejected_without_retry(): void
    {
        $property = $this->property();
        config(['property_articles.admin_choice' => true, 'property_articles.ai_advice' => true]);
        $this->runPage();
        app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $this->fakeAdvice([
            'recommended_position' => 1, 'recommendation' => 'Option 1 is worth it because tickets cost only 99 pesos this weekend.',
            'options' => [['position' => 1, 'headline' => 'Cultural events coming up in Puebla', 'strengths' => 'Dated events.', 'cautions' => '']]]);
        Queue::fake([ProcessArticleOptionAdvice::class]);
        app(ArticleOptionAdvisor::class)->dispatch(CarbonImmutable::now());
        $job = Queue::pushed(ProcessArticleOptionAdvice::class)->sole();

        $this->assertFalse(app(ArticleOptionAdvisor::class)->execute($job->adviceId, $job->ownershipToken));

        $this->assertDatabaseHas('content_article_option_advice', ['id' => $job->adviceId, 'status' => 'failed', 'reason' => 'advice_contract_rejected', 'advice' => null]);
        $this->assertSame(0, app(ArticleOptionAdvisor::class)->dispatch(CarbonImmutable::now()));
        $this->assertNull(app(ArticleOptionAdvisor::class)->forDay(DB::table('content_article_days')->value('id')));
    }

    public function test_retrospective_edition_keeps_its_day_and_real_writing_time_and_is_written_once(): void
    {
        $property = $this->property();
        $this->runPage();
        $editionDate = CarbonImmutable::now('America/Mexico_City')->toDateString();
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                return ['title' => 'Cultural events announced in Puebla', 'excerpt' => 'The cultural programme and printmaking event that were announced in Puebla, Mexico.',
                    'sections' => array_map(fn ($item) => ['heading' => $item['name'], 'paragraphs' => [
                        ['text' => $item['description'], 'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => [$item['local_evidence_id']]],
                    ]], $input->payload['local_guide']['items'])];
            }
        });
        $this->travelTo($this->researchNow->addDays(3));
        $range = ['--from' => $editionDate, '--to' => $editionDate];

        $this->assertSame(0, Artisan::call('content:retrospective-editions', [...$range, '--dry-run' => true]));
        $this->assertDatabaseCount('content_retrospective_articles', 0);
        $this->assertSame(0, Artisan::call('content:retrospective-editions', $range));

        $edition = DB::table('content_retrospective_articles')->sole();
        $this->assertSame('ready', $edition->status);
        $this->assertSame($editionDate, $edition->edition_date);
        $this->assertSame(CarbonImmutable::now()->toDateString(), CarbonImmutable::parse($edition->created_at)->toDateString());
        $this->assertSame(0, Artisan::call('content:retrospective-editions', $range));
        $this->assertDatabaseCount('content_retrospective_articles', 1);
        $this->assertDatabaseCount('content_drafts', 0);
        $account = ContentStudioAccount::create(['name' => 'Edition reader', 'email' => 'edition@example.test', 'password' => 'Fixture-edition-password-41', 'can_review' => false]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-edition-password-41'])->assertRedirect('/content-studio/dashboard');
        $this->get('/content-studio/demo')->assertOk()->assertSee(CarbonImmutable::parse($editionDate)->format('j M Y').' edition')
            ->assertSee('/content-studio/demo/archive/edition/'.$edition->id, false);
        $this->get('/content-studio/demo/archive/edition/'.$edition->id)->assertOk()->assertSee('Cultural events announced in Puebla')
            ->assertSee(CarbonImmutable::parse($editionDate)->format('j F Y').' edition: written on '.CarbonImmutable::now()->format('j F Y'));
    }

    public function test_retrospective_edition_with_an_unverifiable_practical_detail_stops_after_three_attempts(): void
    {
        $this->property();
        $this->runPage();
        $editionDate = CarbonImmutable::now('America/Mexico_City')->toDateString();
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                return ['title' => 'Cultural events announced in Puebla', 'excerpt' => 'The cultural programme and printmaking event that were announced in Puebla, Mexico.',
                    'sections' => array_map(fn ($item) => ['heading' => $item['name'], 'paragraphs' => [
                        ['text' => $item['description'].' Tickets cost 200 pesos at the door.', 'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => [$item['local_evidence_id']]],
                    ]], $input->payload['local_guide']['items'])];
            }
        });
        $this->travelTo($this->researchNow->addDays(3));

        foreach (range(1, 4) as $run) {
            Artisan::call('content:retrospective-editions', ['--from' => $editionDate, '--to' => $editionDate]);
        }

        $attempts = DB::table('content_retrospective_articles')->orderBy('attempt')->get();
        $this->assertSame([1, 2, 3], $attempts->pluck('attempt')->all());
        $this->assertSame(['failed', 'failed', 'failed'], $attempts->pluck('status')->all());
        $this->assertNull($attempts[2]->title);
    }

    private function fakeAdvice(array $advice): void
    {
        config(['destination_research.anthropic.api_key' => 'fixture-advice-key', 'destination_research.anthropic.model' => 'claude-test-model']);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(['id' => 'msg_fixture', 'type' => 'message', 'role' => 'assistant',
            'model' => 'claude-test-model', 'stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => json_encode($advice)]]])]);
    }

    public function test_topic_option_cannot_be_chosen_after_its_local_day(): void
    {
        $property = $this->property();
        config(['property_articles.admin_choice' => true]);
        $this->runPage();
        app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $option = DB::table('content_article_options')->sole();
        $this->travelTo($this->researchNow->addDay());
        $editor = ContentStudioAccount::create(['name' => 'Editor', 'email' => 'late-editor@example.test', 'password' => 'Fixture-editor-password-41', 'can_review' => true]);
        $this->post('/login', ['email' => $editor->email, 'password' => 'Fixture-editor-password-41'])->assertRedirect('/content-studio/dashboard');

        $this->postJson('/content-studio/properties/'.$property->public_id.'/article-options/choose', ['option_id' => $option->id])
            ->assertStatus(409)->assertJsonPath('message', 'This option expired at the end of its local day.');

        $this->assertDatabaseMissing('content_generation_requests', ['request_kind' => 'property_topic']);
    }

    public function test_demo_website_shows_verified_articles_and_events_and_hides_them_once_expired(): void
    {
        $property = $this->property();
        $this->runPage();
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                return ['title' => 'Upcoming cultural events in Puebla', 'excerpt' => 'The announced cultural programme and printmaking event in Puebla, Mexico.',
                    'sections' => array_map(fn ($item) => ['heading' => $item['name'], 'paragraphs' => [
                        ['text' => $item['description'], 'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => [$item['local_evidence_id']]],
                    ]], $input->payload['local_guide']['items'])];
            }
        });
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $this->assertTrue($engine->execute($engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow)));
        $draft = ContentDraft::where('request_id', $request->id)->sole();
        [$first, $second] = $this->rawItems();
        $this->get('/content-studio/demo')->assertRedirect('/login');
        $this->get('/content-studio/demo/articles/'.$draft->id)->assertRedirect('/login');
        $account = ContentStudioAccount::create(['name' => 'Demo editor', 'email' => 'demo-reader@example.test',
            'password' => 'Fixture-demo-password-41', 'can_review' => true]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-demo-password-41'])->assertRedirect('/content-studio/dashboard');
        Queue::fake();
        $tasks = DB::table('destination_timely_tasks')->count();
        // A generated daily article stays off the demo website until an editor approves it.
        $this->get('/content-studio/demo')->assertOk()->assertDontSee('/content-studio/demo/articles/'.$draft->id, false);
        $this->get('/content-studio/demo/articles/'.$draft->id)->assertNotFound();
        $this->postJson('/content-studio/properties/'.$property->public_id.'/daily-review', ['draft_id' => $draft->id, 'action' => 'approved',
            'notes' => '', 'idempotency_key' => '6f1d2a8e-4b8f-4c37-9a51-2f3e9d6b1c01'])->assertOk()
            ->assertJsonPath('data.daily.days.0.articles.0.review_status', 'approved');

        $this->get('/content-studio/demo')->assertOk()->assertSee('Upcoming cultural events in Puebla')
            ->assertSee('/content-studio/demo/articles/'.$draft->id, false)
            ->assertViewHas('stories', fn ($stories) => collect($stories->items())->contains('draft_id', $draft->id));
        $this->get('/content-studio/demo/articles/'.$draft->id)->assertOk()->assertSee('Upcoming cultural events in Puebla')
            ->assertSee('Also happening in Puebla')->assertDontSee('Editorial hold');
        $this->get('/content-studio/demo/stories/'.$property->public_id)->assertOk()->assertSee('More articles about Puebla')
            ->assertSee($first['name'])->assertSee($second['name'])->assertSee('https://puebla.gob.mx/events', false);

        $this->travelTo($this->researchNow->addDays(10));
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-demo-password-41'])->assertRedirect('/content-studio/dashboard');
        $this->get('/content-studio/demo')->assertOk()->assertDontSee('/content-studio/demo/articles/'.$draft->id, false);
        $this->get('/content-studio/demo/stories/'.$property->public_id)->assertOk()->assertDontSee($first['name'])
            ->assertSee('No current verified events or news right now.');
        $this->get('/content-studio/demo/articles/'.$draft->id)->assertNotFound();
        // Once its event dates pass, the same real article moves to the archive with the date it was written.
        $this->get('/content-studio/demo')->assertSee('Archive · Article')->assertSee('/content-studio/demo/archive/article/'.$draft->id, false);
        $this->get('/content-studio/demo/archive/article/'.$draft->id)->assertOk()->assertSee('From the archive: written on')
            ->assertSee('Upcoming cultural events in Puebla')->assertDontSee('Editorial hold');
        Queue::assertNothingPushed();
        $this->assertSame($tasks, DB::table('destination_timely_tasks')->count());
    }

    public function test_property_dashboard_shows_each_day_sources_events_and_article_without_dispatching_work(): void
    {
        $property = $this->property();
        $this->runPage();
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                return ['title' => 'Upcoming cultural events in Puebla', 'excerpt' => 'The announced cultural programme and printmaking event in Puebla, Mexico.',
                    'sections' => array_map(fn ($item) => ['heading' => $item['name'], 'paragraphs' => [
                        ['text' => $item['description'], 'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => [$item['local_evidence_id']]],
                    ]], $input->payload['local_guide']['items'])];
            }
        });
        $request = app(DailyPropertyArticles::class)->reserve($property->id, $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $this->assertTrue($engine->execute($engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow)));
        $draft = ContentDraft::where('request_id', $request->id)->sole();
        $account = ContentStudioAccount::create(['name' => 'Daily viewer', 'email' => 'daily@example.test',
            'password' => 'Fixture-daily-password-41', 'can_review' => false]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-daily-password-41'])->assertRedirect('/content-studio/dashboard');
        Queue::fake();
        $tasks = DB::table('destination_timely_tasks')->count();
        $days = DB::table('content_article_days')->count();

        $this->getJson('/content-studio/properties/'.$property->public_id)->assertOk()
            ->assertJsonPath('data.daily.included', true)
            ->assertJsonPath('data.daily.timezone', 'America/Mexico_City')
            ->assertJsonPath('data.daily.days.0.is_today', true)
            ->assertJsonPath('data.daily.days.0.topic.theme', 'upcoming_events')
            ->assertJsonPath('data.daily.days.0.articles.0.id', $draft->id)
            ->assertJsonPath('data.daily.days.0.articles.0.publication_status', 'not_published')
            ->assertJsonPath('data.daily.days.0.articles.0.preview_url', '/content-studio/website-preview/'.$draft->id)
            ->assertJsonPath('data.daily.days.0.research.items.0.source_url', 'https://puebla.gob.mx/events')
            ->assertJsonPath('data.daily.days.0.research.items.0.status', 'scheduled')
            ->assertJsonPath('data.daily.days.1.article_status', 'before_property_record');
        $this->getJson('/content-studio/data')->assertOk()->assertJsonPath('data.0.daily_today.draft_id', $draft->id);

        Queue::assertNothingPushed();
        $this->assertSame($tasks, DB::table('destination_timely_tasks')->count());
        $this->assertSame($days, DB::table('content_article_days')->count());
    }

    private function property(): PropertySnapshot
    {
        $this->fakeLocalEvidence([]);
        $finalization = $this->finalizedResearch(0);
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full', 'content_generation.policy.enabled' => true,
            'content_generation.policy.create_locale' => 'en', 'property_ingestion.source_system' => '9bnb_main_website',
            'property_articles.enabled' => true, 'property_articles.daily_hour' => 0, 'timely_research.enabled' => true,
            'timely_research.daily_hour' => 0, 'timely_research.destination_ids' => [], 'destination_research.maintenance' => false,
            'timely_research.destinations.puebla' => ['timezone' => 'America/Mexico_City', 'area' => 'Puebla, Puebla, Mexico',
                'hosts' => ['puebla.gob.mx' => 'government'], 'primary_paths' => ['puebla.gob.mx' => ['^/(events|cancellation|other-announcement)$']], 'seeds' => ['https://puebla.gob.mx/events']]]);
        app(RecordContentGenerationPolicy::class)->handle(LocalGuidePolicy::apply(config('content_generation.policy')));
        $this->fakeEvidence();

        return app(StorePropertySnapshot::class)->handle(['source_system' => '9bnb_main_website', 'source_property_id' => 'timely-stay',
            'title' => 'Casa Patio', 'property_type' => 'House', 'property_status' => 'listed', 'city' => 'Puebla',
            'country' => 'Mexico', 'country_code' => 'MX', 'bedrooms' => 3, 'bathrooms' => 2, 'guest_capacity' => 6,
            'description' => 'A house in Puebla with a kitchen and a patio.',
            'source_updated_at' => $this->researchNow->subHour()->toIso8601String()], $finalization->destination_id);
    }

    private function runPage(): void
    {
        Queue::fake([ProcessTimelyResearch::class]);
        app(DailyTimelyResearch::class)->dispatch(CarbonImmutable::now());
        Queue::assertPushed(ProcessTimelyResearch::class);
        $task = DB::table('destination_timely_tasks')->where('kind', 'page')->orderByDesc('id')->first();
        $this->assertTrue(app(DailyTimelyResearch::class)->execute($task->id, $task->ownership_token));
    }

    private function runNewDayPage(): void
    {
        $this->runPage();
    }

    private function catalogue(PropertySnapshot $property): array
    {
        return json_decode(DB::selectOne('SELECT `timely_article_catalogue`(?, app_timestamp(?)) AS `items`',
            [$property->id, CarbonImmutable::now()->toIso8601String()])->items, true, 32, JSON_THROW_ON_ERROR);
    }

    private function fakeEvidence(string $status = 'scheduled', bool $variant = false): void
    {
        $test = $this;
        $this->app->instance(FetchResearchSource::class, new class($test) implements FetchResearchSource
        {
            public function __construct(private TimelyResearchTest $test) {}

            public function handle(PublicWebSourceUrl $url): ResearchSourceContent
            {
                return $this->test->source($url);
            }
        });
        $this->app->instance(TimelyResearchProvider::class, new class($test, $status, $variant) implements TimelyResearchProvider
        {
            public function __construct(private TimelyResearchTest $test, private string $status, private bool $variant) {}

            public function discover(array $scope, CarbonImmutable $now): array
            {
                return [];
            }

            public function extract(ResearchSourceContent $source, array $scope, CarbonImmutable $now): array
            {
                $raw = $this->test->rawItems();
                foreach ($raw as &$item) {
                    $item['status'] = $this->status;
                    if ($this->variant) {
                        $item['name'] .= ' — '.$now->year;
                        $item['venue'] = str_replace(', Puebla', ' in Puebla', $item['venue']);
                    }
                }

                return app(TimelyEvidenceContract::class)->bind(['items' => $raw], $source, $scope, $now);
            }
        });
    }

    public function source(PublicWebSourceUrl $url): ResearchSourceContent
    {
        $raw = $this->rawItems();
        $text = "Puebla, Puebla, Mexico\n".$raw[0]['starts_on']."\n".$raw[0]['description']."\n".$raw[1]['description'];

        return new ResearchSourceContent($url, 'anthropic_web_fetch', $text, 'Official Puebla programme', CarbonImmutable::now());
    }

    public function rawItems(): array
    {
        $date = $this->researchNow->setTimezone('America/Mexico_City')->addDays(2)->toDateString();
        $descriptions = [
            'The Puebla cultural programme presents pottery, textiles, music and printed books at the City Cultural Hall in Puebla. The pottery display includes painted plates, glazed bowls, decorated tiles and clay vessels. Labels describe the preparation of clay and the methods used to shape and fire the objects. A textile display contains woven cloths, embroidered garments and samples of naturally dyed thread. Wooden looms stand beside examples of completed fabrics, with diagrams showing how the threads are arranged. A room devoted to printed books displays illustrated editions, photographs and drawings of regional buildings. The programme includes a presentation of string instruments, with musicians describing the materials used to make them. Visitors can see the instruments before the scheduled performance. A separate exhibition follows the preparation of ceramic pigments, showing the minerals and tools used to produce different colours. The printed programme identifies the participating workshops and lists the subjects covered by each exhibition. Display panels accompany the objects and describe their materials, decorative patterns and methods of production. The cultural hall also presents photographs documenting the work of local artisans.',
            'The Puebla printmaking event presents woodcuts, engravings, drawings and illustrated books at the Print Gallery in Puebla. The woodcut exhibition contains blocks carved with images of plants, buildings and everyday objects. Printed examples hang beside the original blocks, showing how the carved surfaces transfer ink to paper. The engraving display includes copper plates, tools and finished prints. Labels describe the preparation of the plates and the different marks produced by the tools. A collection of illustrated books shows the use of printed images alongside written texts. The programme includes a demonstration of a manual printing press, with examples of the paper and inks used during the process. A separate display presents drawings made before the final images were transferred to the printing surfaces. Photographs document the arrangement of a traditional workshop and the equipment used by its artists. Printed descriptions explain the relationship between the preliminary drawing, the carved or engraved plate and the finished image. The gallery programme lists the participating artists and identifies the techniques used for each group of works. Visitors can see examples of several printing methods.',
        ];

        return array_map(fn ($description, $i) => ['kind' => 'event', 'name' => $i === 0 ? 'Puebla cultural programme' : 'Puebla printmaking event',
            'description' => $description, 'status' => 'scheduled', 'starts_on' => $date, 'ends_on' => $date, 'published_on' => null,
            'venue' => $i === 0 ? 'City Cultural Hall, Puebla' : 'Print Gallery, Puebla', 'organizer' => null,
            'geography_chunk_id' => 0, 'date_chunk_ids' => [1], 'excerpt_chunk_ids' => $i === 0 ? [2, 3, 4] : [5, 6, 7]],
            $descriptions, array_keys($descriptions));
    }
}
