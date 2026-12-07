<?php

namespace App\Domain\LocalContentResearch;

use Carbon\CarbonImmutable;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;

/** Read-only list of the latest verified event and news items for the given properties' destinations. */
final class TimelyEventListing
{
    /** Statuses that describe a current, verified and unconflicted item suitable for a reader-facing page. */
    public const PUBLIC_STATUSES = ['Upcoming', 'Within scheduled dates', 'Recent news', 'Later date — outside this week'];

    /**
     * @param  Collection<int, object>  $properties  rows with destination_id and title
     * @return list<array<string, mixed>>
     */
    public function events(Collection $properties, CarbonImmutable $now): array
    {
        if (! Schema::hasColumn('destination_timely_runs', 'revision')) {
            return [];
        }
        $ids = $properties->pluck('destination_id')->unique();
        $groupingAvailable = DB::table('information_schema.routines')
            ->whereRaw('ROUTINE_SCHEMA = DATABASE()')->where('ROUTINE_NAME', 'timely_event_group')
            ->where('ROUTINE_TYPE', 'FUNCTION')->exists();
        $held = DB::table('destination_local_evidence as local')->join('destination_timely_checks as c', 'c.id', '=', 'local.timely_check_id')
            ->whereIn('local.destination_id', $ids)->whereRaw('(app_json_scalar_text(app_json_get(app_json_get(`c`.`items`, `local`.`timely_item_index`), \'status\')) IN (\'cancelled\', \'postponed\'))')
            ->when($groupingAvailable, fn ($q) => $q->selectRaw('`timely_event_group`(`local`.`destination_id`, app_json_get(`c`.`items`, `local`.`timely_item_index`), app_timestamp(?)) AS `identity_key`', [$now->toIso8601String()]),
                fn ($q) => $q->select('local.identity_key'))
            ->pluck('identity_key')->flip();
        $checks = DB::table('destination_timely_checks as c')->join('destinations as d', 'd.id', '=', 'c.destination_id')
            ->join('destination_timely_tasks as ct', 'ct.id', '=', 'c.task_id')->join('destination_timely_runs as cr', 'cr.id', '=', 'ct.run_id')
            ->whereRaw('timely_primary_page(c.source_url,cr.scope)')
            ->whereIn('c.destination_id', $ids)->where('c.checked_at', '>=', $now->subDays(7))
            ->whereNotExists(fn ($q) => $q->selectRaw('1')->from('destination_timely_checks as newer')
                ->whereColumn('newer.destination_id', 'c.destination_id')->whereColumn('newer.source_url', 'c.source_url')->whereColumn('newer.id', '>', 'c.id'))
            ->orderByDesc('c.id')->limit(100)->get(['c.id', 'c.destination_id', 'd.city', 'c.source_url', 'c.source_title', 'c.source_authority', 'c.status', 'c.checked_at', 'c.fetched_at', 'c.items', 'cr.scope']);
        $events = [];
        foreach ($checks as $check) {
            foreach (json_decode($check->items, true, 32, JSON_THROW_ON_ERROR) as $item) {
                if (! app(TimelySourceRegistry::class)->matchesLocality($item['geography_excerpt'], json_decode($check->scope, true, 32, JSON_THROW_ON_ERROR))) {
                    continue;
                }
                $group = $groupingAvailable ? DB::selectOne('SELECT `timely_event_group`(?, CAST(? AS JSON), app_timestamp(?)) AS `identity`',
                    [$check->destination_id, json_encode($item, JSON_THROW_ON_ERROR), $now->toIso8601String()])->identity : 'timely:'.$item['identity'];
                $today = $now->setTimezone($item['timezone'])->toDateString();
                $status = match (true) {
                    $item['status'] === 'cancelled' => 'Cancelled',
                    $item['status'] === 'postponed' => 'Postponed',
                    $held->has($group) => 'Schedule conflict — held for review',
                    $item['kind'] === 'event' && $item['ends_on'] < $today => 'Expired',
                    $item['kind'] === 'news' && $item['published_on'] < $now->setTimezone($item['timezone'])->subDays(7)->toDateString() => 'Expired',
                    CarbonImmutable::parse($check->fetched_at)->isBefore($now->subHours(36)) => 'Needs recheck',
                    $item['kind'] === 'event' && $item['starts_on'] > $now->setTimezone($item['timezone'])->addDays(7)->toDateString() => 'Later date — outside this week',
                    $item['kind'] === 'news' => 'Recent news',
                    $item['starts_on'] <= $today => 'Within scheduled dates',
                    default => 'Upcoming',
                };
                $events[] = ['name' => $item['name'], 'kind' => $item['kind'], 'description' => $item['description'],
                    'status' => $status, 'starts_on' => $item['starts_on'], 'ends_on' => $item['ends_on'], 'published_on' => $item['published_on'],
                    'venue' => $item['venue'], 'organizer' => $item['organizer'], 'timezone' => $item['timezone'], 'city' => $check->city,
                    'destination_id' => $check->destination_id, 'group' => $group,
                    'properties' => $properties->where('destination_id', $check->destination_id)->pluck('title')->values()->all(),
                    'url' => $check->source_url, 'publisher' => $check->source_title ?: parse_url($check->source_url, PHP_URL_HOST),
                    'checked_at' => CarbonImmutable::parse($check->checked_at)->setTimezone($item['timezone'])->format('j M Y, H:i'),
                    'excerpts' => array_slice($item['excerpts'], 0, 2)];
            }
        }

        return $events;
    }

    /**
     * Current verified items only, one entry per event group, soonest first.
     *
     * @param  Collection<int, object>  $properties
     * @return list<array<string, mixed>>
     */
    public function publicEvents(Collection $properties, CarbonImmutable $now): array
    {
        $events = array_filter($this->events($properties, $now), fn (array $event) => in_array($event['status'], self::PUBLIC_STATUSES, true));
        $unique = [];
        foreach ($events as $event) {
            $key = $event['destination_id'].'|'.$event['group'];
            foreach ($unique as $existing => $kept) {
                if ($this->sameAnnouncement($kept, $event)) {
                    $key = $existing;
                }
            }
            if (isset($unique[$key])) {
                // The same announcement from another approved source becomes an extra citation, not a second listing.
                if (! in_array($event['url'], array_column($unique[$key]['sources'], 'url'), true)) {
                    $unique[$key]['sources'][] = ['url' => $event['url'], 'publisher' => $event['publisher']];
                }

                continue;
            }
            $unique[$key] = [...$event, 'sources' => [['url' => $event['url'], 'publisher' => $event['publisher']]]];
        }
        usort($unique, fn (array $a, array $b) => [$a['kind'] === 'event' ? $a['starts_on'] : $a['published_on'], $a['city'], $a['name']]
            <=> [$b['kind'] === 'event' ? $b['starts_on'] : $b['published_on'], $b['city'], $b['name']]);

        return array_values($unique);
    }

    /**
     * Every verified event and news item found in the last N days, grouped by the local date it was found (newest first).
     * Labels describe the item as of now, so a past event is never shown as upcoming.
     *
     * @param  Collection<int, object>  $properties
     * @return array<string, list<array<string, mixed>>>
     */
    public function history(Collection $properties, CarbonImmutable $now, int $days = 30): array
    {
        if (! Schema::hasColumn('destination_timely_runs', 'revision')) {
            return [];
        }
        $checks = DB::table('destination_timely_checks as c')->join('destinations as d', 'd.id', '=', 'c.destination_id')
            ->join('destination_timely_tasks as ct', 'ct.id', '=', 'c.task_id')->join('destination_timely_runs as cr', 'cr.id', '=', 'ct.run_id')
            ->whereRaw('timely_primary_page(c.source_url,cr.scope)')->where('c.status', 'verified')
            ->whereIn('c.destination_id', $properties->pluck('destination_id')->unique())->where('c.checked_at', '>=', $now->subDays(max(1, min(90, $days))))
            ->orderByDesc('c.checked_at')->orderByDesc('c.id')->limit(500)
            ->get(['c.destination_id', 'd.city', 'c.source_url', 'c.source_title', 'c.checked_at', 'c.items', 'cr.scope']);
        $cancelled = [];
        foreach ($checks as $check) {
            foreach (json_decode($check->items, true, 32, JSON_THROW_ON_ERROR) as $item) {
                if (in_array($item['status'], ['cancelled', 'postponed'], true)) {
                    $cancelled[$check->destination_id.'|'.$item['identity']] = $item['status'];
                }
            }
        }
        $grouped = [];
        foreach ($checks as $check) {
            $scope = json_decode($check->scope, true, 32, JSON_THROW_ON_ERROR);
            foreach (json_decode($check->items, true, 32, JSON_THROW_ON_ERROR) as $item) {
                if (! app(TimelySourceRegistry::class)->matchesLocality($item['geography_excerpt'], $scope)) {
                    continue;
                }
                $today = $now->setTimezone($item['timezone'])->toDateString();
                $found = CarbonImmutable::parse($check->checked_at)->setTimezone($item['timezone'])->toDateString();
                $status = match (true) {
                    in_array($item['status'], ['cancelled', 'postponed'], true) => ucfirst($item['status']),
                    isset($cancelled[$check->destination_id.'|'.$item['identity']]) => 'Later reported '.$cancelled[$check->destination_id.'|'.$item['identity']],
                    $item['kind'] === 'news' => 'News',
                    $item['ends_on'] < $today => 'Ended',
                    $item['starts_on'] <= $today => 'Happening now',
                    default => 'Upcoming',
                };
                $event = ['name' => $item['name'], 'kind' => $item['kind'], 'status' => $status, 'starts_on' => $item['starts_on'], 'ends_on' => $item['ends_on'],
                    'published_on' => $item['published_on'], 'venue' => $item['venue'], 'city' => $check->city, 'destination_id' => $check->destination_id,
                    'url' => $check->source_url, 'publisher' => $check->source_title ?: parse_url($check->source_url, PHP_URL_HOST),
                    'properties' => $properties->where('destination_id', $check->destination_id)->pluck('title')->values()->all(),
                    'sources' => [['url' => $check->source_url, 'publisher' => $check->source_title ?: parse_url($check->source_url, PHP_URL_HOST)]]];
                $duplicate = false;
                foreach ($grouped[$found] ?? [] as $index => $kept) {
                    if (($kept['destination_id'] === $event['destination_id'] && $kept['kind'] === $event['kind'] && $kept['name'] === $event['name']
                        && $kept['starts_on'] === $event['starts_on'] && $kept['published_on'] === $event['published_on']) || $this->sameAnnouncement($kept, $event)) {
                        if (! in_array($event['url'], array_column($kept['sources'], 'url'), true)) {
                            $grouped[$found][$index]['sources'][] = $event['sources'][0];
                        }
                        $duplicate = true;
                        break;
                    }
                }
                if (! $duplicate) {
                    $grouped[$found][] = $event;
                }
            }
        }
        krsort($grouped);

        return $grouped;
    }

    /** Conservative: same destination, kind and exact dates, one venue contained in the other and a shared distinctive name word. */
    private function sameAnnouncement(array $a, array $b): bool
    {
        if ($a['destination_id'] !== $b['destination_id'] || $a['kind'] !== 'event' || $b['kind'] !== 'event'
            || $a['starts_on'] !== $b['starts_on'] || $a['ends_on'] !== $b['ends_on']) {
            return false;
        }
        $normalize = fn (?string $value): string => trim(preg_replace('/[^a-z0-9]+/', ' ', Str::lower(Str::ascii((string) $value))));
        [$venueA, $venueB] = [$normalize($a['venue']), $normalize($b['venue'])];
        if ($venueA === '' || $venueB === '' || (! str_contains($venueA, $venueB) && ! str_contains($venueB, $venueA))) {
            return false;
        }
        $generic = ['live', 'tour', 'fall', 'concierto', 'concert', 'festival', 'evento', 'event', 'show', 'with', 'para', 'presenta', 'mexico',
            ...explode(' ', $normalize($a['city'])), ...explode(' ', $venueA), ...explode(' ', $venueB)];
        $words = fn (string $name): array => array_diff(array_filter(explode(' ', $normalize($name)), fn ($word) => strlen($word) >= 4 && ! ctype_digit($word)), $generic);

        return array_intersect($words($a['name']), $words($b['name'])) !== [];
    }
}
