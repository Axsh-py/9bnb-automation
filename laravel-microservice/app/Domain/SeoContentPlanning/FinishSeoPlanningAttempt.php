<?php

namespace App\Domain\SeoContentPlanning;

use App\Models\SeoContentPlanAttempt;
use App\Models\SeoContentPlanEvaluation;
use App\Models\SeoContentPlanningPolicy;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class FinishSeoPlanningAttempt
{
    public function fail(int $id, string $token, CarbonImmutable $now, string $reason = 'worker_failed', int $delay = 900): bool
    {
        if (! in_array($reason, ['worker_failed', 'dispatch_failed', 'planner_unavailable', 'planner_configuration', 'planner_rate_limited',
            'planner_timeout', 'planner_invalid_response', 'planner_upstream_unavailable', 'planner_response_too_large'], true)) {
            $reason = 'worker_failed';
        }

        return DB::transaction(function () use ($id, $token, $now, $reason, $delay) {
            $evaluation = SeoPlanningOwnership::lockOwned($id, $token, $now);
            if ($evaluation === null) {
                return false;
            }
            $this->release($evaluation, $now, 'failed', $reason, $delay);

            return true;
        }, 3);
    }

    public function release(SeoContentPlanEvaluation $evaluation, CarbonImmutable $now, string $attemptStatus, string $reason, int $delay = 0): void
    {
        $attempt = SeoContentPlanAttempt::where('evaluation_id', $evaluation->id)->where('attempt_number', $evaluation->attempt_count)
            ->where('ownership_token', $evaluation->ownership_token)->where('status', 'running')->lockForUpdate()->sole();
        $policy = SeoContentPlanningPolicy::findOrFail($attempt->policy_id)->payload;
        $attempt->update(['status' => $attemptStatus, 'completed_at' => $now, 'reason_code' => $reason]);
        $failures = $evaluation->failure_count + (int) in_array($attemptStatus, ['failed', 'expired'], true);
        $state = DB::selectOne('SELECT seo_release_state(?,?,?,?) AS state', [$attemptStatus, $reason, $failures, $evaluation->max_failures])->state;
        $evaluation->update(['status' => $state, 'failure_count' => $failures, 'reason_code' => $reason,
            'ownership_token' => null, 'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null,
            'waiting_policy_id' => DB::table('seo_content_planning_policy_state')->value('policy_id'),
            'waiting_snapshot_id' => DB::table('content_inventory_scopes')->where('destination_id', $evaluation->destination_id)->value('current_snapshot_id'),
            'retry_at' => $state === 'exhausted' ? null : $now->addSeconds(max($policy['retry_seconds'], 300 * max(1, $failures), min(86400, $delay))),
            'completed_at' => $state === 'exhausted' ? $now : null]);
    }
}
