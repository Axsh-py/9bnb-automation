<?php

namespace App\Domain\DestinationIntelligence;

use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use RuntimeException;

final class RearmDestinationResearchCycle
{
    private const TRANSIENT_FAILURES = [
        'provider_upstream_unavailable',
        'provider_connection_unavailable',
        'provider_timeout',
        'provider_rate_limited',
    ];

    public function handle(int $stateId, CarbonImmutable $now): DestinationResearchState
    {
        return DB::transaction(function () use ($stateId, $now): DestinationResearchState {
            $state = DestinationResearchState::query()
                ->whereKey($stateId)
                ->lockForUpdate()
                ->firstOrFail();

            if (! in_array($state->status, ['deferred', 'failed'], true)) {
                throw new RuntimeException('Research state is not eligible for operator rearming.');
            }

            if (! in_array($state->failure_code, self::TRANSIENT_FAILURES, true)) {
                throw new RuntimeException('Only transient provider failures may be operator rearmed.');
            }

            if ($state->consecutive_unsuccessful_cycles >= ScheduleDestinationResearchRetry::MAX_UNSUCCESSFUL_CYCLES) {
                throw new RuntimeException('Maximum unsuccessful cycles reached; deeper operator investigation is required.');
            }

            if (
                DestinationResearchDiscovery::query()
                    ->where('destination_id', $state->destination_id)
                    ->where('verification_pending', true)
                    ->exists()
            ) {
                throw new RuntimeException('Pending evidence verification blocks research rearming.');
            }

            $state->update([
                'status' => 'deferred',
                'retry_at' => $now,
                'lease_expires_at' => null,
                'run_token' => null,
            ]);

            return $state->fresh();
        }, 3);
    }
}
