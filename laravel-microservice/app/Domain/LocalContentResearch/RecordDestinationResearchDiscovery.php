<?php

namespace App\Domain\LocalContentResearch;

use App\Domain\DestinationIntelligence\UpdateOwnedDestinationResearchCycle;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;

final class RecordDestinationResearchDiscovery
{
    public function __construct(private UpdateOwnedDestinationResearchCycle $owned) {}

    public function handle(DestinationResearchRequest $request, DestinationResearchCandidateSet $set): ?DestinationResearchHandoff
    {
        $now = CarbonImmutable::now();
        $handoff = null;

        $accepted = $this->owned->handle($request->runToken, $now, function (DestinationResearchState $state, DestinationResearchRun $run) use ($request, $set, $now, &$handoff) {
            $fallback = $request->windowType === 'fallback';
            $start = $fallback ? $run->fallback_window_started_at : $run->window_started_at;
            $end = $fallback ? $run->fallback_window_ended_at : $run->window_ended_at;
            if ($run->executing_at === null || $run->destination_id !== $request->destination->id
                || $run->research_mode !== $request->cycleMode || $run->research_scope !== $request->researchScope
                || ($fallback && $run->fallback_started_at === null)
                || (! $fallback && $run->fallback_started_at !== null)
                || ($start === null) !== ($request->windowStartedAt === null)
                || ($start !== null && ! $start->equalTo($request->windowStartedAt))
                || $end === null || ! $end->equalTo($request->windowEndedAt)
                || $set->discoveredAt->greaterThan($now) || $set->discoveredAt->lessThan($run->executing_at)) {
                return false;
            }
            $discovery = DestinationResearchDiscovery::create([
                'research_run_id' => $run->id, 'destination_id' => $state->destination_id,
                'provider' => $set->provider, 'phase' => $request->windowType, 'discovered_at' => $set->discoveredAt,
                'candidate_count' => count($set->candidates),
                'candidates' => array_map(fn (DestinationResearchCandidate $candidate) => $candidate->jsonSerialize(), $set->candidates),
                'provider_metadata' => $set->metadata(), 'verification_pending' => true,
            ]);
            // Persistence and operational completion commit together. A crash cannot
            // leave saved candidates consuming an execution lease or retry budget.
            $run->update(['status' => 'awaiting_verification', 'completed_at' => $now]);
            $state->update(['status' => 'awaiting_verification', 'run_token' => null,
                'lease_expires_at' => null, 'retry_at' => null]);
            $handoff = new DestinationResearchHandoff($discovery->id);
        });

        return $accepted ? $handoff : null;
    }
}
