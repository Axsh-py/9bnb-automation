<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationEvidenceAssessment;
use App\Models\DestinationEvidenceAssessmentAttempt;
use App\Models\DestinationEvidenceVerification;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class ClaimEvidenceAssessment
{
    public const LEASE_SECONDS = 300;

    public const MAX_FAILURES = 3;

    public function __construct(
        private FinishEvidenceAssessmentAttempt $finish,
    ) {}

    /**
     * Claim the exact verification currently waiting for assessment.
     *
     * Assessment ownership is completely independent from:
     * - destination research run_token
     * - evidence verification ownership_token
     */
    public function handle(
        int $verificationId,
        CarbonImmutable $now,
    ): ?DestinationEvidenceAssessment {
        return DB::transaction(function () use (
            $verificationId,
            $now,
        ) {
            /*
             * Claim only the destination whose CURRENT assessment handoff
             * references this exact verification.
             *
             * SKIP LOCKED gives concurrent dispatchers exactly one winner.
             */
            $state = DestinationResearchState::where(
                'assessment_verification_id',
                $verificationId,
            )
                ->where('status', 'awaiting_assessment')
                ->lock('FOR UPDATE SKIP LOCKED')
                ->first();

            if ($state === null) {
                return null;
            }

            /*
             * Verification must already be terminal and must belong to the
             * same exact destination currently waiting for it.
             */
            $verification = DestinationEvidenceVerification::whereKey(
                $verificationId,
            )
                ->where(
                    'destination_id',
                    $state->destination_id,
                )
                ->where('status', 'completed')
                ->lockForUpdate()
                ->first();

            if ($verification === null) {
                return null;
            }

            $discovery = $verification->discovery;

            if (
                $discovery === null
                || $discovery->destination_id
                    !== $state->destination_id
                || $discovery->research_run_id
                    !== $verification->research_run_id
                || $discovery->verification_pending
            ) {
                return null;
            }

            /*
             * Exactly one assessment root exists per verification.
             *
             * It is created lazily on first dispatcher claim so an assessment
             * record cannot exist without a real completed handoff.
             */
            $assessment = DestinationEvidenceAssessment::where(
                'verification_id',
                $verificationId,
            )
                ->lockForUpdate()
                ->first();

            if ($assessment === null) {
                $assessment = DestinationEvidenceAssessment::create([
                    'verification_id' => $verification->id,
                    'destination_id' => $verification->destination_id,
                    'discovery_id' => $verification->discovery_id,
                    'research_run_id' => $verification->research_run_id,
                    'phase' => $discovery->phase,
                ])->fresh();
            }

            /*
             * Terminal assessments can never be reclaimed.
             */
            if (
                in_array(
                    $assessment->status,
                    [
                        'completed',
                        'exhausted',
                    ],
                    true,
                )
            ) {
                return null;
            }

            /*
             * Backoff has not elapsed yet.
             */
            if (
                $assessment->status === 'retry_wait'
                && $assessment->retry_at !== null
                && $assessment->retry_at->greaterThan($now)
            ) {
                return null;
            }

            /*
             * Another healthy assessment worker owns this verification.
             */
            if (
                $assessment->status === 'running'
                && $assessment->lease_expires_at !== null
                && $assessment->lease_expires_at->greaterThan($now)
            ) {
                return null;
            }

            /*
             * A crashed/stalled assessment consumes only the independent
             * assessment failure budget.
             *
             * Do not immediately reclaim in the same transaction. Release it
             * to bounded backoff first, exactly like evidence verification.
             */
            if ($assessment->status === 'running') {
                $this->finish->release(
                    $assessment,
                    $now,
                    'lease_expired',
                    900,
                    'expired',
                );

                return null;
            }

            /*
             * A retry row reaching MAX_FAILURES would represent corrupted
             * lifecycle state; fail closed rather than manufacturing another
             * ownership attempt.
             */
            if (
                $assessment->failure_count
                >= self::MAX_FAILURES
            ) {
                return null;
            }

            $token =
                (string) Str::uuid();

            $leaseExpiresAt =
                $now->addSeconds(
                    self::LEASE_SECONDS,
                );

            /*
             * Parent becomes owned first.
             *
             * The deferred DB ownership constraint requires the matching
             * attempt to exist before this transaction commits.
             */
            $assessment->update([
                'status' => 'running',
                'ownership_token' => $token,
                'claimed_at' => $now,
                'lease_expires_at' => $leaseExpiresAt,
                'executing_at' => null,
                'retry_at' => null,

                'attempt_count' =>
                    $assessment->attempt_count + 1,
            ]);

            DestinationEvidenceAssessmentAttempt::create([
                'assessment_id' => $assessment->id,
                'ownership_token' => $token,

                'attempt_number' =>
                    $assessment->attempt_count,

                'status' => 'running',
                'claimed_at' => $now,
                'lease_expires_at' => $leaseExpiresAt,
            ]);

            /*
             * Reload after both ownership records exist.
             */
            return $assessment->fresh([
                'verification.discovery.researchRun',
                'attempts',
            ]);
        }, 3);
    }
}