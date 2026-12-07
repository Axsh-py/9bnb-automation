<?php

namespace App\Domain\ContentAutomation;

use App\Domain\ContentGeneration\ArticleOptionAdvisor;
use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\ContentGeneration\EditorialEvidencePolicy;
use App\Domain\ContentGeneration\PropertyArticleTopicPlanner;
use App\Domain\ContentGeneration\PublicContentArticle;
use App\Domain\DestinationIntelligence\DestinationLocalTime;
use App\Models\ContentDraft;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/** Read-only per-property view of daily research, articles and editorials; never schedules or retries work. */
final class PropertyDailyActivity
{
    /**
     * @return array{included:bool,timezone:?string,local_now:?string,schedule:?array,today:?array,days:array}
     */
    public function forSnapshot(int $snapshotId, int $days = 8, ?CarbonImmutable $now = null): array
    {
        $now ??= CarbonImmutable::now();
        $property = app(DailyPropertyArticles::class)->properties()->where('p.id', $snapshotId)->first(['p.*', 'd.city', 'd.region', 'd.country_code']);
        $timezone = $property ? app(DestinationLocalTime::class)->timezone($property) : null;
        if ($property === null || $timezone === null || ! Schema::hasTable('content_article_days')) {
            return ['included' => false, 'timezone' => $timezone, 'local_now' => null, 'schedule' => null, 'today' => null, 'days' => []];
        }
        $localNow = $now->setTimezone($timezone);
        $calendar = [];
        for ($offset = 0; $offset < max(1, min(31, $days)); $offset++) {
            $calendar[] = $this->day($property, $localNow->subDays($offset)->toDateString(), $localNow);
        }
        $today = $calendar[0];
        $local = app(DestinationLocalTime::class);
        $researchHour = (int) config('timely_research.daily_hour');
        $articleHour = (int) config('property_articles.daily_hour');
        $articleDue = $today['article_status'] === 'not_due' ? $local->nextCheck($now, $timezone, $articleHour)
            : ($today['article_requested'] ? $local->nextCheck($now, $timezone, $articleHour, true)
                : ($today['next_check_at'] !== null ? CarbonImmutable::parse($today['next_check_at']) : $now));
        $selection = app(PropertyArticleTopicPlanner::class)->select($property, $now);

        return [
            'included' => true,
            'timezone' => $timezone,
            'local_now' => $localNow->toIso8601String(),
            'schedule' => [
                'research_hour' => $researchHour,
                'article_hour' => $articleHour,
                'next_research_at' => $local->nextCheck($now, $timezone, $researchHour, $today['research'] !== null)->utc()->toIso8601String(),
                'next_article_check_at' => $articleDue->utc()->toIso8601String(),
            ],
            'today' => ['planner_reason' => $selection['reason'], 'planned_theme' => $selection['topic']['brief']['theme'] ?? null],
            'days' => $calendar,
        ];
    }

    /** Cheap listing summary: today's saved record only, without evaluating evidence. */
    public function todayStatus(int $snapshotId, ?CarbonImmutable $now = null): ?array
    {
        $now ??= CarbonImmutable::now();
        $property = app(DailyPropertyArticles::class)->properties()->where('p.id', $snapshotId)->first(['p.*', 'd.city', 'd.region', 'd.country_code']);
        $timezone = $property ? app(DestinationLocalTime::class)->timezone($property) : null;
        if ($property === null || $timezone === null || ! Schema::hasTable('content_article_days')) {
            return null;
        }
        $date = $now->setTimezone($timezone)->toDateString();
        $day = DB::table('content_article_days')->where('source_system', $property->source_system)
            ->where('source_property_id', $property->source_property_id)->where('scheduled_date', $date)->first(['status', 'reason', 'request_id']);

        return ['date' => $date, 'status' => $day?->status ?? 'not_checked', 'reason' => $day?->reason,
            'draft_id' => $day?->request_id ? DB::table('content_drafts')->where('request_id', $day->request_id)->value('id') : null];
    }

    private function day(object $property, string $date, CarbonImmutable $localNow): array
    {
        $day = DB::table('content_article_days')->where('source_system', $property->source_system)
            ->where('source_property_id', $property->source_property_id)->where('scheduled_date', $date)->first();
        $firstSeen = DB::table('property_snapshots')->where('source_system', $property->source_system)
            ->where('source_property_id', $property->source_property_id)->min('created_at');
        $isToday = $date === $localNow->toDateString();
        $status = $day?->status ?? match (true) {
            $firstSeen !== null && CarbonImmutable::parse($firstSeen)->setTimezone($localNow->timezone)->toDateString() > $date => 'before_property_record',
            $isToday && $localNow->hour < (int) config('property_articles.daily_hour') => 'not_due',
            default => 'no_record',
        };
        $evaluation = $day?->request_id ? DB::table('content_generation_evaluations')->where('request_id', $day->request_id)->first(['status', 'reason_code']) : null;
        $topic = $day?->request_id ? DB::table('content_article_topics')->where('request_id', $day->request_id)->first(['theme', 'brief']) : null;
        $articles = $day?->request_id ? ContentDraft::where('request_id', $day->request_id)->orderBy('id')->get()->map(function (ContentDraft $draft) {
            $holds = array_values(array_unique(array_column(EditorialEvidencePolicy::forDraft($draft), 'rule')));
            $checked = DB::table('content_semantic_candidates as c')->join('content_semantic_decisions as s', 's.candidate_id', '=', 'c.id')
                ->where('c.attempt_id', $draft->attempt_id)->where('c.purpose', 'generation')->where('s.verdict', 'passed')->exists();
            $decision = Schema::hasTable('content_article_reviews') ? ReviewDailyArticle::decision($draft->id) : null;

            return ['id' => $draft->id, 'title' => $draft->title, 'word_count' => $draft->word_count, 'publication_status' => $draft->publication_status,
                'created_at' => $draft->created_at?->utc()->toIso8601String(), 'holds' => $holds,
                'fact_check' => $checked ? 'passed' : 'not_passed',
                'sources' => array_map(fn (array $source) => ['label' => $source['label'], 'url' => $source['url']], app(PublicContentArticle::class)->forDraft($draft)['sources']),
                'review_status' => $decision ?? 'awaiting_review', 'can_approve' => $checked && $holds === [] && $decision !== 'approved'];
        })->all() : [];
        $options = $day !== null && Schema::hasTable('content_article_options')
            ? DB::table('content_article_options')->where('day_id', $day->id)->orderBy('position')->orderBy('id')->get()
                ->map(function (object $option) use ($day, $isToday, $localNow) {
                    $explanation = json_decode($option->explanation, true, 32, JSON_THROW_ON_ERROR);

                    return ['id' => $option->id, 'position' => $option->position, 'theme' => $option->theme,
                        'title' => $option->title_hint, 'status' => $option->status, 'explanation' => $explanation,
                        'insights' => $this->insights($explanation, $option->theme, $localNow),
                        'chosen_at' => $option->chosen_at ? CarbonImmutable::parse($option->chosen_at)->utc()->toIso8601String() : null,
                        'can_choose' => $isToday && $option->status === 'proposed' && $day->request_id === null];
                })->all()
            : [];
        $advice = $day !== null && $options !== [] ? app(ArticleOptionAdvisor::class)->forDay($day->id) : null;

        return [
            'date' => $date,
            'is_today' => $isToday,
            'article_status' => $status,
            'article_reason' => $day?->reason,
            'article_requested' => $day?->request_id !== null,
            'next_check_at' => $day?->next_check_at ? CarbonImmutable::parse($day->next_check_at)->utc()->toIso8601String() : null,
            'topic' => $topic ? ['theme' => $topic->theme, 'title_hint' => json_decode($topic->brief, true, 32, JSON_THROW_ON_ERROR)['title_hint'] ?? null] : null,
            'generation' => $evaluation ? ['status' => $evaluation->status, 'reason' => $evaluation->reason_code] : null,
            'articles' => $articles,
            'options' => $options,
            'advice' => $advice,
            'research' => $this->research($property, $date),
        ];
    }

    /**
     * Plain facts that help an editor compare options, computed from the stored verified evidence only.
     *
     * @return array{verified_hours_ago:?int,timing:?string,sources:int,official_sources:int,length:string}
     */
    private function insights(array $explanation, string $theme, CarbonImmutable $localNow): array
    {
        $items = $explanation['items'] ?? [];
        $checked = array_filter(array_column($items, 'checked_at'));
        $today = $localNow->toDateString();
        $events = array_values(array_filter($items, fn (array $item) => $item['kind'] === 'event' && $item['starts_on'] && $item['ends_on']));
        $news = array_filter(array_column(array_filter($items, fn (array $item) => $item['kind'] === 'news'), 'published_on'));
        $timing = null;
        if ($events !== []) {
            $start = min(array_column($events, 'starts_on'));
            $end = max(array_column($events, 'ends_on'));
            $days = (int) CarbonImmutable::parse($today)->diffInDays(CarbonImmutable::parse($start), false);
            $timing = match (true) {
                $end < $today => 'The event dates have passed',
                $start <= $today => 'Happening now, until '.CarbonImmutable::parse($end)->format('j M Y'),
                default => 'Starts in '.$days.' '.($days === 1 ? 'day' : 'days').' ('.CarbonImmutable::parse($start)->format('j M Y').')',
            };
        } elseif ($news !== []) {
            $timing = 'Latest publication '.CarbonImmutable::parse(max($news))->format('j M Y');
        }
        $urls = array_unique(array_filter(array_column($items, 'source_url')));
        $official = array_unique(array_filter(array_map(fn (array $item) => $item['primary_source'] ? $item['source_url'] : null, $items)));

        return ['verified_hours_ago' => $checked === [] ? null : (int) floor(CarbonImmutable::parse(min($checked))->diffInMinutes($localNow, true) / 60),
            'timing' => $timing, 'sources' => count($urls), 'official_sources' => count($official),
            'length' => in_array($theme, ['upcoming_events', 'visitor_news', 'dated_events'], true)
                ? 'Short, factual timely article' : 'Longer evergreen guide (aims for 400–650 words)'];
    }

    private function research(object $property, string $date): ?array
    {
        $run = DB::table('destination_timely_runs')->where('destination_id', $property->destination_id)
            ->where('scheduled_date', $date)->orderByDesc('revision')->first(['id']);
        if ($run === null) {
            return null;
        }
        $tasks = DB::table('destination_timely_tasks')->where('run_id', $run->id)->orderBy('id')->get(['id', 'kind', 'url', 'status', 'reason', 'attempts']);
        $items = [];
        foreach (DB::table('destination_timely_checks')->whereIn('task_id', $tasks->pluck('id'))->where('status', 'verified')->orderBy('id')->get(['source_url', 'source_title', 'items']) as $check) {
            foreach (json_decode($check->items, true, 32, JSON_THROW_ON_ERROR) as $item) {
                $items[] = ['kind' => $item['kind'] ?? null, 'name' => $item['name'] ?? null, 'status' => $item['status'] ?? null,
                    'starts_on' => $item['starts_on'] ?? null, 'ends_on' => $item['ends_on'] ?? null, 'published_on' => $item['published_on'] ?? null,
                    'venue' => $item['venue'] ?? null, 'source_url' => $check->source_url, 'source_title' => $check->source_title];
            }
        }
        $snapshots = DB::table('property_snapshots')->where('source_system', $property->source_system)
            ->where('source_property_id', $property->source_property_id)->pluck('id');
        $editorial = DB::table('destination_timely_editorials')->where('run_id', $run->id)->whereIn('property_snapshot_id', $snapshots)
            ->orderByDesc('id')->first(['status', 'reason', 'section']);

        return [
            'run_id' => $run->id,
            'tasks' => $tasks->map(fn ($task) => ['kind' => $task->kind, 'url' => $task->url ?: null, 'status' => $task->status,
                'reason' => $task->reason, 'attempts' => $task->attempts])->all(),
            'items' => $items,
            'editorial' => $editorial ? ['status' => $editorial->status, 'reason' => $editorial->reason,
                'section' => $editorial->section ? json_decode($editorial->section, true, 32, JSON_THROW_ON_ERROR) : null] : null,
        ];
    }
}
