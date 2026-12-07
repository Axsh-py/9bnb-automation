<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentGenerationAttempt;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class FinishContentGenerationAttempt
{
    /** Maintenance, configuration or credential problems say nothing about the content and never use its failure budget. */
    public const OPERATIONAL_REASONS = ['generator_unavailable', 'generator_configuration', 'feature_disabled'];

    /** Provider throttling or outages defer the work; each retry can repeat a paid writer call, so deferrals are capped. */
    public const PROVIDER_TRANSIENT_REASONS = ['generator_rate_limited', 'generator_timeout', 'generator_upstream_unavailable'];

    public const MAX_PROVIDER_DEFERRALS = 6;

    public function fail(int $evaluationId, string $token, CarbonImmutable $now, string $reason, ?int $retryAfter = null): void
    {
        DB::transaction(function () use ($evaluationId, $token, $now, $reason, $retryAfter) {
            $evaluation = ContentGenerationOwnership::lockOwned($evaluationId, $token, $now);
            if ($evaluation === null) {
                return;
            }
            $attempt = ContentGenerationAttempt::where('evaluation_id', $evaluationId)->where('ownership_token', $token)->where('status', 'running')->lockForUpdate()->first();
            if ($attempt === null) {
                return;
            }
            // attempt_count already includes this attempt; attempts that did not count as failures were deferrals.
            $deferrals = $evaluation->attempt_count - $evaluation->failure_count;
            $counted = ! in_array($reason, self::OPERATIONAL_REASONS, true)
                && ! (in_array($reason, self::PROVIDER_TRANSIENT_REASONS, true) && $deferrals <= self::MAX_PROVIDER_DEFERRALS);
            $failures = $evaluation->failure_count + ($counted ? 1 : 0);
            $status = $failures >= max(1, min(3, (int) config('content_generation.policy.max_failures', 3))) ? 'exhausted' : 'retry_wait';
            if (in_array($reason, ['source_changed', 'policy_changed'], true)) {
                $status = 'stale';
            }
            $attempt->update(['status' => $status === 'stale' ? 'discarded' : 'failed', 'completed_at' => $now, 'reason_code' => $reason]);
            $evaluation->update([
                'status' => $status,
                'failure_count' => $status === 'stale' ? $evaluation->failure_count : $failures,
                'retry_at' => $status === 'retry_wait' ? $now->addSeconds($retryAfter ?? max(60, (int) config('content_generation.policy.retry_seconds', 900))) : null,
                'completed_at' => in_array($status, ['stale', 'exhausted'], true) ? $now : null,
                'reason_code' => $reason,
                'ownership_token' => null, 'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null,
            ]);
        }, 3);
    }
}
