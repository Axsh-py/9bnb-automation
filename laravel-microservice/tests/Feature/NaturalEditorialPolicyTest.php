<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\ReviewEditorialQuality;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use Tests\Support\EditorialCompositionFixtures;
use Tests\TestCase;

class NaturalEditorialPolicyTest extends TestCase
{
    use EditorialCompositionFixtures;

    public function test_new_policy_keeps_historical_writer_contracts_and_bounded_rewrite(): void
    {
        $this->assertSame('95571d3636bf7f1297959f3a6750a573e822c8d74278cfbc6342e8aae8ade08a', SharedEditorialWritingPolicy::definition(EditorialCompositionPolicy::GROUNDED_VERSION)['prompt_sha256']);
        $policy = SharedEditorialWritingPolicy::apply($this->compositionInput()->payload['policy'], EditorialCompositionPolicy::NATURAL_VERSION);
        $this->assertTrue(EditorialCompositionPolicy::enabled($policy));
        $this->assertSame('b40262f21ed5d2c626858236cafccb174e0f5d8cf75cd1bd1a850fd7d32adc1e', $policy['editorial_writing']['prompt_sha256']);
        $this->assertSame(1, $policy['editorial_composition']['max_rewrites']);
        $this->assertSame('identity-location-v2', $policy['editorial_composition']['semantic_scope_version']);
    }

    public function test_generic_sales_hook_is_held_but_direct_informative_prose_is_accepted(): void
    {
        $payload = $this->compositionInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::NATURAL_VERSION);
        $input = new GenerationInput($payload);
        $article = $this->cleanComposition();
        $review = app(ReviewEditorialQuality::class);
        $this->assertSame([], $review->handle($article, $input)['findings']);
        $article['excerpt'] = 'Your perfect getaway with something for everyone.';
        $this->assertContains('promotional_boilerplate', array_column($review->handle($article, $input)['findings'], 'code'));
    }

    public function test_natural_prose_still_flags_unsupported_proximity_and_repeated_venue_details(): void
    {
        $payload = $this->compositionInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::NATURAL_VERSION);
        $article = $this->repetitiveComposition();
        $article['sections'][1]['paragraphs'][0]['text'] .= ' It is nearby.';
        $codes = array_column(app(ReviewEditorialQuality::class)->handle($article, new GenerationInput($payload))['findings'], 'code');
        $this->assertContains('unsupported_proximity_wording', $codes);
        $this->assertContains('itinerary_repeats_prior_facts', $codes);
        $this->assertContains('intro_duplicates_property_overview', $codes);
    }
}
