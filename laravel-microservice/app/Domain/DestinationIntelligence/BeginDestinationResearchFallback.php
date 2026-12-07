<?php

namespace App\Domain\DestinationIntelligence;

use App\Domain\LocalContentResearch\DestinationResearchResult;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;

final class BeginDestinationResearchFallback
{
    public function __construct(private UpdateOwnedDestinationResearchCycle $owned, private DetermineDestinationResearchWindow $policy) {}

    public function handle(string $token, DestinationResearchResult $primary, CarbonImmutable $now): ?DestinationResearchRun
    {
        $fallback = null;
        $accepted = $this->owned->handle($token, $now, function (DestinationResearchState $state, DestinationResearchRun $run) use ($primary, $now, &$fallback) {
            if ($run->executing_at === null || $run->fallback_started_at !== null) {
                return false;
            }
            $window = $this->policy->fallbackWindow($state, $run->started_at, true, $primary->usableEvidenceCount);
            if ($window === null) {
                $state->update(['fallback_status' => 'not_eligible']);

                return false;
            }
            $run->update([
                'primary_usable_evidence_count' => $primary->usableEvidenceCount, 'primary_provider' => $primary->provider,
                'fallback_started_at' => $now, 'fallback_window_started_at' => $window['window_started_at'],
                'fallback_window_ended_at' => $window['window_ended_at'],
            ]);
            $state->update(['fallback_status' => 'executed']);
            $fallback = $run;
        });

        return $accepted ? $fallback : null;
    }
}
