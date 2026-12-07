<?php

namespace App\Http\Controllers;

use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\ContentGeneration\TimelyEditorials;
use App\Domain\DestinationIntelligence\DestinationLocalTime;
use App\Domain\LocalContentResearch\DailyTimelyResearch;
use App\Domain\LocalContentResearch\TimelyEventListing;
use App\Domain\LocalContentResearch\TimelySourceRegistry;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

final class TimelyResearchController extends Controller
{
    public function index(Request $request)
    {
        $filters = $request->validate(['property' => ['nullable', 'uuid']]);
        $properties = app(DailyPropertyArticles::class)->properties()->orderBy('p.title')
            ->get(['p.id', 'p.public_id', 'p.title', 'p.destination_id', 'p.city']);
        $selected = empty($filters['property']) ? $properties : $properties->where('public_id', $filters['property']);
        abort_if(! empty($filters['property']) && $selected->isEmpty(), 404);
        $ids = $selected->pluck('destination_id')->unique();
        $migrated = Schema::hasColumn('destination_timely_runs', 'revision');
        $enabled = app(DailyTimelyResearch::class)->enabled();
        $now = CarbonImmutable::now();
        $events = app(TimelyEventListing::class)->events($selected, $now);
        $history = app(TimelyEventListing::class)->history($selected, $now);
        $tasks = $migrated ? DB::table('destination_timely_tasks as t')->join('destination_timely_runs as r', 'r.id', '=', 't.run_id')
            ->join('destinations as d', 'd.id', '=', 'r.destination_id')->whereIn('r.destination_id', $ids)
            ->whereRaw('(`r`.`scheduled_date` = app_date((app_local_time(app_timestamp(?), (app_json_scalar_text(app_json_get(`r`.`scope`, \'timezone\')))))))', [$now->toIso8601String()])
            ->orderBy('d.city')->orderBy('t.id')->get(['d.city', 't.kind', 't.url', 't.status', 't.reason', 't.attempts']) : collect();
        $unconfigured = DB::table('destinations')->whereIn('id', $ids)->get()->filter(fn ($d) => app(TimelySourceRegistry::class)->forDestination($d) === null)->pluck('city')->values();
        $coverage = $selected->map(function ($property) use ($migrated, $enabled, $now): array {
            $destination = DB::table('destinations')->where('id', $property->destination_id)->first();
            $scope = $destination ? app(TimelySourceRegistry::class)->forDestination($destination) : null;
            $timezone = $scope['timezone'] ?? 'UTC';
            $today = $now->setTimezone($timezone)->toDateString();
            $run = $migrated ? DB::table('destination_timely_runs')->where('destination_id', $property->destination_id)->orderByDesc('id')->first() : null;
            $current = $run && $scope == json_decode($run->scope, true, 32, JSON_THROW_ON_ERROR);
            $runTasks = $run ? DB::table('destination_timely_tasks')->where('run_id', $run->id)->get() : collect();
            $lastCheck = $run ? DB::table('destination_timely_checks')->whereIn('task_id', $runTasks->pluck('id'))->max('checked_at') : null;
            $items = $migrated && $current ? json_decode(DB::selectOne('SELECT `timely_article_catalogue`(?, app_timestamp(?)) AS `items`', [$property->id, $now->toIso8601String()])->items, true, 32, JSON_THROW_ON_ERROR) : [];
            $count = count(array_unique(array_column($items, 'identity_key')));
            $next = app(DestinationLocalTime::class)->nextCheck($now, $timezone, (int) config('timely_research.daily_hour'), $current && $run->scheduled_date >= $today);
            $section = $migrated && app(TimelyEditorials::class)->enabled() ? app(TimelyEditorials::class)->forProperty($property->public_id) : null;
            $editorial = $current ? DB::table('destination_timely_editorials')->where('run_id', $run->id)
                ->where('policy_hash', TimelyEditorials::policyHash())->orderByDesc('id')->first() : null;
            $active = $runTasks->whereIn('status', ['pending', 'running'])->isNotEmpty();
            $retry = $runTasks->where('status', 'pending')->whereNotNull('retry_at')->min('retry_at');
            $waitingRetry = $retry !== null && $runTasks->where('status', 'running')->isEmpty()
                && $runTasks->where('status', 'pending')->whereNull('retry_at')->isEmpty();

            return ['property' => $property->title, 'public_id' => $property->public_id, 'city' => $property->city,
                'scheduled_date' => $current ? $run->scheduled_date : null, 'timezone' => $timezone,
                'last_checked_at' => $lastCheck ? CarbonImmutable::parse($lastCheck)->setTimezone($timezone)->format('j M Y, H:i') : null,
                'verified_items_this_week' => $count, 'section_ready' => $section !== null,
                'next_source_retry' => $retry ? CarbonImmutable::parse($retry)->setTimezone($timezone)->format('j M Y, H:i').' '.$timezone : null,
                'status' => match (true) {
                    $scope === null => 'Official source setup needed',
                    ! $enabled => 'Daily research off',
                    ! $current || $run->scheduled_date !== $today => 'Awaiting today\'s check',
                    $waitingRetry => 'Source unavailable — automatic retry scheduled',
                    $active => 'Research / source verification in progress',
                    $count > 0 && $section !== null => 'Verified blog section ready',
                    $editorial?->status === 'failed' => 'Blog wording checks did not pass — held until the next daily run',
                    $count > 0 => 'Facts verified — section awaiting checks',
                    $runTasks->where('status', 'failed')->isNotEmpty() => 'No eligible facts yet — some sources need attention',
                    default => 'Check complete — no sufficiently verified current items',
                }, 'next_daily_check' => $enabled && $scope ? $next->format('j M Y, H:i').' '.$timezone : null];
        })->values();
        if ($request->expectsJson()) {
            return response()->json(compact('enabled', 'events', 'history', 'tasks', 'unconfigured', 'coverage'));
        }

        return response()->view('content-studio.events', compact('enabled', 'events', 'history', 'tasks', 'properties', 'filters', 'unconfigured', 'coverage'));
    }
}
