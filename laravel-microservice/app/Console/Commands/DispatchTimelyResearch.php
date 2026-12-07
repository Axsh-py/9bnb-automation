<?php

namespace App\Console\Commands;

use App\Domain\ContentGeneration\TimelyEditorials;
use App\Domain\LocalContentResearch\DailyTimelyResearch;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

final class DispatchTimelyResearch extends Command
{
    protected $signature = 'content:timely-research {--status : Read status without dispatching paid work}';

    protected $description = 'Research dated events and visitor news daily without changing the destination research cycle';

    public function handle(DailyTimelyResearch $research, TimelyEditorials $editorials): int
    {
        if ($this->option('status')) {
            $this->line(json_encode(['enabled' => $research->enabled(), 'timezone' => 'destination_local',
                'editorial_enabled' => $editorials->enabled(),
                'editorials' => Schema::hasTable('destination_timely_editorials') ? DB::table('destination_timely_editorials as e')
                    ->join('destination_timely_runs as r', 'r.id', '=', 'e.run_id')->join('destinations as d', 'd.id', '=', 'r.destination_id')
                    ->whereRaw('(`r`.`scheduled_date` = app_date((app_local_time(app_timestamp(?), (app_json_scalar_text(app_json_get(`r`.`scope`, \'timezone\')))))))', [CarbonImmutable::now()->toIso8601String()])->orderBy('e.id')
                    ->get(['d.city', 'e.id', 'e.status', 'e.attempts', 'e.reason', 'e.finished_at']) : [],
                'destination_ids' => config('timely_research.destination_ids'),
                'daily_hour' => config('timely_research.daily_hour'), 'source_limit_per_destination' => config('timely_research.source_limit'),
                'tasks' => Schema::hasTable('destination_timely_runs') ? DB::table('destination_timely_runs as r')
                    ->join('destinations as d', 'd.id', '=', 'r.destination_id')->join('destination_timely_tasks as t', 't.run_id', '=', 'r.id')
                    ->whereRaw('(`r`.`scheduled_date` = app_date((app_local_time(app_timestamp(?), (app_json_scalar_text(app_json_get(`r`.`scope`, \'timezone\')))))))', [CarbonImmutable::now()->toIso8601String()])->orderBy('t.id')
                    ->get(['d.city', DB::raw('app_json_scalar_text(app_json_get(`r`.`scope`, \'timezone\')) AS `timezone`'), 'r.scheduled_date', 't.id', 't.kind', 't.url', 't.status', 't.attempts', 't.reason', 't.finished_at']) : [],
            ], JSON_THROW_ON_ERROR | JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE));

            return self::SUCCESS;
        }
        $this->info('Dispatched '.$research->dispatch(CarbonImmutable::now()).' bounded event/news research tasks.');
        $this->info('Dispatched '.$editorials->dispatch(CarbonImmutable::now()).' verified journal section jobs.');

        return self::SUCCESS;
    }
}
