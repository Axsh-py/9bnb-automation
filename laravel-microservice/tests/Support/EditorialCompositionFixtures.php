<?php

namespace Tests\Support;

use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;

trait EditorialCompositionFixtures
{
    private function compositionInput(): GenerationInput
    {
        $values = ['title' => 'Casa Nopal', 'property_type' => 'Apartment', 'city' => 'Puebla', 'country' => 'Mexico',
            'bedrooms' => '3', 'bathrooms' => '2', 'guest_capacity' => '6',
            'amenities.0' => 'Kitchen', 'amenities.1' => 'Wifi', 'amenities.2' => 'TV', 'amenities.3' => 'Free parking on premises'];
        $policy = SharedEditorialWritingPolicy::apply(config('content_generation.policy'), EditorialCompositionPolicy::VERSION);
        $policy['limits']['min_words'] = 80;

        return new GenerationInput(['request_id' => 1, 'request_kind' => 'property', 'content_type' => 'article',
            'generation_mode' => 'full_draft', 'locale' => 'en', 'policy' => $policy,
            'property' => ['facts' => array_map(fn ($path, $value) => ['path' => $path, 'value' => $value], array_keys($values), array_values($values))],
            'claims' => [], 'local_guide' => ['items' => [
                ['local_evidence_id' => 71, 'name' => 'Iglesia Santa Cruz', 'category' => 'landmark', 'description' => 'Iglesia Santa Cruz dates to 1531 and has three arches.', 'distance_meters' => null],
                ['local_evidence_id' => 72, 'name' => 'Museo del Valle', 'category' => 'museum', 'description' => 'Museo del Valle displays pottery, woven textiles and historical photographs from the valley.', 'distance_meters' => null],
                ['local_evidence_id' => 73, 'name' => 'Zoologico del Valle', 'category' => 'park', 'description' => 'Visitors to Zoologico del Valle can see tigers, monkeys, elephants and giraffes.', 'distance_meters' => null],
                ['local_evidence_id' => 74, 'name' => 'Circuito Central', 'category' => 'attraction', 'description' => 'Circuito Central is a racing circuit in the municipality.', 'distance_meters' => null],
            ]]]);
    }

    private function paragraph(string $text, array $facts = [], array $local = []): array
    {
        return ['text' => $text, 'property_fact_paths' => $facts, 'evidence_claim_ids' => [], 'local_evidence_ids' => $local];
    }

    private function cleanComposition(): array
    {
        return ['title' => 'Casa Nopal and places to explore', 'excerpt' => 'Casa Nopal is an apartment in Puebla, Mexico.', 'sections' => [
            ['heading' => 'About the stay', 'paragraphs' => [
                $this->paragraph('With three bedrooms and two bathrooms, the apartment has room for up to six guests.', ['bedrooms', 'bathrooms', 'guest_capacity']),
                $this->paragraph('Prepare meals in the kitchen, use Wifi for internet connectivity, or watch television. Free parking on the premises is also included.', ['amenities.0', 'amenities.1', 'amenities.2', 'amenities.3']),
            ]],
            ['heading' => 'Exploring the area', 'paragraphs' => [
                $this->paragraph('For a look at local history, consider Iglesia Santa Cruz, which dates to 1531. Three arches distinguish the church.', [], [71]),
                $this->paragraph('Pottery, woven textiles and historical photographs bring the subject of the valley into focus at Museo del Valle.', [], [72]),
                $this->paragraph('At Zoologico del Valle, visitors can see tigers, monkeys, elephants and giraffes.', [], [73]),
                $this->paragraph('Visitors interested in motorsport may consider Circuito Central, a racing circuit in the municipality.', [], [74]),
            ]],
            ['heading' => 'A suggested plan', 'paragraphs' => [
                $this->paragraph('For your shortlist, start with Iglesia Santa Cruz and consider Museo del Valle next. Zoologico del Valle could be an additional option.', [], [71, 72, 73]),
            ]],
        ]];
    }

    private function repetitiveComposition(): array
    {
        $article = $this->cleanComposition();
        array_unshift($article['sections'][0]['paragraphs'], $this->paragraph('Casa Nopal is an apartment located in Puebla, Mexico.', ['title', 'property_type', 'city', 'country']));
        $article['sections'][0]['paragraphs'][2] = $this->paragraph('The apartment includes a kitchen, Wifi, a TV and free parking on premises.', ['amenities.0', 'amenities.1', 'amenities.2', 'amenities.3']);
        $article['sections'][1]['paragraphs'][0]['text'] = 'Iglesia Santa Cruz is a church dating to 1531 with three arches.';
        $article['sections'][1]['paragraphs'][1]['text'] = 'Museo del Valle is a museum displaying pottery, woven textiles and historical photographs from the valley.';
        $article['sections'][1]['paragraphs'][2]['text'] = 'Zoologico del Valle is a zoo where visitors can see tigers, monkeys, elephants and giraffes.';
        $article['sections'][2]['paragraphs'][0]['text'] = 'Begin with Iglesia Santa Cruz, dating to 1531 with three arches, then Museo del Valle for pottery, woven textiles and historical photographs. Consider Zoologico del Valle to see tigers, monkeys, elephants and giraffes.';

        return $article;
    }

    private function providerMessage(array $response): array
    {
        return ['type' => 'message', 'role' => 'assistant', 'model' => 'claude-sonnet-5', 'stop_reason' => 'end_turn',
            'content' => [['type' => 'text', 'text' => json_encode($response, JSON_THROW_ON_ERROR)]]];
    }
}
