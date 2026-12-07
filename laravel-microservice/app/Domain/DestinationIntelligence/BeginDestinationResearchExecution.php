<?php

namespace App\Domain\DestinationIntelligence;

use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;

final class BeginDestinationResearchExecution
{
    public function __construct(private UpdateOwnedDestinationResearchCycle $owned) {}

    public function handle(string $token, CarbonImmutable $now): ?DestinationResearchRun
    {
        $claimed = null;
        $accepted = $this->owned->handle($token, $now, function (DestinationResearchState $state, DestinationResearchRun $run) use ($now, &$claimed) {
            if ($run->executing_at !== null) {
                return false; // Duplicate queue delivery cannot invoke the executor again.
            }
            $run->update(['executing_at' => $now]);
            $claimed = $run->load('destination');
        });

        return $accepted ? $claimed : null;
    }
}
