<?php

namespace App\Domain\ContentGeneration;

final class EffectiveContentWordRange
{
    public static function for(GenerationInput $input): array
    {
        $policy = $input->payload['policy'] ?? [];
        $min = ($input->payload['content_type'] ?? null) === 'faq' ? 80 : ($policy['limits']['min_words'] ?? 320);
        $max = $policy['limits']['max_words'] ?? 1800;
        if (($input->payload['request_kind'] ?? null) === 'property_topic'
            && in_array($input->payload['article_topic']['theme'] ?? null, ['upcoming_events', 'visitor_news'], true)) {
            $items = $input->payload['local_guide']['items'] ?? [];
            $evidenceWords = str_word_count(implode(' ', array_column($items, 'description')));

            return ['min' => 50, 'max' => min($max, max(100, min(650, $evidenceWords * 2)))];
        }
        if (isset($policy['local_guide']) && ($input->payload['request_kind'] ?? null) === 'property') {
            $items = $input->payload['local_guide']['items'] ?? [];
            $evidenceWords = str_word_count(implode(' ', array_column($items, 'description')));
            if (count($items) >= 8 && $evidenceWords >= 400) {
                return ['min' => $policy['local_guide']['rich_min_words'], 'max' => $policy['local_guide']['rich_max_words']];
            }
            if (count($items) >= 5 && $evidenceWords >= 250) {
                return ['min' => 320, 'max' => 850];
            }
            if ($items !== []) {
                return ['min' => 80, 'max' => min(700, 220 + $evidenceWords * 2)];
            }
            if (($input->payload['claims'] ?? []) !== []) {
                return ['min' => 80, 'max' => min(700, 220 + str_word_count(implode(' ', array_column($input->payload['claims'], 'statement'))) * 2)];
            }
        }
        $limited = $policy['property_only_limits'] ?? null;
        if (is_array($limited) && ($input->payload['request_kind'] ?? null) === 'property' && ($input->payload['claims'] ?? []) === []) {
            $count = count($input->payload['property']['facts'] ?? []);
            // More evidence permits more detail; a sparse listing must never be padded to 320 words.
            $min = min($min, (int) $limited['min_words']);
            $max = min($max, (int) $limited['max_words'], max($min, $count * 12));
        }

        return ['min' => $min, 'max' => $max];
    }
}
