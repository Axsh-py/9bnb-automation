<?php

namespace Tests\Unit;

use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\EffectiveContentWordRange;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\LocalGuideEvidence;
use App\Domain\ContentGeneration\ValidateContentDraftResponse;
use PHPUnit\Framework\TestCase;

class LocalGuideValidationTest extends TestCase
{
    public function test_distance_requires_exact_server_measurement(): void
    {
        LocalGuideEvidence::validateDistances('A straight-line distance of 1500 meters.', [['distance_meters' => 1500]], 'body');
        LocalGuideEvidence::validateDistances('A straight-line distance of 1.5 km.', [['distance_meters' => 1500]], 'body');
        $this->addToAssertionCount(2);
        foreach ([['text' => 'It is 2 km away.', 'items' => [['distance_meters' => 1500]]],
            ['text' => 'It is within 10 km.', 'items' => [['distance_meters' => null]]]] as $case) {
            try {
                LocalGuideEvidence::validateDistances($case['text'], $case['items'], 'body');
                $this->fail('Estimated distance accepted.');
            } catch (ContentGenerationUnavailable $error) {
                $this->assertSame('unsupported_distance', $error->validationRule);
            }
        }
    }

    public function test_unknown_local_ids_fabricated_links_and_superlatives_are_rejected(): void
    {
        $text = 'Patio Restaurant serves regional dishes in Puebla. Its menu includes mole poblano and seasonal vegetables. The dining room contains wooden tables and chairs, with framed photographs on the walls. The restaurant offers a menu of traditional dishes prepared with corn, beans, squash, tomatoes, peppers, onions, herbs, and spices. The printed menu describes the ingredients in the dishes, including the sauces served with the main courses. The restaurant also serves coffee, chocolate, fruit drinks, and desserts. A separate counter displays baked goods and pastries.';
        $input = new GenerationInput(['request_kind' => 'property', 'locale' => 'en', 'content_type' => 'article', 'policy' => ['local_guide' => []],
            'property' => ['facts' => []], 'claims' => [], 'local_guide' => ['items' => [['local_evidence_id' => 1, 'name' => 'Patio Restaurant', 'description' => $text, 'distance_meters' => null]]]]);
        $base = ['title' => 'Patio Restaurant', 'excerpt' => 'Regional dishes at Patio Restaurant in Puebla.', 'sections' => [['heading' => 'Dining in Puebla', 'paragraphs' => [
            ['text' => $text, 'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => [1]],
        ]]]];
        $this->assertSame($base, (new ValidateContentDraftResponse)->handle(json_encode($base), $input));
        foreach (['unknown_claim', 'unsafe_markup', 'unsupported_superlative'] as $rule) {
            $response = $base;
            if ($rule === 'unknown_claim') {
                $response['sections'][0]['paragraphs'][0]['local_evidence_ids'] = [999];
            } else {
                $response['sections'][0]['paragraphs'][0]['text'] .= $rule === 'unsafe_markup' ? ' Visit https://invented.example.com/.' : ' It is the best restaurant.';
            }
            try {
                (new ValidateContentDraftResponse)->handle(json_encode($response), $input);
                $this->fail('Unsupported content accepted.');
            } catch (ContentGenerationUnavailable $error) {
                $this->assertSame($rule, $error->validationRule);
            }
        }
        $this->assertLessThan(600, EffectiveContentWordRange::for($input)['min']);
    }
}
