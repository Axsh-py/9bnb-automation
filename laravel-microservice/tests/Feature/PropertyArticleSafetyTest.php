<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\BuildEditorialPlan;
use App\Domain\ContentGeneration\ComposeContentDraft;
use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\PropertyArticleInput;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use Illuminate\Support\Facades\Http;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class PropertyArticleSafetyTest extends TestCase
{
    public function test_topic_stay_context_gets_identity_citations_without_moving_the_property_guide_introduction(): void
    {
        $payload = ['request_kind' => 'property', 'claims' => [], 'property' => ['facts' => [
            ['path' => 'title', 'value' => 'Casa Patio'], ['path' => 'city', 'value' => 'Puebla'],
            ['path' => 'property_type', 'value' => 'House'], ['path' => 'bedrooms', 'value' => '3'],
        ]]];
        $guide = app(BuildEditorialPlan::class)->handle(new GenerationInput($payload));
        $this->assertSame(['title', 'city', 'property_type'], $guide['introduction_purpose']['property_fact_paths']);
        $this->assertSame(['bedrooms'], $guide['property_points']['property_fact_paths']);

        $payload['request_kind'] = 'property_topic';
        $payload['article_topic'] = ['angle' => 'Museums in Puebla'];
        $payload['property']['facts'] = [...$payload['property']['facts'],
            ['path' => 'listing_type', 'value' => 'dual'], ['path' => 'description', 'value' => 'A promotional description.'],
            ['path' => 'nightly_price', 'value' => '1500.00'], ['path' => 'currency', 'value' => 'MXN'],
        ];
        $topic = app(BuildEditorialPlan::class)->handle(new GenerationInput($payload));
        $this->assertSame([], $topic['introduction_purpose']['property_fact_paths']);
        $this->assertSame(['title', 'city', 'property_type', 'bedrooms'], $topic['property_points']['property_fact_paths']);
        $this->assertSame('optional_stay_context', $topic['fact_usage']['property:city']['allocated_to']);
        foreach (['listing_type', 'description', 'nightly_price', 'currency'] as $path) {
            $this->assertSame('omit_from_topic_article', $topic['fact_usage']['property:'.$path]['allocated_to']);
        }
    }

    public function test_citation_preflight_preserves_valid_stay_context_local_only_paragraphs_and_existing_guides(): void
    {
        $payload = ['request_kind' => 'property_topic', 'property' => ['facts' => [
            ['path' => 'title', 'value' => 'Casa Patio'], ['path' => 'city', 'value' => 'Puebla'],
            ['path' => 'property_type', 'value' => 'House'],
        ]]];
        $paragraph = ['text' => 'Casa Patio is a house in Puebla.', 'property_fact_paths' => ['title', 'city', 'property_type']];
        PropertyArticleInput::assertPropertyContext($paragraph, new GenerationInput($payload), 'sections.1.paragraphs.0');
        $paragraph = ['text' => 'The restaurant serves regional dishes in Puebla.', 'property_fact_paths' => []];
        PropertyArticleInput::assertPropertyContext($paragraph, new GenerationInput($payload), 'sections.0.paragraphs.0');
        $payload['request_kind'] = 'property';
        $paragraph = ['text' => 'Casa Patio is a house in Puebla.', 'property_fact_paths' => ['description']];
        PropertyArticleInput::assertPropertyContext($paragraph, new GenerationInput($payload), 'sections.0.paragraphs.0');
        $this->expectNotToPerformAssertions();
    }

    public function test_a_property_summary_cannot_be_counted_as_a_new_topic_article(): void
    {
        $input = new GenerationInput(['request_kind' => 'property_topic', 'local_guide' => ['items' => [['local_evidence_id' => 1], ['local_evidence_id' => 2]]], 'claims' => []]);
        $response = ['sections' => [['paragraphs' => [['text' => 'The house has bedrooms and a kitchen.', 'property_fact_paths' => ['description'], 'local_evidence_ids' => [], 'evidence_claim_ids' => []]]]]];

        try {
            PropertyArticleInput::assertCoverage($response, $input);
            $this->fail('A listing summary passed as a distinct local topic.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('topic_coverage', $error->validationRule);
        }
    }

    public static function topicRepairCases(): array
    {
        return [['proximity'], ['section_shape'], ['missing_identity'], ['opaque_booking']];
    }

    #[DataProvider('topicRepairCases')]
    public function test_current_writer_policy_receives_the_topic_brief_and_exact_citation_schema(string $failure): void
    {
        config(['content_generation.enabled' => true, 'destination_research.maintenance' => false,
            'destination_research.anthropic.api_key' => 'fixture-topic-writer-key']);
        Http::preventStrayRequests();
        $description = 'Patio Restaurant serves regional dishes in Puebla. Its menu includes mole poblano and seasonal vegetables. The dining room contains wooden tables and chairs, with framed photographs on the walls. The restaurant offers a menu of traditional dishes prepared with corn, beans, squash, tomatoes, peppers, onions, herbs, and spices. The printed menu describes the ingredients in the dishes, including the sauces served with the main courses. The restaurant also serves coffee, chocolate, fruit drinks, and desserts. A separate counter displays baked goods and pastries.';
        $policy = SharedEditorialWritingPolicy::apply(config('content_generation.policy'), EditorialCompositionPolicy::DEVELOPED_VERSION);
        $policy['limits']['min_words'] = 80;
        $payload = ['request_kind' => 'property_topic', 'content_type' => 'article', 'generation_mode' => 'full_draft', 'locale' => 'en',
            'policy' => $policy, 'property' => ['facts' => [
                ['path' => 'title', 'value' => 'Casa Patio'], ['path' => 'city', 'value' => 'Puebla'],
                ['path' => 'property_type', 'value' => 'House'], ['path' => 'listing_type', 'value' => 'dual'],
            ]], 'claims' => [], 'article_topic' => ['angle' => 'Regional dishes in Puebla.'],
            'local_guide' => ['items' => [['local_evidence_id' => 7, 'name' => 'Patio Restaurant', 'category' => 'restaurant',
                'description' => $description, 'distance_meters' => null]]]];
        $payload['editorial_plan'] = app(BuildEditorialPlan::class)->writerPlan(new GenerationInput($payload));
        $payload['article_retry_feedback'] = ['source_attempt_id' => 123, 'rewrite_number' => 0, 'findings' => [
            ['code' => 'previous_attempt_rejected', 'path' => 'body', 'repair' => 'Use exact citations and remove unsupported wording.'],
        ]];
        $input = new GenerationInput($payload);
        $answer = ['title' => 'Regional dishes at Patio Restaurant', 'excerpt' => 'A restaurant menu in Puebla.',
            'sections' => [['heading' => 'Food and dining', 'paragraphs' => [['text' => $description, 'property_fact_paths' => [],
                'local_evidence_ids' => [7], 'evidence_claim_ids' => []]]]]];
        $calls = 0;
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function ($request) use ($answer, $failure, &$calls) {
            $calls++;
            $this->assertStringContainsString(PropertyArticleInput::PROMPT, $request['system']);
            $this->assertArrayNotHasKey('tools', $request->data());
            $sent = json_decode($request['messages'][0]['content'], true);
            $this->assertSame('property_topic', $sent['request_kind']);
            $this->assertSame('Regional dishes in Puebla.', $sent['editorial_plan']['article_angle']);
            $this->assertStringContainsString('proximity between landmarks', implode(' ', $sent['editorial_plan']['topic_writing_checks']));
            $paragraph = $request['output_config']['format']['schema']['properties']['sections']['items']['properties']['paragraphs']['items'];
            $this->assertSame([7], $paragraph['properties']['local_evidence_ids']['items']['enum']);
            if ($calls === 1) {
                $this->assertSame(123, $sent['editorial_review']['source_attempt_id']);
                if ($failure === 'proximity') {
                    $answer['sections'][0]['paragraphs'][0]['text'] .= ' The restaurant is nearby.';
                } elseif ($failure === 'section_shape') {
                    $answer['sections'][0]['paragraphs'] = array_fill(0, 5, $answer['sections'][0]['paragraphs'][0]);
                } else {
                    $answer['sections'][] = ['heading' => 'Stay context', 'paragraphs' => [[
                        'text' => $failure === 'missing_identity'
                            ? 'Casa Patio is a house located in the city of Puebla.'
                            : 'The listing has a booking arrangement recorded as dual.',
                        'property_fact_paths' => $failure === 'missing_identity' ? ['property_type'] : ['listing_type'],
                        'local_evidence_ids' => [], 'evidence_claim_ids' => [],
                    ]]];
                }
            } else {
                $this->assertSame(1, $sent['editorial_review']['rewrite_number']);
                $expectedRepair = match ($failure) {
                    'proximity' => 'even when the source describes a relationship between two landmarks',
                    'section_shape' => '1-4 paragraphs per section',
                    default => 'Do not cite listing_type, nightly_price, currency or description',
                };
                $this->assertStringContainsString($expectedRepair, $sent['editorial_review']['findings'][0]['repair']);
                if (in_array($failure, ['missing_identity', 'opaque_booking'], true)) {
                    $this->assertSame('validation_topic_property_context', $sent['editorial_review']['findings'][0]['code']);
                    $this->assertSame('sections.1.paragraphs.0', $sent['editorial_review']['findings'][0]['path']);
                }
            }

            return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
                'content' => [['type' => 'text', 'text' => json_encode($answer, JSON_THROW_ON_ERROR)]]]);
        }]);

        $this->assertSame($answer, app(ComposeContentDraft::class)->handle($input));
        Http::assertSentCount(2);
    }
}
