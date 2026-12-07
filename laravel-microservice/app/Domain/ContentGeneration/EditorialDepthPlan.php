<?php

namespace App\Domain\ContentGeneration;

final class EditorialDepthPlan
{
    public const PROMPT = <<<'TEXT'
DEVELOPED EDITORIAL 1.5: Use editorial_plan.depth to develop the available material into a connected article, rather than a compressed catalogue. The recommended body range is an evidence-dependent writing brief, never permission to invent, repeat or pad. The unchanged hard word bounds and independent semantic validation still apply.
For a rich catalogue, aim for a substantial travel blog with a clear angle, grouped local themes and developed paragraphs, normally around 600-1000 body words when the supplied range and evidence support it. A smaller catalogue supports a shorter guide. Property-only evidence remains a property summary; do not pretend it supplies a destination blog. Do not automatically choose the bottom of the hard word range.
Use the distinctive supplied details of the selected places: their documented subject, history, exhibits, food or services. A detailed source item can support two to four connected sentences that explain DIFFERENT supplied facts. Sparse items need less. Group related places under useful theme headings instead of a heading and one definition sentence for every record. Lead each paragraph with its strongest supported detail; explain the remaining distinct detail naturally, without narrating sources. Develop useful variety across the eligible local items rather than using one item and ignoring the rest.
Organize the stay around layout and narrow functional amenities, then move once into local themes. Omit a generic introduction, a repeated conclusion and an itinerary that adds only another list of names. A paragraph should answer a reader question with exact facts, not announce what the article will discuss. No generic travel tips, rhetorical padding, scene-setting, fabricated atmosphere, proximity, personal experience or recommendations. Preserve exact citations and qualifiers. If the evidence is insufficient to meet the recommended range, keep the article shorter and truthful.
TEXT;

    public function for(GenerationInput $input): array
    {
        $range = EffectiveContentWordRange::for($input);
        $items = [];
        $seen = [];
        foreach ($input->payload['local_guide']['items'] ?? [] as $item) {
            $identity = mb_strtolower(trim(preg_replace('/\s+/u', ' ', $item['name'] ?? '')));
            $description = trim(preg_replace('/\s+/u', ' ', $item['description'] ?? ''));
            $key = $identity.'|'.mb_strtolower($description);
            if ($description === '' || isset($seen[$key])) {
                continue;
            }
            $seen[$key] = true;
            $items[] = ['id' => $item['local_evidence_id'], 'words' => str_word_count($description)];
        }
        $words = array_sum(array_column($items, 'words'));
        $claims = array_unique(array_column($input->payload['claims'] ?? [], 'statement'));
        $claimWords = str_word_count(implode(' ', $claims));
        $developed = count($items) >= 4 && $words >= 120;
        $target = $developed ? min($range['max'], max($range['min'], min(1000, 180 + (int) floor(($words + $claimWords) * 1.3))))
            : min($range['max'], max($range['min'], 120 + $words + $claimWords));
        $propertyOnly = ($input->payload['request_kind'] ?? null) === 'property' && $claims === [];

        return ['version' => 'evidence-depth-v1', 'kind' => $items === [] ? ($propertyOnly ? 'property_summary' : 'evidence_article') : ($developed ? 'developed_guide' : 'concise_guide'),
            'available_local_ids' => array_column($items, 'id'), 'local_evidence_words' => $words, 'claim_evidence_words' => $claimWords,
            'recommended_body_words' => ['min' => max($range['min'], (int) floor($target * 0.8)), 'max' => $target],
            'minimum_local_items_to_develop' => $developed ? min(10, (int) ceil(count($items) * 0.65)) : 0,
            'local_item_depth' => array_map(fn ($item) => ['local_evidence_id' => $item['id'],
                'guidance' => $item['words'] >= 35 ? 'Develop distinct supplied details in two to four connected sentences.' : 'Use one or two precise sentences; do not pad sparse evidence.'], $items),
            'length_rule' => 'Recommended range only. Cover distinct cited details; never invent or repeat facts to reach it.'];
    }

    public function findings(array $article, GenerationInput $input): array
    {
        $plan = $this->for($input);
        if ($plan['minimum_local_items_to_develop'] === 0) {
            return [];
        }
        $covered = [];
        $names = array_column($input->payload['local_guide']['items'] ?? [], 'name', 'local_evidence_id');
        foreach ($article['sections'] as $section) {
            if (preg_match('/\b(plan|planning|itinerary|itinerario|recorrido)\b/iu', $section['heading'])) {
                continue;
            }
            foreach ($section['paragraphs'] as $paragraph) {
                foreach ($paragraph['local_evidence_ids'] ?? [] as $id) {
                    if (in_array($id, $plan['available_local_ids'], true) && str_word_count($paragraph['text']) >= 12
                        && isset($names[$id]) && mb_stripos($paragraph['text'], $names[$id]) !== false) {
                        $covered[$id] = true;
                    }
                }
            }
        }
        if (count($covered) >= $plan['minimum_local_items_to_develop']) {
            return [];
        }

        return [['code' => 'local_material_underused', 'path' => 'body', 'related_path' => null,
            'repair' => 'Develop distinct supported details from at least '.$plan['minimum_local_items_to_develop'].' available local items in useful topic paragraphs. Names in an itinerary alone are not coverage. Do not pad or add unsupported claims.']];
    }
}
