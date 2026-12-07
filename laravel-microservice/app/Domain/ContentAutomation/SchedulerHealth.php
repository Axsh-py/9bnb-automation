<?php

namespace App\Domain\ContentAutomation;

use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Cache;
use RuntimeException;
use Throwable;

final class SchedulerHealth
{
    public const CACHE_KEY = 'content-automation:scheduler-heartbeat';

    /** Only the scheduled callback records a heartbeat; status reads never refresh it. */
    public function record(): void
    {
        $now = CarbonImmutable::now('UTC');
        Cache::put(self::CACHE_KEY, $now->getTimestamp(), $now->addDay());
        $path = config('content_automation.heartbeat_file');
        if (is_string($path) && $path !== '' && file_put_contents($path, (string) $now->getTimestamp(), LOCK_EX) === false) {
            throw new RuntimeException('Scheduler heartbeat file could not be written.');
        }
    }

    public function status(): array
    {
        try {
            $timestamp = Cache::get(self::CACHE_KEY);
        } catch (Throwable) {
            return ['status' => 'unavailable', 'last_seen_at' => null, 'age_seconds' => null];
        }
        // Redis returns unencoded numeric cache values as strings.
        if (is_string($timestamp) && preg_match('/^[1-9][0-9]{0,10}$/D', $timestamp)) {
            $timestamp = filter_var($timestamp, FILTER_VALIDATE_INT);
        }
        $now = CarbonImmutable::now('UTC');
        if (! is_int($timestamp) || $timestamp <= 0 || $timestamp > $now->getTimestamp() + 5) {
            return ['status' => 'missing', 'last_seen_at' => null, 'age_seconds' => null];
        }
        $age = max(0, $now->getTimestamp() - $timestamp);

        return ['status' => $age <= 180 ? 'healthy' : 'stale',
            'last_seen_at' => CarbonImmutable::createFromTimestamp($timestamp)->toIso8601String(),
            'age_seconds' => $age];
    }
}
