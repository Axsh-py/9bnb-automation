<?php

namespace Tests\Unit;

use App\Domain\SeoContentPlanning\DeterministicSeoStructure;
use App\Domain\SeoContentPlanning\PlanningInput;
use App\Domain\SeoContentPlanning\PlanningUnavailable;
use App\Domain\SeoContentPlanning\ValidateSeoPlanResponse;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class SeoContentPlanningResponseTest extends TestCase
{
    public static function fixture(): PlanningInput
    {
        $policy = require __DIR__.'/../../config/seo_content_planning.php';
        $node = static fn (string $text, array $ids = []) => ['text' => $text, 'evidence_claim_ids' => $ids];

        return new PlanningInput(['opportunity' => ['id' => 1, 'action' => 'create', 'content_type' => 'article'], 'locale' => 'en',
            'policy' => $policy['policy'], 'claims' => [['evidence_claim_id' => 10, 'statement' => 'Puebla museum opened on 2026-09-19.']],
            'allowed_search_intents' => ['informational'], 'allowed_schema_intents' => ['Article', 'BlogPosting', 'BreadcrumbList'],
            'allowed_update_scopes' => ['initial_structure'], 'catalogue' => [
                'phrases' => [$node('Puebla visitor information', [10]), $node('Puebla travel context', [10]), $node('Puebla museum opened on 2026-09-19.', [10])],
                'headings' => [$node('Overview'), $node('What to know'), $node('Puebla museum opened on 2026-09-19.', [10])],
                'questions' => [$node('What should visitors know about Puebla?')],
            ]]);
    }

    public function test_exact_supported_structure_is_valid_and_has_no_metrics_or_body(): void
    {
        $input = self::fixture();
        $response = app(DeterministicSeoStructure::class)->handle($input);
        $response['outline'][0]['h3'][] = $input->payload['catalogue']['headings'][1];
        $response['supporting_topics'][] = $input->payload['catalogue']['phrases'][1];
        $response['faq_questions'] = $input->payload['catalogue']['questions'];
        $this->assertSame($response, app(ValidateSeoPlanResponse::class)->handle(json_encode($response), $input));
        $this->assertSame('Puebla museum opened on 2026-09-19.', $response['primary_topic']['text']);
        $this->assertSame(['text', 'evidence_claim_ids'], array_keys($response['seo_title']));
        $this->assertArrayNotHasKey('body', $response);
        $this->assertArrayNotHasKey('search_volume', $response);
    }

    public function test_wire_catalogue_excludes_text_exceeding_each_fields_limit(): void
    {
        $payload = self::fixture()->payload;
        $long = str_repeat('Long neutral phrase ', 5);
        $payload['catalogue']['phrases'][] = ['text' => $long, 'evidence_claim_ids' => [10]];
        $schema = ValidateSeoPlanResponse::schema(new PlanningInput($payload))['properties'];
        $this->assertNotContains($long, $schema['seo_title']['properties']['text']['enum']);
        $this->assertContains($long, $schema['meta_description']['properties']['text']['enum']);
        $this->assertSame([10], $schema['primary_topic']['properties']['evidence_claim_ids']['items']['enum']);
    }

    public static function invalidResponses(): array
    {
        return [
            'extra identity' => ['locale', 'es'], 'action rewrite' => ['action', 'update'], 'target selection' => ['target_content_id', 123],
            'fake volume' => ['search_volume', 5000], 'fake CPC' => ['cpc', 3.2], 'fake difficulty' => ['keyword_difficulty', 2],
            'fake ranking' => ['ranking_position', 1], 'fake traffic' => ['projected_visits', 1000], 'fake trend' => ['trend_percentage', 20],
            'fake CTR' => ['click_through_rate', 0.3], 'body prose' => ['body', 'An introduction.'], 'faq answers' => ['faq_questions.0.answer', 'Unsupported answer.'],
            'media' => ['image_prompt', 'A picture.'], 'internal links' => ['internal_links', ['https://cms.example/private']],
            'JSON LD' => ['json_ld', ['@type' => 'Article']], 'slug output' => ['slug_candidate', '../../private'],
            'canonical URL' => ['canonical_url', 'https://cms.example/preview?token=fixture'], 'nested URL' => ['outline.0.h2.url', 'https://cms.example'],
            'unsupported number' => ['seo_title.text', 'Puebla: 10 minutes from the airport'], 'unsupported year' => ['h1.text', 'Puebla travel 2028'],
            'unsupported best' => ['seo_title.text', 'Best Puebla hotels'], 'unsupported cheapest' => ['seo_title.text', 'Cheapest Puebla hotels'],
            'unsupported top' => ['seo_title.text', 'Top Puebla attractions'], 'unsupported ultimate' => ['seo_title.text', 'Ultimate Puebla guide'],
            'popularity claim' => ['primary_topic.text', 'Popular high-volume Puebla keywords'], 'foreign location' => ['primary_topic.text', 'Cancun travel guide'],
            'changed fact' => ['outline.0.h2.text', 'Puebla museum closed on 2026-09-19.'], 'foreign evidence' => ['outline.0.h2.evidence_claim_ids', [23]],
            'duplicate evidence' => ['seo_title.evidence_claim_ids', [10, 10]], 'string evidence ID' => ['seo_title.evidence_claim_ids', ['10']],
            'boolean ID' => ['h1.evidence_claim_ids', [true]], 'zero ID' => ['h1.evidence_claim_ids', [0]],
            'full URL text' => ['meta_description.text', 'https://cms.example/preview?token=secret'],
            'code fence' => ['meta_description.text', '```article```'], 'article introduction' => ['introduction', 'Welcome to Puebla.'],
            'arbitrary intent' => ['search_intent', 'commercial_investigation'], 'arbitrary update scope' => ['update_scope', 'full_rewrite'],
            'incompatible schema' => ['schema_intents', ['FAQPage']], 'schema properties' => ['schema_intents', [['type' => 'Article']]],
            'duplicate schema' => ['schema_intents', ['Article', 'Article']], 'empty schema' => ['schema_intents', []],
            'missing primary' => ['primary_topic', null], 'multiple primaries' => ['primary_topic', []], 'empty outline' => ['outline', []],
            'topic count' => ['supporting_topics', 'excess_topics'], 'section count' => ['outline', 'excess_sections'], 'h3 count' => ['outline.0.h3', 'excess_h3'],
            'faq count' => ['faq_questions', 'excess_faq'], 'duplicate topics' => ['supporting_topics', 'duplicate_topic'],
            'duplicate questions' => ['faq_questions', 'duplicate_faq'], 'title limit' => ['seo_title.text', str_repeat('x', 66)],
            'meta limit' => ['meta_description.text', str_repeat('x', 161)], 'H1 limit' => ['h1.text', str_repeat('x', 121)],
            'heading limit' => ['outline.0.h2.text', str_repeat('x', 161)], 'question premise' => ['faq_questions.0.text', 'Why is admission $10?'],
            'heading prose field' => ['outline.0.body', 'Complete section paragraphs.'],
        ];
    }

    #[DataProvider('invalidResponses')]
    public function test_malformed_or_unsupported_response_is_rejected_whole(string $path, mixed $value): void
    {
        $input = self::fixture();
        $response = app(DeterministicSeoStructure::class)->handle($input);
        $response['faq_questions'] = $input->payload['catalogue']['questions'];
        $value = match ($value) {
            'excess_topics' => array_fill(0, 9, $response['primary_topic']),
            'excess_sections' => array_fill(0, 13, $response['outline'][0]),
            'excess_h3' => array_fill(0, 5, $response['outline'][0]['h2']),
            'excess_faq' => array_fill(0, 9, $response['faq_questions'][0]),
            'duplicate_topic' => [$response['primary_topic']], 'duplicate_faq' => array_fill(0, 2, $response['faq_questions'][0]),
            default => $value,
        };
        data_set($response, $path, $value);
        $this->expectException(PlanningUnavailable::class);
        app(ValidateSeoPlanResponse::class)->handle(json_encode($response), $input);
    }

    public function test_duplicate_json_keys_including_escaped_nested_keys_are_rejected(): void
    {
        $input = self::fixture();
        $json = json_encode(app(DeterministicSeoStructure::class)->handle($input));
        $variants = ['not JSON', '[]', 'prose '.$json, $json.' prose', '{"search_intent":"informational",'.substr($json, 1),
            str_replace('"text":', '"t\\u0065xt":"ignored","text":', $json),
            str_replace('"supporting_topics":[]', '"supporting_topics":{}', $json)];
        foreach ($variants as $variant) {
            try {
                app(ValidateSeoPlanResponse::class)->handle($variant, $input);
                $this->fail('Ambiguous or malformed JSON accepted.');
            } catch (PlanningUnavailable $error) {
                $this->assertSame('planner_invalid_response', $error->reason);
            }
        }
    }

    public function test_normalization_rejects_case_and_spacing_equivalent_topics(): void
    {
        $p = self::fixture()->payload;
        $p['catalogue']['phrases'][] = ['text' => 'PUEBLA  MUSEUM OPENED ON 2026-09-19.', 'evidence_claim_ids' => [10]];
        $input = new PlanningInput($p);
        $response = app(DeterministicSeoStructure::class)->handle($input);
        $response['supporting_topics'] = [end($p['catalogue']['phrases'])];
        $this->expectException(PlanningUnavailable::class);
        app(ValidateSeoPlanResponse::class)->handle(json_encode($response), $input);
    }
}
