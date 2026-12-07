<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationEvidenceVerification;
use App\Models\DestinationEvidenceVerificationAttempt;
use App\Models\DestinationResearchDiscovery;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

final class FinishEvidenceVerificationAttempt
{
    /** Failures about the one source being checked: it could not be fetched, or the fetch could not be proven or read. */
    public const SOURCE_REASONS = ['source_fetch_unavailable', 'provider_missing_provenance', 'provider_malformed_response',
        'provider_unsafe_response', 'provider_response_too_large', 'provider_invalid_response'];

    /** Overall bound on consecutive failed attempts of any kind, so operational retries cannot run up cost forever. */
    public const MAX_CONSECUTIVE_ATTEMPTS = 12;

    public function fail(int $discoveryId, string $token, CarbonImmutable $now, EvidenceVerificationUnavailable $error): bool
    {
        return DB::transaction(function () use ($discoveryId, $token, $now, $error) {
            DestinationResearchDiscovery::whereKey($discoveryId)->lockForUpdate()->first();
            $verification = DestinationEvidenceVerification::where('discovery_id', $discoveryId)
                ->where('status', 'running')->where('ownership_token', $token)
                ->where('lease_expires_at', '>', $now)->lockForUpdate()->first();
            if ($verification === null) {
                return false;
            }
            $this->release($verification, $now, $error->reason, $error->retryAfter);
            if (in_array($error->reason, ['provider_rate_limited', 'provider_request_unavailable', 'provider_configuration', 'provider_unavailable'], true)) {
                DB::statement("INSERT INTO evidence_provider_cooldowns (provider,paused_until) VALUES ('anthropic',?)
                    AS incoming ON DUPLICATE KEY UPDATE paused_until = GREATEST(evidence_provider_cooldowns.paused_until,incoming.paused_until)",
                    [$now->addSeconds(max(300, min(86400, $error->retryAfter)))]);
            }

            return true;
        }, 3);
    }

    /** Caller must hold discovery and verification locks. Never touches source-cycle accounting. */
    public function release(DestinationEvidenceVerification $verification, CarbonImmutable $now, string $reason, int $delay, string $attemptStatus = 'failed'): void
    {
        $allowed = ['lease_expired', 'worker_failed', 'dispatch_failed', 'provider_unavailable', 'provider_configuration',
            'provider_rate_limited', 'provider_request_unavailable', 'provider_upstream_unavailable', 'provider_unsafe_response',
            'provider_malformed_response', 'provider_missing_provenance', 'source_fetch_unavailable', 'provider_timeout',
            'provider_invalid_response', 'provider_response_too_large'];
        $reason = in_array($reason, $allowed, true) ? $reason : 'worker_failed';
        DestinationEvidenceVerificationAttempt::where('ownership_token', $verification->ownership_token)->where('status', 'running')
            ->update(['status' => $attemptStatus, 'completed_at' => $now, 'error_code' => $reason]);
        // failure_count is a monotonic lifetime audit counter.
        // Exhaustion, however, must be based on consecutive failed attempts so
        // successful source checkpoints reset the operational failure streak.
        $failures = $verification->failure_count + 1;

        // Only failures about the current source count towards exhaustion; the verifier checkpoints such a
        // source as unavailable after two of them. Provider, configuration and infrastructure failures say
        // nothing about the source: they defer with a capped backoff, bounded by a larger overall limit.
        $consecutiveFailures = $sourceFailures = 0;
        foreach (DestinationEvidenceVerificationAttempt::where('verification_id', $verification->id)
            ->orderByDesc('id')->get(['status', 'error_code']) as $attempt) {
            if ($attempt->status === 'completed') {
                break;
            }
            $consecutiveFailures++;
            $sourceFailures += in_array($attempt->error_code, self::SOURCE_REASONS, true) ? 1 : 0;
        }

        $exhausted = $failures >= ClaimEvidenceVerification::MAX_FAILURES
            && ($sourceFailures >= ClaimEvidenceVerification::MAX_FAILURES || $consecutiveFailures >= self::MAX_CONSECUTIVE_ATTEMPTS);
        $backoff = in_array($reason, self::SOURCE_REASONS, true)
            ? 300 * max(1, $sourceFailures)
            : min(86400, 300 * (2 ** min(9, max(0, $consecutiveFailures - 1))));

        $verification->update(['status' => $exhausted ? 'exhausted' : 'retry_wait',
            'failure_count' => $failures, 'error_code' => $reason, 'ownership_token' => null, 'claimed_at' => null,
            'lease_expires_at' => null, 'executing_at' => null,
            'retry_at' => $exhausted ? null : $now->addSeconds(max($backoff, min(86400, $delay)))]);
        DB::afterCommit(fn () => Log::info($exhausted ? 'content.evidence_exhausted' : 'content.evidence_retry_scheduled', [
            'destination_id' => $verification->destination_id, 'verification_id' => $verification->id,
            'reason_code' => $reason, 'failure_count' => $failures,
        ]));
    }
}
