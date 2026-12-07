<?php

namespace App\Domain\ContentGeneration;

use App\Domain\DestinationIntelligence\DestinationLocalTime;
use App\Models\ContentGenerationRequest;
use Carbon\CarbonImmutable;
use Illuminate\Database\Query\Builder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

final class DailyPropertyArticles
{
    public function enabled(): bool
    {
        return config('property_articles.enabled') && config('content_generation.enabled')
            && config('content_generation.scope') === 'full' && ! config('destination_research.maintenance')
            && Schema::hasTable('content_article_topics');
    }

    public function properties(): Builder
    {
        return DB::table('property_snapshots as p')->join('destinations as d', 'd.id', '=', 'p.destination_id')
            ->where('p.is_current', true)->where('p.property_status', 'listed')->where('d.status', 'active')
            ->where('p.source_system', config('property_ingestion.source_system'))
            ->whereRaw('LOCATE(?, p.source_property_id) = 0', ['__demo'])->where('d.canonical_key', 'not like', 'mx/demo/%');
    }

    /** Reserve today's work only. An outage never creates a paid backfill burst. */
    public function dispatch(CarbonImmutable $now): int
    {
        if (! $this->enabled()) {
            return 0;
        }
        $properties = $this->properties()
            ->orderByRaw('(SELECT max(t.created_at) FROM content_article_topics t WHERE t.source_system=p.source_system AND t.source_property_id=p.source_property_id) ASC')
            ->orderBy('p.id')->select(['p.id', 'p.source_system', 'p.source_property_id', 'd.city', 'd.region', 'd.country_code'])->lazy(100);
        $count = 0;
        $checked = 0;
        foreach ($properties as $property) {
            $timezone = app(DestinationLocalTime::class)->timezone($property);
            if ($timezone === null || $now->setTimezone($timezone)->hour < config('property_articles.daily_hour')) {
                continue;
            }
            $date = $now->setTimezone($timezone)->toDateString();
            $blocked = DB::table('content_article_days')->where('source_system', $property->source_system)->where('source_property_id', $property->source_property_id)
                ->where(fn ($q) => $q->where('scheduled_date', '>', $date)->orWhere(fn ($q) => $q->where('scheduled_date', $date)
                    ->where(fn ($q) => $q->whereNotNull('request_id')->orWhere('next_check_at', '>', $now))))->exists();
            if ($blocked) {
                continue;
            }
            $count += (int) ($this->reserve((int) $property->id, $now) !== null);
            if (++$checked >= max(1, min(25, (int) config('property_articles.dispatch_limit')))) {
                break;
            }
        }

        return $count;
    }

    public function reserve(int $snapshotId, CarbonImmutable $now): ?ContentGenerationRequest
    {
        if (! $this->enabled()) {
            return null;
        }

        return DB::transaction(function () use ($snapshotId, $now) {
            // Shared across scheduler replicas: bounds the total daily paid workload.
            DB::select('SELECT app_transaction_lock(\'9bnb-property-articles-daily-budget\') AS `value`');
            $property = $this->properties()->where('p.id', $snapshotId)->first(['p.*']);
            if ($property === null) {
                return null;
            }
            $destination = DB::table('destinations')->where('id', $property->destination_id)->lockForUpdate()->sole();
            $timezone = app(DestinationLocalTime::class)->timezone($destination);
            if ($timezone === null || $now->setTimezone($timezone)->hour < config('property_articles.daily_hour')) {
                return null;
            }
            DB::table('property_snapshots')->where('id', $snapshotId)->sharedLock()->sole();
            $property = $this->properties()->where('p.id', $snapshotId)->first(['p.*']);
            if ($property === null) {
                return null;
            }
            $date = $now->setTimezone($timezone)->toDateString();
            if (DB::table('content_article_days')->where('source_system', $property->source_system)->where('source_property_id', $property->source_property_id)
                ->where('scheduled_date', '>', $date)->exists()) {
                return null;
            }
            $identity = ['source_system' => $property->source_system, 'source_property_id' => $property->source_property_id, 'scheduled_date' => $date];
            $day = DB::table('content_article_days')->where($identity)->lockForUpdate()->first();
            if ($day !== null && ($day->request_id !== null || CarbonImmutable::parse($day->next_check_at)->isAfter($now))) {
                return null;
            }
            // Historic day rows retain their original calendar and cannot accept a mismatched request date.
            if ($day !== null && $now->setTimezone($day->timezone)->toDateString() !== $date) {
                return null;
            }
            if ($day === null) {
                $id = DB::table('content_article_days')->insertGetId([...$identity, 'property_snapshot_id' => $snapshotId,
                    'timezone' => $timezone, 'status' => 'waiting_evidence', 'reason' => 'checking_evidence',
                    'checked_at' => $now, 'next_check_at' => $now->addHour(), 'created_at' => $now]);
                $day = DB::table('content_article_days')->where('id', $id)->sole();
            }
            if (DB::table('content_article_days')->where('scheduled_date', $date)->whereNotNull('request_id')->count() >= max(1, min(100, (int) config('property_articles.daily_limit')))) {
                return $this->wait($day->id, $snapshotId, $now, 'waiting_generation', 'daily_budget_reached');
            }
            $policy = DB::table('content_generation_policy_state as s')->join('content_generation_policies as p', 'p.id', '=', 's.policy_id')->first(['p.policy']);
            $policy = $policy ? json_decode($policy->policy, true, 32, JSON_THROW_ON_ERROR) : [];
            if (($policy['enabled'] ?? false) !== true || ($policy['create_locale'] ?? '') !== 'en' || ! isset($policy['local_guide'])) {
                return $this->wait($day->id, $snapshotId, $now, 'waiting_generation', 'policy_unavailable');
            }
            $inFlight = DB::table('content_article_topics as t')->leftJoin('content_generation_evaluations as e', 'e.request_id', '=', 't.request_id')
                ->where('t.source_system', $property->source_system)->where('t.source_property_id', $property->source_property_id)
                ->where(fn ($q) => $q->whereNull('e.id')->orWhereIn('e.status', ['pending', 'running', 'retry_wait']))->exists();
            if ($inFlight) {
                return $this->wait($day->id, $snapshotId, $now, 'waiting_generation', 'previous_article_processing');
            }
            $choiceWindow = 60 * max(1, (int) config('property_articles.admin_choice_timeout_hours', 6));
            if ($this->adminChoice() && CarbonImmutable::parse($day->created_at)->diffInMinutes($now, true) < $choiceWindow) {
                // The editor may choose today's topic; an unanswered proposal falls back to automatic selection.
                $result = app(PropertyArticleTopicPlanner::class)->options($property, $now);
                $this->propose($day->id, $property, $result['options'], $now);

                return $result['options'] === []
                    ? $this->wait($day->id, $snapshotId, $now, $result['reason'] === 'topics_already_covered' ? 'waiting_topic' : 'waiting_evidence', $result['reason'])
                    : $this->wait($day->id, $snapshotId, $now, 'waiting_generation', 'awaiting_admin_choice');
            }
            $selection = app(PropertyArticleTopicPlanner::class)->select($property, $now);
            if ($selection['topic'] === null) {
                return $this->wait($day->id, $snapshotId, $now, $selection['reason'] === 'topics_already_covered' ? 'waiting_topic' : 'waiting_evidence', $selection['reason']);
            }

            return $this->request($property, $day->id, $selection['topic'], $now);
        }, 3);
    }

    public function adminChoice(): bool
    {
        return (bool) config('property_articles.admin_choice') && Schema::hasTable('content_article_options');
    }

    /**
     * Turn an editor's chosen option into today's single article request, re-checking the same gates and fresh evidence.
     *
     * @throws \InvalidArgumentException when the option can no longer be chosen
     */
    public function choose(int $optionId, string $grantId, CarbonImmutable $now): ContentGenerationRequest
    {
        if (! $this->enabled() || ! $this->adminChoice()) {
            throw new \InvalidArgumentException('Daily articles are not accepting topic choices right now.');
        }

        return DB::transaction(function () use ($optionId, $grantId, $now): ContentGenerationRequest {
            DB::select('SELECT app_transaction_lock(\'9bnb-property-articles-daily-budget\') AS `value`');
            $option = DB::table('content_article_options')->where('id', $optionId)->lockForUpdate()->first();
            if ($option === null || $option->status !== 'proposed') {
                throw new \InvalidArgumentException('This option is no longer available. Refresh to see the current options.');
            }
            $day = DB::table('content_article_days')->where('id', $option->day_id)->lockForUpdate()->sole();
            if ($day->request_id !== null) {
                throw new \InvalidArgumentException('A topic has already been chosen for this day.');
            }
            $property = $this->properties()->where('p.source_system', $day->source_system)
                ->where('p.source_property_id', $day->source_property_id)->first(['p.*']);
            if ($property === null) {
                throw new \InvalidArgumentException('This property is no longer listed for daily articles.');
            }
            DB::table('property_snapshots')->where('id', $property->id)->sharedLock()->sole();
            if ($now->setTimezone($day->timezone)->toDateString() !== $day->scheduled_date) {
                throw new \InvalidArgumentException('This option expired at the end of its local day.');
            }
            if (DB::table('content_article_days')->where('scheduled_date', $day->scheduled_date)->whereNotNull('request_id')->count() >= max(1, min(100, (int) config('property_articles.daily_limit')))) {
                throw new \InvalidArgumentException('Today\'s article limit has been reached.');
            }
            $inFlight = DB::table('content_article_topics as t')->leftJoin('content_generation_evaluations as e', 'e.request_id', '=', 't.request_id')
                ->where('t.source_system', $property->source_system)->where('t.source_property_id', $property->source_property_id)
                ->where(fn ($q) => $q->whereNull('e.id')->orWhereIn('e.status', ['pending', 'running', 'retry_wait']))->exists();
            if ($inFlight) {
                throw new \InvalidArgumentException('The previous article for this property is still being written.');
            }
            // Evidence can change during the day: only an option that is still fully supported now may be written.
            $topic = collect(app(PropertyArticleTopicPlanner::class)->options($property, $now)['options'])
                ->first(fn (array $candidate) => $candidate['brief']['topic_key'] === trim($option->topic_key));
            if ($topic === null) {
                throw new \InvalidArgumentException('The verified evidence behind this option changed. Refresh to see the current options.');
            }
            $request = $this->request($property, $day->id, $topic, $now);
            DB::table('content_article_options')->where('id', $option->id)->update(['status' => 'chosen', 'request_id' => $request->id,
                'chosen_by' => $grantId, 'chosen_at' => $now, 'updated_at' => $now]);
            DB::table('content_article_options')->where('day_id', $day->id)->whereIn('status', ['proposed', 'unavailable'])
                ->update(['status' => 'not_chosen', 'updated_at' => $now]);

            return $request;
        }, 3);
    }

    private function request(object $property, int $dayId, array $topic, CarbonImmutable $now): ContentGenerationRequest
    {
        $request = ContentGenerationRequest::create(['request_kind' => 'property_topic', 'destination_id' => $property->destination_id,
            'property_snapshot_id' => $property->id, 'locale' => 'en', 'action' => 'create', 'content_type' => 'article',
            'generation_mode' => 'full_draft', 'created_at' => $now]);
        DB::table('content_article_topics')->insert([
            'request_id' => $request->id, 'day_id' => $dayId, 'property_snapshot_id' => $property->id, 'destination_id' => $property->destination_id,
            'source_system' => $property->source_system, 'source_property_id' => $property->source_property_id,
            'topic_key' => $topic['brief']['topic_key'], 'theme' => $topic['brief']['theme'],
            'brief' => json_encode($topic['brief'], JSON_THROW_ON_ERROR), 'local_items' => json_encode($topic['items'], JSON_THROW_ON_ERROR),
            'claims' => json_encode($topic['claims'], JSON_THROW_ON_ERROR), 'entity_keys' => json_encode($topic['entity_keys'], JSON_THROW_ON_ERROR),
            'created_at' => $now,
        ]);
        DB::table('content_article_days')->where('id', $dayId)->update(['property_snapshot_id' => $property->id, 'status' => 'requested',
            'reason' => 'topic_selected', 'request_id' => $request->id, 'checked_at' => $now, 'next_check_at' => null]);

        return $request;
    }

    /** Keep today's options in step with the evidence: new options appear, unsupported ones are marked unavailable. */
    private function propose(int $dayId, object $property, array $options, CarbonImmutable $now): void
    {
        $keys = [];
        foreach (array_values($options) as $index => $topic) {
            $key = $topic['brief']['topic_key'];
            $keys[] = $key;
            $values = ['position' => $index + 1, 'title_hint' => $topic['brief']['title_hint'],
                'explanation' => json_encode($this->explain($topic, $property), JSON_THROW_ON_ERROR), 'updated_at' => $now];
            $existing = DB::table('content_article_options')->where('day_id', $dayId)->where('topic_key', $key)->first(['id', 'status']);
            if ($existing === null) {
                DB::table('content_article_options')->insert([...$values, 'day_id' => $dayId, 'topic_key' => $key,
                    'theme' => $topic['brief']['theme'], 'status' => 'proposed', 'created_at' => $now]);
            } elseif (in_array($existing->status, ['proposed', 'unavailable'], true)) {
                DB::table('content_article_options')->where('id', $existing->id)->update([...$values, 'status' => 'proposed']);
            }
        }
        DB::table('content_article_options')->where('day_id', $dayId)->where('status', 'proposed')
            ->when($keys !== [], fn ($q) => $q->whereNotIn('topic_key', $keys))->update(['status' => 'unavailable', 'updated_at' => $now]);
    }

    /**
     * A plain description of an option built only from its verified evidence; no model writes it.
     *
     * @return array{summary:string,why:string,items:list<array<string,mixed>>,claims:int}
     */
    private function explain(array $topic, object $property): array
    {
        $theme = $topic['brief']['theme'];
        $items = array_map(fn (array $item) => [
            'name' => $item['name'], 'kind' => $item['timely']['kind'] ?? 'place', 'category' => $item['category'] ?? null,
            'starts_on' => $item['timely']['starts_on'] ?? null, 'ends_on' => $item['timely']['ends_on'] ?? null,
            'published_on' => $item['timely']['published_on'] ?? null, 'venue' => $item['timely']['venue'] ?? ($item['address'] ?? null),
            'source_url' => $item['source_url'] ?? null, 'primary_source' => EditorialEvidencePolicy::primary($item),
            'checked_at' => $item['checked_at'] ?? null,
        ], $topic['items']);
        $count = count($items) + count($topic['claims']);
        [$summary, $why] = match ($theme) {
            'upcoming_events' => [$count.' verified upcoming '.($count === 1 ? 'event' : 'events').' in or around '.$property->city.', each with an exact date, venue and official source.',
                'Timely: useful for guests planning a stay in the coming days. A short, factual article; it describes the announced schedule and never guarantees the event.'],
            'visitor_news' => [$count.' recent visitor '.($count === 1 ? 'news item' : 'news items').' about '.$property->city.' with a real publication date.',
                'Timely: reports what was announced. It does not invite readers to attend unless attendance details are verified.'],
            'dated_events' => [$count.' dated local '.($count === 1 ? 'update' : 'updates').' from verified destination research.', 'Timely: based on dated statements checked against their sources.'],
            default => [$count.' distinct verified places for "'.$topic['brief']['title_hint'].'".',
                'Evergreen: stays useful for longer and is based on at least 200 words of verified source detail.'],
        };

        return ['summary' => $summary, 'why' => $why, 'items' => $items, 'claims' => count($topic['claims'])];
    }

    private function wait(int $id, int $snapshot, CarbonImmutable $now, string $status, string $reason): null
    {
        DB::table('content_article_days')->where('id', $id)->update(['property_snapshot_id' => $snapshot, 'status' => $status,
            'reason' => $reason, 'checked_at' => $now, 'next_check_at' => $now->addMinutes(max(15, (int) config('property_articles.recheck_minutes')))]);

        return null;
    }
}
