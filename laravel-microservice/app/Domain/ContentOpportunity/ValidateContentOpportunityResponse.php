<?php

namespace App\Domain\ContentOpportunity;

use Carbon\CarbonImmutable;
use JsonException;

final class ValidateContentOpportunityResponse
{
    public const TYPES = ['destination_guide', 'destination_page', 'article', 'faq'];

    public function handle(string $json, OpportunityInput $input): array
    {
        try {
            $object = json_decode($json, false, 16, JSON_THROW_ON_ERROR);
            $data = json_decode($json, true, 16, JSON_THROW_ON_ERROR);
        } catch (JsonException) {
            throw new OpportunityUnavailable;
        }
        $this->rejectDuplicateObjectKeys($json);
        if (! is_object($object) || array_keys($data) !== ['decisions'] || ! is_array($object->decisions)
            || count($data['decisions']) > max(1, min(4, (int) config('content_opportunity.max_opportunities', 4), (int) ($input->payload['policy']['maximum_opportunities'] ?? 4)))) {
            throw new OpportunityUnavailable;
        }
        $claims = array_column($input->payload['claims'], null, 'evidence_claim_id');
        $candidates = array_column($input->payload['candidates'], null, 'id');
        $baseline = $input->payload['finalization']['research_scope'] === 'baseline';
        $seen = [];
        $validated = [];
        foreach ($data['decisions'] as $rowIndex => $row) {
            if (! is_array($row) || ! is_object($object->decisions[$rowIndex])
                || ! is_array($object->decisions[$rowIndex]->evidence_claim_ids ?? null)) {
                throw new OpportunityUnavailable;
            }
            $keys = array_keys($row);
            sort($keys);
            if ($keys !== ['action', 'content_type', 'evidence_claim_ids', 'priority', 'target_existing_content_id']
                || ! in_array($row['action'], ['create', 'update'], true)
                || ! in_array($row['content_type'], self::TYPES, true)
                || ! in_array($row['content_type'], $input->payload['policy']['content_types'] ?? self::TYPES, true)
                || ! in_array($row['action'], $input->payload['policy']['actions'] ?? ['create', 'update'], true)
                || ! in_array($row['priority'], ['low', 'medium', 'high', 'urgent'], true)
                || ! is_array($row['evidence_claim_ids']) || ! array_is_list($row['evidence_claim_ids'])
                || count($row['evidence_claim_ids']) < 1 || count($row['evidence_claim_ids']) > 100) {
                throw new OpportunityUnavailable;
            }
            $ids = [];
            $meaningful = false;
            $urgent = false;
            foreach ($row['evidence_claim_ids'] as $id) {
                if (! is_int($id) || ! isset($claims[$id]) || isset($ids[$id])
                    || ! in_array($claims[$id]['classification'], $baseline ? ['baseline_fact'] : ['new_nonmeaningful', 'new_meaningful'], true)) {
                    throw new OpportunityUnavailable;
                }
                $ids[$id] = $id;
                $claim = $claims[$id];
                if ($claim['classification'] === 'new_meaningful') {
                    $meaningful = true;
                    $date = $claim['event_date'];
                    $today = $input->payload['policy']['frozen_date'];
                    if ($date !== null && in_array($claim['category'], ['access_update', 'operating_change'], true)
                        && $date >= CarbonImmutable::parse($today, 'UTC')->subDay()->toDateString()
                        && $date <= CarbonImmutable::parse($today, 'UTC')->addDays(3)->toDateString()) {
                        $urgent = true;
                    }
                }
            }
            if (($row['priority'] === 'urgent' && ! $urgent) || ($row['priority'] === 'high' && ! $meaningful)
                || (! $baseline && ! $meaningful && $row['priority'] !== 'low')) {
                throw new OpportunityUnavailable;
            }
            $target = $row['target_existing_content_id'];
            if ($row['action'] === 'update') {
                if (! is_int($target) || ! isset($candidates[$target]) || $candidates[$target]['content_type'] !== $row['content_type']
                    || (! $meaningful && $row['content_type'] === 'article')) {
                    throw new OpportunityUnavailable;
                }
            } elseif ($target !== null || in_array($row['content_type'], $input->payload['policy']['create_blocked_types'], true)
                || ($baseline && ! in_array($row['content_type'], ['destination_guide', 'destination_page', 'article'], true))
                || (! $baseline && ! $meaningful)) {
                throw new OpportunityUnavailable;
            }
            if ($row['content_type'] !== 'article') {
                $key = $row['content_type'].':singleton';
            } elseif ($row['action'] === 'update') {
                $key = 'article:update:'.$target;
            } else {
                // Destination/type/action are constant for article creates in this
                // manifest. Match the DB subject equivalence: sorted DISTINCT claim
                // hashes, independent of claim order or duplicate supporting sources.
                $hashes = [];
                foreach ($ids as $id) {
                    $hash = $claims[$id]['claim_hash'] ?? null;
                    if (! is_string($hash) || ! preg_match('/^[0-9a-f]{64}$/D', $hash)) {
                        throw new OpportunityUnavailable;
                    }
                    $hashes[$hash] = $hash;
                }
                sort($hashes, SORT_STRING);
                $key = 'article:create:'.hash('sha256', json_encode($hashes, JSON_THROW_ON_ERROR));
            }
            if (isset($seen[$key])) {
                throw new OpportunityUnavailable;
            }
            $seen[$key] = true;
            sort($ids, SORT_NUMERIC);
            $row['evidence_claim_ids'] = array_values($ids);
            $validated[] = $row;
        }

        return $validated;
    }

    /** json_decode otherwise silently keeps the last duplicate field, an ambiguous response. */
    private function rejectDuplicateObjectKeys(string $json): void
    {
        preg_match_all('/"(?:\\\\.|[^"\\\\])*"|[\[\]{},:]/s', $json, $tokens);
        $stack = [];
        foreach ($tokens[0] as $token) {
            if ($token === '{' || $token === '[') {
                $stack[] = ['object' => $token === '{', 'key' => $token === '{', 'seen' => []];
            } elseif ($token === '}' || $token === ']') {
                array_pop($stack);
            } elseif ($stack !== []) {
                $index = array_key_last($stack);
                if ($token === ',' && $stack[$index]['object']) {
                    $stack[$index]['key'] = true;
                } elseif ($token[0] === '"' && $stack[$index]['key']) {
                    $key = json_decode($token, true, 4, JSON_THROW_ON_ERROR);
                    if (isset($stack[$index]['seen'][$key])) {
                        throw new OpportunityUnavailable;
                    }
                    $stack[$index]['seen'][$key] = true;
                    $stack[$index]['key'] = false;
                }
            }
        }
    }

    public static function schema(): array
    {
        return ['type' => 'object', 'additionalProperties' => false, 'required' => ['decisions'], 'properties' => [
            // Anthropic does not support maxItems. Domain validation and PostgreSQL
            // enforce the hard limits; the wire schema uses supported keywords only.
            'decisions' => ['type' => 'array', 'description' => 'At most four opportunities.', 'items' => [
                'type' => 'object', 'additionalProperties' => false,
                'required' => ['action', 'content_type', 'target_existing_content_id', 'priority', 'evidence_claim_ids'],
                'properties' => [
                    'action' => ['type' => 'string', 'enum' => ['create', 'update']],
                    'content_type' => ['type' => 'string', 'enum' => self::TYPES],
                    'target_existing_content_id' => ['type' => ['integer', 'null']],
                    'priority' => ['type' => 'string', 'enum' => ['low', 'medium', 'high', 'urgent']],
                    'evidence_claim_ids' => ['type' => 'array', 'minItems' => 1, 'description' => 'One to 100 unique supplied eligible claim IDs.', 'items' => ['type' => 'integer']],
                ],
            ]],
        ]];
    }
}
