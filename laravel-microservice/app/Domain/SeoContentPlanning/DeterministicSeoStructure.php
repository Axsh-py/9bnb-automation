<?php

namespace App\Domain\SeoContentPlanning;

final class DeterministicSeoStructure
{
    /** Explicit policy mode: arrange supported text without calling a language model. */
    public function handle(PlanningInput $input): array
    {
        $p = $input->payload;
        $limits = $p['policy']['limits'];
        $select = static function (array $catalogue, int $limit): array {
            foreach ($catalogue as $node) {
                if (mb_strlen($node['text']) <= $limit) {
                    return $node;
                }
            }
            throw new PlanningUnavailable('planner_configuration');
        };
        $phrases = $p['catalogue']['phrases'];
        // Prefer a complete short evidence statement for the primary article subject.
        if ($p['opportunity']['content_type'] === 'article') {
            $phrases = array_merge(array_values(array_filter($phrases, fn ($n) => count($n['evidence_claim_ids']) === 1
                && in_array($n['text'], array_column($p['claims'], 'statement'), true))), $phrases);
        }
        $outline = [['h2' => $select($p['catalogue']['headings'], $limits['heading']), 'h3' => []]];
        $factHeadings = array_values(array_filter($p['catalogue']['headings'], fn ($n) => $n['evidence_claim_ids'] !== [] && mb_strlen($n['text']) <= $limits['heading']));
        foreach (array_slice($factHeadings, 0, min($limits['sections'] - 1, 3)) as $node) {
            $outline[] = ['h2' => $node, 'h3' => []];
        }

        return ['search_intent' => $p['allowed_search_intents'][0], 'primary_topic' => $select($phrases, $limits['topic']), 'supporting_topics' => [],
            'seo_title' => $select($phrases, $limits['title']), 'meta_description' => $select($phrases, $limits['meta']), 'h1' => $select($phrases, $limits['h1']),
            'update_scope' => $p['allowed_update_scopes'][0], 'outline' => $outline,
            'faq_questions' => $p['opportunity']['content_type'] === 'faq' ? [$select($p['catalogue']['questions'], $limits['question'])] : [],
            'schema_intents' => [array_values(array_diff($p['allowed_schema_intents'], ['BreadcrumbList']))[0] ?? $p['allowed_schema_intents'][0]]];
    }
}
