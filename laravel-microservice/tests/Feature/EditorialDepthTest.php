<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\BuildEditorialPlan;
use App\Domain\ContentGeneration\ComposeContentDraft;
use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\EditorialDepthPlan;
use App\Domain\ContentGeneration\EffectiveContentWordRange;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\ReviewEditorialQuality;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\EditorialCompositionFixtures;
use Tests\TestCase;

class EditorialDepthTest extends TestCase
{
    use EditorialCompositionFixtures;

    private function richInput(): GenerationInput
    {
        $payload = $this->compositionInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::DEVELOPED_VERSION);
        $payload['local_guide']['items'] = [];
        for ($i = 1; $i <= 8; $i++) {
            $payload['local_guide']['items'][] = ['local_evidence_id' => $i, 'name' => 'Gallery '.$i, 'category' => 'museum',
                'description' => 'Gallery '.$i.' displays ceramic bowls, woven textiles and historical photographs from the valley. Its pottery collection includes painted dishes and glazed vessels. Separate displays explain the materials used in weaving. The photographic collection shows the town square, local workshops and markets. Labels identify the makers and dates of the objects. A courtyard contains a collection of carved stone fragments.',
                'distance_meters' => null];
        }

        return new GenerationInput($payload);
    }

    public function test_rich_material_receives_a_developed_brief_inside_the_unchanged_hard_range(): void
    {
        $input = $this->richInput();
        $plan = app(BuildEditorialPlan::class)->writerPlan($input);
        $range = EffectiveContentWordRange::for($input);

        $this->assertSame('fact-allocation-v3', $plan['version']);
        $this->assertSame('developed_guide', $plan['depth']['kind']);
        $this->assertGreaterThanOrEqual(600, $plan['depth']['recommended_body_words']['min']);
        $this->assertLessThanOrEqual($range['max'], $plan['depth']['recommended_body_words']['max']);
        $this->assertLessThanOrEqual(1000, $plan['depth']['recommended_body_words']['max']);
        $this->assertSame(6, $plan['depth']['minimum_local_items_to_develop']);
    }

    public function test_sparse_property_input_is_not_inflated_into_a_destination_blog(): void
    {
        $payload = $this->richInput()->payload;
        $payload['local_guide']['items'] = [];
        $plan = app(EditorialDepthPlan::class)->for(new GenerationInput($payload));

        $this->assertSame('property_summary', $plan['kind']);
        $this->assertLessThanOrEqual(220, $plan['recommended_body_words']['max']);
        $this->assertSame(0, $plan['minimum_local_items_to_develop']);
        $this->assertSame([], app(EditorialDepthPlan::class)->findings($this->cleanComposition(), new GenerationInput($payload)));
    }

    public function test_duplicate_items_cannot_make_a_small_catalogue_look_rich(): void
    {
        $payload = $this->richInput()->payload;
        $payload['local_guide']['items'] = array_fill(0, 8, $payload['local_guide']['items'][0]);
        $plan = app(EditorialDepthPlan::class)->for(new GenerationInput($payload));

        $this->assertSame('concise_guide', $plan['kind']);
        $this->assertCount(1, $plan['available_local_ids']);
        $this->assertSame(0, $plan['minimum_local_items_to_develop']);
    }

    public function test_dated_claims_without_local_places_still_receive_an_evidence_article_brief(): void
    {
        $payload = $this->richInput()->payload;
        $payload['local_guide']['items'] = [];
        $payload['claims'] = [['evidence_claim_id' => 1, 'statement' => 'The city museum opened a new pottery exhibition on October 1.']];
        foreach (['property', 'destination'] as $kind) {
            $payload['request_kind'] = $kind;
            $input = new GenerationInput($payload);
            $plan = app(EditorialDepthPlan::class)->for($input);
            $this->assertSame('evidence_article', $plan['kind']);
            $this->assertGreaterThan(0, $plan['claim_evidence_words']);
            $this->assertSame(0, $plan['minimum_local_items_to_develop']);
            $this->assertGreaterThanOrEqual(EffectiveContentWordRange::for($input)['min'], $plan['recommended_body_words']['min']);
            $this->assertLessThanOrEqual(EffectiveContentWordRange::for($input)['max'], $plan['recommended_body_words']['max']);
        }
    }

    public function test_citations_or_itinerary_names_alone_do_not_count_as_developed_local_coverage(): void
    {
        $input = $this->richInput();
        $article = $this->cleanComposition();
        $article['sections'] = [['heading' => 'About the stay', 'paragraphs' => [$this->paragraph(
            'The apartment has three bedrooms and two bathrooms, with room for up to six guests.', ['bedrooms', 'bathrooms', 'guest_capacity'], range(1, 8))]],
            ['heading' => 'A suggested plan', 'paragraphs' => [$this->paragraph('Gallery 1, Gallery 2, Gallery 3, Gallery 4, Gallery 5 and Gallery 6 could be choices.', [], range(1, 6))]]];

        $this->assertContains('local_material_underused', array_column(app(ReviewEditorialQuality::class)->handle($article, $input)['findings'], 'code'));
        $article['sections'] = [['heading' => 'Collections', 'paragraphs' => array_map(fn ($item) => $this->paragraph($item['description'], [], [$item['local_evidence_id']]), array_slice($input->payload['local_guide']['items'], 0, 6))]];
        $this->assertSame([], app(EditorialDepthPlan::class)->findings($article, $input));
    }

    public function test_previous_policy_does_not_gain_new_depth_checks_or_a_changed_fingerprint(): void
    {
        $payload = $this->richInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::NATURAL_VERSION);
        $this->assertSame('b40262f21ed5d2c626858236cafccb174e0f5d8cf75cd1bd1a850fd7d32adc1e', $payload['policy']['editorial_writing']['prompt_sha256']);
        $this->assertArrayNotHasKey('depth', app(BuildEditorialPlan::class)->writerPlan(new GenerationInput($payload)));
        $this->assertNotContains('local_material_underused', array_column(app(ReviewEditorialQuality::class)->handle($this->cleanComposition(), new GenerationInput($payload))['findings'], 'code'));
        $this->assertSame(1, $this->richInput()->payload['policy']['editorial_composition']['max_rewrites']);
    }

    public function test_developed_policy_still_flags_unsupported_proximity(): void
    {
        $payload = $this->compositionInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::DEVELOPED_VERSION);
        $article = $this->cleanComposition();
        $article['sections'][1]['paragraphs'][0]['text'] .= ' This church is nearby.';

        $this->assertContains('unsupported_proximity_wording', array_column(app(ReviewEditorialQuality::class)->handle($article, new GenerationInput($payload))['findings'], 'code'));
    }

    public function test_actual_writer_receives_the_versioned_depth_plan_inside_existing_factual_guards(): void
    {
        config(['content_generation.enabled' => true, 'destination_research.maintenance' => false,
            'destination_research.anthropic.api_key' => 'fixture-depth-key']);
        $payload = $this->compositionInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::DEVELOPED_VERSION);
        Http::preventStrayRequests();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->providerMessage($this->cleanComposition()))]);

        $article = app(ComposeContentDraft::class)->handle(new GenerationInput($payload));

        $this->assertSame($this->cleanComposition()['title'], $article['title']);
        Http::assertSent(function ($request) {
            $sent = json_decode($request['messages'][0]['content'], true);

            return $sent['editorial_plan']['version'] === 'fact-allocation-v3'
                && $sent['editorial_plan']['depth']['kind'] === 'concise_guide'
                && $request['output_config']['effort'] === 'medium'
                && $request['thinking'] === ['type' => 'disabled']
                && $request['max_tokens'] === 12000
                && $request['output_config']['format']['type'] === 'json_schema'
                && str_contains($request['system'], 'DEVELOPED EDITORIAL 1.5')
                && str_contains($request['system'], 'Every assertion must be directly entailed');
        });
        Http::assertSentCount(1);
    }

    public function test_previous_writer_policy_keeps_its_original_transport_settings(): void
    {
        config(['content_generation.enabled' => true, 'destination_research.maintenance' => false,
            'destination_research.anthropic.api_key' => 'fixture-depth-key']);
        $payload = $this->compositionInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::NATURAL_VERSION);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->providerMessage($this->cleanComposition()))]);

        app(ComposeContentDraft::class)->handle(new GenerationInput($payload));

        Http::assertSent(fn ($request) => ! isset($request['output_config']['effort'])
            && ! isset($request['thinking'])
            && $request['output_config']['format']['type'] === 'json_schema');
        Http::assertSentCount(1);
    }

    public function test_sonnet_specific_transport_does_not_disable_thinking_for_other_models(): void
    {
        $payload = $this->recoveryInput()->payload;
        $payload['policy']['model'] = 'claude-sonnet-5-5';
        $payload['policy']['writer'] = ['thinking' => 'default', 'effort' => null, 'max_tokens' => 12000];
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->providerMessage($this->cleanComposition()))]);

        app(ComposeContentDraft::class)->handle(new GenerationInput($payload));

        Http::assertSent(fn ($request) => $request['model'] === 'claude-sonnet-5-5'
            && ! isset($request['thinking']) && ! isset($request['output_config']['effort']));
        Http::assertSentCount(1);
    }

    public function test_disabled_thinking_on_a_model_that_rejects_it_never_reaches_the_provider(): void
    {
        $payload = $this->recoveryInput()->payload;
        $payload['policy']['model'] = 'claude-sonnet-5-5';
        $payload['policy']['writer'] = ['thinking' => 'disabled', 'effort' => 'medium', 'max_tokens' => 12000];
        Http::fake();

        try {
            app(ComposeContentDraft::class)->handle(new GenerationInput($payload));
            $this->fail('An invalid writer configuration was sent to the provider.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('generator_configuration', $error->reason);
        }
        Http::assertNothingSent();
    }

    public function test_incomplete_provider_response_logs_only_bounded_diagnostics_and_stays_rejected(): void
    {
        config(['content_generation.enabled' => true, 'destination_research.maintenance' => false,
            'destination_research.anthropic.api_key' => 'fixture-depth-key']);
        $payload = $this->compositionInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::DEVELOPED_VERSION);
        $response = $this->providerMessage($this->cleanComposition());
        $response['stop_reason'] = 'max_tokens';
        $response['usage'] = ['output_tokens' => 12000];
        $response['content'] = [['type' => 'thinking', 'thinking' => 'private-provider-text', 'signature' => 'private-signature']];
        Http::preventStrayRequests();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response)]);
        Log::spy();

        try {
            app(ComposeContentDraft::class)->handle(new GenerationInput($payload));
            $this->fail('An incomplete response was accepted.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('generator_invalid_response', $error->reason);
        }
        Log::shouldHaveReceived('warning')->with('content.writer_response_rejected', \Mockery::on(function ($context) {
            $this->assertSame('max_tokens', $context['stop_reason']);
            $this->assertSame(12000, $context['output_tokens']);
            $this->assertSame(200, $context['http_status']);
            $this->assertSame(['request_id', 'exception_type', 'http_status', 'stop_reason', 'output_tokens', 'response_bytes'], array_keys($context));
            foreach (['fixture-depth-key', 'private-provider-text', 'private-signature'] as $secret) {
                $this->assertStringNotContainsString($secret, json_encode($context));
            }

            return true;
        }))->once();
        Http::assertSentCount(1);
    }

    private function recoveryInput(int $rewrites = 1, string $version = EditorialCompositionPolicy::DEVELOPED_VERSION): GenerationInput
    {
        config(['content_generation.enabled' => true, 'destination_research.maintenance' => false,
            'destination_research.anthropic.api_key' => 'fixture-recovery-key']);
        Http::preventStrayRequests();
        $payload = $this->compositionInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], $version);
        $payload['policy']['editorial_composition'] = EditorialCompositionPolicy::definition($rewrites, $version);

        return new GenerationInput($payload);
    }

    private function rejectedComposition(string $rule): array
    {
        $article = $this->cleanComposition();
        if ($rule === 'word_count') {
            $article['sections'] = [['heading' => 'The space', 'paragraphs' => [$article['sections'][0]['paragraphs'][0]]]];
        } elseif ($rule === 'unsupported_distance') {
            $article['sections'][1]['paragraphs'][0]['text'] .= ' The church is 5 km away.';
        } elseif ($rule === 'unsupported_superlative') {
            $article['sections'][0]['paragraphs'][0]['text'] .= ' This is the perfect getaway.';
        } elseif ($rule === 'unknown_claim') {
            $article['sections'][1]['paragraphs'][0]['local_evidence_ids'] = [99999];
        } elseif ($rule === 'unsafe_markup') {
            $article['sections'][0]['paragraphs'][0]['text'] .= ' <script>untrusted()</script>';
        }

        return $article;
    }

    public static function recoverableValidationFailures(): array
    {
        return ['short body' => ['word_count', 'body'],
            'unsupported promotion' => ['unsupported_superlative', 'sections.0.paragraphs.0'],
            'unsupported proximity' => ['unsupported_distance', 'sections.1.paragraphs.0']];
    }

    #[DataProvider('recoverableValidationFailures')]
    public function test_validation_failure_gets_one_correction_using_only_original_evidence(string $rule, string $path): void
    {
        $input = $this->recoveryInput();
        $before = $input->json();
        $calls = [];
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function ($request) use (&$calls, $rule) {
            $calls[] = json_decode($request['messages'][0]['content'], true);

            return Http::response($this->providerMessage(count($calls) === 1 ? $this->rejectedComposition($rule) : $this->cleanComposition()));
        }]);

        $article = app(ComposeContentDraft::class)->handle($input);

        $this->assertSame($this->cleanComposition(), $article);
        $this->assertSame($before, $input->json());
        $this->assertSame($input->payload['property'], $calls[1]['property']);
        $this->assertSame($input->payload['local_guide'], $calls[1]['local_guide']);
        $this->assertSame(1, $calls[1]['editorial_review']['rewrite_number']);
        $this->assertSame('validation_'.$rule, $calls[1]['editorial_review']['findings'][0]['code']);
        $this->assertSame($path, $calls[1]['editorial_review']['findings'][0]['path']);
        $this->assertSame($rule === 'word_count' ? $this->rejectedComposition($rule) : null,
            $calls[1]['editorial_review']['previous_article'] ?? null);
        Http::assertSentCount(2);
    }

    #[DataProvider('recoverableValidationFailures')]
    public function test_repeated_validation_failure_stays_rejected_after_one_correction(string $rule, string $path): void
    {
        $input = $this->recoveryInput();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->providerMessage($this->rejectedComposition($rule)))]);

        try {
            app(ComposeContentDraft::class)->handle($input);
            $this->fail('An invalid correction was accepted.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame($rule, $error->validationRule);
            $this->assertSame($path, $error->validationPath);
        }
        Http::assertSentCount(2);
    }

    public function test_an_overlong_body_is_trimmed_within_the_same_unchanged_word_bounds(): void
    {
        $input = $this->recoveryInput();
        $article = $this->cleanComposition();
        $paragraphs = array_map(fn ($paragraph) => array_replace($paragraph,
            ['text' => $paragraph['text'].' '.$paragraph['text'].' '.$paragraph['text']]), $article['sections'][1]['paragraphs']);
        $article['sections'] = array_map(fn ($heading) => ['heading' => $heading, 'paragraphs' => $paragraphs],
            ['History and collections', 'Animals and activities', 'Local subjects']);
        $calls = [];
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function ($request) use (&$calls, $article) {
            $calls[] = json_decode($request['messages'][0]['content'], true);

            return Http::response($this->providerMessage(count($calls) === 1 ? $article : $this->cleanComposition()));
        }]);

        $this->assertSame($this->cleanComposition(), app(ComposeContentDraft::class)->handle($input));

        $this->assertStringContainsString('Remove repetition', $calls[1]['editorial_review']['findings'][0]['repair']);
        Http::assertSentCount(2);
    }

    public static function noValidationCorrection(): array
    {
        return ['disabled rewrite' => [0, EditorialCompositionPolicy::DEVELOPED_VERSION, 'word_count'],
            'historical policy' => [1, EditorialCompositionPolicy::NATURAL_VERSION, 'word_count'],
            'unknown citation' => [1, EditorialCompositionPolicy::DEVELOPED_VERSION, 'unknown_claim'],
            'unsafe markup' => [1, EditorialCompositionPolicy::DEVELOPED_VERSION, 'unsafe_markup']];
    }

    #[DataProvider('noValidationCorrection')]
    public function test_unsafe_responses_and_disabled_or_historical_policies_do_not_gain_retries(int $rewrites, string $version, string $rule): void
    {
        $input = $this->recoveryInput($rewrites, $version);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->providerMessage($this->rejectedComposition($rule)))]);

        try {
            app(ComposeContentDraft::class)->handle($input);
            $this->fail('An ineligible correction was attempted.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame($rule, $error->validationRule);
        }
        Http::assertSentCount(1);
    }

    public function test_transport_failure_does_not_spend_the_editorial_rewrite_budget(): void
    {
        $input = $this->recoveryInput();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response([], 503)]);

        try {
            app(ComposeContentDraft::class)->handle($input);
            $this->fail('A provider failure was hidden.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('generator_upstream_unavailable', $error->reason);
        }
        Http::assertSentCount(1);
    }

    public function test_validation_correction_does_not_open_a_second_editorial_rewrite_budget(): void
    {
        $input = $this->recoveryInput();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::sequence()
            ->push($this->providerMessage($this->rejectedComposition('word_count')))
            ->push($this->providerMessage($this->repetitiveComposition()))]);

        try {
            app(ComposeContentDraft::class)->handle($input);
            $this->fail('A third writer call was allowed.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('editorial_quality', $error->validationRule);
        }
        Http::assertSentCount(2);
    }

    public function test_editorial_rewrite_cannot_open_another_validation_correction_budget(): void
    {
        $input = $this->recoveryInput();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::sequence()
            ->push($this->providerMessage($this->repetitiveComposition()))
            ->push($this->providerMessage($this->rejectedComposition('unsupported_distance')))]);

        try {
            app(ComposeContentDraft::class)->handle($input);
            $this->fail('A third writer call was allowed.');
        } catch (ContentGenerationUnavailable $error) {
            $this->assertSame('unsupported_distance', $error->validationRule);
        }
        Http::assertSentCount(2);
    }

    public static function proximityOutsideParagraphs(): array
    {
        return ['title' => ['title', 'Casa Nopal near the airport', 'metadata'],
            'excerpt' => ['excerpt', 'Casa Nopal is an apartment in Puebla, offering a base near the airport and vineyard routes.', 'metadata'],
            'heading' => ['sections.1.heading', 'Nearby places', 'sections.1.heading']];
    }

    #[DataProvider('proximityOutsideParagraphs')]
    public function test_title_excerpt_and_heading_proximity_are_caught_in_the_bounded_editorial_rewrite(string $field, string $text, string $path): void
    {
        $input = $this->recoveryInput();
        $bad = $this->cleanComposition();
        data_set($bad, $field, $text);
        $calls = [];
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function ($request) use (&$calls, $bad) {
            $calls[] = json_decode($request['messages'][0]['content'], true);

            return Http::response($this->providerMessage(count($calls) === 1 ? $bad : $this->cleanComposition()));
        }]);

        $this->assertSame($this->cleanComposition(), app(ComposeContentDraft::class)->handle($input));

        $finding = collect($calls[1]['editorial_review']['findings'])->firstWhere('code', 'unsupported_proximity_wording');
        $this->assertNotNull($finding);
        $this->assertSame($path, $finding['path']);
        Http::assertSentCount(2);
    }

    public function test_measured_named_place_is_not_flagged_because_other_catalogue_items_lack_distances(): void
    {
        $payload = $this->recoveryInput()->payload;
        $payload['local_guide']['items'][0]['distance_meters'] = 800;
        $article = $this->cleanComposition();
        $article['excerpt'] = 'Iglesia Santa Cruz is near Casa Nopal in Puebla, Mexico.';

        $review = app(ReviewEditorialQuality::class)->handle($article, new GenerationInput($payload));

        $this->assertNotContains('unsupported_proximity_wording', array_column($review['findings'], 'code'));
    }

    public function test_historical_policy_keeps_its_original_metadata_review_behavior(): void
    {
        $input = $this->recoveryInput(version: EditorialCompositionPolicy::NATURAL_VERSION);
        $article = $this->cleanComposition();
        $article['excerpt'] = 'Casa Nopal is an apartment in Puebla, near the airport and vineyard routes.';

        $review = app(ReviewEditorialQuality::class)->handle($article, $input);

        $this->assertNotContains('unsupported_proximity_wording', array_column($review['findings'], 'code'));
    }
}
