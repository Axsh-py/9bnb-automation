<?php

namespace App\Domain\DestinationIntelligence;

use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;

final class DetermineDestinationResearchWindow
{
    /** Pure policy only: never dispatches research or records provider success. */
    public function handle(DestinationResearchState $state, CarbonImmutable $now): array
    {
        $due = $state->initial_researched_at !== null
            && $state->next_research_at !== null
            && $state->next_research_at->lessThanOrEqualTo($now)
            && in_array($state->status, ['succeeded_changed', 'succeeded_no_change'], true);

        return [
            'eligible' => $due,
            'window_started_at' => $now->subDays(3),
            'window_ended_at' => $now,
        ];
    }

    /** null usable count means failure/unknown, never a successful empty result. */
    public function fallbackEligible(
        DestinationResearchState $state,
        CarbonImmutable $cycleStartedAt,
        bool $primarySucceeded,
        ?int $usableNewEvidenceCount,
    ): bool {
        return $primarySucceeded && $usableNewEvidenceCount === 0
            && $state->initial_researched_at !== null
            && $state->initial_researched_at->lessThanOrEqualTo($cycleStartedAt->subDays(7));
    }

    public function nextResearchAt(CarbonImmutable $successfulCompletionAt): CarbonImmutable
    {
        return $successfulCompletionAt->addDays(3);
    }

    public function fallbackWindow(
        DestinationResearchState $state,
        CarbonImmutable $cycleStartedAt,
        bool $primarySucceeded,
        ?int $usableNewEvidenceCount,
    ): ?array {
        if (! $this->fallbackEligible($state, $cycleStartedAt, $primarySucceeded, $usableNewEvidenceCount)) {
            return null;
        }

        return ['window_started_at' => $cycleStartedAt->subDays(7), 'window_ended_at' => $cycleStartedAt];
    }
}
