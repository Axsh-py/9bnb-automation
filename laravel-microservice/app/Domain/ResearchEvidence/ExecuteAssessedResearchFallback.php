<?php

namespace App\Domain\ResearchEvidence;

use App\Domain\LocalContentResearch\DestinationResearchCandidate;
use App\Domain\LocalContentResearch\DestinationResearchCandidateSet;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\SearchDestinationWebSources;
use App\Models\Destination;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchFallback;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class ExecuteAssessedResearchFallback
{
    public function __construct(private SearchDestinationWebSources $search) {}

    public function begin(int $id, string $token, CarbonImmutable $now): ?DestinationResearchFallback
    {
        return DB::transaction(function () use ($id, $token, $now) {
            $fallback = self::lockOwned($id, $token, $now);
            if ($fallback === null || $fallback->executing_at !== null) {
                return null;
            }
            $fallback->update(['executing_at' => $now]);
            DB::table('destination_research_fallback_attempts')->where('fallback_id', $id)->where('ownership_token', $token)
                ->where('status', 'running')->update(['executing_at' => $now]);

            return $fallback->fresh();
        }, 3);
    }

    public function result(DestinationResearchFallback $fallback): DestinationResearchCandidateSet
    {
        if (DB::transactionLevel() !== 0) {
            throw new EvidenceAssessmentUnavailable('assessor_configuration');
        }
        $run = DestinationResearchRun::findOrFail($fallback->research_run_id);

        return $this->search->handle(new DestinationResearchRequest(
            Destination::findOrFail($fallback->destination_id), $fallback->ownership_token,
            $run->research_mode, $run->research_scope, 'fallback', $fallback->window_started_at, $fallback->window_ended_at,
        ));
    }

    public function persist(int $id, string $token, DestinationResearchCandidateSet $set, CarbonImmutable $now): bool
    {
        return DB::transaction(function () use ($id, $token, $set, $now) {
            $fallback = self::lockOwned($id, $token, $now);
            if ($fallback === null || $fallback->executing_at === null || $set->discoveredAt->lessThan($fallback->executing_at)
                || $set->discoveredAt->greaterThan($now)) {
                return false;
            }
            DestinationResearchDiscovery::create([
                'research_run_id' => $fallback->research_run_id, 'destination_id' => $fallback->destination_id,
                'provider' => $set->provider, 'phase' => 'fallback', 'discovered_at' => $set->discoveredAt,
                'candidate_count' => count($set->candidates),
                'candidates' => array_map(fn (DestinationResearchCandidate $candidate) => $candidate->jsonSerialize(), $set->candidates),
                'provider_metadata' => $set->metadata(), 'verification_pending' => true,
                'fallback_execution_id' => $fallback->id, 'fallback_ownership_token' => $token,
            ]);
            DB::table('destination_research_fallback_attempts')->where('fallback_id', $id)->where('ownership_token', $token)
                ->where('status', 'running')->update(['status' => 'completed', 'completed_at' => $now]);
            $fallback->update(['status' => 'completed', 'completed_at' => $now, 'ownership_token' => null,
                'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null]);
            DestinationResearchState::where('fallback_execution_id', $id)->where('status', 'awaiting_fallback')
                ->update(['status' => 'awaiting_verification', 'fallback_status' => 'executed']);

            return true;
        }, 3);
    }

    public static function lockOwned(int $id, string $token, CarbonImmutable $now): ?DestinationResearchFallback
    {
        if (! Str::isUuid($token)) {
            return null;
        }
        $state = DestinationResearchState::where('fallback_execution_id', $id)->where('status', 'awaiting_fallback')->lockForUpdate()->first();
        if ($state === null) {
            return null;
        }

        return DestinationResearchFallback::whereKey($id)->where('destination_id', $state->destination_id)
            ->where('status', 'running')->where('ownership_token', $token)->where('lease_expires_at', '>', $now)
            ->whereRaw('(`lease_expires_at` > UTC_TIMESTAMP(6))')->lockForUpdate()->first();
    }
}
