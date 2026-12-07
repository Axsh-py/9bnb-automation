<?php

namespace App\Domain\ResearchEvidence;

use App\Infrastructure\Anthropic\AnthropicLocalEvidenceExtractor;
use Illuminate\Container\Attributes\Bind;

#[Bind(AnthropicLocalEvidenceExtractor::class)]
interface ExtractLocalEvidence
{
    /** A bounded, independently checked projection of an already fetched source. */
    public function handle(ResearchSourceContent $source, array $geography, ?float $deadline = null): array;
}
