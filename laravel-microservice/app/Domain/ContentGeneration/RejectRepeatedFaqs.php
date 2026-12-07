<?php

namespace App\Domain\ContentGeneration;

/** Conservative lexical overlap catches obvious paraphrases without a second model call. */
final class RejectRepeatedFaqs
{
    public function handle(array $sections): void
    {
        $seen = [];
        foreach ($sections as $section) {
            if (! preg_match('/[?؟]\s*$/u', $section['heading'])) {
                continue;
            }
            $answer = implode(' ', array_column($section['paragraphs'], 'text'));
            $normalized = mb_strtolower(trim(preg_replace('/[^\pL\pN]+/u', ' ', $answer)));
            $tokens = array_fill_keys(preg_split('/\s+/u', $normalized, -1, PREG_SPLIT_NO_EMPTY), true);
            $references = [];
            foreach ($section['paragraphs'] as $paragraph) {
                foreach ($paragraph['evidence_claim_ids'] as $id) {
                    $references['claim:'.$id] = true;
                }
                foreach ($paragraph['property_fact_paths'] as $path) {
                    $references['property:'.$path] = true;
                }
            }
            foreach ($seen as $prior) {
                $intersection = count(array_intersect_key($tokens, $prior['tokens']));
                $union = count($tokens + $prior['tokens']);
                $overlap = $intersection / max(1, min(count($tokens), count($prior['tokens'])));
                $sameSources = $references == $prior['references'];
                if ($normalized === $prior['normalized'] || ($sameSources && $intersection >= 8
                    && $overlap >= 0.8 && $intersection / max(1, $union) >= 0.65)) {
                    throw new ContentGenerationUnavailable('duplicate_draft');
                }
            }
            $seen[] = compact('normalized', 'tokens', 'references');
        }
    }
}
