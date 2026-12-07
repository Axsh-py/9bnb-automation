<?php

namespace App\Domain\DestinationIntelligence;

use App\Domain\LocalContentResearch\DestinationResearchDeferred;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;

final class DeferDestinationResearchCycle
{
    public function __construct(private UpdateOwnedDestinationResearchCycle $owned, private ScheduleDestinationResearchRetry $retry) {}

    public function handle(string $token, CarbonImmutable $now, DestinationResearchDeferred $reason): bool
    {
        return $this->owned->handle($token, $now, function (DestinationResearchState $state, DestinationResearchRun $run) use ($now, $reason) {
            // A deferral says nothing about the destination's sources, so it never uses the failure budget that stops
            // research. Consecutive deferrals since the last other outcome drive a capped backoff instead.
            $deferrals = 1;
            foreach (DestinationResearchRun::where('destination_id', $run->destination_id)->where('id', '<', $run->id)
                ->orderByDesc('id')->limit(20)->pluck('status') as $status) {
                if ($status !== 'deferred') {
                    break;
                }
                $deferrals++;
            }
            $run->update(['status' => 'deferred', 'completed_at' => $now, 'failure_code' => $reason->reasonCode, 'failure_message' => 'Research execution deferred.']);
            $state->update([
                'status' => 'deferred',
                'failure_code' => $reason->reasonCode, 'retry_at' => $this->retry->deferral($now, $deferrals, $reason->retryAfterSeconds),
                'run_token' => null, 'lease_expires_at' => null,
            ]);
        });
    }
}
