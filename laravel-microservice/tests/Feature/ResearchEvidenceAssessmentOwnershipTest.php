<?php

namespace Tests\Feature;

use App\Domain\ResearchEvidence\ClaimEvidenceAssessment;
use App\Domain\ResearchEvidence\ClaimEvidenceVerification;
use App\Domain\ResearchEvidence\FinishEvidenceAssessmentAttempt;
use App\Domain\ResearchEvidence\VerifyOwnedResearchEvidence;
use App\Jobs\VerifyClaimedResearchEvidence;
use App\Models\DestinationEvidenceAssessment;
use App\Models\DestinationEvidenceAssessmentAttempt;
use App\Models\DestinationEvidenceVerification;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Support\Str;
use Symfony\Component\Process\Process;
use Tests\Support\EvidenceVerificationFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ResearchEvidenceAssessmentOwnershipTest extends TestCase
{
    use EvidenceVerificationFixtures;

    use UsesResearchTestSchema {
        setUp as protected setUpResearchSchema;
    }

    protected function setUp(): void
    {
        $this->setUpResearchSchema();

        config([
            'destination_research.anthropic.api_key' => 'assessment-test-secret',
            'destination_research.maintenance' => false,
        ]);
    }

    private function completedVerification(): DestinationEvidenceVerification
    {
        $discovery = $this->discovery(0);

        $verification = app(ClaimEvidenceVerification::class)->handle(
            $discovery->id,
            $this->researchNow,
        );

        $this->assertNotNull($verification);

        (new VerifyClaimedResearchEvidence(
            $discovery->id,
            $verification->ownership_token,
        ))->handle(app(VerifyOwnedResearchEvidence::class));

        $verification->refresh();

        $this->assertSame('completed', $verification->status);

        $this->assertSame(
            'awaiting_assessment',
            $discovery->destination->researchState->fresh()->status,
        );

        $this->assertFalse($discovery->fresh()->verification_pending);

        return $verification;
    }

    private function claim(
        DestinationEvidenceVerification $verification,
        ?CarbonImmutable $now = null,
    ): ?DestinationEvidenceAssessment {
        return app(ClaimEvidenceAssessment::class)->handle(
            $verification->id,
            $now ?? CarbonImmutable::now(),
        );
    }

    public function test_exact_completed_handoff_can_claim_independent_assessment_ownership(): void
    {
        $verification = $this->completedVerification();

        $state = DestinationResearchState::where(
            'destination_id',
            $verification->destination_id,
        )->sole();

        $before = $state->only([
            'status',
            'assessment_verification_id',
            'initial_researched_at',
            'last_researched_at',
            'next_research_at',
            'last_meaningful_change_at',
            'failure_count',
            'consecutive_unsuccessful_cycles',
            'failed_at',
            'failure_code',
            'fallback_status',
        ]);

        $researchToken = $verification->discovery->researchRun->run_token;

        $assessment = $this->claim($verification);

        $this->assertNotNull($assessment);
        $this->assertSame('running', $assessment->status);
        $this->assertTrue(Str::isUuid($assessment->ownership_token));
        $this->assertNotSame($researchToken, $assessment->ownership_token);
        $this->assertSame(1, $assessment->attempt_count);
        $this->assertSame(0, $assessment->failure_count);
        $this->assertSame($verification->id, $assessment->verification_id);
        $this->assertSame($verification->destination_id, $assessment->destination_id);
        $this->assertSame($verification->discovery_id, $assessment->discovery_id);
        $this->assertSame($verification->research_run_id, $assessment->research_run_id);
        $this->assertSame($verification->discovery->phase, $assessment->phase);

        $attempt = DestinationEvidenceAssessmentAttempt::sole();

        $this->assertSame($assessment->id, $attempt->assessment_id);
        $this->assertSame($assessment->ownership_token, $attempt->ownership_token);
        $this->assertSame(1, $attempt->attempt_number);
        $this->assertSame('running', $attempt->status);

        $this->assertSame(
            $before,
            $state->fresh()->only(array_keys($before)),
        );
    }

    public function test_duplicate_assessment_claim_has_exactly_one_owner(): void
    {
        $verification = $this->completedVerification();

        $first = $this->claim($verification);

        $this->assertNotNull($first);
        $this->assertNull($this->claim($verification));

        $this->assertSame(1, DestinationEvidenceAssessment::count());
        $this->assertSame(
            1,
            DestinationEvidenceAssessment::where('status', 'running')->count(),
        );
        $this->assertSame(1, DestinationEvidenceAssessmentAttempt::count());
        $this->assertSame(
            1,
            DestinationEvidenceAssessmentAttempt::where('status', 'running')->count(),
        );
    }

    public function test_two_processes_claim_exactly_one_assessment_worker(): void
    {
        $verification = $this->completedVerification();

        $command = [
            PHP_BINARY,
            base_path('tests/Support/claim_assessment_worker.php'),
            $this->researchSchema,
            (string) $verification->id,
            $this->researchNow->toIso8601String(),
        ];

        $workers = [
            new Process($command, base_path(), timeout: 60),
            new Process($command, base_path(), timeout: 60),
        ];

        foreach ($workers as $worker) {
            $worker->start();
        }

        $results = [];

        foreach ($workers as $worker) {
            $worker->wait();

            $this->assertTrue(
                $worker->isSuccessful(),
                $worker->getErrorOutput(),
            );

            $results[] = trim($worker->getOutput());
        }

        $notClaimed = array_values(array_filter(
            $results,
            fn (string $value): bool => $value === 'not_claimed',
        ));

        $tokens = array_values(array_filter(
            $results,
            fn (string $value): bool => Str::isUuid($value),
        ));

        $this->assertCount(1, $notClaimed);
        $this->assertCount(1, $tokens);
        $this->assertSame(1, DestinationEvidenceAssessment::count());
        $this->assertSame(
            1,
            DestinationEvidenceAssessmentAttempt::where('status', 'running')->count(),
        );
        $this->assertSame(
            $tokens[0],
            DestinationEvidenceAssessment::sole()->ownership_token,
        );
    }

    public function test_expired_assessment_is_fenced_and_recovers_with_new_token_after_backoff(): void
    {
        $verification = $this->completedVerification();

        $state = DestinationResearchState::where(
            'destination_id',
            $verification->destination_id,
        )->sole();

        $before = $state->only([
            'status',
            'assessment_verification_id',
            'initial_researched_at',
            'last_researched_at',
            'next_research_at',
            'last_meaningful_change_at',
            'failure_count',
            'consecutive_unsuccessful_cycles',
            'failed_at',
            'failure_code',
            'fallback_status',
        ]);

        $old = $this->claim($verification);

        $this->assertNotNull($old);

        $oldToken = $old->ownership_token;

        CarbonImmutable::setTestNow(
            $this->researchNow->addSeconds(ClaimEvidenceAssessment::LEASE_SECONDS + 1),
        );

        $this->assertNull(
            $this->claim($verification, CarbonImmutable::now()),
        );

        $old->refresh();

        $this->assertSame('retry_wait', $old->status);
        $this->assertSame(1, $old->failure_count);
        $this->assertNull($old->ownership_token);
        $this->assertNotNull($old->retry_at);
        $this->assertSame(
            'expired',
            DestinationEvidenceAssessmentAttempt::sole()->status,
        );

        $this->assertNull(
            $this->claim($verification, CarbonImmutable::now()),
        );

        CarbonImmutable::setTestNow($old->retry_at);

        $new = $this->claim($verification, CarbonImmutable::now());

        $this->assertNotNull($new);
        $this->assertTrue(Str::isUuid($new->ownership_token));
        $this->assertNotSame($oldToken, $new->ownership_token);
        $this->assertSame(2, $new->attempt_count);

        $this->assertFalse(
            app(FinishEvidenceAssessmentAttempt::class)->fail(
                $verification->id,
                $oldToken,
                CarbonImmutable::now(),
            ),
        );

        $this->assertSame('running', $new->fresh()->status);
        $this->assertSame(
            $new->ownership_token,
            $new->fresh()->ownership_token,
        );

        $this->assertSame(
            $before,
            $state->fresh()->only(array_keys($before)),
        );
    }

    public function test_repeated_assessment_lease_failures_exhaust_only_assessment_budget(): void
    {
        $verification = $this->completedVerification();

        $state = DestinationResearchState::where(
            'destination_id',
            $verification->destination_id,
        )->sole();

        $before = $state->only([
            'status',
            'assessment_verification_id',
            'initial_researched_at',
            'last_researched_at',
            'next_research_at',
            'last_meaningful_change_at',
            'failure_count',
            'consecutive_unsuccessful_cycles',
            'failed_at',
            'failure_code',
            'fallback_status',
        ]);

        $assessment = $this->claim($verification);

        $this->assertNotNull($assessment);

        for (
            $failure = 1;
            $failure <= ClaimEvidenceAssessment::MAX_FAILURES;
            $failure++
        ) {
            $assessment->refresh();

            CarbonImmutable::setTestNow(
                $assessment->lease_expires_at->addSecond(),
            );

            $this->assertNull(
                $this->claim($verification, CarbonImmutable::now()),
            );

            $assessment->refresh();

            $this->assertSame($failure, $assessment->failure_count);

            if ($failure === ClaimEvidenceAssessment::MAX_FAILURES) {
                $this->assertSame('exhausted', $assessment->status);
                $this->assertNotNull($assessment->completed_at);
                break;
            }

            $this->assertSame('retry_wait', $assessment->status);
            $this->assertNotNull($assessment->retry_at);

            CarbonImmutable::setTestNow($assessment->retry_at);

            $assessment = $this->claim(
                $verification,
                CarbonImmutable::now(),
            );

            $this->assertNotNull($assessment);
        }

        $this->assertSame(
            ClaimEvidenceAssessment::MAX_FAILURES,
            DestinationEvidenceAssessmentAttempt::count(),
        );

        $this->assertSame(
            ClaimEvidenceAssessment::MAX_FAILURES,
            DestinationEvidenceAssessmentAttempt::where('status', 'expired')->count(),
        );

        $this->assertSame(
            $before,
            $state->fresh()->only(array_keys($before)),
        );

        $this->assertNull(
            $this->claim(
                $verification,
                CarbonImmutable::now()->addYear(),
            ),
        );
    }
}
