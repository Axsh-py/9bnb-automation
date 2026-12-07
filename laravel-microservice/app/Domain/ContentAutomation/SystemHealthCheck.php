<?php

namespace App\Domain\ContentAutomation;

use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\DestinationIntelligence\DestinationLocalTime;
use App\Domain\LocalContentResearch\DailyTimelyResearch;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Laravel\Horizon\Contracts\MasterSupervisorRepository;
use Throwable;

/**
 * Read-only self-check shown to the editor: is the automation running today, and what needs attention.
 * It never schedules, retries or pays for anything.
 */
final class SystemHealthCheck
{
    /**
     * @return array{status:string,checked_at:string,issues:list<string>,cities:list<array<string,mixed>>}
     */
    public function handle(CarbonImmutable $now): array
    {
        $issues = [];
        $scheduler = app(SchedulerHealth::class)->status();
        if ($scheduler['status'] !== 'healthy') {
            $issues[] = 'The scheduler is not running, so no research or articles are being started. Check that Docker Desktop is running on this computer.';
        }
        try {
            $horizon = collect(app(MasterSupervisorRepository::class)->all())->contains(fn ($master) => ($master->status ?? null) === 'running');
        } catch (Throwable) {
            $horizon = false;
        }
        if (! $horizon) {
            $issues[] = 'The background workers (Horizon) are not running, so research and writing jobs wait in the queue.';
        }
        $failed = DB::table('failed_jobs')->where('failed_at', '>=', $now->subDay())->count();
        if ($failed > 0) {
            $issues[] = $failed.' background job(s) failed in the last 24 hours.';
        }
        $researchHour = (int) config('timely_research.daily_hour');
        $cities = [];
        $research = app(DailyTimelyResearch::class)->enabled();
        $destinations = app(DailyPropertyArticles::class)->properties()->select(['d.id', 'd.city', 'd.region', 'd.country_code'])->distinct()->get();
        foreach ($destinations as $destination) {
            $timezone = app(DestinationLocalTime::class)->timezone($destination);
            if ($timezone === null) {
                continue;
            }
            $local = $now->setTimezone($timezone);
            $tasks = DB::table('destination_timely_tasks as t')->join('destination_timely_runs as r', 'r.id', '=', 't.run_id')
                ->where('r.destination_id', $destination->id)->where('r.scheduled_date', $local->toDateString())->get(['t.status', 't.reason']);
            $status = match (true) {
                $local->hour < $researchHour => 'not_due',
                $tasks->isEmpty() => $local->hour >= $researchHour + 1 ? 'missing' : 'starting',
                $tasks->whereIn('status', ['pending', 'running'])->isNotEmpty() => 'running',
                default => 'done',
            };
            if ($research && $status === 'missing') {
                $issues[] = 'Today\'s events & news research has not started for '.$destination->city.' although it was due at '.sprintf('%02d:00', $researchHour).' local time.';
            }
            $auth = $tasks->filter(fn ($task) => in_array($task->reason, ['timely_provider_http_401', 'timely_provider_http_403'], true))->count();
            if ($auth > 0) {
                $issues[] = 'The AI provider rejected the API key during '.$destination->city.' research today. Replace the key in the backend settings.';
            }
            $cities[] = ['city' => $destination->city, 'timezone' => $timezone, 'local_time' => $local->format('H:i'), 'research' => $status,
                'completed' => $tasks->where('status', 'completed')->count(), 'failed' => $tasks->where('status', 'failed')->count(),
                'open' => $tasks->whereIn('status', ['pending', 'running'])->count()];
        }
        usort($cities, fn ($a, $b) => strcmp($a['city'], $b['city']));

        return ['status' => $issues === [] ? 'ok' : 'attention', 'checked_at' => $now->utc()->toIso8601String(),
            'issues' => array_values(array_unique($issues)), 'cities' => $cities];
    }
}
