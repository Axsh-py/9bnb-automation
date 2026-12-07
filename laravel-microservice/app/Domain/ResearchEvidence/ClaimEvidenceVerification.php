<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationEvidenceVerification;
use App\Models\DestinationEvidenceVerificationAttempt;
use App\Models\DestinationResearchDiscovery;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class ClaimEvidenceVerification
{
    public const LEASE_SECONDS = 300;

    public const MAX_FAILURES = 3;

    public function handle(int $discoveryId, CarbonImmutable $now): ?DestinationEvidenceVerification
    {
        return DB::transaction(function () use ($discoveryId, $now) {
            if (DB::table('evidence_provider_cooldowns')->where('paused_until', '>', $now)->exists()) {
                return null;
            }
            // All verification transactions use discovery -> verification -> attempt order.
            // Source ownership has already been released; its old token is never reused.
            $discovery = DestinationResearchDiscovery::pendingVerification()->whereKey($discoveryId)
                ->lock('FOR UPDATE SKIP LOCKED')->first();
            if ($discovery === null) {
                return null;
            }
            $verification = DestinationEvidenceVerification::where('discovery_id', $discoveryId)->lockForUpdate()->first();
            if ($verification === null) {
                $destination = $discovery->destination;
                $verification = DestinationEvidenceVerification::create([
                    'discovery_id' => $discovery->id, 'destination_id' => $discovery->destination_id,
                    'research_run_id' => $discovery->research_run_id,
                    'geography_context' => $destination->only(['name', 'city', 'region', 'country', 'country_code']),
                ])->fresh();
            }
            if (in_array($verification->status, ['completed', 'exhausted'], true)
                || ($verification->status === 'retry_wait' && $verification->retry_at->greaterThan($now))
                || ($verification->status === 'running' && $verification->lease_expires_at->greaterThan($now))) {
                return null;
            }
            if ($verification->status === 'running') {
                // Expiry consumes only the verification failure budget, followed by backoff.
                app(FinishEvidenceVerificationAttempt::class)->release($verification, $now, 'lease_expired', 900, 'expired');

                return null;
            }
            $token = (string) Str::uuid();
            $verification->update(['status' => 'running', 'ownership_token' => $token,
                'claimed_at' => $now, 'lease_expires_at' => $now->addSeconds(self::LEASE_SECONDS),
                'executing_at' => null, 'retry_at' => null, 'claim_count' => $verification->claim_count + 1]);
            DestinationEvidenceVerificationAttempt::create([
                'verification_id' => $verification->id, 'ownership_token' => $token,
                'claim_number' => $verification->claim_count, 'status' => 'running',
                'claimed_at' => $now, 'lease_expires_at' => $verification->lease_expires_at,
            ]);

            return $verification->fresh();
        }, 3);
    }
}
