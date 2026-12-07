<?php

namespace App\Console\Commands;

use App\Domain\ContentGeneration\ArticleOptionAdvisor;
use App\Domain\ContentGeneration\DailyPropertyArticles;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

final class DispatchDailyPropertyArticles extends Command
{
    protected $signature = 'content:daily-articles {--status : Read status without scheduling any work}';

    protected $description = 'Plan distinct daily property articles from verified evidence, independently of destination research cadence';

    public function handle(DailyPropertyArticles $articles): int
    {
        if ($this->option('status')) {
            $migrated = Schema::hasTable('content_article_days');
            $this->line(json_encode(['enabled' => $articles->enabled(), 'timezone' => 'destination_local',
                'daily_hour' => config('property_articles.daily_hour'), 'per_property_daily_limit' => 1,
                'global_daily_limit' => config('property_articles.daily_limit'), 'migrated' => $migrated,
                'today' => $migrated ? DB::table('content_article_days as day')->leftJoin('content_generation_evaluations as e', 'e.request_id', '=', 'day.request_id')
                    ->leftJoin('content_drafts as draft', 'draft.request_id', '=', 'day.request_id')
                    ->join('property_snapshots as p', 'p.id', '=', 'day.property_snapshot_id')
                    ->whereRaw('(`day`.`scheduled_date` = app_date((app_local_time(app_timestamp(?), `day`.`timezone`))))', [CarbonImmutable::now()->toIso8601String()])
                    ->orderBy('day.id')->get(['p.title as property', 'day.scheduled_date', 'day.timezone', 'day.status', 'day.reason', 'day.checked_at',
                        'day.next_check_at', 'e.status as generation_status', 'e.reason_code', 'e.retry_at', 'e.failure_count', 'draft.id as draft_id', 'draft.title', 'draft.created_at', 'draft.word_count']) : [],
            ], JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR));

            return self::SUCCESS;
        }
        $this->info('Reserved '.$articles->dispatch(CarbonImmutable::now()).' daily property article requests.');
        $this->info('Dispatched '.app(ArticleOptionAdvisor::class)->dispatch(CarbonImmutable::now()).' topic option advice requests.');

        return self::SUCCESS;
    }
}
