<?php

namespace Tests\Feature;

use App\Domain\DestinationIntelligence\DestinationLocalTime;
use Carbon\CarbonImmutable;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class DestinationLocalTimeTest extends TestCase
{
    #[DataProvider('locations')]
    public function test_next_daily_check_uses_the_reviewed_mexican_city_calendar(string $city, string $region, string $instant, string $expected): void
    {
        $clock = app(DestinationLocalTime::class);
        $timezone = $clock->timezone((object) ['country_code' => 'MX', 'city' => $city, 'region' => $region]);

        $this->assertSame($expected, $clock->nextCheck(CarbonImmutable::parse($instant), $timezone, 8)->toIso8601String());
    }

    public static function locations(): array
    {
        return [
            ['Guadalajara', 'Jalisco', '2026-10-13T13:30:00Z', '2026-10-13T08:00:00-06:00'],
            ['El Marqués', 'Querétaro', '2026-10-13T13:30:00Z', '2026-10-13T08:00:00-06:00'],
            ['Monterrey', 'Nuevo León', '2026-10-13T13:30:00Z', '2026-10-13T08:00:00-06:00'],
            ['Mexico City', 'Ciudad de México', '2026-10-13T13:30:00Z', '2026-10-13T08:00:00-06:00'],
            ['Tepatitlán de Morelos', 'Jalisco', '2026-10-13T13:30:00Z', '2026-10-13T08:00:00-06:00'],
            ['Cancún', 'Quintana Roo', '2026-10-13T13:30:00Z', '2026-10-14T08:00:00-05:00'],
            ['Tijuana', 'Baja California', '2026-10-13T13:30:00Z', '2026-10-13T08:00:00-07:00'],
            ['Tijuana', 'Baja California', '2026-10-31T16:00:00Z', '2026-11-01T08:00:00-08:00'],
            ['Tijuana', 'Baja California', '2026-03-07T17:00:00Z', '2026-03-08T08:00:00-07:00'],
        ];
    }

    public function test_already_scheduled_work_is_not_advertised_as_a_second_run_today(): void
    {
        $this->assertSame('2026-10-14T08:00:00-06:00', app(DestinationLocalTime::class)
            ->nextCheck(CarbonImmutable::parse('2026-10-13T12:00:00Z'), 'America/Mexico_City', 8, true)->toIso8601String());
    }

    public function test_unknown_and_conflicting_locations_do_not_silently_use_a_foreign_calendar(): void
    {
        $clock = app(DestinationLocalTime::class);
        $this->assertNull($clock->timezone((object) ['country_code' => 'AE', 'city' => 'Dubai']));
        $this->assertNull($clock->timezone((object) ['country_code' => 'MX', 'city' => 'Unreviewed town']));
        $this->assertNull($clock->timezone((object) ['country_code' => 'MX', 'city' => 'Guadalajara', 'region' => 'Zacatecas']));
    }
}
