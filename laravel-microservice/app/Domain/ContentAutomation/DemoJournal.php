<?php

namespace App\Domain\ContentAutomation;

use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\ContentGeneration\EditorialEvidencePolicy;
use App\Domain\ContentGeneration\PropertyPreviewMedia;
use App\Domain\ContentGeneration\TimelyEditorials;
use App\Domain\LocalContentResearch\TimelyEventListing;
use App\Models\ContentDraft;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Database\Query\Builder;
use Illuminate\Pagination\LengthAwarePaginator;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;

final class DemoJournal
{
    public function __construct(private PropertyContentStatus $status, private PropertyPreviewMedia $media) {}

    public function listing(string $search = '', string $city = '', int $page = 1): LengthAwarePaginator
    {
        $query = $this->query();
        if ($city !== '') {
            $query->where('status_rows.destination_city', $city);
        }
        if ($search !== '') {
            $query->where(fn (Builder $query) => $query
                ->whereRaw('LOCATE(LOWER(?), LOWER(status_rows.title)) > 0', [$search])
                ->orWhereRaw('LOCATE(LOWER(?), LOWER(status_rows.destination_city)) > 0', [$search])
                ->orWhereRaw('LOCATE(LOWER(?), LOWER(story.title)) > 0', [$search]));
        }

        $stories = $query->orderByRaw('(`status_rows`.`draft_generated_at` IS NULL) ASC, `status_rows`.`draft_generated_at` DESC')->orderBy('status_rows.id')
            ->get()->map(fn (object $row) => $this->card($row))->all();
        // Reader-visible daily articles share the same collection, newest first, under the same filters.
        $articles = array_filter($this->articles(null, 100), fn (array $article) => ($city === '' || $article['city'] === $city)
            && ($search === '' || collect([$article['title'], $article['city'], $article['property_title']])
                ->contains(fn ($value) => mb_stripos((string) $value, $search) !== false)));
        $archive = array_filter($this->archive(), fn (array $entry) => ($city === '' || $entry['city'] === $city)
            && ($search === '' || collect([$entry['title'], $entry['city'], $entry['property_title']])
                ->contains(fn ($value) => mb_stripos((string) $value, $search) !== false)));
        $items = [...$stories, ...$articles, ...$archive];
        // Current stories and articles come first; archived pieces follow, newest first, and are never featured as the latest story.
        usort($items, fn (array $a, array $b) => isset($a['archive_kind']) <=> isset($b['archive_kind'])
            ?: ($b['updated_at'] !== null) <=> ($a['updated_at'] !== null) ?: strcmp((string) $b['updated_at'], (string) $a['updated_at']));
        $page = max(1, $page);

        return new LengthAwarePaginator(array_slice($items, ($page - 1) * 12, 12), count($items), 12, $page,
            ['path' => LengthAwarePaginator::resolveCurrentPath(), 'pageName' => 'page']);
    }

    /** Old snapshot links continue to resolve to the current property and its newest checked draft. */
    public function story(string $property): ?array
    {
        $identity = PropertySnapshot::query()->where('public_id', $property)
            ->where('source_system', config('property_ingestion.source_system'))->first();
        if ($identity === null) {
            return null;
        }
        $row = $this->query()->where('status_rows.source_property_id', $identity->source_property_id)->first();

        return $row === null ? null : $this->card($row);
    }

    /**
     * Daily topic articles a reader may see: editor-approved, semantically verified and free of current editorial holds.
     * Held, superseded or expired-event articles stay in the private studio only.
     *
     * @return list<array<string, mixed>>
     */
    public function articles(?string $sourcePropertyId = null, int $limit = 12): array
    {
        $rows = DB::table('content_drafts as d')->join('content_generation_requests as r', 'r.id', '=', 'd.request_id')
            ->join('content_article_topics as topic', 'topic.request_id', '=', 'd.request_id')
            ->joinSub(app(DailyPropertyArticles::class)->properties()->select(['p.id', 'p.public_id', 'p.title', 'p.images', 'p.source_property_id', 'p.source_system', 'd.city', 'd.region']), 'stay',
                fn ($join) => $join->on('stay.source_system', '=', 'topic.source_system')->on('stay.source_property_id', '=', 'topic.source_property_id'))
            ->where('r.request_kind', 'property_topic')
            // Only an editor's latest decision of approval puts a daily article on the demo website.
            ->whereRaw("(SELECT e.action FROM content_article_reviews e WHERE e.draft_id = d.id ORDER BY e.id DESC LIMIT 1) = 'approved'")
            ->whereExists(fn ($q) => $q->selectRaw('1')->from('content_semantic_candidates as c')->join('content_semantic_decisions as s', 's.candidate_id', '=', 'c.id')
                ->whereColumn('c.attempt_id', 'd.attempt_id')->where('c.purpose', 'generation')->where('s.verdict', 'passed'))
            ->when($sourcePropertyId !== null, fn ($q) => $q->where('stay.source_property_id', $sourcePropertyId))
            ->orderByDesc('d.created_at')->orderByDesc('d.id')->limit(100)
            ->get(['d.id', 'd.title', 'd.excerpt', 'd.word_count', 'd.created_at', 'topic.theme', 'stay.public_id', 'stay.title as property_title', 'stay.images', 'stay.city', 'stay.region']);
        $articles = [];
        foreach ($rows as $row) {
            if (EditorialEvidencePolicy::forDraft(ContentDraft::findOrFail($row->id)) !== []) {
                continue;
            }
            $images = is_string($row->images) ? json_decode($row->images, true, 64, JSON_THROW_ON_ERROR) : null;
            $articles[] = ['draft_id' => $row->id, 'available' => true, 'title' => $row->title, 'excerpt' => $row->excerpt,
                'category' => in_array($row->theme, ['upcoming_events', 'visitor_news', 'dated_events'], true) ? 'Events & news' : 'Local guide',
                'property' => $row->public_id, 'property_title' => $row->property_title, 'city' => $row->city, 'region' => $row->region,
                'image' => $this->media->hero($images), 'reading_minutes' => max(1, (int) ceil($row->word_count / 200)),
                'updated_at' => CarbonImmutable::parse($row->created_at)->toIso8601String(),
                'url' => route('studio.demo.article', ['draft' => $row->id], absolute: false)];
            if (count($articles) >= $limit) {
                break;
            }
        }

        return $articles;
    }

    /**
     * Real past content, shown with the date it was actually written: the latest ready "what's on" section per stay and local day,
     * and fact-checked daily articles whose only hold is that their event dates have passed. Nothing is backdated or rewritten.
     *
     * @return list<array<string, mixed>>
     */
    public function archive(): array
    {
        $stays = app(DailyPropertyArticles::class)->properties()->get(['p.public_id', 'p.title', 'p.images', 'p.source_system', 'p.source_property_id', 'd.city', 'd.region'])
            ->keyBy(fn ($stay) => $stay->source_system.'|'.$stay->source_property_id);
        $entries = [];
        $sections = DB::table('destination_timely_editorials as e')->join('destination_timely_runs as r', 'r.id', '=', 'e.run_id')
            ->join('property_snapshots as p', 'p.id', '=', 'e.property_snapshot_id')->where('e.status', 'ready')->whereNotNull('e.section')
            ->orderByDesc('e.id')->get(['e.id', 'e.section', 'e.evidence', 'e.finished_at', 'r.scheduled_date', 'p.source_system', 'p.source_property_id']);
        // A full edition for the same stay and day supersedes that day's short "what was on" section.
        $seen = Schema::hasTable('content_retrospective_articles')
            ? DB::table('content_retrospective_articles')->where('status', 'ready')->get(['source_system', 'source_property_id', 'edition_date'])
                ->mapWithKeys(fn ($row) => [$row->source_system.'|'.$row->source_property_id.'|'.$row->edition_date => true])->all()
            : [];
        foreach ($sections as $row) {
            $stay = $stays->get($row->source_system.'|'.$row->source_property_id);
            $key = $row->source_system.'|'.$row->source_property_id.'|'.$row->scheduled_date;
            if ($stay === null || isset($seen[$key])) {
                continue;
            }
            $seen[$key] = true;
            $section = json_decode($row->section, true, 16, JSON_THROW_ON_ERROR);
            $paragraphs = array_column($section['paragraphs'], 'text');
            $entries[] = $this->archiveCard($stay, 'section', $row->id, $section['heading'], Str::limit($paragraphs[0] ?? '', 220),
                str_word_count(implode(' ', $paragraphs)), $row->finished_at, $row->scheduled_date, 'Archive · What was on',
                ['paragraphs' => $paragraphs, 'sources' => collect(json_decode($row->evidence, true, 32, JSON_THROW_ON_ERROR))
                    ->unique('source_url')->map(fn ($item) => ['url' => $item['source_url'], 'label' => $item['name']])->values()->all()]);
        }
        $drafts = DB::table('content_drafts as d')->join('content_article_topics as t', 't.request_id', '=', 'd.request_id')
            ->join('content_article_days as day', 'day.id', '=', 't.day_id')
            ->whereExists(fn ($q) => $q->selectRaw('1')->from('content_semantic_candidates as c')->join('content_semantic_decisions as s', 's.candidate_id', '=', 'c.id')
                ->whereColumn('c.attempt_id', 'd.attempt_id')->where('c.purpose', 'generation')->where('s.verdict', 'passed'))
            ->orderByDesc('d.id')->get(['d.id', 'd.title', 'd.excerpt', 'd.word_count', 'd.created_at', 'day.scheduled_date', 't.source_system', 't.source_property_id']);
        foreach ($drafts as $row) {
            $stay = $stays->get($row->source_system.'|'.$row->source_property_id);
            $holds = array_values(array_unique(array_column(EditorialEvidencePolicy::forDraft(ContentDraft::findOrFail($row->id)), 'rule')));
            // Only an article that was clean when written and is held solely because its event dates have passed.
            if ($stay !== null && $holds === ['stale_timely_source']) {
                $entries[] = $this->archiveCard($stay, 'article', $row->id, $row->title, $row->excerpt, $row->word_count, $row->created_at,
                    $row->scheduled_date, 'Archive · Article', []);
            }
        }
        if (Schema::hasTable('content_retrospective_articles')) {
            foreach (DB::table('content_retrospective_articles')->where('status', 'ready')->orderByDesc('edition_date')->get() as $row) {
                $stay = $stays->get($row->source_system.'|'.$row->source_property_id);
                if ($stay === null) {
                    continue;
                }
                $entries[] = $this->archiveCard($stay, 'edition', $row->id, $row->title, $row->excerpt, $row->word_count, $row->created_at, $row->edition_date,
                    CarbonImmutable::parse($row->edition_date)->format('j M Y').' edition', [
                        'sections' => json_decode($row->sections, true, 16, JSON_THROW_ON_ERROR),
                        'sources' => collect(json_decode($row->evidence, true, 32, JSON_THROW_ON_ERROR))->unique('source_url')
                            ->map(fn ($item) => ['url' => $item['source_url'], 'label' => $item['name']])->values()->all()]);
            }
        }
        // Newest local day first; within a day, the most recently written piece first.
        usort($entries, fn (array $a, array $b) => strcmp($b['local_date'], $a['local_date']) ?: strcmp($b['updated_at'], $a['updated_at']));

        return $entries;
    }

    public function archiveEntry(string $kind, int $id): ?array
    {
        return collect($this->archive())->first(fn (array $entry) => $entry['archive_kind'] === $kind && $entry['archive_id'] === $id);
    }

    private function archiveCard(object $stay, string $kind, int $id, string $title, ?string $excerpt, int $words, string $writtenAt, string $localDate, string $category, array $content): array
    {
        $images = is_string($stay->images) ? json_decode($stay->images, true, 64, JSON_THROW_ON_ERROR) : null;

        return ['archive_kind' => $kind, 'archive_id' => $id, 'draft_id' => null, 'available' => true, 'title' => $title,
            'excerpt' => (string) $excerpt, 'category' => $category, 'property' => $stay->public_id, 'property_title' => $stay->title,
            'city' => $stay->city, 'region' => $stay->region, 'image' => $this->media->hero($images),
            'reading_minutes' => max(1, (int) ceil($words / 200)), 'updated_at' => CarbonImmutable::parse($writtenAt)->toIso8601String(),
            'local_date' => $localDate, 'content' => $content,
            'url' => route('studio.demo.archive', ['kind' => $kind, 'id' => $id], absolute: false)];
    }

    /** A reader-visible daily article, or null when it is unknown, held or no longer verified. */
    public function article(int $draftId): ?array
    {
        foreach ($this->articles(null, 100) as $article) {
            if ($article['draft_id'] === $draftId) {
                return $article;
            }
        }

        return null;
    }

    /**
     * Current verified events and news for all included stays, or one stay's destination.
     *
     * @return list<array<string, mixed>>
     */
    public function events(?string $property = null): array
    {
        $properties = app(DailyPropertyArticles::class)->properties()
            ->when($property !== null, fn ($q) => $q->where('p.public_id', $property))
            ->get(['p.title', 'p.destination_id']);

        return app(TimelyEventListing::class)->publicEvents($properties, CarbonImmutable::now());
    }

    public function destinations(): array
    {
        return $this->status->query()->select('destination_city')->distinct()->orderBy('destination_city')->pluck('destination_city')->all();
    }

    public function revision(?string $property = null): string
    {
        $state = $property === null
            ? $this->status->query()->reorder()->orderBy('id')->get(['status_rows.*'])->map(fn (object $row) => [
                $row->public_id, $row->draft_id, $row->facts_match, $row->semantic_status,
            ])->all()
            : $this->story($property);
        if ($property !== null && $state !== null) {
            $state['timely_section'] = app(TimelyEditorials::class)->forProperty($state['property']);
        }
        // New reader-visible articles and events also count as an update.
        $current = $property === null ? null : ($state['property'] ?? null);
        $source = $current === null ? null : PropertySnapshot::query()->where('public_id', $current)->value('source_property_id');
        $events = $current === null ? [] : $this->events($current);
        $state = ['story' => $state, 'articles' => $property !== null && $source === null ? [] : array_column($this->articles($source), 'draft_id'),
            'events' => array_map(fn (array $event) => [$event['group'], $event['status']], $events)];

        return hash('sha256', json_encode($state, JSON_THROW_ON_ERROR));
    }

    private function query(): Builder
    {
        return DB::query()->fromSub($this->status->query(), 'status_rows')
            ->join('property_snapshots as media', 'media.id', '=', 'status_rows.id')
            ->leftJoin('content_drafts as story', 'story.id', '=', 'status_rows.draft_id')
            ->select(['status_rows.public_id', 'status_rows.title', 'status_rows.destination_city', 'status_rows.destination_region',
                'status_rows.draft_id', 'status_rows.draft_word_count', 'status_rows.draft_generated_at', 'status_rows.facts_match',
                'status_rows.semantic_status', 'status_rows.local_guide_item_count', 'media.images', 'story.title as article_title', 'story.excerpt']);
    }

    /** Editorial allowlist only: no review notes, evidence payloads, tokens or job identifiers. */
    private function card(object $row): array
    {
        $available = $row->draft_id !== null && $row->facts_match && $row->semantic_status === 'passed';
        $images = is_string($row->images) ? json_decode($row->images, true, 64, JSON_THROW_ON_ERROR) : null;

        return [
            'property' => $row->public_id, 'property_title' => $row->title,
            'city' => $row->destination_city, 'region' => $row->destination_region,
            'available' => $available, 'draft_id' => $available ? $row->draft_id : null,
            'title' => $available ? $row->article_title : $row->title,
            'excerpt' => $available ? $row->excerpt : 'A new story for this stay is being prepared. Check back here for the latest version.',
            'image' => $this->media->hero($images),
            'reading_minutes' => $available ? max(1, (int) ceil($row->draft_word_count / 200)) : null,
            'updated_at' => $available ? CarbonImmutable::parse($row->draft_generated_at)->toIso8601String() : null,
            'category' => $available && $row->local_guide_item_count > 0 ? 'Local guide' : 'Stay notes',
            'url' => route('studio.demo.story', ['property' => $row->public_id], absolute: false),
        ];
    }
}
