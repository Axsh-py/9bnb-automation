<?php

namespace App\Console\Commands;

use App\Domain\ContentAutomation\SchedulerHealth;
use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\ContentGeneration\EditorialEvidencePolicy;
use App\Domain\ContentGeneration\TimelyEditorials;
use App\Domain\DestinationIntelligence\DestinationLocalTime;
use App\Domain\LocalContentResearch\DailyTimelyResearch;
use App\Models\ContentDraft;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;

final class ContentProductionAudit extends Command
{
    protected $signature = 'content:production-audit {--days=8 : Number of local calendar days, including today (1-31)}';

    protected $description = 'Read-only daily research, article and source-hold audit; never generates or retries work';

    public function handle(): int
    {
        $days = filter_var($this->option('days'), FILTER_VALIDATE_INT, ['options' => ['min_range' => 1, 'max_range' => 31]]);
        if ($days === false) {
            $this->error('Use --days between 1 and 31.');

            return self::INVALID;
        }
        $now = CarbonImmutable::now();
        $health = app(SchedulerHealth::class)->status();
        $enabled = ['articles' => app(DailyPropertyArticles::class)->enabled(), 'research' => app(DailyTimelyResearch::class)->enabled(),
            'editorials' => app(TimelyEditorials::class)->enabled()];
        $horizon = Artisan::call('horizon:status') === 0;
        $attention = $health['status'] !== 'healthy' || ! $horizon || in_array(false, $enabled, true);
        $properties = app(DailyPropertyArticles::class)->properties()->orderBy('p.id')->get(['p.*', 'd.city', 'd.region', 'd.country_code']);
        $rows = [];
        foreach ($properties as $property) {
            $timezone = app(DestinationLocalTime::class)->timezone($property);
            if ($timezone === null) {
                $rows[] = ['property_id' => $property->id, 'title' => $property->title, 'status' => 'unverified_timezone'];
                $attention = true;

                continue;
            }
            $localNow = $now->setTimezone($timezone);
            $firstSeen = DB::table('property_snapshots')->where('source_system', $property->source_system)
                ->where('source_property_id', $property->source_property_id)->min('created_at');
            $calendar = [];
            for ($offset = $days - 1; $offset >= 0; $offset--) {
                $date = $localNow->subDays($offset)->toDateString();
                $day = DB::table('content_article_days')->where('source_system', $property->source_system)
                    ->where('source_property_id', $property->source_property_id)->where('scheduled_date', $date)->first();
                $notYetDue = $date === $localNow->toDateString() && $localNow->hour < config('property_articles.daily_hour');
                $notPresent = $firstSeen && CarbonImmutable::parse($firstSeen)->setTimezone($timezone)->toDateString() > $date;
                $status = $day?->status ?? ($notPresent ? 'before_property_record' : ($notYetDue ? 'not_due' : 'no_record'));
                $drafts = $day?->request_id ? ContentDraft::with('sections')->where('request_id', $day->request_id)->get() : collect();
                $evaluation = $day?->request_id ? DB::table('content_generation_evaluations')->where('request_id', $day->request_id)->first(['status', 'reason_code']) : null;
                $articles = $drafts->map(fn ($draft) => ['id' => $draft->id, 'title' => $draft->title, 'created_at' => $draft->created_at,
                    'word_count' => $draft->word_count, 'publication_status' => $draft->publication_status,
                    'editorial_holds' => EditorialEvidencePolicy::forDraft($draft)])->all();
                $run = DB::table('destination_timely_runs')->where('destination_id', $property->destination_id)->where('scheduled_date', $date)->orderByDesc('revision')->first();
                $tasks = $run ? DB::table('destination_timely_tasks')->where('run_id', $run->id)->get(['kind', 'status', 'reason', 'attempts']) : collect();
                $editorial = $run ? DB::table('destination_timely_editorials')->where('run_id', $run->id)->orderByDesc('id')->first(['status', 'reason', 'attempts']) : null;
                $attention = $attention || $status === 'no_record' || $tasks->contains('status', 'failed')
                    || (! $notPresent && ($date < $localNow->toDateString() || $localNow->hour >= config('timely_research.daily_hour')) && ($run === null || $tasks->isEmpty()))
                    || $editorial?->status === 'failed' || $evaluation?->status === 'exhausted' || collect($articles)->contains(fn ($a) => $a['editorial_holds'] !== []);
                $calendar[] = ['date' => $date, 'article_check' => $status, 'reason' => $day?->reason, 'generation' => $evaluation,
                    'articles' => $articles, 'research_run_id' => $run?->id, 'research_tasks' => $tasks, 'timely_editorial' => $editorial];
            }
            $rows[] = ['property_id' => $property->id, 'title' => $property->title, 'city' => $property->city, 'timezone' => $timezone, 'days' => $calendar];
        }
        $failedJobs = DB::table('failed_jobs')->count();
        $attention = $attention || $failedJobs > 0 || $properties->isEmpty();
        $this->line(json_encode(['observed_at' => $now->toIso8601String(), 'read_only' => true,
            'status' => $attention ? 'needs_attention' : 'observed_checks_clear', 'scheduler' => $health, 'horizon_running' => $horizon,
            'enabled' => $enabled, 'failed_queue_jobs' => $failedJobs, 'publishing' => 'not_implemented_drafts_only',
            'note' => 'Missing records are not backfilled. A clean snapshot does not prove uninterrupted uptime or guarantee source correctness.',
            'properties' => $rows], JSON_THROW_ON_ERROR | JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES));

        return $attention ? self::FAILURE : self::SUCCESS;
    }
}
