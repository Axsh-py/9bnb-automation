<?php

namespace App\Domain\ContentGeneration;

final class ReviewEditorialQuality
{
    /** Findings are conservative, observable repairs, never a subjective quality score. */
    public function handle(array $article, GenerationInput $input): array
    {
        $findings = [];
        $rows = [];
        $facts = array_column($input->payload['property']['facts'] ?? [], 'value', 'path');
        $items = array_column($input->payload['local_guide']['items'] ?? [], null, 'local_evidence_id');
        $usage = (new BuildEditorialPlan)->handle($input)['fact_usage'];
        foreach ($usage as &$entry) {
            $entry['used_at'] = [];
        }
        unset($entry);
        $excerpt = ['text' => $article['excerpt'], 'path' => 'metadata', 'section' => -1, 'refs' => [], 'local' => [], 'plan' => false];
        $developed = ($input->payload['policy']['version'] ?? null) === EditorialCompositionPolicy::DEVELOPED_VERSION;
        if ($developed && $this->unsupportedProximityWording($article['title'].' '.$article['excerpt'], array_keys($items), $items)) {
            $this->add($findings, 'unsupported_proximity_wording', 'metadata', null,
                'Remove unsupported proximity from the title and excerpt. Keep a factual property/destination identity; do not infer airport, vineyard, neighbourhood or route proximity from a marketing description.');
        }
        $natural = in_array($input->payload['policy']['version'] ?? null, [EditorialCompositionPolicy::NATURAL_VERSION, EditorialCompositionPolicy::DEVELOPED_VERSION], true);
        if ($natural && ($input->payload['locale'] ?? '') === 'en') {
            $this->reviewBoilerplate($findings, $article['title'].' '.$article['excerpt'], 'metadata');
        }
        foreach ($facts as $path => $value) {
            if (is_scalar($value) && mb_strlen((string) $value) >= 3 && $this->contains($excerpt['text'], (string) $value)) {
                $excerpt['refs'][] = 'property:'.$path;
                $usage['property:'.$path]['state'] = 'used';
                $usage['property:'.$path]['used_at'][] = 'metadata';
            }
        }
        if (($input->payload['locale'] ?? '') === 'en' && preg_match('/\b(introduced here|the source (states|documents)|according to the evidence|the listing records)\b/i', $excerpt['text'])) {
            $this->add($findings, 'research_report_prose', 'metadata', null, 'Use a direct article angle instead of narrating the article or research process.');
        }
        $previousSections = [];
        foreach ($article['sections'] as $si => $section) {
            $sectionRows = [];
            foreach ($section['paragraphs'] as $pi => $paragraph) {
                $path = "sections.{$si}.paragraphs.{$pi}";
                $refs = array_merge(array_map(fn ($p) => 'property:'.$p, $paragraph['property_fact_paths']),
                    array_map(fn ($id) => 'claim:'.$id, $paragraph['evidence_claim_ids']),
                    array_map(fn ($id) => 'local:'.$id, $paragraph['local_evidence_ids'] ?? []));
                $row = ['text' => $paragraph['text'], 'path' => $path, 'section' => $si, 'refs' => $refs,
                    'local' => $paragraph['local_evidence_ids'] ?? [],
                    'plan' => (bool) preg_match('/\b(plan|planning|itinerary|itinerario|itinerário|recorrido)\b/iu', $section['heading'])];
                foreach ($refs as $reference) {
                    if (isset($usage[$reference])) {
                        $usage[$reference]['state'] = 'used';
                        $usage[$reference]['used_at'][] = $path;
                    }
                }
                if ($si === 0 && ($this->similar($excerpt['text'], $row['text']) || $this->repeatedIntroduction($excerpt, $row, $facts))) {
                    $this->add($findings, 'intro_duplicates_property_overview', $path, 'metadata', 'Give the first body section new details; remove the paraphrased introduction.');
                }
                foreach ($previousSections as $prior) {
                    if ($this->similar($prior['text'], $row['text']) || $this->sameFactCluster($prior, $row)) {
                        $this->add($findings, 'adjacent_section_redundancy', $path, $prior['path'], 'Merge the repeated fact cluster or add distinct cited information.');
                        break;
                    }
                    if ($this->repeatedIntroduction($prior, $row, $facts)) {
                        $this->add($findings, 'repeated_property_introduction', $path, $prior['path'], 'Remove the repeated property/location introduction.');
                    }
                }
                if (! $row['plan']) {
                    foreach ($rows as $prior) {
                        if ($prior['section'] >= $si - 1 || array_intersect($prior['refs'], $row['refs']) === []) {
                            continue;
                        }
                        if ($this->sameFactCluster($prior, $row) || $this->similar($prior['text'], $row['text'])) {
                            $this->add($findings, 'fact_reexplained', $path, $prior['path'], 'Reference this earlier detail briefly or omit it; use remaining distinct facts instead of explaining it again.');
                            break;
                        }
                    }
                }
                if (in_array($input->payload['policy']['version'] ?? null, [EditorialCompositionPolicy::GROUNDED_VERSION, EditorialCompositionPolicy::NATURAL_VERSION, EditorialCompositionPolicy::DEVELOPED_VERSION], true)
                    && $this->unsupportedProximityWording($row['text'], $row['local'], $items)) {
                    $this->add(
                        $findings,
                        'unsupported_proximity_wording',
                        $path,
                        null,
                        'Remove the unsupported proximity wording. When distance_meters is null, retain only the cited non-proximity detail.'
                    );
                }
                if (($input->payload['locale'] ?? '') === 'en') {
                    if ($natural) {
                        $this->reviewBoilerplate($findings, $row['text'], $path);
                    }
                    $functional = array_filter($paragraph['property_fact_paths'], fn ($ref) => BuildEditorialPlan::functionalMeaning(['path' => $ref, 'value' => $facts[$ref] ?? null]) !== null);
                    if (count($functional) >= 3 && preg_match('/\b(has|includes?|offers?|features|amenities)\b/i', $row['text'])
                        && ! preg_match('/\b(prepar\w*|cook\w*|connect\w*|internet|watch\w*|viewing|laundry|wash\w*|swim\w*|outdoor space)\b/i', $row['text'])
                        && count($this->words($row['text'])) <= 65) {
                        $this->add($findings, 'amenity_list_style', $path, null, 'Group the cited features by narrow supported function; no extra amenities, benefits or padding.');
                    }
                    if (preg_match('/\b(introduced here|the source (states|documents)|according to the evidence|the listing records|evidence shows)\b/i', $row['text'])) {
                        $this->add($findings, 'research_report_prose', $path, null, 'State the supported detail directly; remove narration of the article or research process.');
                    }
                }
                if ($row['plan']) {
                    foreach ($rows as $prior) {
                        $shared = array_intersect($prior['local'], $row['local']);
                        if ($shared === [] || $prior['plan']) {
                            continue;
                        }
                        $names = array_map(fn ($id) => $items[$id]['name'] ?? '', $row['local']);
                        $oldDetails = $this->detailWords($prior['text'], $names);
                        $newDetails = $this->detailWords($row['text'], $names);
                        if ($this->similar($prior['text'], $row['text']) || count(array_intersect($oldDetails, $newDetails)) >= 4) {
                            $this->add($findings, 'itinerary_repeats_prior_facts', $path, $prior['path'], 'Organize the named choices; remove dates, exhibit/species lists and descriptions already explained.');
                            break;
                        }
                    }
                }
                $rows[] = $row;
                $sectionRows[] = $row;
            }
            if ($developed && $this->unsupportedProximityWording($section['heading'], array_merge(...array_column($sectionRows, 'local')), $items)) {
                $this->add($findings, 'unsupported_proximity_wording', "sections.{$si}.heading", null,
                    'Use a neutral topic heading without unsupported proximity. A city-level local catalogue does not establish that these places are near the property.');
            }
            $previousSections = $sectionRows;
        }
        if (($input->payload['locale'] ?? '') === 'en') {
            $venueRows = array_filter($rows, fn ($row) => ! $row['plan'] && $row['local'] !== []);
            $definitions = [];
            foreach ($venueRows as $row) {
                foreach ($row['local'] as $id) {
                    $name = $items[$id]['name'] ?? '';
                    if ($name !== '' && preg_match('/^'.preg_quote($name, '/').'\s+(is|are)\b/iu', trim($row['text']))) {
                        $definitions[] = $row;
                        break;
                    }
                }
            }
            if (count($definitions) >= 3 && count($definitions) / max(1, count($venueRows)) >= 0.6) {
                $this->add($findings, 'venue_template_repetition', $definitions[0]['path'], null, 'Vary the venue openings using the distinct supported subject or detail; avoid a repeated category-definition template.');
            }
            $stems = [];
            foreach ($rows as $row) {
                $words = $this->words($row['text']);
                if (count($words) >= 8) {
                    $stems[implode(' ', array_slice($words, 0, 3))][] = $row['path'];
                }
            }
            foreach ($stems as $paths) {
                if (count($paths) >= 3) {
                    $this->add($findings, 'repeated_sentence_stem', $paths[2], $paths[0], 'Vary the repeated opening while retaining the exact factual meaning.');
                }
            }
        }
        foreach ($usage as &$entry) {
            $entry['first_used_at'] = $entry['used_at'][0] ?? null;
        }
        unset($entry);

        if (($input->payload['policy']['version'] ?? null) === EditorialCompositionPolicy::DEVELOPED_VERSION) {
            $findings = array_merge($findings, (new EditorialDepthPlan)->findings($article, $input));
        }

        return ['findings' => array_values($findings), 'fact_usage' => $usage];
    }

    public function assertClean(array $article, GenerationInput $input): void
    {
        if (EditorialCompositionPolicy::appliesTo($input) && $this->handle($article, $input)['findings'] !== []) {
            throw new ContentGenerationUnavailable('generator_invalid_response', validationRule: 'editorial_quality', validationPath: 'body');
        }
    }

    private function add(array &$findings, string $code, string $path, ?string $related, string $repair): void
    {
        $findings[$code.':'.$path] = ['code' => $code, 'path' => $path, 'related_path' => $related, 'repair' => $repair];
    }

    private function reviewBoilerplate(array &$findings, string $text, string $path): void
    {
        if (preg_match('/\b(something for everyone|unforgettable experience|perfect getaway|nestled in|boasting an? |hidden gem|look no further|whether you are looking for)\b/iu', $text)) {
            $this->add($findings, 'promotional_boilerplate', $path, null,
                'Replace the generic sales phrase with a distinct cited detail or omit it. Do not invent a hook, experience or guest benefit.');
        }
    }

    private function sameFactCluster(array $a, array $b): bool
    {
        foreach (array_merge($a['refs'], $b['refs']) as $ref) {
            if (! str_starts_with($ref, 'property:') || $ref === 'property:description') {
                return false;
            }
        }
        $detail = fn ($refs) => array_values(array_filter($refs, fn ($ref) => str_starts_with($ref, 'property:')
            && ! in_array($ref, ['property:title', 'property:property_type', 'property:city', 'property:region', 'property:country', 'property:description'], true)));
        $left = $detail($a['refs']);
        $right = $detail($b['refs']);

        return count($left) >= 2 && count($right) >= 2 && array_diff($a['refs'], $b['refs']) === [] && array_diff($b['refs'], $a['refs']) === [];
    }

    private function repeatedIntroduction(array $a, array $b, array $facts): bool
    {
        if (! isset($facts['title']) || ! $this->contains($a['text'], $facts['title']) || ! $this->contains($b['text'], $facts['title'])) {
            return false;
        }
        $common = 0;
        foreach (['property_type', 'city', 'region', 'country'] as $path) {
            if (isset($facts[$path]) && $this->contains($a['text'], $facts[$path]) && $this->contains($b['text'], $facts[$path])) {
                $common++;
            }
        }
        $new = array_filter(array_diff($b['refs'], $a['refs']), fn ($ref) => ! in_array($ref, ['property:title', 'property:description', 'property:property_type', 'property:city', 'property:region', 'property:country'], true));

        return $common >= 2 && count($new) < 2;
    }

    /** Shared citations alone do not prove repetition: compare the expressed details. */
    private function similar(string $a, string $b): bool
    {
        foreach (preg_split('/[.!?]+\s*/u', $a, -1, PREG_SPLIT_NO_EMPTY) as $left) {
            $wa = $this->detailWords($left);
            foreach (preg_split('/[.!?]+\s*/u', $b, -1, PREG_SPLIT_NO_EMPTY) as $right) {
                $wb = $this->detailWords($right);
                $min = min(count($wa), count($wb));
                $max = max(count($wa), count($wb));
                if ($min >= 6 && $max <= $min * 1.5 && (2 * count(array_intersect($wa, $wb)) / (count($wa) + count($wb))) >= 0.82) {
                    return true;
                }
            }
        }

        return false;
    }

    private function unsupportedProximityWording(
        string $text,
        array $localIds,
        array $items
    ): bool {
        if ($localIds === [] || ! $this->hasProximityWording($text)) {
            return false;
        }

        $cited = [];

        foreach (array_values(array_unique($localIds)) as $id) {
            if (isset($items[$id]) && is_array($items[$id])) {
                $cited[] = $items[$id];
            }
        }

        if ($cited === []) {
            return false;
        }

        $withoutDistance = array_values(array_filter(
            $cited,
            fn (array $item) => ! array_key_exists('distance_meters', $item)
                || $item['distance_meters'] === null
        ));

        if ($withoutDistance === []) {
            return false;
        }

        /*
         * If every cited local item lacks a server-computed distance,
         * any proximity expression in this paragraph is unsupported.
         */
        if (count($withoutDistance) === count($cited)) {
            return true;
        }

        /*
         * Mixed paragraph: only reject when the null-distance item's
         * own sentence contains the proximity wording.
         */
        $sentences = preg_split(
            '/(?<=[.!?])\s+/u',
            $text,
            -1,
            PREG_SPLIT_NO_EMPTY
        ) ?: [];

        foreach ($withoutDistance as $item) {
            $name = trim((string) ($item['name'] ?? ''));

            if ($name === '') {
                continue;
            }

            foreach ($sentences as $sentence) {
                if ($this->contains($sentence, $name)
                    && $this->hasProximityWording($sentence)) {
                    return true;
                }
            }
        }

        return false;
    }

    private function hasProximityWording(string $text): bool
    {
        return (bool) preg_match(
            '/\b(?:'
            .'nearby'
            .'|near'
            .'|close\s+to'
            .'|walkable'
            .'|walking\s+distance'
            .'|steps?\s+away'
            .'|minutes?\s+(?:away|from)'
            .'|short\s+(?:walk|drive|trip)'
            .'|easy\s+to\s+reach'
            .'|within\s+\d+(?:\.\d+)?\s*(?:m|km|mi|miles?|kilomet(?:er|re)s?)'
            .'|cerca(?:no|na|nos|nas)?(?:\s+de)?'
            .'|perto\s+de'
            .'|près\s+de'
            .'|proche\s+de'
            .'|vicino\s+a'
            .'|in\s+der\s+nähe'
            .')\b/iu',
            $text
        );
    }

    private function detailWords(string $text, array $names = []): array
    {
        foreach ($names as $name) {
            if ($name !== '') {
                $text = str_ireplace($name, '', $text);
            }
        }
        $stop = explode(' ', 'a an the is are was were be been being to of in at on for with and or as by it its this that those these from has have can could may might would visitors visitor visit exploring explore begin then before after continue consider option options stop stops shortlist another your their through into also such among local');

        return array_values(array_diff(array_unique($this->words($text)), $stop));
    }

    private function words(string $text): array
    {
        return preg_split('/[^\pL\pN]+/u', mb_strtolower($text), -1, PREG_SPLIT_NO_EMPTY);
    }

    private function contains(string $text, string $value): bool
    {
        return str_contains(' '.implode(' ', $this->words($text)).' ', ' '.implode(' ', $this->words($value)).' ');
    }
}
