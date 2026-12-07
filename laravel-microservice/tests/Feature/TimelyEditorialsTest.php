<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\DemoJournal;
use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\ContentGeneration\TimelyEditorials;
use App\Domain\LocalContentResearch\DailyTimelyResearch;
use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Domain\LocalContentResearch\TimelyResearchProvider;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Domain\ResearchEvidence\FetchResearchSource;
use App\Domain\ResearchEvidence\ResearchSourceContent;
use App\Domain\ResearchEvidence\TimelyEvidenceContract;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Jobs\ProcessTimelyEditorial;
use App\Jobs\ProcessTimelyResearch;
use App\Models\ContentDraft;
use App\Models\ContentStudioAccount;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\LocalGuideFixtures;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class TimelyEditorialsTest extends TestCase
{
    use ContentOpportunityFixtures;
    use LocalGuideFixtures;
    use UsesResearchTestSchema;

    public function test_one_city_section_is_shared_and_waits_for_finished_research_without_changing_research_dates(): void
    {
        $property = $this->property(false);
        $second = app(StorePropertySnapshot::class)->handle(['source_system' => '9bnb_main_website', 'source_property_id' => 'second-stay',
            'title' => 'Second stay', 'property_status' => 'listed', 'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'source_updated_at' => $this->researchNow->toIso8601String()], $property->destination_id);
        $before = (array) DB::table('destination_research_states')->where('destination_id', $property->destination_id)->sole();
        $engine = app(TimelyEditorials::class);
        $this->assertSame(0, $engine->dispatch(CarbonImmutable::now()));
        $this->finishResearch();
        $this->assertSame(1, $engine->dispatch(CarbonImmutable::now()));
        $this->assertSame(0, $engine->dispatch(CarbonImmutable::now()));
        Queue::assertPushed(ProcessTimelyEditorial::class, 1);
        $this->fakeWriter();
        $job = DB::table('destination_timely_editorials')->sole();
        $this->assertTrue($engine->execute($job->id, $job->ownership_token));
        $this->assertSame($engine->forProperty($property->public_id), $engine->forProperty($second->public_id));
        $this->assertSame($before, (array) DB::table('destination_research_states')->where('destination_id', $property->destination_id)->sole());
        $this->assertDatabaseCount('destination_timely_editorials', 1);
        $this->assertDatabaseCount('content_drafts', 0);
        Http::assertSentCount(2);
    }

    public function test_a_saved_section_stays_in_the_demo_archive_with_the_date_it_was_written(): void
    {
        $property = $this->property();
        $section = $this->section();
        $this->fakeWriter($section);
        $this->writeSection();
        $editorial = DB::table('destination_timely_editorials')->where('status', 'ready')->sole();
        $account = ContentStudioAccount::create(['name' => 'Archive reader', 'email' => 'archive@example.test', 'password' => 'Fixture-Reader-42', 'can_review' => false]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-Reader-42'])->assertRedirect('/content-studio/dashboard');
        $url = '/content-studio/demo/archive/section/'.$editorial->id;

        $this->get('/content-studio/demo')->assertOk()->assertSee('Archive · What was on')->assertSee($section['heading'])->assertSee($url, false);
        $this->get($url)->assertOk()->assertSee('From the archive: written on '.CarbonImmutable::parse($editorial->finished_at)->format('j F Y'))
            ->assertSee($section['paragraphs'][0]['text'])->assertSee('https://puebla.gob.mx/events', false)->assertDontSee('local_evidence_ids');

        $this->get('/content-studio/demo/archive/section/'.($editorial->id + 1000))->assertNotFound();
        $this->get('/content-studio/demo/archive/article/'.$editorial->id)->assertNotFound();
        $this->assertDatabaseCount('content_drafts', 0);
    }

    public function test_a_real_saved_section_appears_as_prose_inside_the_demo_article_without_mutating_its_draft(): void
    {
        $property = $this->property();
        $draft = $this->guide($property);
        $before = $draft->getRawOriginal();
        $revision = app(DemoJournal::class)->revision($property->public_id);
        $section = $this->section();
        $this->fakeWriter($section);
        $this->writeSection();
        $url = '/content-studio/demo/stories/'.$property->public_id;
        $this->get($url)->assertRedirect('/login');
        $account = ContentStudioAccount::create(['name' => 'Journal reader', 'email' => 'journal@example.test', 'password' => 'Fixture-Reader-42', 'can_review' => false]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-Reader-42'])->assertRedirect('/content-studio/dashboard');
        Queue::fake();
        $response = $this->get($url)->assertOk()->assertSee($section['heading'])->assertSee($section['paragraphs'][0]['text'])
            ->assertSee('https://puebla.gob.mx/events', false)->assertDontSee('Scheduled dates:')->assertDontSee('local_evidence_ids')
            ->assertHeader('X-Robots-Tag', 'noindex, nofollow, noarchive');
        $document = new \DOMDocument;
        @$document->loadHTML($response->getContent());
        $xpath = new \DOMXPath($document);
        $this->assertSame(1, $xpath->query('//h1')->length);
        $this->assertSame(1, $xpath->query('//article/descendant::section[@id="journal-whats-on"]')->length);
        $this->assertSame(0, $xpath->query('//section[@id="journal-whats-on"]//ul')->length);
        $this->assertSame(2, $xpath->query('//nav//a[@href="#journal-whats-on"]')->length);
        $this->getJson('/content-studio/demo/updates?property='.$property->public_id)
            ->assertExactJson(['revision' => app(DemoJournal::class)->revision($property->public_id)]);
        $this->assertNotSame($revision, app(DemoJournal::class)->revision($property->public_id));
        $this->assertSame($before, $draft->fresh()->getRawOriginal());
        $this->assertSame('not_published', $draft->publication_status);
        $this->assertDatabaseCount('content_drafts', 1);
        $this->assertDatabaseCount('content_draft_review_events', 0);
        Http::assertSentCount(2);
        Http::assertSent(fn ($request) => isset($request['messages'][0]['content']) && str_contains($request['messages'][0]['content'], 'original_excerpts'));
        Queue::assertNothingPushed();
    }

    public function test_wrong_owner_and_duplicate_delivery_cannot_repeat_paid_calls(): void
    {
        $this->property();
        app(TimelyEditorials::class)->dispatch(CarbonImmutable::now());
        $row = DB::table('destination_timely_editorials')->sole();
        $engine = app(TimelyEditorials::class);
        $section = $this->section();
        $calls = 0;
        Http::preventStrayRequests();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function () use ($engine, $row, $section, &$calls) {
            $calls++;
            if ($calls === 1) {
                $this->assertFalse($engine->execute($row->id, $row->ownership_token));
            }

            return Http::response(['id' => 'msg_fixture', 'type' => 'message', 'role' => 'assistant', 'model' => 'claude-test-model',
                'stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => json_encode($calls === 1 ? $section : ['supported' => true, 'narrative' => true, 'unsupported_claims' => []])]]]);
        }]);
        $this->assertFalse($engine->execute($row->id, '00000000-0000-0000-0000-000000000001'));
        $this->assertTrue($engine->execute($row->id, $row->ownership_token));
        $this->assertFalse($engine->execute($row->id, $row->ownership_token));
        $this->assertNull($engine->claim($row->id, CarbonImmutable::now()->addMinutes(10)));
        Http::assertSentCount(2);
    }

    public function test_disabling_the_feature_during_writing_prevents_another_paid_call_or_saved_output(): void
    {
        $property = $this->property();
        $engine = app(TimelyEditorials::class);
        $engine->dispatch(CarbonImmutable::now());
        $row = DB::table('destination_timely_editorials')->sole();
        $section = $this->section();
        Http::preventStrayRequests();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function () use ($section) {
            config(['timely_research.editorial_enabled' => false]);

            return Http::response(['id' => 'msg_fixture', 'type' => 'message', 'role' => 'assistant', 'model' => 'claude-test-model',
                'stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => json_encode($section)]]]);
        }]);
        $this->assertFalse($engine->execute($row->id, $row->ownership_token));
        $this->assertNull($engine->forProperty($property->public_id));
        $this->assertDatabaseHas('destination_timely_editorials', ['id' => $row->id, 'section' => null]);
        Http::assertSentCount(1);
    }

    #[DataProvider('failedVerdicts')]
    public function test_failed_independent_verification_is_hidden_and_retry_budget_is_bounded(array $verdict): void
    {
        $property = $this->property();
        $this->fakeWriter(verdict: $verdict, repeats: 2);
        $engine = app(TimelyEditorials::class);
        $engine->dispatch(CarbonImmutable::now());
        $row = DB::table('destination_timely_editorials')->sole();
        $this->assertFalse($engine->execute($row->id, $row->ownership_token));
        $this->assertNull($engine->forProperty($property->public_id));
        $this->assertNull($engine->claim($row->id, CarbonImmutable::now()));
        CarbonImmutable::setTestNow($this->researchNow->addMinutes(31));
        $token = $engine->claim($row->id, CarbonImmutable::now());
        $this->assertNotNull($token);
        $this->assertFalse($engine->execute($row->id, $token));
        $this->assertDatabaseHas('destination_timely_editorials', ['id' => $row->id, 'status' => 'failed', 'attempts' => 2, 'section' => null, 'reason' => 'factual_or_editorial_checks_failed']);
        $this->assertSame(0, $engine->dispatch(CarbonImmutable::now()->addHour()));
        Http::assertSentCount(4);
        $account = ContentStudioAccount::create(['name' => 'Research viewer', 'email' => 'held-section@example.test',
            'password' => 'Fixture-Reader-42', 'can_review' => false]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-Reader-42'])->assertRedirect('/content-studio/dashboard');
        Queue::fake();
        $this->getJson('/content-studio/events')->assertOk()->assertJsonPath('coverage.0.section_ready', false)
            ->assertJsonPath('coverage.0.status', 'Blog wording checks did not pass — held until the next daily run');
        Queue::assertNothingPushed();
    }

    public function test_stale_source_or_changed_registry_hides_the_section_and_changes_the_preview_revision(): void
    {
        $property = $this->property();
        $this->fakeWriter();
        $this->writeSection();
        $engine = app(TimelyEditorials::class);
        $this->assertNotNull($engine->forProperty($property->public_id));
        $revision = app(DemoJournal::class)->revision($property->public_id);
        config(['timely_research.destinations.puebla.hosts' => []]);
        $this->assertNull($engine->forProperty($property->public_id));
        config(['timely_research.destinations.puebla.hosts' => ['puebla.gob.mx' => 'government']]);
        CarbonImmutable::setTestNow($this->researchNow->addHours(37));
        $this->assertNull($engine->forProperty($property->public_id));
        $this->assertNotSame($revision, app(DemoJournal::class)->revision($property->public_id));
        $this->assertSame(0, $engine->dispatch(CarbonImmutable::now()));
        $this->assertDatabaseCount('destination_timely_editorials', 1);
        Http::assertSentCount(2);
    }

    public static function failedVerdicts(): array
    {
        return [
            'unsupported facts' => [['supported' => false, 'narrative' => true, 'unsupported_claims' => ['Unsupported venue']]],
            'report style' => [['supported' => true, 'narrative' => false, 'unsupported_claims' => []]],
            'contradictory verdict' => [['supported' => true, 'narrative' => true, 'unsupported_claims' => ['Unsupported rarity']]],
        ];
    }

    public function test_policy_repair_preserves_the_original_record_and_shares_its_daily_paid_attempt_budget(): void
    {
        $property = $this->property();
        $run = DB::table('destination_timely_runs')->sole();
        $evidence = DB::selectOne('SELECT `timely_article_catalogue`(?, app_timestamp(?)) AS `items`', [$property->id, CarbonImmutable::now()->toIso8601String()])->items;
        $oldId = DB::table('destination_timely_editorials')->insertGetId(['run_id' => $run->id, 'property_snapshot_id' => $property->id,
            'evidence' => $evidence, 'policy_hash' => hash('sha256', 'previous-editorial-policy'), 'model_name' => 'claude-test-model', 'status' => 'pending', 'created_at' => CarbonImmutable::now()]);
        DB::table('destination_timely_editorials')->where('id', $oldId)->update(['attempts' => 1, 'status' => 'failed', 'reason' => 'verification_unavailable']);
        $before = (array) DB::table('destination_timely_editorials')->where('id', $oldId)->sole();
        $this->fakeWriter(verdict: ['supported' => false, 'narrative' => true, 'unsupported_claims' => ['Unsupported venue']]);
        $engine = app(TimelyEditorials::class);
        $this->assertSame(1, $engine->dispatch(CarbonImmutable::now()));
        $new = DB::table('destination_timely_editorials')->where('id', '!=', $oldId)->sole();
        $this->assertFalse($engine->execute($new->id, $new->ownership_token));
        $this->assertDatabaseHas('destination_timely_editorials', ['id' => $new->id, 'attempts' => 1, 'status' => 'failed']);
        $this->assertSame(2, (int) DB::table('destination_timely_editorials')->sum('attempts'));
        $this->assertSame($before, (array) DB::table('destination_timely_editorials')->where('id', $oldId)->sole());
        $this->assertSame(0, $engine->dispatch(CarbonImmutable::now()->addHour()));
        Http::assertSentCount(2);
        $this->expectException(QueryException::class);
        DB::table('destination_timely_editorials')->insert(['run_id' => $run->id, 'property_snapshot_id' => $property->id,
            'evidence' => $evidence, 'policy_hash' => hash('sha256', 'another-policy'), 'model_name' => 'claude-test-model', 'status' => 'pending', 'created_at' => CarbonImmutable::now()]);
    }

    public function test_cancellation_hides_an_existing_section_without_erasing_its_history(): void
    {
        $property = $this->property();
        $this->fakeWriter();
        $this->writeSection();
        $before = (array) DB::table('destination_timely_editorials')->sole();
        CarbonImmutable::setTestNow($this->researchNow->addDay());
        $this->evidence('cancelled');
        app(DailyTimelyResearch::class)->dispatch(CarbonImmutable::now());
        $this->finishResearch();
        $this->assertNull(app(TimelyEditorials::class)->forProperty($property->public_id));
        $this->assertSame($before, (array) DB::table('destination_timely_editorials')->sole());
        $this->assertSame(0, app(TimelyEditorials::class)->dispatch(CarbonImmutable::now()));
        Http::assertSentCount(2);
    }

    public function test_feature_off_and_next_day_do_not_execute_old_paid_work(): void
    {
        $property = $this->property();
        $engine = app(TimelyEditorials::class);
        config(['timely_research.editorial_enabled' => false]);
        $this->assertSame(0, $engine->dispatch(CarbonImmutable::now()));
        config(['timely_research.editorial_enabled' => true]);
        $engine->dispatch(CarbonImmutable::now());
        $row = DB::table('destination_timely_editorials')->sole();
        CarbonImmutable::setTestNow($this->researchNow->addDay());
        Http::preventStrayRequests();
        $this->assertFalse($engine->execute($row->id, $row->ownership_token));
        $this->assertNull($engine->claim($row->id, CarbonImmutable::now()));
        $this->assertDatabaseHas('destination_timely_editorials', ['id' => $row->id, 'status' => 'failed', 'attempts' => 1]);
        $this->assertNull($engine->forProperty($property->public_id));
        Http::assertNothingSent();
    }

    #[DataProvider('invalidSections')]
    public function test_invalid_or_list_style_output_is_rejected_before_semantic_verification(string $fault): void
    {
        $property = $this->property();
        $section = $this->section();
        match ($fault) {
            'html' => $section['heading'] = '<script>alert(1)</script>',
            'url' => $section['paragraphs'][0]['text'] .= ' https://fake.example/tickets',
            'list' => $section['paragraphs'][0]['text'] = 'Scheduled dates: '.$section['paragraphs'][0]['text'],
            'unsupported_promotion' => $section['paragraphs'][0]['text'] .= ' This is a rare chance to see iconic artists.',
            'assumed_evening' => $section['paragraphs'][0]['text'] .= ' See both performers in one evening.',
            'city_history' => $section['heading'] = 'The band returns to Puebla this October',
            'old_promotion' => $section['paragraphs'][0]['text'] .= ' Presales followed their sold-out tour.',
            'unknown_id' => $section['paragraphs'][0]['local_evidence_ids'] = [999999],
            'empty' => $section['paragraphs'] = [],
            'long' => $section['paragraphs'][0]['text'] = str_repeat('Filler words. ', 200),
        };
        $this->fakeWriter($section);
        app(TimelyEditorials::class)->dispatch(CarbonImmutable::now());
        $row = DB::table('destination_timely_editorials')->sole();
        $this->assertFalse(app(TimelyEditorials::class)->execute($row->id, $row->ownership_token));
        $this->assertDatabaseHas('destination_timely_editorials', ['reason' => 'section_contract_rejected', 'section' => null]);
        $this->assertNull(app(TimelyEditorials::class)->forProperty($property->public_id));
        Http::assertSentCount(1);
    }

    public static function invalidSections(): array
    {
        return array_map(fn ($fault) => [$fault], ['html', 'url', 'list', 'unsupported_promotion', 'assumed_evening', 'city_history', 'old_promotion', 'unknown_id', 'empty', 'long']);
    }

    public function test_finished_editorial_history_cannot_be_overwritten(): void
    {
        $this->property();
        $this->fakeWriter();
        $this->writeSection();
        $this->expectException(QueryException::class);
        DB::table('destination_timely_editorials')->update(['section' => json_encode(['heading' => 'Unverified replacement'])]);
    }

    public function test_editorial_database_guard_and_coverage_use_the_mexican_day_after_dubai_midnight(): void
    {
        $this->researchNow = $this->researchNow->addDay()->setTime(20, 30);
        $this->travelTo($this->researchNow);
        $property = $this->property();
        $this->fakeWriter();
        $this->writeSection();
        $section = app(TimelyEditorials::class)->forProperty($property->public_id);
        $this->assertSame('America/Mexico_City', $section['timezone']);
        $this->assertDatabaseHas('destination_timely_editorials', ['status' => 'ready']);
        $account = ContentStudioAccount::create(['name' => 'Local clock reader', 'email' => 'clock@example.test', 'password' => 'Fixture-Reader-42', 'can_review' => false]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-Reader-42'])->assertRedirect('/content-studio/dashboard');
        $response = $this->getJson('/content-studio/events')->assertOk();
        $response->assertJsonPath('coverage.0.timezone', 'America/Mexico_City')
            ->assertJsonPath('coverage.0.scheduled_date', $this->researchNow->toDateString())
            ->assertJsonPath('coverage.0.section_ready', true)
            ->assertJsonPath('coverage.0.last_checked_at', $this->researchNow->format('j M Y').', 14:30');
        $this->assertNotEmpty($response->json('tasks'));
        $this->get('/content-studio/events')->assertOk()->assertSee('America/Mexico_City')->assertDontSee('Dubai');
        Http::assertSentCount(2);
    }

    public function test_recent_news_cannot_be_used_to_offer_future_tickets_even_if_the_model_would_approve(): void
    {
        $property = $this->property(kind: 'news');
        $section = $this->section();
        $section['paragraphs'][0]['text'] = 'The cultural announcement published this week describes a printmaking programme in Puebla. Further concerts are set to unfold at the theatre, with tickets available through the box office for 150 pesos and discounts for students.';
        $this->fakeWriter($section);
        $engine = app(TimelyEditorials::class);
        $this->assertSame(1, $engine->dispatch(CarbonImmutable::now()));
        $row = DB::table('destination_timely_editorials')->sole();

        $this->assertFalse($engine->execute($row->id, $row->ownership_token));
        $this->assertNull($engine->forProperty($property->public_id));
        $this->assertDatabaseHas('destination_timely_editorials', ['id' => $row->id, 'section' => null, 'reason' => 'section_contract_rejected']);
        Http::assertSentCount(1);
    }

    public function test_a_dated_news_summary_remains_available_without_becoming_an_attendance_recommendation(): void
    {
        $property = $this->property(kind: 'news');
        $section = $this->section();
        $section['heading'] = 'Printmaking in Puebla: a recent cultural announcement';
        $section['paragraphs'][0]['text'] = 'A cultural announcement published on '.$this->researchNow->setTimezone('America/Mexico_City')->subDays(2)->format('j F Y').' describes a Puebla printmaking programme at Print Gallery. Its subject is book arts and the relationship between carved wooden blocks and the prints made from them, alongside illustrated books and the tools used by printmakers. This is a report of the announcement, with the original source linked below.';
        $this->fakeWriter($section);
        $this->writeSection();

        $this->assertSame($section['heading'], app(TimelyEditorials::class)->forProperty($property->public_id)['heading']);
        Http::assertSentCount(2);
    }

    private function property(bool $complete = true, string $kind = 'event'): PropertySnapshot
    {
        $this->fakeLocalEvidence([]);
        $finalization = $this->finalizedResearch(0);
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full', 'content_generation.policy.enabled' => true,
            'content_generation.policy.create_locale' => 'en', 'content_generation.policy.limits.min_words' => 80,
            'property_ingestion.source_system' => '9bnb_main_website', 'timely_research.enabled' => true,
            'timely_research.editorial_enabled' => true, 'timely_research.daily_hour' => 0, 'timely_research.destination_ids' => [],
            'destination_research.maintenance' => false, 'destination_research.anthropic.api_key' => 'fixture-editorial-key',
            'destination_research.anthropic.model' => 'claude-test-model', 'destination_research.anthropic.workspace_id' => null,
            'timely_research.destinations.puebla' => ['timezone' => 'America/Mexico_City', 'area' => 'Puebla, Puebla, Mexico',
                'hosts' => ['puebla.gob.mx' => 'government'], 'primary_paths' => ['puebla.gob.mx' => ['^/events$']], 'seeds' => ['https://puebla.gob.mx/events']]]);
        app(RecordContentGenerationPolicy::class)->handle(config('content_generation.policy'));
        $property = app(StorePropertySnapshot::class)->handle(['source_system' => '9bnb_main_website', 'source_property_id' => 'editorial-stay',
            'title' => 'Casa Patio', 'property_type' => 'House', 'property_status' => 'listed', 'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'bedrooms' => 3, 'bathrooms' => 2, 'guest_capacity' => 6, 'amenities' => ['Kitchen', 'Patio'],
            'description' => 'The house has a kitchen, a dining room, a living room, a patio, and a garden. The kitchen contains a stove, an oven, a refrigerator, a sink, cupboards, and a preparation counter. The dining room contains a wooden table and dining chairs. The living room contains a sofa, armchairs, a coffee table, bookshelves, lamps, and framed prints. The patio contains outdoor chairs and a table. The garden contains trees, shrubs, potted plants, stone paths, flower beds, and a small ornamental pond.',
            'source_updated_at' => $this->researchNow->subHour()->toIso8601String()], $finalization->destination_id);
        Queue::fake([ProcessTimelyResearch::class, ProcessTimelyEditorial::class]);
        $this->evidence(kind: $kind);
        app(DailyTimelyResearch::class)->dispatch(CarbonImmutable::now());
        Queue::assertPushed(ProcessTimelyResearch::class);
        if ($complete) {
            $this->finishResearch();
        }

        return $property;
    }

    private function evidence(string $status = 'scheduled', string $kind = 'event'): void
    {
        $date = $this->researchNow->setTimezone('America/Mexico_City')->addDays($kind === 'event' ? 2 : -2)->toDateString();
        $description = 'The Puebla printmaking event at Print Gallery, Puebla presents woodcuts and illustrated books. Carved wooden blocks are displayed beside the prints made from them, showing how ink transfers to paper. The programme also includes a demonstration of a manual printing press. Labels explain the tools and techniques used in the works.';
        $this->mock(FetchResearchSource::class)->shouldReceive('handle')->andReturnUsing(fn (PublicWebSourceUrl $url) => new ResearchSourceContent($url, 'anthropic_web_fetch', "Puebla, Puebla, Mexico\n".$date."\n".$description, 'Official printmaking programme', CarbonImmutable::now()));
        $provider = $this->mock(TimelyResearchProvider::class);
        $provider->shouldReceive('discover')->andReturn([]);
        $provider->shouldReceive('extract')->andReturnUsing(fn ($source, $scope, $now) => app(TimelyEvidenceContract::class)->bind(['items' => [
            ['kind' => $kind, 'name' => 'Puebla printmaking event', 'description' => $description, 'status' => $status,
                'starts_on' => $kind === 'event' ? $date : null, 'ends_on' => $kind === 'event' ? $date : null, 'published_on' => $kind === 'news' ? $date : null, 'venue' => 'Print Gallery, Puebla', 'organizer' => null,
                'geography_chunk_id' => 0, 'date_chunk_ids' => [1], 'excerpt_chunk_ids' => [2]],
        ]], $source, $scope, $now));
    }

    private function finishResearch(): void
    {
        foreach (DB::table('destination_timely_tasks')->where('status', 'running')->get() as $task) {
            $this->assertTrue(app(DailyTimelyResearch::class)->execute($task->id, $task->ownership_token));
        }
    }

    private function section(): array
    {
        $date = $this->researchNow->setTimezone('America/Mexico_City')->addDays(2)->format('j F Y');

        return ['heading' => 'A closer look at printmaking in Puebla', 'paragraphs' => [[
            'text' => 'For visitors interested in how prints are made, the Puebla printmaking event is scheduled at Print Gallery, Puebla on '.$date.'. Carved wooden blocks will be displayed alongside their prints, showing how ink transfers to paper. The programme also includes illustrated books and a demonstration of a manual printing press, with labels explaining the tools and techniques behind the works.',
            'local_evidence_ids' => [(int) DB::table('destination_local_evidence')->whereNotNull('timely_check_id')->value('id')],
        ]]];
    }

    private function fakeWriter(?array $section = null, array $verdict = ['supported' => true, 'narrative' => true, 'unsupported_claims' => []], int $repeats = 1): void
    {
        Http::preventStrayRequests();
        $message = fn ($data) => ['id' => 'msg_fixture', 'type' => 'message', 'role' => 'assistant', 'model' => 'claude-test-model',
            'stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => json_encode($data)]]];
        $sequence = Http::sequence();
        for ($i = 0; $i < $repeats; $i++) {
            $sequence->push($message($section ?? $this->section()))->push($message($verdict));
        }
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => $sequence]);
    }

    private function writeSection(): void
    {
        $this->assertSame(1, app(TimelyEditorials::class)->dispatch(CarbonImmutable::now()));
        $row = DB::table('destination_timely_editorials')->sole();
        $this->assertTrue(app(TimelyEditorials::class)->execute($row->id, $row->ownership_token));
    }

    private function guide(PropertySnapshot $property): ContentDraft
    {
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->mock(GenerateContentDraft::class)->shouldReceive('handle')->once()->andReturnUsing(function (GenerationInput $input) {
            $facts = collect($input->payload['property']['facts']);

            return ['title' => 'A stay in Puebla', 'excerpt' => 'Property details for a house in Puebla.',
                'sections' => [['heading' => 'About the stay', 'paragraphs' => [['text' => $facts->firstWhere('path', 'description')['value'],
                    'property_fact_paths' => ['description'], 'evidence_claim_ids' => []]]]]];
        });
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', CarbonImmutable::now());
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, CarbonImmutable::now());
        $engine = app(EvaluateContentGeneration::class);
        $this->assertTrue($engine->execute($engine->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now())));

        return ContentDraft::where('request_id', $request->id)->sole();
    }
}
