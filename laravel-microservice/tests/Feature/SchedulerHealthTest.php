<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\SchedulerHealth;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Cache;
use Tests\TestCase;

class SchedulerHealthTest extends TestCase
{
    public function test_reads_never_create_a_scheduler_heartbeat(): void
    {
        Cache::forget(SchedulerHealth::CACHE_KEY);
        $this->assertSame('missing', app(SchedulerHealth::class)->status()['status']);
        $this->assertNull(Cache::get(SchedulerHealth::CACHE_KEY));
    }

    public function test_scheduler_becomes_stale_even_while_status_is_read(): void
    {
        $this->travelTo(CarbonImmutable::parse('2026-10-08T12:00:00Z'));
        config(['content_automation.heartbeat_file' => null]);
        $health = app(SchedulerHealth::class);
        $health->record();
        $this->assertSame('healthy', $health->status()['status']);
        $this->travel(181)->seconds();
        $this->assertSame('stale', $health->status()['status']);
        $this->assertSame(181, $health->status()['age_seconds']);
        $this->assertSame(1791460800, Cache::get(SchedulerHealth::CACHE_KEY));
    }

    public function test_cache_failure_does_not_report_healthy_or_leak_connection_details(): void
    {
        Cache::shouldReceive('get')->once()->with(SchedulerHealth::CACHE_KEY)->andThrow(new \RuntimeException('private connection data'));
        $this->assertSame(['status' => 'unavailable', 'last_seen_at' => null, 'age_seconds' => null], app(SchedulerHealth::class)->status());
    }

    public function test_redis_numeric_string_reports_actual_health_without_refreshing_the_heartbeat(): void
    {
        $this->travelTo(CarbonImmutable::parse('2026-10-08T12:00:45Z'));
        Cache::put(SchedulerHealth::CACHE_KEY, '1791460800', 3600);
        $health = app(SchedulerHealth::class);
        $this->assertSame(['status' => 'healthy', 'last_seen_at' => '2026-10-08T12:00:00+00:00', 'age_seconds' => 45], $health->status());
        $this->travel(136)->seconds();
        $this->assertSame('stale', $health->status()['status']);
        $this->assertSame('1791460800', Cache::get(SchedulerHealth::CACHE_KEY));
    }

    public function test_malformed_or_future_timestamps_never_report_a_healthy_scheduler(): void
    {
        $this->travelTo(CarbonImmutable::parse('2026-10-08T12:00:00Z'));
        foreach (['1791460800junk', '1791460800.1', '1791460900', str_repeat('9', 30), -1, true, []] as $value) {
            Cache::put(SchedulerHealth::CACHE_KEY, $value, 3600);
            $this->assertSame('missing', app(SchedulerHealth::class)->status()['status']);
        }
    }
}
