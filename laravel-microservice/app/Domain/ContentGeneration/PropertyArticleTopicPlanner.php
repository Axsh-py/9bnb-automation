<?php

namespace App\Domain\ContentGeneration;

use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class PropertyArticleTopicPlanner
{
    private const THEMES = [
        'food_and_dining' => ['label' => 'Food and dining', 'categories' => ['restaurant', 'cafe', 'food']],
        'museums_and_culture' => ['label' => 'Museums and cultural places', 'categories' => ['museum', 'landmark']],
        'parks_and_activities' => ['label' => 'Parks and activities', 'categories' => ['park', 'activity', 'experience', 'attraction']],
        'local_history' => ['label' => 'Local history and landmarks', 'categories' => ['landmark', 'destination']],
        'shopping_and_markets' => ['label' => 'Shopping and markets', 'categories' => ['shopping', 'grocery']],
    ];

    /** @return array{topic:?array,reason:string} */
    public function select(object $property, CarbonImmutable $now): array
    {
        $result = $this->options($property, $now, 1);

        return ['topic' => $result['options'][0] ?? null, 'reason' => $result['reason']];
    }

    /**
     * Every distinct, fully supported topic for today, in the same priority order, never padded.
     *
     * @return array{options:list<array>,reason:string}
     */
    public function options(object $property, CarbonImmutable $now, int $limit = 4): array
    {
        $row = DB::selectOne('SELECT `property_article_catalogue`(?, app_timestamp(?)) AS `items`, `property_article_claims`(?, app_timestamp(?)) AS `claims`',
            [$property->id, $now->toIso8601String(), $property->id, $now->toIso8601String()]);
        $items = json_decode($row->items, true, 32, JSON_THROW_ON_ERROR);
        $claims = json_decode($row->claims, true, 32, JSON_THROW_ON_ERROR);
        $history = DB::table('content_article_topics')->where('source_system', $property->source_system)
            ->where('source_property_id', $property->source_property_id)->get(['entity_keys', 'topic_key', 'local_items']);
        $used = [];
        foreach ($history as $prior) {
            foreach (json_decode($prior->entity_keys, true, 32, JSON_THROW_ON_ERROR) as $key) {
                $used[$key] = true;
            }
            foreach (json_decode($prior->local_items, true, 32, JSON_THROW_ON_ERROR) as $item) {
                $used[EditorialEvidencePolicy::entityKey($item, (array) $property)] = true;
            }
        }
        $freshItems = array_values(array_filter($items, fn ($item) => ! isset($used[$this->localKey($item)])
            && ! isset($used[EditorialEvidencePolicy::entityKey($item, (array) $property)])));
        $freshClaims = array_values(array_filter($claims, fn ($claim) => ! isset($used[$this->claimKey($claim)])));
        if ($items === [] && $claims === []) {
            return ['options' => [], 'reason' => 'fresh_verified_evidence_unavailable'];
        }
        if ($freshItems === [] && $freshClaims === []) {
            return ['options' => [], 'reason' => 'topics_already_covered'];
        }
        $candidates = [];
        foreach (['event' => ['upcoming_events', 'Current and upcoming events'], 'news' => ['visitor_news', 'Recent local visitor news']] as $kind => [$theme, $label]) {
            $timely = array_values(array_filter($freshItems, fn ($item) => ($item['timely']['kind'] ?? null) === $kind));
            if ($timely !== []) {
                $candidates[] = $this->candidate($theme, $label, $timely, [], $property);
            }
        }
        if ($freshClaims !== []) {
            $candidates[] = $this->candidate('dated_events', 'Dated local updates and events', [], $freshClaims, $property);
        }
        foreach (self::THEMES as $theme => $definition) {
            $selected = array_values(array_filter($freshItems, fn ($item) => ! isset($item['timely']) && in_array($item['category'], $definition['categories'], true)));
            if (count($selected) >= 2) {
                $candidates[] = $this->candidate($theme, $definition['label'], $selected, [], $property);
            }
        }
        $options = array_slice(array_values(array_filter($candidates)), 0, max(1, min(4, $limit)));
        if ($options !== []) {
            return ['options' => $options, 'reason' => 'topic_selected'];
        }

        return ['options' => [], 'reason' => $history->isNotEmpty() ? 'not_enough_unused_evidence' : 'insufficient_topic_detail'];
    }

    private function candidate(string $theme, string $label, array $items, array $claims, object $property): ?array
    {
        $items = EditorialEvidencePolicy::uniqueItems($items, (array) $property);
        usort($items, fn ($a, $b) => mb_strlen($b['description']) <=> mb_strlen($a['description']) ?: strcmp($a['identity_key'], $b['identity_key']));
        $selected = [];
        foreach ($items as $item) {
            // The same place may appear in more than one catalogue category.
            $selected[$this->localKey($item)] ??= $item;
        }
        $items = array_values(array_slice($selected, 0, 10));
        usort($items, fn ($a, $b) => $a['local_evidence_id'] <=> $b['local_evidence_id']);
        $words = str_word_count(implode(' ', [...array_column($items, 'description'), ...array_column($claims, 'statement')]));
        $timely = in_array($theme, ['upcoming_events', 'visitor_news'], true);
        if ($timely) {
            // These objects already passed source, date, locality and excerpt verification.
            $complete = array_filter($items, fn ($item) => EditorialEvidencePolicy::primary($item)
                && ($item['timely']['status'] ?? null) === 'scheduled'
                && ! empty($item['source_url']) && ! empty($item['evidence_hash'])
                && (($item['timely']['kind'] ?? null) === 'event'
                    ? ! empty($item['timely']['starts_on']) && ! empty($item['timely']['ends_on']) && ! empty($item['timely']['venue'])
                    : ! empty($item['timely']['published_on'])));
            if (count($complete) !== count($items) || $items === [] || $words < 30) {
                return null;
            }
        } elseif ($words < 200 || ($items !== [] && count($items) < 2)) {
            return null;
        }
        $keys = [...array_map($this->localKey(...), $items), ...array_map($this->claimKey(...), $claims)];
        sort($keys, SORT_STRING);
        $topicKey = hash('sha256', $property->destination_id.'|'.$theme.'|'.implode('|', $keys));

        return ['brief' => [
            'version' => 'property-article-v1', 'theme' => $theme, 'topic_key' => $topicKey,
            'title_hint' => $label.' in '.$property->city,
            'angle' => 'A standalone article about '.$label.' in '.$property->city.'. Develop the selected distinct source details; mention the property only as a brief factual stay context.'
                .(in_array($theme, ['upcoming_events', 'visitor_news'], true) ? ' State the exact supported calendar dates including the year and actual venue locality. Describe the announced schedule, never guarantee the event will happen. Regional and citywide events are not necessarily near the property. Never imply walking distance, add unsourced hours or turn an observation date into a publication date.' : ''),
            'prompt_sha256' => hash('sha256', PropertyArticleInput::PROMPT),
        ], 'items' => $items, 'claims' => $claims, 'entity_keys' => $keys];
    }

    private function localKey(array $item): string
    {
        return 'place:'.$item['identity_key'];
    }

    private function claimKey(array $claim): string
    {
        return 'claim:'.hash('sha256', mb_strtolower(trim($claim['statement'])).'|'.($claim['event_date'] ?? ''));
    }
}
