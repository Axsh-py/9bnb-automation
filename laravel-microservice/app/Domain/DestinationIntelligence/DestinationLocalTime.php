<?php

namespace App\Domain\DestinationIntelligence;

use App\Domain\LocalContentResearch\TimelySourceRegistry;
use Carbon\CarbonImmutable;
use DateTimeZone;

final class DestinationLocalTime
{
    /** Only a reviewed location mapping may choose the daily calendar. */
    public function timezone(object $destination): ?string
    {
        $timezone = app(TimelySourceRegistry::class)->forDestination($destination)['timezone'] ?? null;

        return in_array($timezone, DateTimeZone::listIdentifiers(), true) ? $timezone : null;
    }

    public function nextCheck(CarbonImmutable $now, string $timezone, int $hour, bool $alreadyScheduled = false): CarbonImmutable
    {
        $next = $now->setTimezone($timezone)->startOfDay()->addHours($hour);

        return $alreadyScheduled || $next->lessThanOrEqualTo($now) ? $next->addDay() : $next;
    }
}
