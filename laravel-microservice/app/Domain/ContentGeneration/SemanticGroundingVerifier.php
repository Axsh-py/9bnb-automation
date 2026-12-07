<?php

namespace App\Domain\ContentGeneration;

use App\Infrastructure\Anthropic\AnthropicSemanticGroundingVerifier;
use Illuminate\Container\Attributes\Bind;

#[Bind(AnthropicSemanticGroundingVerifier::class)]
interface SemanticGroundingVerifier
{
    /** Each unit is an isolated request containing only its text and exact cited sources. */
    public function verify(array $units, array $policy): array;
}
