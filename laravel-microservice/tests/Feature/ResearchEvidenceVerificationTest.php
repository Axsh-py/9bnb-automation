<?php

namespace Tests\Feature;

use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\DestinationIntelligence\FindDestinationsDueForResearch;
use App\Domain\ResearchEvidence\ClaimEvidenceVerification;
use App\Domain\ResearchEvidence\DispatchEvidenceVerification;
use App\Domain\ResearchEvidence\EvidenceVerificationUnavailable;
use App\Domain\ResearchEvidence\FinishEvidenceVerificationAttempt;
use App\Domain\ResearchEvidence\VerifyOwnedResearchEvidence;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Jobs\VerifyClaimedResearchEvidence;
use App\Models\DestinationEvidenceClaim;
use App\Models\DestinationEvidenceVerification;
use App\Models\DestinationEvidenceVerificationAttempt;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchState;
use App\Models\DestinationSourceEvidence;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Http;
use RuntimeException;
use Symfony\Component\Process\Process;
use Tests\Support\EvidenceVerificationFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ResearchEvidenceVerificationTest extends TestCase
{
    use EvidenceVerificationFixtures;
    use UsesResearchTestSchema {
        setUp as protected setUpResearchSchema;
    }

    protected function setUp(): void
    {
        $this->setUpResearchSchema();
        config(['destination_research.anthropic.api_key' => 'evidence-test-secret', 'destination_research.maintenance' => false]);
    }

    private function claim(DestinationResearchDiscovery $discovery): DestinationEvidenceVerification
    {
        return app(ClaimEvidenceVerification::class)->handle($discovery->id, CarbonImmutable::now());
    }

    private function execute(DestinationEvidenceVerification $verification): void
    {
        (new VerifyClaimedResearchEvidence($verification->discovery_id, $verification->ownership_token))
            ->handle(app(VerifyOwnedResearchEvidence::class));
    }

    public function test_full_verified_handoff_preserves_exact_origin_and_every_cadence_and_budget_field(): void
    {
        $discovery = $this->discovery();
        $state = $discovery->destination->researchState;
        $before = $state->toArray();
        $runBefore = $discovery->researchRun->toArray();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse())]);
        $verification = $this->claim($discovery);
        $this->assertNotSame($discovery->researchRun->run_token, $verification->ownership_token);
        $this->execute($verification);
        $verification->refresh();
        $this->assertSame('completed', $verification->status, $verification->error_code ?? '');
        $this->assertSame(1, $verification->verified_source_count);
        $this->assertSame(1, $verification->verified_claim_count);
        $this->assertSame(0, $verification->rejected_source_count);
        $this->assertNull($verification->ownership_token);
        $this->assertNull($verification->lease_expires_at);
        $this->assertFalse($discovery->fresh()->verification_pending);
        $this->assertSame('awaiting_assessment', $state->fresh()->status);
        $this->assertSame($runBefore, $discovery->researchRun->fresh()->toArray());
        foreach (['initial_researched_at', 'last_researched_at', 'next_research_at', 'last_meaningful_change_at',
            'failure_count', 'consecutive_unsuccessful_cycles', 'failed_at', 'failure_code', 'fallback_status'] as $field) {
            $this->assertSame($before[$field], $state->fresh()->toArray()[$field]);
        }
        $source = DestinationSourceEvidence::usable()->sole();
        $this->assertSame($discovery->id, $source->discovery_id);
        $this->assertSame($discovery->research_run_id, $source->research_run_id);
        $this->assertSame($discovery->destination_id, $source->destination_id);
        $this->assertSame('confirmed', $source->geography_status);
        $this->assertSame($this->sourceDate(), $source->published_at->toDateString());
        $this->assertSame(1, DestinationEvidenceClaim::finalized()->count());
        $this->assertNull(app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow->addYear()));
        $this->assertTrue(app(FindDestinationsDueForResearch::class)->handle($this->researchNow->addYear())->isEmpty());
        $this->assertSame(0, DestinationResearchDiscovery::pendingVerification()->whereKey($discovery->id)->update(['verification_pending' => false]));
        Http::assertSentCount(1);
    }

    public function test_claim_and_duplicate_queue_delivery_have_one_winner_and_no_repeat_paid_work_after_commit(): void
    {
        $discovery = $this->discovery();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse())]);
        $verification = $this->claim($discovery);
        $this->assertNull(app(ClaimEvidenceVerification::class)->handle($discovery->id, $this->researchNow));
        $this->execute($verification);
        $this->execute($verification);
        $this->assertNull(app(ClaimEvidenceVerification::class)->handle($discovery->id, $this->researchNow->addYear()));
        $this->assertSame(1, DestinationEvidenceVerificationAttempt::count());
        $this->assertSame(1, DestinationSourceEvidence::count());
        Http::assertSentCount(1);
    }

    public function test_two_processes_claim_exactly_one_verifier(): void
    {
        $discovery = $this->discovery();
        $command = [PHP_BINARY, base_path('tests/Support/claim_evidence_worker.php'), $this->researchSchema,
            (string) $discovery->id, $this->researchNow->toIso8601String()];
        $workers = [new Process($command, base_path(), timeout: 60), new Process($command, base_path(), timeout: 60)];
        foreach ($workers as $worker) {
            $worker->start();
        }
        $results = [];
        foreach ($workers as $worker) {
            $worker->wait();
            $this->assertTrue($worker->isSuccessful(), $worker->getErrorOutput());
            $results[] = trim($worker->getOutput());
        }
        $this->assertCount(1, array_filter($results, fn ($value) => $value === 'not_claimed'));
        $this->assertSame(1, DestinationEvidenceVerificationAttempt::where('status', 'running')->count());
    }

    public function test_expired_verifier_is_fenced_then_recovers_with_new_token_after_backoff(): void
    {
        $discovery = $this->discovery();
        $old = $this->claim($discovery);
        $service = app(VerifyOwnedResearchEvidence::class);
        $started = $service->begin($discovery->id, $old->ownership_token, $this->researchNow);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse())]);
        $result = $service->result($started);
        CarbonImmutable::setTestNow($this->researchNow->addSeconds(301));
        $this->assertFalse($service->persist($discovery->id, $old->ownership_token, $result, CarbonImmutable::now()));
        $this->assertNull(app(ClaimEvidenceVerification::class)->handle($discovery->id, CarbonImmutable::now()));
        $this->assertSame('retry_wait', $old->fresh()->status);
        $this->assertSame(1, $old->fresh()->failure_count);
        $this->assertSame('expired', DestinationEvidenceVerificationAttempt::sole()->status);
        $this->assertSame(0, DestinationSourceEvidence::count());
        CarbonImmutable::setTestNow($old->fresh()->retry_at);
        $new = $this->claim($discovery);
        $this->assertNotSame($old->ownership_token, $new->ownership_token);
        $this->execute($old);
        Http::assertSentCount(1);
        $this->execute($new);
        $this->assertSame('completed', $new->fresh()->status);
        $this->assertSame(0, $discovery->destination->researchState->failure_count);
    }

    public function test_candidate_checkpoints_resume_without_refetch_and_are_not_finalized_early(): void
    {
        $discovery = $this->discovery(2);
        Http::fakeSequence()->push($this->fetchedResponse())->pushStatus(429, ['Retry-After' => '600'])
            ->push($this->fetchedResponse('https://puebla.gob.mx/news/1', str_replace('museum', 'gallery', $this->sourceText())));
        $first = $this->claim($discovery);
        $this->execute($first);
        $this->assertSame('pending', $first->fresh()->status);
        $this->assertSame(1, DestinationSourceEvidence::count());
        $this->assertSame(0, DestinationSourceEvidence::finalized()->count());
        $this->assertSame(0, DestinationEvidenceClaim::finalized()->count());
        $this->assertSame(0, DB::table('finalized_destination_source_evidence')->count());
        $this->assertSame(0, DB::table('finalized_destination_evidence_claims')->count());
        $this->assertTrue($discovery->fresh()->verification_pending);
        $this->execute($this->claim($discovery));
        $verification = $first->fresh();
        $this->assertSame('retry_wait', $verification->status);
        $this->assertSame(1, DestinationSourceEvidence::count());
        $this->assertSame(0, app(DispatchEvidenceVerification::class)->handle(CarbonImmutable::now()));
        CarbonImmutable::setTestNow($verification->retry_at);
        $this->execute($this->claim($discovery));
        $this->assertSame('completed', $verification->fresh()->status);
        $this->assertSame(2, DestinationSourceEvidence::usable()->count());
        Http::assertSentCount(3);
    }

    public function test_crash_before_final_commit_rolls_back_sources_claims_ack_and_state(): void
    {
        $discovery = $this->discovery();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse())]);
        $verification = $this->claim($discovery);
        $service = app(VerifyOwnedResearchEvidence::class);
        $started = $service->begin($discovery->id, $verification->ownership_token, $this->researchNow);
        $result = $service->result($started);
        $event = 'eloquent.updating: '.DestinationResearchState::class;
        Event::listen($event, function ($state) {
            if ($state->status === 'awaiting_assessment') {
                throw new RuntimeException('Simulated commit failure.');
            }
        });
        try {
            $service->persist($discovery->id, $verification->ownership_token, $result, $this->researchNow);
            $this->fail('Expected rollback.');
        } catch (RuntimeException $error) {
            $this->assertSame('Simulated commit failure.', $error->getMessage());
        } finally {
            Event::forget($event);
        }
        $this->assertSame(0, DestinationSourceEvidence::count());
        $this->assertSame(0, DestinationEvidenceClaim::count());
        $this->assertTrue($discovery->fresh()->verification_pending);
        $this->assertSame('running', $verification->fresh()->status);
        $this->assertSame('awaiting_verification', $discovery->destination->researchState->fresh()->status);
        $this->assertTrue($service->persist($discovery->id, $verification->ownership_token, $result, $this->researchNow));
    }

    public function test_zero_candidates_and_zero_usable_results_are_completed_without_change_assessment(): void
    {
        foreach ([0, 1] as $count) {
            $discovery = $this->discovery($count);
            Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse(text: 'Unusable source content.'))]);
            $verification = $this->claim($discovery);
            $this->execute($verification);
            $this->assertSame('completed', $verification->fresh()->status);
            $this->assertSame(0, $verification->fresh()->verified_source_count);
            $this->assertSame($count, $verification->fresh()->rejected_source_count);
            $this->assertSame('awaiting_assessment', $discovery->destination->researchState->status);
            $this->assertSame('awaiting_verification', $discovery->researchRun->status);
            $this->assertNull($discovery->researchRun->meaningful_change_detected);
            $this->assertNull($discovery->destination->researchState->last_researched_at);
        }
    }

    public function test_provider_outage_backs_off_without_exhausting_until_the_overall_bound(): void
    {
        $discovery = $this->discovery();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response('', 503)]);
        $bound = FinishEvidenceVerificationAttempt::MAX_CONSECUTIVE_ATTEMPTS;
        $previousWait = 0;
        for ($attempt = 1; $attempt <= $bound; $attempt++) {
            $now = CarbonImmutable::now();
            $verification = $this->claim($discovery);
            $this->execute($verification);
            $verification->refresh();
            $this->assertSame($attempt, $verification->failure_count);
            if ($attempt < $bound) {
                // An outage says nothing about the source: it is deferred with a growing wait capped at one day.
                $this->assertSame('retry_wait', $verification->status);
                $wait = (int) $now->diffInSeconds($verification->retry_at, true);
                $this->assertGreaterThanOrEqual($previousWait, $wait);
                $this->assertLessThanOrEqual(86400, $wait);
                $previousWait = $wait;
                CarbonImmutable::setTestNow($verification->retry_at);
            }
        }
        $this->assertSame(86400, $previousWait);
        $this->assertSame('exhausted', $verification->status);
        $this->assertNull($verification->ownership_token);
        $this->assertNull($verification->retry_at);
        $this->assertNull(app(ClaimEvidenceVerification::class)->handle($discovery->id, $this->researchNow->addYear()));
        $this->assertTrue($discovery->fresh()->verification_pending);
        $this->assertSame(0, DestinationSourceEvidence::count());
        $this->assertSame(0, $discovery->destination->researchState->failure_count);
        Http::assertSentCount($bound);
    }

    public function test_unprovable_source_is_recorded_unavailable_and_the_batch_continues_without_promoting_it(): void
    {
        $discovery = $this->discovery(2);
        $unproven = $this->fetchedResponse();
        $unproven['content'][0]['input']['url'] = 'https://elsewhere.example/page';
        Http::fakeSequence()->push($unproven)->push($unproven)->push($unproven)
            ->push($this->fetchedResponse('https://puebla.gob.mx/news/1', str_replace('museum', 'gallery', $this->sourceText())));
        for ($attempt = 1; $attempt <= 2; $attempt++) {
            $verification = $this->claim($discovery);
            $this->execute($verification);
            $verification->refresh();
            $this->assertSame('retry_wait', $verification->status);
            $this->assertSame('provider_missing_provenance', $verification->error_code);
            CarbonImmutable::setTestNow($verification->retry_at);
        }
        // The third failure about the same page checkpoints it as unavailable instead of exhausting the batch.
        $this->execute($this->claim($discovery));
        $this->execute($this->claim($discovery));

        $verification = $verification->fresh();
        $this->assertSame('completed', $verification->status);
        $this->assertSame(1, $verification->verified_source_count);
        $unavailable = DestinationSourceEvidence::where('candidate_index', 0)->sole();
        $this->assertSame('rejected', $unavailable->verification_status);
        $this->assertSame('source_unavailable', $unavailable->rejection_reason);
        $this->assertSame(0, DestinationEvidenceClaim::where('source_evidence_id', $unavailable->id)->count());
        $this->assertFalse($discovery->fresh()->verification_pending);
        Http::assertSentCount(4);
    }

    public function test_provider_failure_between_source_failures_still_checkpoints_the_source_instead_of_exhausting(): void
    {
        // Seen live on 29 November: source failure, provider outage, source failure. The interleaved outage
        // must not stop the source from being checkpointed, or the third source failure exhausts the batch.
        $discovery = $this->discovery(2);
        $unproven = $this->fetchedResponse();
        $unproven['content'][0]['input']['url'] = 'https://elsewhere.example/page';
        Http::fakeSequence()->push($unproven)->push('', 503)->push($unproven)->push($unproven)
            ->push($this->fetchedResponse('https://puebla.gob.mx/news/1', str_replace('museum', 'gallery', $this->sourceText())));
        foreach (['provider_missing_provenance', 'provider_upstream_unavailable', 'provider_missing_provenance'] as $reason) {
            $verification = $this->claim($discovery);
            $this->execute($verification);
            $verification->refresh();
            $this->assertSame('retry_wait', $verification->status);
            $this->assertSame($reason, $verification->error_code);
            CarbonImmutable::setTestNow($verification->retry_at);
        }
        $this->execute($this->claim($discovery));
        $this->execute($this->claim($discovery));

        $verification = $verification->fresh();
        $this->assertSame('completed', $verification->status);
        $this->assertSame(1, $verification->verified_source_count);
        $this->assertSame('source_unavailable', DestinationSourceEvidence::where('candidate_index', 0)->sole()->rejection_reason);
        $this->assertFalse($discovery->fresh()->verification_pending);
        Http::assertSentCount(5);
    }

    public function test_dispatcher_is_bounded_and_uses_existing_evidence_queue(): void
    {
        Bus::fake();
        $this->assertSame(0, app(DispatchEvidenceVerification::class)->handle($this->researchNow));
        $this->discovery();
        $this->discovery();
        $this->assertSame(1, app(DispatchEvidenceVerification::class)->handle($this->researchNow, 1));
        Bus::assertDispatched(VerifyClaimedResearchEvidence::class, fn ($job) => $job->queue === 'research-evidence'
            && $job->connection === 'redis' && $job->tries === 1 && $job->timeout < ClaimEvidenceVerification::LEASE_SECONDS);
        Bus::assertDispatchedTimes(VerifyClaimedResearchEvidence::class, 1);
    }

    public function test_begin_is_one_shot_and_stale_failed_callback_cannot_disturb_replacement(): void
    {
        $discovery = $this->discovery();
        $verification = $this->claim($discovery);
        $service = app(VerifyOwnedResearchEvidence::class);
        $this->assertNotNull($service->begin($discovery->id, $verification->ownership_token, $this->researchNow));
        $this->assertNull($service->begin($discovery->id, $verification->ownership_token, $this->researchNow));
        $this->assertTrue(app(FinishEvidenceVerificationAttempt::class)->fail($discovery->id, $verification->ownership_token,
            $this->researchNow, new EvidenceVerificationUnavailable('provider_timeout', 300)));
        CarbonImmutable::setTestNow($verification->fresh()->retry_at);
        $replacement = $this->claim($discovery);
        (new VerifyClaimedResearchEvidence($discovery->id, $verification->ownership_token))->failed(null);
        $this->assertSame($replacement->ownership_token, $replacement->fresh()->ownership_token);
        $this->assertSame(1, $replacement->fresh()->failure_count);
        Http::assertNothingSent();
    }

    public function test_duplicate_canonical_urls_are_auditable_without_a_second_fetch(): void
    {
        $discovery = $this->discovery(2, urls: ['https://puebla.gob.mx/news/0', 'https://puebla.gob.mx/news/0#section']);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse())]);
        $this->execute($this->claim($discovery));
        $this->execute($this->claim($discovery));
        $this->assertSame(1, DestinationSourceEvidence::usable()->count());
        $this->assertSame('duplicate_source', DestinationSourceEvidence::where('candidate_index', 1)->sole()->rejection_reason);
        $this->assertSame(1, DestinationEvidenceClaim::finalized()->count());
        Http::assertSentCount(1);
    }

    public function test_identical_content_hashes_prevent_duplicate_claim_persistence_with_distinct_source_audit(): void
    {
        $discovery = $this->discovery(2, extract: $this->sourceText());
        $this->execute($this->claim($discovery));
        $this->execute($this->claim($discovery));
        $this->assertSame(1, DestinationSourceEvidence::usable()->count());
        $this->assertSame(2, DestinationSourceEvidence::finalized()->count());
        $this->assertSame('duplicate_content', DestinationSourceEvidence::where('candidate_index', 1)->sole()->rejection_reason);
        Http::assertNothingSent();
    }

    public function test_recent_and_fallback_batches_use_exact_immutable_source_windows(): void
    {
        $old = $this->researchNow->subDays(10);
        foreach ([false, true] as $fallback) {
            $discovery = $this->discovery(stateFields: ['status' => 'succeeded_no_change',
                'initial_researched_at' => $old, 'last_researched_at' => $old,
                'last_meaningful_change_at' => $old, 'next_research_at' => $this->researchNow],
                extract: $this->sourceText(), fallback: $fallback);
            $runBefore = $discovery->researchRun->toArray();
            $stateBefore = $discovery->destination->researchState->toArray();
            $verification = $this->claim($discovery);
            $this->execute($verification);
            $this->assertSame('completed', $verification->fresh()->status);
            $this->assertSame(1, $verification->fresh()->verified_source_count);
            $this->assertSame($runBefore, $discovery->researchRun->fresh()->toArray());
            $this->assertSame($fallback ? 'fallback' : 'primary', $discovery->phase);
            $this->assertSame('recent_changes', $discovery->researchRun->research_scope);
            foreach (['initial_researched_at', 'last_researched_at', 'next_research_at', 'last_meaningful_change_at', 'fallback_status'] as $field) {
                $this->assertSame($stateBefore[$field], $discovery->destination->researchState->fresh()->toArray()[$field]);
            }
        }
        Http::assertNothingSent();
    }

    public function test_provider_cooldown_blocks_other_destinations_and_already_queued_workers(): void
    {
        $first = $this->discovery();
        $second = $this->discovery();
        $firstClaim = $this->claim($first);
        $secondClaim = $this->claim($second);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response('', 429, ['Retry-After' => '600'])]);
        $this->execute($firstClaim);
        $this->execute($secondClaim);
        $this->assertSame('retry_wait', $firstClaim->fresh()->status);
        $this->assertSame('retry_wait', $secondClaim->fresh()->status);
        $this->assertSame(0, app(DispatchEvidenceVerification::class)->handle($this->researchNow));
        $this->assertSame(0, DestinationSourceEvidence::count());
        Http::assertSentCount(1);
    }

    public function test_concurrent_queue_deliveries_cannot_both_begin_provider_work(): void
    {
        $discovery = $this->discovery();
        $verification = $this->claim($discovery);
        $command = [PHP_BINARY, base_path('tests/Support/claim_evidence_worker.php'), $this->researchSchema,
            (string) $discovery->id, $this->researchNow->toIso8601String(), $verification->ownership_token];
        $workers = [new Process($command, base_path(), timeout: 60), new Process($command, base_path(), timeout: 60)];
        foreach ($workers as $worker) {
            $worker->start();
        }
        $results = [];
        foreach ($workers as $worker) {
            $worker->wait();
            $this->assertTrue($worker->isSuccessful(), $worker->getErrorOutput());
            $results[] = trim($worker->getOutput());
        }
        sort($results);
        $this->assertSame(['not_started', 'started'], $results);
        $this->assertNotNull($verification->fresh()->executing_at);
    }
}
