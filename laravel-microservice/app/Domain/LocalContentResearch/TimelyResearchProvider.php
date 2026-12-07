<?php

namespace App\Domain\LocalContentResearch;

use App\Domain\ResearchEvidence\ResearchSourceContent;
use App\Infrastructure\Anthropic\AnthropicTimelyResearchProvider;
use Carbon\CarbonImmutable;
use Illuminate\Container\Attributes\Bind;

#[Bind(AnthropicTimelyResearchProvider::class)]
interface TimelyResearchProvider
{
    /** Only URLs returned by actual search tool results, never assistant prose. */
    public function discover(array $scope, CarbonImmutable $now): array;

    /** Independently supported, server-bound source fragments and calendar facts. */
    public function extract(ResearchSourceContent $source, array $scope, CarbonImmutable $now): array;
}
