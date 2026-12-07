<?php

namespace Tests\Unit;

use App\Domain\ContentGeneration\EffectiveContentWordRange;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\ParseSemanticVerdict;
use PHPUnit\Framework\TestCase;

class SemanticVerdictTest extends TestCase
{
    public function test_rejections_preserve_exact_offsets_without_provider_prose(): void
    {
        $decision = (new ParseSemanticVerdict)->handle('{"supported":false,"unsupported":[{"span":"ideal for families","category":"unsupported_suitability"}]}', 'Three bedrooms make it ideal for families.');
        $this->assertSame(['verdict' => 'rejected', 'category' => 'unsupported_suitability', 'spans' => [['start' => 23, 'length' => 18, 'category' => 'unsupported_suitability']]], $decision);
    }

    public function test_ambiguous_incomplete_and_untrusted_verdicts_fail_closed(): void
    {
        foreach (['{}', '{"supported":true,"supported":false,"unsupported":[]}', '{"supported":false,"unsupported":[]}', '{"supported":true,"unsupported":{},"reason":"secret"}', '{"supported":false,"unsupported":[{"span":"not in candidate","category":"insufficient_evidence"}]}', '{"supported":false,"unsupported":[{"span":"text","category":"provider secret"}]}'] as $json) {
            $decision = (new ParseSemanticVerdict)->handle($json, 'text');
            $this->assertSame('unavailable', $decision['verdict']);
            $this->assertSame('semantic_malformed', $decision['category']);
        }
        $this->assertSame('passed', (new ParseSemanticVerdict)->handle('{"supported":true,"unsupported":[]}', 'text')['verdict']);
    }

    public function test_word_range_is_explicitly_limited_to_property_only_policy(): void
    {
        $payload = ['request_kind' => 'property', 'content_type' => 'article', 'claims' => [], 'property' => ['facts' => array_fill(0, 12, ['path' => 'x', 'value' => 'y'])], 'policy' => ['limits' => ['min_words' => 320, 'max_words' => 1800], 'property_only_limits' => ['min_words' => 80, 'max_words' => 220]]];
        $this->assertSame(['min' => 80, 'max' => 144], EffectiveContentWordRange::for(new GenerationInput($payload)));
        $payload['claims'] = [['evidence_claim_id' => 1]];
        $this->assertSame(['min' => 320, 'max' => 1800], EffectiveContentWordRange::for(new GenerationInput($payload)));
        $payload['claims'] = [];
        unset($payload['policy']['property_only_limits']);
        $this->assertSame(['min' => 320, 'max' => 1800], EffectiveContentWordRange::for(new GenerationInput($payload)));
    }
}
