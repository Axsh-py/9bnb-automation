<?php

namespace App\Domain\DestinationIntelligence;

use Carbon\CarbonImmutable;

final class ScheduleDestinationResearchRetry
{
    /** Consecutive failed cycles (executor errors, lost leases) before an operator must investigate and recover. */
    public const MAX_UNSUCCESSFUL_CYCLES = 5;

    public const LEASE_SECONDS = 900;

    public const MAX_DEFERRAL_SECONDS = 86400;

    public function handle(CarbonImmutable $now, int $attempts, ?int $deferSeconds = null): ?CarbonImmutable
    {
        if ($attempts >= self::MAX_UNSUCCESSFUL_CYCLES) {
            return null; // Requires explicit operator investigation/rearming.
        }

        $seconds = $deferSeconds === null
            ? [60, 300, 900, 3600][max(0, $attempts - 1)]
            : max(60, min(86400, $deferSeconds));

        return $now->addSeconds($seconds);
    }

    /**
     * Maintenance, configuration, credential and provider outages never stop research permanently:
     * the wait doubles from five minutes up to one day, and never undercuts the provider's own delay.
     */
    public function deferral(CarbonImmutable $now, int $consecutiveDeferrals, ?int $providerDelay = null): CarbonImmutable
    {
        $backoff = 300 * (2 ** min(10, max(0, $consecutiveDeferrals - 1)));

        return $now->addSeconds(min(self::MAX_DEFERRAL_SECONDS, max($backoff, $providerDelay ?? 0)));
    }
}
