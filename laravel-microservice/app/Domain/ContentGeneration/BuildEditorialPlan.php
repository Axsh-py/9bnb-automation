<?php

namespace App\Domain\ContentGeneration;

final class BuildEditorialPlan
{
    public function handle(GenerationInput $input): array
    {
        $facts = $input->payload['property']['facts'] ?? [];
        $identity = [];
        $property = [];
        $functions = [];
        $usage = [];
        foreach ($facts as $fact) {
            $reference = 'property:'.$fact['path'];
            $role = in_array($fact['path'], ['title', 'property_type', 'city', 'region', 'country'], true) ? 'orientation' : 'stay';
            if ($role === 'orientation') {
                $identity[] = $fact['path'];
            } else {
                $property[] = $fact['path'];
            }
            $usage[$reference] = ['allocated_to' => $role, 'state' => 'unused', 'later_use' => 'brief_reference_only'];
            $meaning = self::functionalMeaning($fact);
            if ($meaning !== null) {
                $functions[] = ['property_fact_path' => $fact['path'], ...$meaning];
            }
        }
        $venues = [];
        $food = [];
        $groups = [];
        foreach ($input->payload['local_guide']['items'] ?? [] as $item) {
            $id = $item['local_evidence_id'];
            $category = $item['category'] ?? '';
            if ($category === 'food') {
                $food[] = $id;
                $role = 'food';
            } else {
                $role = in_array($category, ['landmark', 'museum'], true) ? 'local_context' : 'local_options';
                $groups[$role][] = $id;
                $venues[] = ['evidence_id' => $id, 'entity' => $item['name'], 'section_purpose' => $role,
                    'visitor_relevance' => $this->relevance($item),
                    'facts_to_use' => ['category', 'distinct details in description; omit unknown attributes'],
                    'facts_already_used_elsewhere' => [], 'later_use' => 'name_only_in_optional_plan'];
            }
            $usage['local:'.$id] = ['allocated_to' => $role, 'state' => 'unused', 'later_use' => 'brief_reference_only'];
        }
        $claims = array_column($input->payload['claims'] ?? [], 'evidence_claim_id');
        foreach ($claims as $id) {
            $usage['claim:'.$id] = ['allocated_to' => 'destination_context', 'state' => 'unused', 'later_use' => 'brief_reference_only'];
        }

        $plan = ['version' => 'fact-allocation-v1',
            'article_angle' => $facts === [] ? 'Explain the distinct supplied destination claims in a coherent article.' : 'Orient the reader to the stay, then develop its features and only the supported local interests.',
            'introduction_purpose' => ['purpose' => 'Establish identity and angle in the excerpt; the first body section adds new information.', 'property_fact_paths' => $identity],
            'property_points' => ['purpose' => 'Explain layout and features without repeating the location introduction.', 'property_fact_paths' => $property, 'functional_meanings' => $functions],
            'local_sections' => array_map(fn ($role, $ids) => ['purpose' => $role, 'local_evidence_ids' => $ids], array_keys($groups), array_values($groups)),
            'venue_points' => $venues, 'food_points' => $food, 'destination_claims' => $claims,
            'itinerary_entities' => count($venues) >= 2 ? array_column(array_slice($venues, 0, 3), 'evidence_id') : [],
            'fact_usage' => $usage,
            'facts_to_avoid_repeating' => ['property identity/location after the excerpt', 'room counts and capacity after the stay section', 'full venue details in the optional plan'],
            'length_strategy' => 'Use distinct supported details; no padding, mandatory itinerary or editorial minimum word count.'];

        if (isset($input->payload['article_topic'])) {
            $plan['article_angle'] = $input->payload['article_topic']['angle'];
            $plan['introduction_purpose'] = ['purpose' => 'Establish the local topic in the excerpt; open the body with a distinct sourced detail.', 'property_fact_paths' => []];
            $plan['property_points']['purpose'] = 'Optional brief stay context at the end; keep the article focused on its selected local topic.';
            $plan['property_points']['property_fact_paths'] = array_values(array_diff([...$identity, ...$property], ['listing_type', 'nightly_price', 'currency', 'description']));
            foreach ($identity as $path) {
                $plan['fact_usage']['property:'.$path]['allocated_to'] = 'optional_stay_context';
            }
            foreach (['listing_type', 'nightly_price', 'currency', 'description'] as $path) {
                if (isset($plan['fact_usage']['property:'.$path])) {
                    $plan['fact_usage']['property:'.$path]['allocated_to'] = 'omit_from_topic_article';
                }
            }
            $plan['facts_to_avoid_repeating'] = ['local descriptions already developed earlier', 'room counts and amenities after the optional stay section'];
            $plan['itinerary_entities'] = [];
            $plan['topic_writing_checks'] = [
                'Keep the response within the supplied schema: no more than '.($input->payload['policy']['limits']['paragraphs_per_section'] ?? 4).' paragraphs per section, '.($input->payload['policy']['limits']['sections'] ?? 10).' sections, and '.($input->payload['policy']['limits']['excerpt'] ?? 320).' excerpt characters.',
                'Use plain theme headings. Do not collectively locate or characterize places from a fact supplied for only one place. Avoid inferred historic districts, oldest claims, visitor benefits, comparisons and causal explanations.',
                'When distance_meters is null, omit near, nearby, close to, walkable, walking-distance and travel-time expressions even if a source describes proximity between landmarks. Keep the other exact details without inventing replacement geography.',
                'Optional stay context must cite every mentioned identity, city, property type, room count and feature with its exact path. Omit raw booking codes, rates and marketing descriptions from this local-topic article.',
                'Each sentence should convey a distinct supplied fact. Keep a narrower article near the lower hard word bound when the catalogue is limited; never inflate it to the aspirational length with new assertions or repetition.',
            ];
        }

        return $plan;
    }

    public function writerPlan(GenerationInput $input): array
    {
        $plan = $this->handle($input);

        $plan['version'] = 'fact-allocation-v2';

        $plan['venue_points'] = array_map(
            static fn (array $venue): array => [
                'evidence_id' => $venue['evidence_id'],
                'visitor_relevance' => $venue['visitor_relevance'],
            ],
            $plan['venue_points'],
        );

        $compactUsage = [];

        foreach ($plan['fact_usage'] as $reference => $usage) {
            $compactUsage[$reference] = (string) $usage['allocated_to'];
        }

        $plan['fact_usage'] = $compactUsage;

        if (($input->payload['policy']['version'] ?? null) === EditorialCompositionPolicy::DEVELOPED_VERSION) {
            $plan['version'] = 'fact-allocation-v3';
            $plan['depth'] = (new EditorialDepthPlan)->for($input);
        }

        return $plan;
    }

    public static function functionalMeaning(array $fact): ?array
    {
        if (! preg_match('/^(amenities|features)\.\d+$/D', $fact['path'] ?? '') || ! is_string($fact['value'] ?? null)) {
            return null;
        }
        $value = mb_strtolower(trim(preg_replace('/[\s_-]+/u', ' ', $fact['value'])));

        return match ($value) {
            'kitchen' => ['group' => 'meals', 'meaning' => 'option to prepare meals; no equipment or meals provided implied'],
            'wifi', 'wi fi', 'wireless internet' => ['group' => 'connectivity', 'meaning' => 'internet connectivity; no speed, reliability or work suitability implied'],
            'tv', 'television' => ['group' => 'viewing', 'meaning' => 'watching television; no channels or subscriptions implied'],
            'washer', 'washing machine' => ['group' => 'laundry', 'meaning' => 'washing laundry; no supplies, cost or exclusive access implied'],
            'balcony' => ['group' => 'outdoor_space', 'meaning' => 'outdoor space; no views, furniture or privacy implied'],
            'pool', 'swimming pool' => ['group' => 'swimming', 'meaning' => 'swimming; no current availability, safety, heating or private access implied'],
            'parking', 'free parking', 'free parking on premises', 'parking on premises' => ['group' => 'parking', 'meaning' => 'parking available; preserve only explicitly supplied cost/location qualifiers'],
            default => null,
        };
    }

    private function relevance(array $item): string
    {
        if (isset($item['timely'])) {
            return $item['timely']['kind'] === 'event'
                ? 'Write connected travel-journal paragraphs around the explicitly sourced programme, weaving calendar dates including year and actual venue locality into natural sentences. Explain the documented subject for an interested visitor. Use an inviting factual heading, not a catalogue of event names or date/venue labels. Describe an announced schedule, never guaranteed availability, invented atmosphere, or proximity to the property.'
                : 'Explain the concrete sourced visitor-relevant change and its publication date; do not present evergreen facts as breaking news.';
        }

        return match ($item['category'] ?? '') {
            'museum' => 'Connect interest only to the museum subject and exhibits explicitly described.',
            'landmark' => 'Connect interest only to the supplied history, architecture or other described feature.',
            'park' => 'Use the explicitly described function or animals; the category alone does not prove recreation facilities.',
            'restaurant', 'cafe' => 'Connect interest only to documented food or service; no quality or popularity judgement.',
            default => preg_match('/\b(racing circuit|race track|circuito de carreras)\b/iu', $item['description'] ?? '')
                ? 'Interest in motorsport, only as a topic of the documented racing circuit; no events or visitor access implied.'
                : 'Lead with a distinct detail from the description; omit a relevance claim if it would require an assumption.',
        };
    }
}
