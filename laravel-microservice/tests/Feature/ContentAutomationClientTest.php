<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\PropertyContentStatus;
use App\Domain\ContentAutomation\ReviewPropertyDraft;
use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\FinishContentGenerationAttempt;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Domain\ResearchEvidence\ClaimEvidenceVerification;
use App\Domain\ResearchEvidence\EvidenceVerificationUnavailable;
use App\Domain\ResearchEvidence\FinishEvidenceVerificationAttempt;
use App\Domain\ResearchEvidence\RecoverExhaustedEvidence;
use App\Models\ContentDraft;
use App\Models\ContentGenerationRequest;
use App\Models\ContentStudioAccount;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\URL;
use Illuminate\Support\Str;
use Symfony\Component\Process\Process;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentAutomationClientTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    private function listing(array $changes = [], ?int $destination = null): PropertySnapshot
    {
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $destination ??= $this->finalizedResearch(0)->destination_id;
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full', 'content_generation.policy.enabled' => true,
            'content_generation.policy.create_locale' => 'en', 'content_generation.policy.limits.min_words' => 40,
            'property_ingestion.source_system' => '9bnb_main_website', 'content_automation.api_token' => 'test-status-token']);
        app(RecordContentGenerationPolicy::class)->handle(config('content_generation.policy'));

        return app(StorePropertySnapshot::class)->handle(array_replace([
            'source_system' => '9bnb_main_website', 'source_property_id' => 'client-property', 'title' => 'Casa Patio',
            'description' => 'A country house with a kitchen and patio.', 'property_type' => 'House', 'listing_type' => 'entire', 'property_status' => 'listed',
            'bedrooms' => 3, 'bathrooms' => 2, 'guest_capacity' => 6, 'city' => 'Puebla', 'region' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'amenities' => ['Kitchen', 'Patio'], 'source_updated_at' => $this->researchNow->subMonth()->toIso8601String(),
        ], $changes), $destination);
    }

    private function generate(PropertySnapshot $property, ?ContentGenerationRequest $request = null): ContentDraft
    {
        $request ??= app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', CarbonImmutable::now());
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                $count = collect($input->payload['property']['facts'])->firstWhere('path', 'bedrooms')['value'];
                $lead = isset($input->payload['editorial_feedback']) ? 'Planning a stay begins with the accommodation details. ' : '';

                return ['title' => 'A stay at Casa Patio', 'excerpt' => 'A house with a kitchen and outdoor patio.', 'sections' => [
                    ['heading' => 'The house', 'paragraphs' => [['text' => $lead.'Casa Patio is a house with '.$count.' bedrooms and a kitchen. The supplied room count helps guests compare the house with their accommodation needs. These are property details for planning a stay, without making assumptions about activities or attractions outside the house.',
                        'property_fact_paths' => ['title', 'property_type', 'bedrooms', 'amenities.0'], 'evidence_claim_ids' => []]]],
                    ['heading' => 'Outdoor space', 'paragraphs' => [['text' => 'A patio is listed among the property amenities. Guests considering the house can take that outdoor space into account alongside their own preferences. The description also presents a country house, giving readers another piece of recorded context when considering the accommodation.',
                        'property_fact_paths' => ['description', 'amenities.1'], 'evidence_claim_ids' => []]]],
                ]];
            }
        });
        $e = app(ClaimContentGeneration::class)->handle($request->id, CarbonImmutable::now());
        $this->assertNotNull($e);
        $engine = app(EvaluateContentGeneration::class);
        $owned = $engine->begin($e->id, $e->ownership_token, CarbonImmutable::now());
        $this->assertNotNull($owned);
        $this->assertTrue($engine->execute($owned));

        return ContentDraft::where('request_id', $request->id)->sole();
    }

    private function grant(bool $review = true): string
    {
        $id = (string) Str::uuid();
        DB::table('content_studio_access_grants')->insert(['id' => $id, 'reviewer' => 'test reviewer', 'can_review' => $review,
            'created_at' => CarbonImmutable::now(), 'expires_at' => CarbonImmutable::now()->addDay()]);

        return $id;
    }

    public function test_matching_property_facts_do_not_hide_an_overdue_research_check(): void
    {
        $property = $this->listing();
        $this->generate($property);
        $status = app(PropertyContentStatus::class);
        $row = $status->query()->where('id', $property->id)->first();
        $row->research_status = 'succeeded_no_change';
        $row->next_research_at = CarbonImmutable::now()->subHour()->toIso8601String();

        $item = $status->normalize($row, CarbonImmutable::now());

        $this->assertTrue($item['property_facts_match']);
        $this->assertTrue($item['research_overdue']);
        $this->assertSame('overdue', $item['research_health']);
    }

    public function test_exhausted_deferred_research_is_visible_even_with_a_saved_draft(): void
    {
        $property = $this->listing();
        $this->generate($property);
        $status = app(PropertyContentStatus::class);
        $row = $status->query()->where('id', $property->id)->first();
        $row->research_status = 'deferred';
        $row->consecutive_unsuccessful_cycles = 5;
        $row->research_retry_at = null;

        $item = $status->normalize($row, CarbonImmutable::now());

        $this->assertSame('needs_attention', $item['status']);
        $this->assertSame('needs_attention', $item['research_health']);
        $this->assertStringContainsString('Research needs an operator check', $item['attention_reason']);
    }

    public function test_recent_verification_retry_is_not_flagged_overdue_before_dispatch_grace(): void
    {
        $property = $this->listing();
        $status = app(PropertyContentStatus::class);
        $row = $status->query()->where('id', $property->id)->first();
        $row->research_status = 'awaiting_verification';
        $row->evidence_retry_at = CarbonImmutable::now()->subMinutes(5)->toIso8601String();
        $row->evidence_status = 'retry_wait';

        $item = $status->normalize($row, CarbonImmutable::now());

        $this->assertFalse($item['research_overdue']);
        $this->assertSame('checking', $item['research_health']);
    }

    private function signed(string $route, string $grant, array $extra = []): string
    {
        return URL::temporarySignedRoute($route, CarbonImmutable::now()->addDay(), ['grant' => $grant] + $extra, absolute: false);
    }

    private function refused(callable $operation): void
    {
        try {
            DB::transaction($operation);
            $this->fail('Database accepted an illegal review operation.');
        } catch (\PDOException) {
            $this->assertTrue(true);
        }
    }

    public function test_session_dashboard_review_uses_account_grant_and_keeps_publishing_off(): void
    {
        $p = $this->listing();
        $draft = $this->generate($p);
        $account = ContentStudioAccount::create(['name' => 'Editor', 'email' => 'editor@example.test', 'password' => 'Fixture-studio-password-29', 'can_review' => true]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-studio-password-29'])->assertRedirect('/content-studio/dashboard');
        $response = $this->getJson('/content-studio/data')->assertOk()->assertJsonPath('summary.total', 1);
        $links = $response->json('data.0.links');
        $this->assertStringNotContainsString('signature=', json_encode($links));
        $this->getJson($links['detail'])->assertOk()->assertJsonPath('data.draft.id', $draft->id);
        $this->postJson($links['action'], ['draft_id' => $draft->id, 'action' => 'reviewed', 'notes' => '', 'idempotency_key' => (string) Str::uuid()])->assertOk();
        $event = DB::table('content_draft_review_events')->sole();
        $this->assertSame($account->id, DB::table('content_studio_account_grants')->where('grant_id', $event->grant_id)->value('account_id'));
        $this->assertSame('not_published', $draft->fresh()->publication_status);
        $this->assertSame('needs_review', $draft->fresh()->review_status);
    }

    public function test_api_projects_real_state_and_zero_verified_sources_without_internal_tokens(): void
    {
        $p = $this->listing();
        $draft = $this->generate($p);
        $this->getJson('/api/v1/content-automation/properties')->assertUnauthorized();
        $response = $this->withToken('test-status-token')->getJson('/api/v1/content-automation/properties')->assertOk()
            ->assertJsonPath('summary.total', 1)->assertJsonPath('data.0.status', 'ready_for_review')
            ->assertJsonPath('data.0.evidence_status', 'completed')->assertJsonPath('data.0.sources_verified', 0)
            ->assertJsonPath('data.0.source_check_progress.checked_pages', 0)
            ->assertJsonPath('data.0.source_check_progress.total_pages', 0)
            ->assertJsonPath('data.0.draft_word_count', $draft->word_count)
            ->assertJsonPath('data.0.draft_coverage', 'property_summary')
            ->assertJsonPath('data.0.seo_status', 'completed')->assertJsonPath('data.0.freshness_status', 'up_to_date')
            ->assertJsonPath('data.0.latest_draft_id', $draft->id)->assertJsonPath('publishing_enabled', false);
        foreach (['ownership_token', 'verification_id', 'provider_timeout', 'input_token', 'raw_source_payload'] as $private) {
            $this->assertStringNotContainsString($private, $response->getContent());
        }
        $detail = $this->withToken('test-status-token')->getJson('/api/v1/content-automation/properties/'.$p->public_id)->assertOk();
        $detail->assertJsonPath('data.seo.method', 'property-facts-v1')->assertJsonPath('data.draft.id', $draft->id)->assertJsonCount(1, 'data.versions');
    }

    public function test_source_progress_counts_the_current_cycle_and_does_not_reuse_an_older_verification(): void
    {
        config(['destination_research.anthropic.api_key' => 'progress-test-key', 'destination_research.maintenance' => false]);
        $verification = $this->completedVerification(2);
        $property = $this->listing(destination: $verification->destination_id);
        $projection = app(PropertyContentStatus::class);
        $row = $projection->query()->where('id', $property->id)->first();
        $progress = $projection->normalize($row, CarbonImmutable::now())['source_check_progress'];

        $this->assertSame(2, $progress['checked_pages']);
        $this->assertSame(2, $progress['total_pages']);
        $this->assertSame(0, $progress['local_items_found']);
        $this->assertNull($progress['retry_at']);
        $row->research_status = 'awaiting_verification';
        $row->research_updated_at = CarbonImmutable::now()->subDays(3)->toIso8601String();
        $row->research_retry_at = null;
        $row->evidence_status = 'pending';
        $row->evidence_updated_at = CarbonImmutable::now()->toIso8601String();
        $this->assertFalse($projection->normalize($row, CarbonImmutable::now())['research_overdue']);
        $this->assertTrue($projection->normalize($row, CarbonImmutable::now()->addMinutes(26))['research_overdue']);
        $row->evidence_run_id = -1;
        $this->assertNull($projection->normalize($row, CarbonImmutable::now())['source_check_progress']);
        $this->assertTrue($projection->normalize($row, CarbonImmutable::now())['research_overdue']);
    }

    public function test_review_and_regeneration_preserve_history_and_freeze_feedback(): void
    {
        $p = $this->listing();
        $draft = $this->generate($p);
        $before = $draft->getRawOriginal();
        $grant = $this->grant();
        $review = app(ReviewPropertyDraft::class);
        $aiActivity = app(PropertyContentStatus::class)->detail($p->public_id)['last_ai_activity_at'];
        $this->travelTo(CarbonImmutable::now()->addMinute());
        $review->handle($draft->id, $grant, 'approved', '', (string) Str::uuid());
        $this->assertSame('approved', app(PropertyContentStatus::class)->detail($p->public_id)['review_status']);
        $this->assertSame($aiActivity, app(PropertyContentStatus::class)->detail($p->public_id)['last_ai_activity_at']);
        $review->handle($draft->id, $grant, 'changes_requested', 'Emphasize the listed kitchen.', (string) Str::uuid());
        $this->assertSame('changes_requested', app(PropertyContentStatus::class)->detail($p->public_id)['review_status']);
        $key = (string) Str::uuid();
        $event = $review->handle($draft->id, $grant, 'regenerate', 'Emphasize the listed kitchen.', $key);
        $this->assertSame($event->id, $review->handle($draft->id, $grant, 'regenerate', 'Emphasize the listed kitchen.', $key)->id);
        $this->assertSame('updating', app(PropertyContentStatus::class)->detail($p->public_id)['status']);
        $this->refused(fn () => $review->handle($draft->id, $grant, 'regenerate', 'Another request', (string) Str::uuid()));
        $request = ContentGenerationRequest::where('property_review_event_id', $event->id)->sole();
        $new = $this->generate($p, $request);
        $this->assertSame('Emphasize the listed kitchen.', json_decode(DB::table('content_generation_inputs')->where('request_id', $request->id)->value('payload'), true)['editorial_feedback']);
        $this->assertEquals($before, $draft->fresh()->getRawOriginal());
        $detail = app(PropertyContentStatus::class)->detail($p->public_id);
        $this->assertSame(2, $detail['latest_version']);
        $this->assertSame($new->id, $detail['latest_draft_id']);
        $this->assertSame('needs_review', $detail['review_status']);
        $this->assertSame('not_published', $detail['publication_status']);
        $this->assertSame($draft->id, app(PropertyContentStatus::class)->detail($p->public_id, $draft->id)['draft']['id']);
        $historical = app(PropertyContentStatus::class)->detail($p->public_id, $draft->id);
        $this->assertSame(1, $historical['draft']['version']);
        $this->assertSame($p->id, $historical['draft']['property_snapshot_id']);
        $this->assertSame('changes_requested', $historical['draft']['review_status']);
        $this->assertFalse($historical['draft']['is_latest']);
        $this->assertFalse($historical['can_review']);
        $this->refused(fn () => $review->handle($draft->id, $grant, 'approved', '', (string) Str::uuid()));
        $this->refused(fn () => DB::table('content_draft_review_events')->where('id', $event->id)->update(['notes' => 'rewrite']));
        $this->refused(fn () => DB::table('content_drafts')->where('id', $draft->id)->update(['review_status' => 'approved']));
    }

    public function test_freshness_uses_detection_sla_preserves_v1_and_accepts_photo_only_updates(): void
    {
        $p = $this->listing();
        $service = app(PropertyContentStatus::class);
        $this->assertFalse($service->detail($p->public_id)['overdue']); // Source timestamp is a month old.
        $v1 = $this->generate($p);
        $this->travelTo($this->researchNow->addHour());
        $photo = $this->listing(['images' => ['https://example.com/photo.jpg'], 'source_updated_at' => CarbonImmutable::now()->toIso8601String()], $p->destination_id);
        $item = $service->detail($p->public_id);
        $this->assertTrue($item['property_facts_match']);
        $this->assertFalse($item['exact_snapshot_match']);
        $this->assertSame('up_to_date', $item['freshness_status']);
        $this->travelTo(CarbonImmutable::now()->addHour());
        $updated = $this->listing(['bedrooms' => 4, 'source_updated_at' => CarbonImmutable::now()->toIso8601String()], $p->destination_id);
        app(RequestAutomaticPropertyDraft::class)->handle($updated->id, 'en', CarbonImmutable::now());
        $this->assertSame('updating', $service->detail($p->public_id)['freshness_status']);
        $this->refused(fn () => app(ReviewPropertyDraft::class)->handle($v1->id, $this->grant(), 'approved', '', (string) Str::uuid()));
        $this->travelTo(CarbonImmutable::now()->addDays(3));
        $this->assertSame('overdue', $service->detail($p->public_id)['freshness_status']);
        $this->assertTrue($service->detail($p->public_id)['overdue']);
        $v2 = $this->generate($updated, ContentGenerationRequest::where('property_snapshot_id', $updated->id)->sole());
        $this->assertSame('up_to_date', $service->detail($p->public_id)['freshness_status']);
        $this->assertSame($v2->id, $service->detail($p->public_id)['latest_draft_id']);
        $this->assertNotNull($v1->fresh());
    }

    public function test_signed_access_is_revocable_scoped_and_supports_pagination_and_versions(): void
    {
        $p = $this->listing();
        $draft = $this->generate($p);
        $grant = $this->grant();
        $url = $this->signed('automation.dashboard', $grant);
        $this->get($url)->assertOk()->assertHeader('Referrer-Policy', 'no-referrer');
        $this->getJson($this->signed('automation.data', $grant).'&page=1&per_page=1')->assertOk()->assertJsonCount(1, 'data');
        $this->getJson($this->signed('automation.detail', $grant, ['property' => $p->public_id]).'&version='.$draft->id)->assertOk();
        $this->getJson($this->signed('automation.detail', $grant, ['property' => $p->public_id]).'&version=999999')->assertNotFound();
        $ro = $this->grant(false);
        $this->postJson($this->signed('automation.action', $ro, ['property' => $p->public_id]), ['draft_id' => $draft->id, 'action' => 'approved', 'idempotency_key' => (string) Str::uuid()])->assertForbidden();
        $this->get('/content-studio/automation/'.$grant)->assertForbidden();
        $preview = $this->getJson($this->signed('automation.detail', $grant, ['property' => $p->public_id]))->assertOk()->json('data.website_preview_url');
        $this->assertStringContainsString('grant='.$grant, $preview);
        $this->get($preview)->assertOk();
        // The grant is part of the signature, so it cannot be stripped to outlive a revocation.
        $this->get(preg_replace('/[?&]grant=[^&]+/', '', $preview))->assertForbidden();
        DB::table('content_studio_access_grants')->where('id', $grant)->update(['revoked_at' => CarbonImmutable::now()]);
        $this->get($url)->assertForbidden();
        // Revoking the grant also ends the preview links it handed out, before their own expiry.
        $this->get($preview)->assertForbidden();
        $this->refused(fn () => DB::table('content_studio_access_grants')->where('id', $ro)->update(['can_review' => true]));
    }

    public function test_regeneration_requires_atomic_authorization_and_monitor_records_only_transitions(): void
    {
        $p = $this->listing();
        $draft = $this->generate($p);
        $grant = $this->grant();
        $this->refused(fn () => DB::table('content_draft_review_events')->insert(['draft_id' => $draft->id, 'property_snapshot_id' => $p->id,
            'grant_id' => $grant, 'action' => 'regenerate', 'notes' => 'A valid preference', 'idempotency_key' => (string) Str::uuid(), 'created_at' => CarbonImmutable::now()]));
        $this->refused(fn () => ContentGenerationRequest::create(['request_kind' => 'property', 'destination_id' => $p->destination_id,
            'property_snapshot_id' => $p->id, 'property_source_system' => $p->source_system, 'property_source_id' => $p->source_property_id,
            'locale' => 'en', 'action' => 'create', 'content_type' => 'article', 'generation_mode' => 'full_draft', 'created_at' => CarbonImmutable::now()]));
        $this->artisan('content:monitor-freshness')->assertSuccessful();
        $this->artisan('content:monitor-freshness')->assertSuccessful();
        $this->assertSame(1, DB::table('content_property_freshness_events')->count());
    }

    public function test_concurrent_regeneration_requests_create_only_one_new_generation(): void
    {
        $property = $this->listing();
        $draft = $this->generate($property);
        $grant = $this->grant();
        $workers = [];
        for ($i = 0; $i < 2; $i++) {
            $workers[] = new Process([PHP_BINARY, base_path('tests/Support/review_property_worker.php'), $this->researchSchema,
                (string) $draft->id, $grant, (string) Str::uuid(), CarbonImmutable::now()->toIso8601String()], base_path(), timeout: 60);
        }
        foreach ($workers as $worker) {
            $worker->start();
        }
        $accepted = 0;
        foreach ($workers as $worker) {
            $worker->wait();
            $this->assertTrue($worker->isSuccessful(), $worker->getErrorOutput());
            $accepted += json_decode($worker->getOutput(), true, 16, JSON_THROW_ON_ERROR)['accepted'] ? 1 : 0;
        }
        $this->assertSame(1, $accepted);
        $this->assertSame(1, DB::table('content_draft_review_events')->where('action', 'regenerate')->count());
        $this->assertSame(2, ContentGenerationRequest::count());
    }

    public function test_recovery_status_retires_attention_without_exposing_provider_errors(): void
    {
        $discovery = $this->discovery();
        $property = $this->listing([], $discovery->destination_id);
        for ($attempt = 0; $attempt < 3; $attempt++) {
            $verification = app(ClaimEvidenceVerification::class)->handle($discovery->id, CarbonImmutable::now());
            app(FinishEvidenceVerificationAttempt::class)->fail($discovery->id, $verification->ownership_token, CarbonImmutable::now(),
                new EvidenceVerificationUnavailable('source_fetch_unavailable', 300));
            if ($verification->fresh()->retry_at !== null) {
                $this->travelTo($verification->fresh()->retry_at->addSecond());
            }
        }
        $status = app(PropertyContentStatus::class);
        $failed = $status->detail($property->public_id);
        $this->assertSame('needs_attention', $failed['status']);
        $this->assertSame('exhausted', $failed['evidence_status']);
        $this->assertStringNotContainsString('source_fetch_unavailable', json_encode($failed));
        app(RecoverExhaustedEvidence::class)->handle($verification->id);
        $recovering = $status->detail($property->public_id);
        $this->assertSame('queued', $recovering['status']);
        $this->assertNull($recovering['attention_reason']);
        $this->assertSame('updating', $recovering['freshness_status']);
        $this->assertSame('exhausted', $verification->fresh()->status);
    }

    public function test_browser_review_requires_csrf_even_with_a_valid_signed_grant(): void
    {
        $property = $this->listing();
        $draft = $this->generate($property);
        $url = $this->signed('automation.action', $this->grant(), ['property' => $property->public_id]);
        // Laravel normally skips CSRF during tests. Exercise the production middleware path.
        $this->app['env'] = 'production';
        try {
            $this->postJson($url, ['draft_id' => $draft->id, 'action' => 'approved', 'idempotency_key' => (string) Str::uuid()])->assertStatus(419);
        } finally {
            $this->app['env'] = 'testing';
        }
        $this->assertSame(0, DB::table('content_draft_review_events')->count());
    }

    public function test_terminal_superseded_generation_is_attention_not_processing(): void
    {
        $property = $this->listing();
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', CarbonImmutable::now());
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, CarbonImmutable::now());
        app(FinishContentGenerationAttempt::class)->fail($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now(), 'policy_changed');
        $status = app(PropertyContentStatus::class)->detail($property->public_id);
        $this->assertSame('stale', $status['generation_status']);
        $this->assertSame('needs_attention', $status['status']);
        $this->assertSame('needs_attention', $status['freshness_status']);
        $this->assertSame(0, app(PropertyContentStatus::class)->listing()['summary']['processing']);
    }
}
