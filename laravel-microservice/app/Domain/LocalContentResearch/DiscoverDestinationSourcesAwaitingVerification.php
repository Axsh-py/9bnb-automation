<?php

namespace App\Domain\LocalContentResearch;

use App\Models\DestinationResearchDiscovery;

final class DiscoverDestinationSourcesAwaitingVerification implements ExecuteDestinationResearch
{
    public function __construct(private SearchDestinationWebSources $sources, private RecordDestinationResearchDiscovery $record) {}

    public function handle(DestinationResearchRequest $request): DestinationResearchHandoff
    {
        // Retained output survives crashes/reclaims and suppresses repeat paid discovery.
        // Only the future verification consumer can acknowledge this handoff.
        $pending = DestinationResearchDiscovery::where('destination_id', $request->destination->id)->pendingVerification()->first();
        if ($pending !== null) {
            return new DestinationResearchHandoff($pending->id);
        }
        $candidates = $this->sources->handle($request);
        $handoff = $this->record->handle($request, $candidates);
        if ($handoff === null) {
            throw new DestinationResearchDeferred('research_ownership_lost');
        }

        // Even zero raw search results say nothing about VERIFIED, NEW usable evidence.
        return $handoff;
    }
}
