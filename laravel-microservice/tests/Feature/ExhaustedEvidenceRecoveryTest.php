<?php

namespace Tests\Feature;

use App\Domain\DestinationIntelligence\BeginDestinationResearchExecution;
use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\LocalContentResearch\DestinationResearchCandidateSet;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\RecordDestinationResearchDiscovery;
use App\Domain\ResearchEvidence\AdvanceAssessedResearchCycle;
use App\Domain\ResearchEvidence\AssessOwnedResearchEvidence;
use App\Domain\ResearchEvidence\ClaimEvidenceAssessment;
use App\Domain\ResearchEvidence\ClaimEvidenceVerification;
use App\Domain\ResearchEvidence\EvidenceVerificationUnavailable;
use App\Domain\ResearchEvidence\FinishEvidenceVerificationAttempt;
use App\Domain\ResearchEvidence\RecoverExhaustedEvidence;
use App\Domain\ResearchEvidence\VerifyOwnedResearchEvidence;
use App\Jobs\VerifyClaimedResearchEvidence;
use App\Models\Destination;
use App\Models\DestinationEvidenceVerification;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use PHPUnit\Framework\Attributes\DataProvider;
use Symfony\Component\Process\Process;
use Tests\Support\EvidenceAssessmentFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ExhaustedEvidenceRecoveryTest extends TestCase
{
    use EvidenceAssessmentFixtures;
    use UsesResearchTestSchema;

    private function exhausted(string $reason = 'provider_timeout'): DestinationEvidenceVerification
    {
        $discovery = $this->discovery();
        // Source failures exhaust after three; operational failures only at the overall consecutive-attempt bound.
        for ($attempt = 0; $attempt < FinishEvidenceVerificationAttempt::MAX_CONSECUTIVE_ATTEMPTS && ($verification ?? null)?->status !== 'exhausted'; $attempt++) {
            $verification = app(ClaimEvidenceVerification::class)->handle($discovery->id, CarbonImmutable::now());
            $this->assertNotNull($verification);
            $this->assertTrue(app(FinishEvidenceVerificationAttempt::class)->fail($discovery->id,
                $verification->ownership_token, CarbonImmutable::now(), new EvidenceVerificationUnavailable($reason, 300)));
            $verification->refresh();
            if ($verification->retry_at !== null) {
                $this->travelTo($verification->retry_at->addDay()); // Also respect provider cooldown.
            }
        }
        $this->assertSame('exhausted', $verification->status);

        return $verification;
    }

    private function audit(DestinationEvidenceVerification $verification): array
    {
        return [DB::table('destination_evidence_verifications')->where('id', $verification->id)->sole(),
            DB::table('destination_evidence_verification_attempts')->where('verification_id', $verification->id)->orderBy('id')->get()->all(),
            DB::table('destination_research_runs')->where('id', $verification->research_run_id)->sole()];
    }

    public static function transientErrors(): array
    {
        return array_map(fn ($code) => [$code], ['provider_timeout', 'provider_upstream_unavailable', 'provider_rate_limited', 'source_fetch_unavailable',
            // An unparseable provider reply (for example a malformed tool call) proves nothing about the source.
            'provider_invalid_response',
            // An expired lease means our own worker stopped, not that the source failed.
            'lease_expired',
            // Operational failures and an unprovable fetch of an unreachable page say nothing against the destination.
            'provider_unavailable', 'provider_configuration', 'provider_request_unavailable', 'provider_missing_provenance']);
    }

    #[DataProvider('transientErrors')]
    public function test_recovery_preserves_terminal_audit_and_creates_one_fresh_complete_cycle(string $reason): void
    {
        $verification = $this->exhausted($reason);
        $history = $this->audit($verification);
        $discovery = $verification->discovery->getRawOriginal();
        $state = DestinationResearchState::where('destination_id', $verification->destination_id)->sole();
        $this->assertNull(app(ClaimDestinationResearchCycle::class)->handle($state->id, CarbonImmutable::now()));
        $recover = app(RecoverExhaustedEvidence::class);
        $result = $recover->handle($verification->id);
        $this->assertTrue($result['recovered']);
        $this->assertFalse($recover->handle($verification->id)['recovered']);
        $this->assertSame(1, DB::table('destination_evidence_recoveries')->count());
        $this->assertEquals($history, $this->audit($verification));
        $retired = $verification->discovery->fresh()->getRawOriginal();
        unset($discovery['verification_pending'], $discovery['updated_at'], $retired['verification_pending'], $retired['updated_at']);
        $this->assertSame($discovery, $retired);
        $this->assertSame('deferred', $state->fresh()->status);
        // Recovery does not bypass a provider-wide rate-limit cooldown.
        $this->travelTo(CarbonImmutable::now()->addMinutes(6));
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, CarbonImmutable::now());
        $this->assertNotNull($run);
        $this->assertSame($result['recovery_id'], $run->evidence_recovery_id);
        $this->assertNotSame($verification->research_run_id, $run->id);
        $this->assertNull(app(ClaimDestinationResearchCycle::class)->handle($state->id, CarbonImmutable::now()));
        app(BeginDestinationResearchExecution::class)->handle($run->run_token, CarbonImmutable::now());
        $destination = Destination::findOrFail($run->destination_id);
        app(RecordDestinationResearchDiscovery::class)->handle(
            new DestinationResearchRequest($destination, $run->run_token, $run->research_mode, $run->research_scope, 'primary', $run->window_started_at, $run->window_ended_at),
            new DestinationResearchCandidateSet('anthropic', CarbonImmutable::now(), [], 'msg_recovery_test', 'claude-sonnet-5', false, 0, 10, 10));
        $freshDiscovery = DestinationResearchDiscovery::where('research_run_id', $run->id)->sole();
        $fresh = app(ClaimEvidenceVerification::class)->handle($freshDiscovery->id, CarbonImmutable::now());
        $this->assertNotSame($verification->id, $fresh->id);
        $this->assertSame(0, $fresh->failure_count);
        $this->assertSame(1, $fresh->claim_count);
        $this->assertFalse(DB::table('destination_evidence_verification_attempts')->where('verification_id', $verification->id)->where('ownership_token', $fresh->ownership_token)->exists());
        (new VerifyClaimedResearchEvidence($freshDiscovery->id, $fresh->ownership_token))->handle(app(VerifyOwnedResearchEvidence::class));
        $this->assertSame('completed', $fresh->fresh()->status);
        $assessment = app(ClaimEvidenceAssessment::class)->handle($fresh->id, CarbonImmutable::now());
        $assess = app(AssessOwnedResearchEvidence::class);
        $this->assertTrue($assess->execute($assess->begin($fresh->id, $assessment->ownership_token, CarbonImmutable::now())));
        $this->assertSame('finalized', app(AdvanceAssessedResearchCycle::class)->handle($assessment->id, CarbonImmutable::now()));
        $finished = $state->fresh()->getRawOriginal();
        $this->assertFalse($recover->handle($verification->id)['recovered']);
        $this->assertSame($finished, $state->fresh()->getRawOriginal());
        $this->assertEquals($history, $this->audit($verification));
    }

    public static function permanentErrors(): array
    {
        return array_map(fn ($code) => [$code], ['provider_unsafe_response', 'provider_malformed_response', 'provider_response_too_large']);
    }

    #[DataProvider('permanentErrors')]
    public function test_non_transient_exhaustion_cannot_be_recovered(string $reason): void
    {
        $verification = $this->exhausted($reason);
        $before = $this->audit($verification);
        try {
            app(RecoverExhaustedEvidence::class)->handle($verification->id);
            $this->fail('Non-transient evidence was recovered.');
        } catch (InvalidArgumentException) {
            $this->assertSame(0, DB::table('destination_evidence_recoveries')->count());
            $this->assertEquals($before, $this->audit($verification));
        }
    }

    public function test_pending_running_retry_and_completed_verifications_cannot_be_recovered(): void
    {
        $discovery = $this->discovery();
        $running = app(ClaimEvidenceVerification::class)->handle($discovery->id, CarbonImmutable::now());
        foreach (['running', 'retry_wait'] as $status) {
            if ($status === 'retry_wait') {
                app(FinishEvidenceVerificationAttempt::class)->fail($discovery->id, $running->ownership_token, CarbonImmutable::now(), new EvidenceVerificationUnavailable('provider_timeout'));
            }
            $this->refused($running->id);
        }
        $completed = $this->completedVerification(0);
        $this->refused($completed->id);
        $other = $this->discovery();
        $pending = DestinationEvidenceVerification::create(['discovery_id' => $other->id,
            'destination_id' => $other->destination_id, 'research_run_id' => $other->research_run_id,
            'geography_context' => $other->destination->only(['name', 'city', 'region', 'country', 'country_code'])])->fresh();
        $this->assertSame('pending', $pending->status);
        $this->refused($pending->id);
        $this->assertSame(0, DB::table('destination_evidence_recoveries')->count());
    }

    private function refused(int $id): void
    {
        try {
            app(RecoverExhaustedEvidence::class)->handle($id);
            $this->fail('Non-exhausted verification was recovered.');
        } catch (InvalidArgumentException) {
            $this->assertTrue(true);
        }
    }

    public function test_raw_transitions_and_audit_rewrites_are_rejected(): void
    {
        $verification = $this->exhausted();
        foreach ([
            fn () => DB::table('destination_research_discoveries')->where('id', $verification->discovery_id)->update(['verification_pending' => false]),
            fn () => DB::table('destination_research_states')->where('destination_id', $verification->destination_id)->update(['status' => 'deferred', 'retry_at' => CarbonImmutable::now()]),
            fn () => DB::table('destination_evidence_verifications')->where('id', $verification->id)->update(['status' => 'retry_wait', 'retry_at' => CarbonImmutable::now()]),
        ] as $mutation) {
            $this->databaseRefuses($mutation);
        }
        $recovered = app(RecoverExhaustedEvidence::class)->handle($verification->id);
        $this->databaseRefuses(fn () => DB::table('destination_evidence_recoveries')->where('id', $recovered['recovery_id'])->update(['requested_by' => 'another']));
        $this->databaseRefuses(fn () => DB::table('destination_evidence_recoveries')->where('id', $recovered['recovery_id'])->delete());
        $this->databaseRefuses(fn () => DB::table('destination_evidence_verifications')->where('id', $verification->id)->update(['failure_count' => 0]));
        $this->databaseRefuses(fn () => DB::table('destination_evidence_verification_attempts')->where('verification_id', $verification->id)->update(['error_code' => 'worker_failed']));
    }

    private function databaseRefuses(callable $mutation): void
    {
        try {
            DB::transaction($mutation);
            $this->fail('Illegal database transition was accepted.');
        } catch (QueryException) {
            $this->assertTrue(true);
        }
    }

    public function test_concurrent_recovery_and_claim_have_only_one_winner(): void
    {
        $verification = $this->exhausted();
        $command = [PHP_BINARY, base_path('tests/Support/recover_evidence_worker.php'), $this->researchSchema,
            (string) $verification->id, CarbonImmutable::now()->toIso8601String()];
        $workers = [new Process($command, base_path(), timeout: 60), new Process($command, base_path(), timeout: 60)];
        foreach ($workers as $worker) {
            $worker->start();
        }
        $results = [];
        foreach ($workers as $worker) {
            $worker->wait();
            $this->assertTrue($worker->isSuccessful(), $worker->getErrorOutput());
            $results[] = json_decode(trim($worker->getOutput()), true, 16, JSON_THROW_ON_ERROR);
        }
        $this->assertCount(1, array_filter($results, fn ($r) => $r['recovered']));
        $this->assertCount(1, array_filter($results, fn ($r) => $r['claimed']));
        $this->assertSame(1, DB::table('destination_evidence_recoveries')->count());
        $this->assertSame(1, DB::table('destination_research_runs')->whereNotNull('evidence_recovery_id')->count());
    }
}
