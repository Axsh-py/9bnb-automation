<?php

namespace App\Domain\ContentGeneration;

final class ValidateContentDraftResponse
{
    public function handle(string $json, GenerationInput $input): array
    {
        if (strlen($json) > 131072) {
            throw new ContentGenerationUnavailable('generator_response_too_large');
        }
        try {
            $this->rejectDuplicateKeys($json);
            $shape = json_decode($json, false, 24, JSON_THROW_ON_ERROR);
            $data = json_decode($json, true, 24, JSON_THROW_ON_ERROR);
        } catch (\JsonException) {
            throw new ContentGenerationUnavailable('generator_invalid_response');
        }
        if (! $shape instanceof \stdClass || ! is_array($shape->sections ?? null)) {
            throw new ContentGenerationUnavailable('generator_invalid_response');
        }
        foreach ($shape->sections as $section) {
            if (! $section instanceof \stdClass || ! is_array($section->paragraphs ?? null)) {
                throw new ContentGenerationUnavailable('generator_invalid_response');
            }
            foreach ($section->paragraphs as $paragraph) {
                if (! $paragraph instanceof \stdClass || ! is_array($paragraph->evidence_claim_ids ?? null) || ! is_array($paragraph->property_fact_paths ?? null)
                    || (isset($input->payload['policy']['local_guide']) && ! is_array($paragraph->local_evidence_ids ?? null))) {
                    throw new ContentGenerationUnavailable('generator_invalid_response');
                }
            }
        }
        $keys = ['title', 'excerpt', 'sections'];
        if (! is_array($data) || ! $this->exactKeys($data, $keys)) {
            throw new ContentGenerationUnavailable('generator_invalid_response');
        }
        $limits = $input->payload['policy']['limits'] ?? [];
        $localGuide = isset($input->payload['policy']['local_guide']);
        $localMap = array_column($input->payload['local_guide']['items'] ?? [], null, 'local_evidence_id');
        $englishNumbers = preg_match('/^en(?:-|$)/i', $input->payload['locale'] ?? '') === 1;
        if (! is_string($data['title']) || mb_strlen($data['title']) < 3 || mb_strlen($data['title']) > ($limits['title'] ?? 140)
            || ! is_string($data['excerpt']) || mb_strlen($data['excerpt']) < 20 || mb_strlen($data['excerpt']) > ($limits['excerpt'] ?? 320)
            || ! is_array($data['sections']) || $data['sections'] === [] || count($data['sections']) > ($limits['sections'] ?? 10)) {
            throw new ContentGenerationUnavailable('generator_invalid_response', validationRule: 'metadata_shape', validationPath: 'metadata');
        }
        $claimMap = array_column($input->payload['claims'] ?? [], null, 'evidence_claim_id');
        $factMap = [];
        foreach (($input->payload['property']['facts'] ?? []) as $fact) {
            $factMap[$fact['path']] = $fact['value'];
        }
        $headings = [];
        $words = 0;
        $allSourceText = '';
        foreach ($claimMap as $claim) {
            $allSourceText .= ' '.$claim['statement'];
        } foreach ($factMap as $v) {
            $allSourceText .= ' '.(is_array($v) ? implode(' ', array_map('strval', $v)) : (string) $v);
        }
        foreach ($localMap as $item) {
            $allSourceText .= ' '.LocalGuideEvidence::sourceText($item);
        }
        if ($this->containsUnsafeMarkup($data['title']) || $this->containsUnsafeMarkup($data['excerpt'])) {
            throw new ContentGenerationUnavailable('grounding_failed');
        }
        $this->assertSpecificitySupported($data['title'].' '.$data['excerpt'], $allSourceText, 'metadata', $englishNumbers);
        foreach ($data['sections'] as $sectionIndex => $section) {
            if (! is_array($section) || ! $this->exactKeys($section, ['heading', 'paragraphs']) || ! is_string($section['heading']) || mb_strlen($section['heading']) < 2 || mb_strlen($section['heading']) > ($limits['heading'] ?? 160)
                || ! is_array($section['paragraphs']) || $section['paragraphs'] === [] || count($section['paragraphs']) > ($limits['paragraphs_per_section'] ?? 4)) {
                throw new ContentGenerationUnavailable('generator_invalid_response', validationRule: 'section_shape', validationPath: "sections.{$sectionIndex}.heading");
            }
            $norm = mb_strtolower(trim(preg_replace('/\s+/u', ' ', $section['heading'])));
            if (isset($headings[$norm])) {
                throw new ContentGenerationUnavailable('duplicate_draft');
            } $headings[$norm] = true;
            if ($this->containsUnsafeMarkup($section['heading'])) {
                throw new ContentGenerationUnavailable('grounding_failed');
            }
            $this->assertSpecificitySupported($section['heading'], $allSourceText, "sections.{$sectionIndex}.heading", $englishNumbers);
            foreach ($section['paragraphs'] as $paragraphIndex => $p) {
                $fieldPath = "sections.{$sectionIndex}.paragraphs.{$paragraphIndex}";
                if (! is_array($p) || ! $this->exactKeys($p, $localGuide ? ['text', 'evidence_claim_ids', 'property_fact_paths', 'local_evidence_ids'] : ['text', 'evidence_claim_ids', 'property_fact_paths']) || ! is_string($p['text']) || mb_strlen($p['text']) < 40 || mb_strlen($p['text']) > ($limits['paragraph'] ?? 1800)
                    || ! is_array($p['evidence_claim_ids']) || ! is_array($p['property_fact_paths'])
                    || ($localGuide && (! is_array($p['local_evidence_ids']) || ! array_is_list($p['local_evidence_ids'])))
                    || ($p['evidence_claim_ids'] === [] && $p['property_fact_paths'] === [] && ($p['local_evidence_ids'] ?? []) === [])) {
                    throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'paragraph_shape', validationPath: $fieldPath);
                }
                if ($this->containsUnsafeMarkup($p['text'])) {
                    throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'unsafe_markup', validationPath: $fieldPath);
                }
                $sourceText = '';
                $citedLocal = [];
                foreach ($p['local_evidence_ids'] ?? [] as $id) {
                    if (! is_int($id) || ! isset($localMap[$id])) {
                        throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'unknown_claim', validationPath: $fieldPath);
                    }
                    $citedLocal[] = $localMap[$id];
                    $sourceText .= ' '.LocalGuideEvidence::sourceText($localMap[$id]);
                }
                if ($localGuide && $citedLocal !== []) {
                    LocalGuideEvidence::validateDistances($p['text'], $citedLocal, $fieldPath);
                }
                foreach ($p['evidence_claim_ids'] as $id) {
                    if (! is_int($id) || ! isset($claimMap[$id])) {
                        throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'unknown_claim', validationPath: $fieldPath);
                    } $sourceText .= ' '.$claimMap[$id]['statement'];
                }
                foreach ($p['property_fact_paths'] as $path) {
                    if (! is_string($path) || ! array_key_exists($path, $factMap)) {
                        throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'unknown_property_fact', validationPath: $fieldPath);
                    } $v = $factMap[$path];
                    $sourceText .= ' '.(is_array($v) ? implode(' ', array_map('strval', $v)) : (string) $v);
                }
                $this->assertSpecificitySupported($p['text'], $sourceText, $fieldPath, $englishNumbers);
                PropertyArticleInput::assertPropertyContext($p, $input, $fieldPath);
                $words += $this->wordCount($p['text']);
            }
        }
        (new RejectRepeatedFaqs)->handle($data['sections']);
        EditorialEvidencePolicy::assertArticle($data, $input);
        $range = EffectiveContentWordRange::for($input);
        if ($words < $range['min'] || $words > $range['max']) {
            throw new ContentGenerationUnavailable('thin_content', validationRule: 'word_count', validationPath: 'body', observedWords: $words, rejectedDraft: $data);
        }

        PropertyArticleInput::assertCoverage($data, $input);

        return $data;
    }

    public static function schema(?GenerationInput $input = null): array
    {
        $ids = ['type' => 'array', 'items' => ['type' => 'integer']];
        $paths = ['type' => 'array', 'items' => ['type' => 'string']];
        $claimIds = array_column($input?->payload['claims'] ?? [], 'evidence_claim_id');
        $factPaths = array_column($input?->payload['property']['facts'] ?? [], 'path');
        if ($claimIds !== []) {
            $ids['items']['enum'] = $claimIds;
        }
        if ($factPaths !== []) {
            $paths['items']['enum'] = $factPaths;
        }
        $p = ['type' => 'object', 'additionalProperties' => false, 'required' => ['text', 'evidence_claim_ids', 'property_fact_paths'], 'properties' => ['text' => ['type' => 'string'], 'evidence_claim_ids' => $ids, 'property_fact_paths' => $paths]];
        if (isset($input?->payload['policy']['local_guide'])) {
            $localIds = array_column($input->payload['local_guide']['items'] ?? [], 'local_evidence_id');
            $p['required'][] = 'local_evidence_ids';
            $p['properties']['local_evidence_ids'] = ['type' => 'array', 'items' => $localIds === [] ? ['type' => 'integer'] : ['type' => 'integer', 'enum' => $localIds]];
        }

        return ['type' => 'object', 'additionalProperties' => false, 'required' => ['title', 'excerpt', 'sections'], 'properties' => [
            'title' => ['type' => 'string'], 'excerpt' => ['type' => 'string'], 'sections' => ['type' => 'array', 'items' => ['type' => 'object', 'additionalProperties' => false, 'required' => ['heading', 'paragraphs'], 'properties' => ['heading' => ['type' => 'string'], 'paragraphs' => ['type' => 'array', 'items' => $p]]]],
        ]];
    }

    private function exactKeys(array $data, array $expected): bool
    {
        $keys = array_keys($data);
        sort($keys);
        sort($expected);

        return $keys === $expected;
    }

    private function wordCount(string $text): int
    {
        preg_match_all('/[\pL\pN]+(?:[’\'][\pL\pN]+)*/u', $text, $m);

        return count($m[0]);
    }

    private function containsUnsafeMarkup(string $text): bool
    {
        return preg_match('/https?:\/\/|www\.|\[[^\]]+\]\(|<\/?[a-z][^>]*>|sk-ant-|api[_ -]?key/i', $text) === 1;
    }

    private function assertSpecificitySupported(string $text, string $source, string $path, bool $englishNumbers): void
    {
        preg_match_all('/\b\d+(?:[.,]\d+)*\b/u', $text, $a);
        preg_match_all('/\b\d+(?:[.,]\d+)*\b/u', $source, $b);
        $normalize = static function (string $number) use ($englishNumbers): string {
            // Accept equivalent English thousands formatting, never rounding or a different value.
            if ($englishNumbers && preg_match('/^\d{1,3}(?:,\d{3})+(?:\.\d+)?$/D', $number)) {
                $number = str_replace(',', '', $number);
            }

            return str_contains($number, '.') ? rtrim(rtrim($number, '0'), '.') : $number;
        };
        $allowed = array_flip(array_map($normalize, $b[0]));
        foreach (array_unique($a[0]) as $n) {
            if (! isset($allowed[$normalize($n)])) {
                throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'unsupported_number', validationPath: $path);
            }
        }
        foreach (['best', 'cheapest', '#1', 'number one', 'most popular', 'guaranteed', 'perfect'] as $term) {
            if (str_contains(mb_strtolower($text), $term) && ! str_contains(mb_strtolower($source), $term)) {
                throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'unsupported_superlative', validationPath: $path);
            }
        }
    }

    private function rejectDuplicateKeys(string $json): void
    {
        preg_match_all('/"(?:\\\\.|[^"\\\\])*"|[\[\]{},:]/s', $json, $tokens);
        $stack = [];
        foreach ($tokens[0] as $t) {
            if ($t === '{' || $t === '[') {
                $stack[] = ['o' => $t === '{', 'k' => $t === '{', 's' => []];
            } elseif ($t === '}' || $t === ']') {
                array_pop($stack);
            } elseif ($stack) {
                $i = array_key_last($stack);
                if ($t === ',' && $stack[$i]['o']) {
                    $stack[$i]['k'] = true;
                } elseif ($t[0] === '"' && $stack[$i]['k']) {
                    $k = json_decode($t, true, 4, JSON_THROW_ON_ERROR);
                    if (isset($stack[$i]['s'][$k])) {
                        throw new ContentGenerationUnavailable('generator_invalid_response');
                    } $stack[$i]['s'][$k] = 1;
                    $stack[$i]['k'] = false;
                }
            }
        }
    }
}
