<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use App\Infrastructure\Anthropic\AnthropicContentDraftGenerator;
use Illuminate\Http\Client\Factory;
use Illuminate\Support\Facades\Http;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class LocalGuideWriterProviderTest extends TestCase
{
    public static function editorialContentTypes(): array
    {
        $types = [
            'property-only' => ['property', 'article', false, 'full_draft', 'en'],
            'property-and-guide' => ['property', 'article', true, 'full_draft', 'en'],
            'localized-property' => ['property', 'article', false, 'full_draft', 'es'],
            'destination-blog' => ['opportunity', 'article', false, 'full_draft', 'en'],
            'destination-guide' => ['opportunity', 'destination_guide', false, 'full_draft', 'en'],
            'destination-page' => ['opportunity', 'destination_page', false, 'full_draft', 'en'],
            'faq' => ['opportunity', 'faq', false, 'full_draft', 'en'],
            'update-patch' => ['opportunity', 'article', false, 'update_patch', 'en'],
        ];
        $cases = [];
        foreach ([SharedEditorialWritingPolicy::VERSION, SharedEditorialWritingPolicy::REFINED_VERSION] as $version) {
            foreach ($types as $name => $arguments) {
                $cases[$version.':'.$name] = [...$arguments, $version];
            }
        }

        return $cases;
    }

    #[DataProvider('editorialContentTypes')]
    public function test_versioned_editorial_instructions_reach_all_public_prose_without_changing_reference_contracts(string $kind, string $type, bool $local, string $mode, string $locale, string $version): void
    {
        config(['content_generation.enabled' => true, 'destination_research.maintenance' => false,
            'destination_research.anthropic.api_key' => 'fixture-editorial-writer-key']);
        Http::preventStrayRequests();
        $text = 'A kitchen, a dining room and a covered terrace are part of Casa Patio in Puebla. In the kitchen, a stove and oven sit alongside a refrigerator, sink and preparation counter. A wooden table and chairs furnish the dining room. The living room brings together a sofa, armchairs, bookshelves and framed prints. Outside, the patio has a table and chairs, while trees, shrubs and flower beds form the garden. Stone paths run between the planted areas, and an ornamental pond is another feature of the garden.';
        $policy = SharedEditorialWritingPolicy::apply(config('content_generation.policy'), $version);
        $policy['limits']['min_words'] = 80;
        $values = ['description' => $text, 'title' => 'Casa Patio', 'city' => 'Puebla', 'country' => 'Mexico',
            'property_type' => 'House', 'bedrooms' => 3, 'bathrooms' => 2, 'guest_capacity' => 6,
            'amenities.0' => 'Kitchen', 'amenities.1' => 'Patio', 'amenities.2' => 'Garden'];
        $property = ['facts' => array_map(fn ($path, $value) => ['path' => $path, 'value' => $value], array_keys($values), array_values($values))];
        $input = new GenerationInput(['request_kind' => $kind, 'content_type' => $type, 'generation_mode' => $mode, 'locale' => $locale,
            'policy' => $policy, 'property' => $kind === 'property' ? $property : null,
            'claims' => $kind === 'opportunity' ? [['evidence_claim_id' => 2, 'statement' => $text]] : [],
            'local_guide' => ['items' => $local ? [['local_evidence_id' => 7, 'name' => 'Casa Patio', 'description' => $text, 'distance_meters' => null]] : []]]);
        $paragraph = ['text' => $text, 'property_fact_paths' => $kind === 'property' ? ['description'] : [],
            'evidence_claim_ids' => $kind === 'opportunity' ? [2] : [], 'local_evidence_ids' => $local ? [7] : []];
        $answer = ['title' => 'Casa Patio in Puebla', 'excerpt' => 'A kitchen, a covered terrace and a garden at Casa Patio.',
            'sections' => [['heading' => $type === 'faq' ? 'What is at Casa Patio?' : 'The space', 'paragraphs' => [$paragraph]]]];
        Http::fake(function ($request) use ($input, $answer, $kind, $type, $mode, $locale, $version) {
            $this->assertStringContainsString(SharedEditorialWritingPolicy::instructions($input), $request['system']);
            $this->assertStringNotContainsString("'You could consider [A], then [B]. [C] is another option.'", $request['system']);
            $this->assertSame($version === SharedEditorialWritingPolicy::REFINED_VERSION, str_contains($request['system'], 'EDITORIAL REVISION 1.1:'));
            $this->assertStringContainsString($kind === 'property' ? 'PROPERTY ARTICLE:' : 'DESTINATION ARTICLE/PAGE:', $request['system']);
            $this->assertSame($type === 'faq', str_contains($request['system'], 'FAQ CONTENT:'));
            $this->assertSame($mode === 'update_patch', str_contains($request['system'], 'UPDATE PATCH:'));
            $this->assertArrayNotHasKey('tools', $request->data());
            $sent = json_decode($request['messages'][0]['content'], true);
            $this->assertSame($locale, $sent['locale']);
            $schema = $request['output_config']['format']['schema'];
            $this->assertSame(['title', 'excerpt', 'sections'], $schema['required']);
            $section = $schema['properties']['sections']['items'];
            $this->assertFalse($section['additionalProperties']);
            $this->assertContains('local_evidence_ids', $section['properties']['paragraphs']['items']['required']);
            if ($kind === 'property' && $locale === 'en') {
                $this->assertContains('The space', $section['properties']['heading']['enum']);
                $this->assertNotContains('Nearby attractions', $section['properties']['heading']['enum']);
            } else {
                $this->assertArrayNotHasKey('enum', $section['properties']['heading']);
            }

            return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
                'content' => [['type' => 'text', 'text' => json_encode($answer)]]]);
        });
        $this->assertSame($answer, app(AnthropicContentDraftGenerator::class)->handle($input));
        Http::assertSentCount(1);
    }

    public function test_local_writer_bounds_headings_and_citations_without_changing_the_legacy_wire_contract(): void
    {
        config(['content_generation.enabled' => true, 'destination_research.maintenance' => false,
            'destination_research.anthropic.api_key' => 'fixture-local-writer-key']);
        $text = 'Patio Restaurant serves regional dishes in Puebla. Its menu includes mole poblano and seasonal vegetables. The dining room contains wooden tables and chairs, with framed photographs on the walls. The restaurant offers a menu of traditional dishes prepared with corn, beans, squash, tomatoes, peppers, onions, herbs, and spices. The printed menu describes the ingredients in the dishes, including the sauces served with the main courses. The restaurant also serves coffee, chocolate, fruit drinks, and desserts. A separate counter displays baked goods and pastries.';
        foreach ([false, true] as $local) {
            Http::swap(new Factory);
            Http::preventStrayRequests();
            $policy = ['provider' => 'anthropic', 'model' => 'claude-sonnet-5', 'limits' => ['min_words' => 80, 'max_words' => 1300]];
            if ($local) {
                $policy['local_guide'] = [];
            }
            $input = new GenerationInput(['request_kind' => 'property', 'content_type' => 'article', 'locale' => 'en', 'policy' => $policy,
                'property' => ['facts' => []], 'claims' => $local ? [] : [['evidence_claim_id' => 2, 'statement' => $text]],
                ...($local ? ['local_guide' => ['items' => [['local_evidence_id' => 7, 'name' => 'Patio Restaurant', 'description' => $text, 'distance_meters' => null]]]] : [])]);
            $paragraph = ['text' => $text, 'property_fact_paths' => [], 'evidence_claim_ids' => $local ? [] : [2],
                ...($local ? ['local_evidence_ids' => [7]] : [])];
            $answer = ['title' => 'Patio Restaurant', 'excerpt' => 'Regional dishes at Patio Restaurant in Puebla.',
                'sections' => [['heading' => 'Food and dining', 'paragraphs' => [$paragraph]]]];
            Http::fake(function ($request) use ($local, $answer) {
                $this->assertArrayNotHasKey('tools', $request->data());
                $schema = $request['output_config']['format']['schema'];
                $section = $schema['properties']['sections']['items'];
                $heading = $section['properties']['heading'];
                $this->assertFalse($section['additionalProperties']);
                if ($local) {
                    $this->assertContains('Food and dining', $heading['enum']);
                    $this->assertContains('Museums', $heading['enum']);
                    $this->assertContains('About the stay', $heading['enum']);
                    $this->assertContains('Things to see and do', $heading['enum']);
                    $this->assertContains('What amenities are available?', $heading['enum']);
                    $this->assertStringContainsString('700–1100 useful body words', $request['system']);
                    $this->assertStringContainsString('omit the FAQ entirely', $request['system']);
                    $this->assertStringNotContainsString('Do not include an optional FAQ section', $request['system']);
                    $this->assertNotContains('Parks and museums', $heading['enum']);
                    $this->assertNotContains('Museums and nearby towns', $heading['enum']);
                    $this->assertNotContains('Historic Landmarks in the Centro Histórico', $heading['enum']);
                    $paragraphSchema = $section['properties']['paragraphs']['items'];
                    $this->assertContains('local_evidence_ids', $paragraphSchema['required']);
                    $this->assertSame([7], $paragraphSchema['properties']['local_evidence_ids']['items']['enum']);
                } else {
                    $this->assertArrayNotHasKey('enum', $heading);
                    $this->assertStringContainsString('Do not include an optional FAQ section', $request['system']);
                }

                return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
                    'content' => [['type' => 'text', 'text' => json_encode($answer)]]]);
            });
            $this->assertSame($answer, app(AnthropicContentDraftGenerator::class)->handle($input));
        }
    }
}
