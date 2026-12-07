<?php

namespace App\Domain\DestinationIntelligence;

use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Closure;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class UpdateOwnedDestinationResearchCycle
{
    /** All transitions lock state first, then run, and enforce unexpired ownership. */
    public function handle(string $token, CarbonImmutable $now, Closure $transition): bool
    {
        if (! Str::isUuid($token)) {
            return false;
        }

        $startedTick = hrtime(true);

        return DB::transaction(function () use ($token, $now, $transition, $startedTick) {
            $state = DestinationResearchState::where('run_token', $token)->lockForUpdate()->first();
            if ($state === null || $state->status !== 'running' || $state->lease_expires_at === null
                || $state->started_at === null || $state->started_at->greaterThan($now)) {
                return false;
            }
            $run = DestinationResearchRun::where('run_token', $token)->where('status', 'running')->lockForUpdate()->first();
            // Include time spent waiting for locks; a lease can expire while waiting.
            $checkedAt = $now->addMicroseconds((int) ((hrtime(true) - $startedTick) / 1000));
            if ($run === null || $state->lease_expires_at->lessThanOrEqualTo($checkedAt)) {
                return false;
            }

            return $transition($state, $run) !== false;
        }, 3);
    }
}
