<?php

namespace App\Domain\ContentOpportunity;

use App\Models\ContentOpportunityAttempt;
use App\Models\ContentOpportunityEvaluation;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class FinishContentOpportunityAttempt
{
    public function fail(int $evaluationId, string $token, CarbonImmutable $now, string $reason = 'worker_failed', int $delay = 900): bool
    {
        $allowed = ['worker_failed', 'dispatch_failed', 'classifier_unavailable', 'classifier_configuration', 'classifier_rate_limited',
            'classifier_timeout', 'classifier_invalid_response', 'classifier_upstream_unavailable', 'classifier_response_too_large'];
        $reason = in_array($reason, $allowed, true) ? $reason : 'worker_failed';

        return DB::transaction(function () use ($evaluationId, $token, $now, $reason, $delay) {
            $evaluation = ContentOpportunityOwnership::lockOwned($evaluationId, $token, $now);
            if ($evaluation === null) {
                return false;
            }
            $this->release($evaluation, $now, 'failed', $reason, $delay);

            return true;
        }, 3);
    }

    /** Caller holds exact destination/evaluation locks. Operational deferrals do not spend the failure budget. */
    public function release(ContentOpportunityEvaluation $evaluation, CarbonImmutable $now, string $attemptStatus, string $reason, int $delay = 900): void
    {
        $attempt = ContentOpportunityAttempt::where('evaluation_id', $evaluation->id)->where('attempt_number', $evaluation->attempt_count)
            ->where('ownership_token', $evaluation->ownership_token)->where('status', 'running')->lockForUpdate()->firstOrFail();
        $attempt->update(['status' => $attemptStatus, 'completed_at' => $now, 'reason_code' => $reason]);
        $failures = $evaluation->failure_count + (int) in_array($attemptStatus, ['failed', 'expired'], true);
        $status = match (true) {
            $failures >= 3 => 'exhausted',
            $reason === 'inventory_unavailable' => 'inventory_wait',
            default => 'retry_wait',
        };
        $terminal = $status === 'exhausted';
        $evaluation->update([
            'status' => $status, 'failure_count' => $failures, 'reason_code' => $reason,
            'ownership_token' => null, 'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null,
            'retry_at' => $terminal ? null : $now->addSeconds(max(300 * max(1, $failures), min(86400, max(300, $delay)))),
            'completed_at' => $terminal ? $now : null,
        ]);
    }
}
