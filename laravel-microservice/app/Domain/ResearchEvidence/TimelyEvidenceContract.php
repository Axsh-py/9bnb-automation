<?php

namespace App\Domain\ResearchEvidence;

use App\Domain\LocalContentResearch\TimelySourceRegistry;
use Carbon\CarbonImmutable;
use Illuminate\Support\Str;
use InvalidArgumentException;

final class TimelyEvidenceContract
{
    public static function schema(): array
    {
        $nullable = ['type' => ['string', 'null']];
        $properties = [
            'kind' => ['type' => 'string', 'enum' => ['event', 'news']],
            'name' => ['type' => 'string'], 'description' => ['type' => 'string'],
            'status' => ['type' => 'string', 'enum' => ['scheduled', 'cancelled', 'postponed']],
            'starts_on' => $nullable, 'ends_on' => $nullable, 'published_on' => $nullable,
            'venue' => $nullable, 'organizer' => $nullable,
            'geography_chunk_id' => ['type' => 'integer'],
            'date_chunk_ids' => ['type' => 'array', 'items' => ['type' => 'integer']],
            'excerpt_chunk_ids' => ['type' => 'array', 'items' => ['type' => 'integer']],
        ];

        return ['type' => 'object', 'additionalProperties' => false, 'required' => ['items'], 'properties' => [
            'items' => ['type' => 'array', 'items' => ['type' => 'object', 'additionalProperties' => false,
                'required' => array_keys($properties), 'properties' => $properties]],
        ]];
    }

    public function bind(array $data, ResearchSourceContent $source, array $scope, CarbonImmutable $now): array
    {
        if (array_keys($data) !== ['items'] || ! is_array($data['items']) || ! array_is_list($data['items']) || count($data['items']) > 6
            || $source->fetchStatus !== 'fetched' || ! $source->text || $source->fetchedAt === null
            || $source->fetchedAt->isAfter($now) || $source->fetchedAt->isBefore($now->subHours(36))) {
            throw new InvalidArgumentException('invalid_timely_evidence');
        }
        $chunks = LocalEvidencePage::chunks($source->text);
        $keys = self::schema()['properties']['items']['items']['required'];
        sort($keys);
        $result = [];
        foreach ($data['items'] as $item) {
            $actual = is_array($item) ? array_keys($item) : [];
            sort($actual);
            if ($keys !== $actual || ! in_array($item['kind'], ['event', 'news'], true)
                || ! in_array($item['status'], ['scheduled', 'cancelled', 'postponed'], true)) {
                throw new InvalidArgumentException('invalid_timely_shape');
            }
            foreach (['name' => 180, 'description' => 1350, 'venue' => 500, 'organizer' => 180] as $field => $max) {
                $value = $item[$field];
                if ($value === null && in_array($field, ['venue', 'organizer'], true)) {
                    continue;
                }
                if (! is_string($value) || trim($value) === '' || mb_strlen($value) > $max || EvidenceText::sensitive($value)
                    || preg_match('/<[^>]*>|https?:\/\//iu', $value)) {
                    throw new InvalidArgumentException('invalid_timely_text');
                }
                $item[$field] = EvidenceText::normalize($value);
            }
            $ids = [];
            foreach (['date_chunk_ids', 'excerpt_chunk_ids'] as $field) {
                if (! is_array($item[$field]) || ! array_is_list($item[$field]) || count($item[$field]) < 1 || count($item[$field]) > 8) {
                    throw new InvalidArgumentException('missing_exact_fragments');
                }
                $ids = [...$ids, ...$item[$field]];
            }
            $ids[] = $item['geography_chunk_id'];
            foreach ($ids as $id) {
                if (! is_int($id) || ! array_key_exists($id, $chunks)) {
                    throw new InvalidArgumentException('unknown_source_fragment');
                }
            }
            $today = $now->setTimezone($scope['timezone'])->startOfDay();
            $dates = [];
            foreach (['starts_on', 'ends_on', 'published_on'] as $field) {
                $value = $item[$field];
                if ($value === null) {
                    continue;
                }
                if (! is_string($value) || ! preg_match('/^(\d{4})-(\d{2})-(\d{2})$/D', $value, $match)
                    || ! checkdate((int) $match[2], (int) $match[3], (int) $match[1])) {
                    throw new InvalidArgumentException('invalid_calendar_date');
                }
                $dates[$field] = CarbonImmutable::parse($value, $scope['timezone']);
            }
            if ($item['kind'] === 'event') {
                if (! isset($dates['starts_on'], $dates['ends_on']) || $dates['ends_on']->isBefore($dates['starts_on'])
                    || $dates['ends_on']->diffInDays($dates['starts_on'], true) > 120 || $item['venue'] === null) {
                    throw new InvalidArgumentException('ambiguous_event_dates');
                }
                $date = $dates['starts_on'];
                if ($item['status'] === 'scheduled' && $dates['ends_on']->isBefore($today)) {
                    continue;
                }
            } else {
                if (! isset($dates['published_on']) || $item['starts_on'] !== null || $item['ends_on'] !== null
                    || $dates['published_on']->isAfter($today) || $dates['published_on']->isBefore($today->subDays(7))) {
                    throw new InvalidArgumentException('stale_or_undated_news');
                }
                $date = $dates['published_on'];
            }
            $dateText = implode(' ', array_map(fn ($id) => $chunks[$id], $item['date_chunk_ids']));
            if (! preg_match('/(?<!\d)'.$date->year.'(?!\d)/u', $dateText)) {
                throw new InvalidArgumentException('event_year_not_evidenced');
            }
            $item['geography_excerpt'] = $chunks[$item['geography_chunk_id']];
            if (! app(TimelySourceRegistry::class)->matchesLocality($item['geography_excerpt'], $scope)) {
                continue;
            }
            $item['excerpts'] = array_map(fn ($id) => $chunks[$id], array_values(array_unique([...$item['date_chunk_ids'], ...$item['excerpt_chunk_ids']])));
            if (count($item['excerpts']) > 8) {
                throw new InvalidArgumentException('too_many_source_fragments');
            }
            $item['timezone'] = $scope['timezone'];
            $item['identity'] = hash('sha256', Str::lower(Str::ascii($item['kind'].'|'.$item['name'].'|'.($item['venue'] ?? '').'|'.$date->toDateString())));
            $calendar = $item['kind'] === 'event'
                ? 'Scheduled dates: '.$date->format('j F Y').' to '.$dates['ends_on']->format('j F Y').'. Venue: '.$item['venue'].'. '
                : 'Published: '.$date->format('j F Y').'. ';
            $item['description'] = $calendar.$item['description'];
            if (mb_strlen($item['description']) > 1800) {
                throw new InvalidArgumentException('timely_description_too_long');
            }
            unset($item['geography_chunk_id'], $item['date_chunk_ids'], $item['excerpt_chunk_ids']);
            $result[] = $item;
        }

        return $result;
    }
}
