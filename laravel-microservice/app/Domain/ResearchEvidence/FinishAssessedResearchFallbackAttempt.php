<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationResearchFallback;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class FinishAssessedResearchFallbackAttempt
{
    public function fail(int $fallbackId, string $token, CarbonImmutable $now, string $reason = 'worker_failed', int $delay = 900): bool
    {
        return DB::transaction(function () use ($fallbackId, $token, $now, $reason, $delay) {
            $fallback = ExecuteAssessedResearchFallback::lockOwned($fallbackId, $token, $now);
            if ($fallback === null) {
                return false;
            }
            $this->release($fallback, $now, $reason, delay: $delay);

            return true;
        }, 3);
    }

    /** Caller holds the exact state and fallback locks. Failures leave research cadence unresolved. */
    public function release(DestinationResearchFallback $fallback, CarbonImmutable $now, string $reason, string $status = 'failed', int $delay = 900): void
    {
        $reason = in_array($reason, ['lease_expired', 'worker_failed', 'dispatch_failed', 'provider_rate_limited',
            'provider_timeout', 'provider_unavailable', 'provider_request_unavailable', 'provider_upstream_unavailable',
            'provider_invalid_response', 'provider_response_too_large', 'provider_maintenance', 'provider_configuration',
            'provider_authentication', 'provider_redirect_rejected', 'provider_request_rejected',
            'provider_malformed_response', 'provider_sensitive_response'], true) ? $reason : 'provider_invalid_response';
        DB::table('destination_research_fallback_attempts')->where('fallback_id', $fallback->id)
            ->where('ownership_token', $fallback->ownership_token)->where('status', 'running')
            ->update(['status' => $status, 'completed_at' => $now, 'failure_code' => $reason]);
        $failures = $fallback->failure_count + 1;
        $exhausted = $failures >= 3;
        $fallback->update(['status' => $exhausted ? 'exhausted' : 'retry_wait', 'failure_count' => $failures,
            'ownership_token' => null, 'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null,
            'retry_at' => $exhausted ? null : $now->addSeconds(max(300 * $failures, min(86400, max(300, $delay)))),
            'completed_at' => $exhausted ? $now : null]);
    }
}
