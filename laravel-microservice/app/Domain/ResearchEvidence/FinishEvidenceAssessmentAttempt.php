<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationEvidenceAssessment;
use App\Models\DestinationEvidenceAssessmentAttempt;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class FinishEvidenceAssessmentAttempt
{
    /**
     * Fail only the exact currently-owned assessment attempt.
     *
     * This does NOT:
     * - consume destination research failure budget
     * - advance research cadence
     * - modify verified evidence
     * - revive the old research token
     */
    public function fail(
        int $verificationId,
        string $token,
        CarbonImmutable $now,
        string $reason = 'worker_failed',
        int $delay = 900,
    ): bool {
        return DB::transaction(function () use (
            $verificationId,
            $token,
            $now,
            $reason,
            $delay,
        ) {
            /*
             * Lock destination workflow state first.
             *
             * Every assessment ownership mutation uses:
             *
             * state -> assessment -> attempt
             *
             * This gives the assessment domain one deterministic lock order.
             */
            $state = DestinationResearchState::where(
                'assessment_verification_id',
                $verificationId,
            )
                ->where('status', 'awaiting_assessment')
                ->lockForUpdate()
                ->first();

            if ($state === null) {
                return false;
            }

            $assessment = DestinationEvidenceAssessment::where(
                'verification_id',
                $verificationId,
            )
                ->where('status', 'running')
                ->where('ownership_token', $token)
                ->where('lease_expires_at', '>', $now)
                ->whereRaw('(`lease_expires_at` > UTC_TIMESTAMP(6))')
                ->lockForUpdate()
                ->first();

            if ($assessment === null) {
                return false;
            }

            $this->release(
                $assessment,
                $now,
                $reason,
                $delay,
            );

            return true;
        }, 3);
    }

    /**
     * Release an owned assessment attempt into retry/exhaustion.
     *
     * Caller must already hold the destination state and assessment locks.
     */
    public function release(
        DestinationEvidenceAssessment $assessment,
        CarbonImmutable $now,
        string $reason,
        int $delay,
        string $attemptStatus = 'failed',
    ): void {
        $allowedReasons = [
            'lease_expired',
            'worker_failed',
            'dispatch_failed',

            'assessor_unavailable',
            'assessor_configuration',
            'assessor_rate_limited',
            'assessor_request_unavailable',
            'assessor_upstream_unavailable',
            'assessor_timeout',
            'assessor_invalid_response',
            'assessor_response_too_large',
        ];

        $reason = in_array(
            $reason,
            $allowedReasons,
            true,
        )
            ? $reason
            : 'worker_failed';

        $attemptStatus = in_array(
            $attemptStatus,
            [
                'failed',
                'expired',
            ],
            true,
        )
            ? $attemptStatus
            : 'failed';

        DestinationEvidenceAssessmentAttempt::where(
            'ownership_token',
            $assessment->ownership_token,
        )
            ->where('status', 'running')
            ->update([
                'status' => $attemptStatus,
                'completed_at' => $now,
                'failure_code' => $reason,
            ]);

        $failures =
            $assessment->failure_count + 1;

        $exhausted =
            $failures >= ClaimEvidenceAssessment::MAX_FAILURES;

        /*
         * Backoff is assessment-local.
         *
         * Destination research cadence and destination research failure
         * accounting remain untouched while assessment is unresolved.
         */
        $retryDelay = max(
            300 * $failures,
            min(
                86400,
                max(300, $delay),
            ),
        );

        $assessment->update([
            'status' => $exhausted
                ? 'exhausted'
                : 'retry_wait',

            'failure_count' => $failures,

            'ownership_token' => null,
            'claimed_at' => null,
            'lease_expires_at' => null,
            'executing_at' => null,

            'retry_at' => $exhausted
                ? null
                : $now->addSeconds($retryDelay),

            /*
             * Exhaustion is a terminal assessment audit state.
             * It still does NOT mean the destination research cycle succeeded.
             */
            'completed_at' => $exhausted
                ? $now
                : null,
        ]);
    }
}
