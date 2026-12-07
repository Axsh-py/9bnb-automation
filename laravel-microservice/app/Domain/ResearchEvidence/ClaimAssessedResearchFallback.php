<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationResearchFallback;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class ClaimAssessedResearchFallback
{
    public const LEASE_SECONDS = 300;

    public function handle(int $fallbackId, CarbonImmutable $now): ?DestinationResearchFallback
    {
        return DB::transaction(function () use ($fallbackId, $now) {
            $state = DestinationResearchState::where('fallback_execution_id', $fallbackId)
                ->where('status', 'awaiting_fallback')->lock('FOR UPDATE SKIP LOCKED')->first();
            if ($state === null) {
                return null;
            }
            $fallback = DestinationResearchFallback::whereKey($fallbackId)->where('destination_id', $state->destination_id)->lockForUpdate()->first();
            if ($fallback === null || in_array($fallback->status, ['completed', 'exhausted'], true)
                || ($fallback->status === 'retry_wait' && $fallback->retry_at->greaterThan($now))
                || ($fallback->status === 'running' && $fallback->lease_expires_at->greaterThan($now))) {
                return null;
            }
            if ($fallback->status === 'running') {
                app(FinishAssessedResearchFallbackAttempt::class)->release($fallback, $now, 'lease_expired', 'expired');

                return null;
            }
            $token = (string) Str::uuid();
            $fallback->update(['status' => 'running', 'ownership_token' => $token, 'claimed_at' => $now,
                'lease_expires_at' => $now->addSeconds(self::LEASE_SECONDS), 'retry_at' => null,
                'attempt_count' => $fallback->attempt_count + 1]);
            DB::table('destination_research_fallback_attempts')->insert([
                'fallback_id' => $fallbackId, 'ownership_token' => $token, 'attempt_number' => $fallback->attempt_count,
                'status' => 'running', 'claimed_at' => $now, 'lease_expires_at' => $fallback->lease_expires_at,
            ]);

            return $fallback->fresh();
        }, 3);
    }
}
