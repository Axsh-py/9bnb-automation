<?php

namespace App\Domain\LocalContentResearch;

use App\Models\Destination;
use Carbon\CarbonImmutable;
use InvalidArgumentException;

final readonly class DestinationResearchRequest
{
    public function __construct(
        public Destination $destination,
        public string $runToken,
        public string $cycleMode,
        public string $researchScope,
        public string $windowType,
        public ?CarbonImmutable $windowStartedAt,
        public CarbonImmutable $windowEndedAt,
    ) {
        if (! in_array($cycleMode, ['initial', 'recurring', 'retry', 'recovery'], true)
            || ! in_array($researchScope, ['baseline', 'recent_changes'], true)
            || ! in_array($windowType, ['primary', 'fallback'], true)) {
            throw new InvalidArgumentException('Invalid research strategy.');
        }
        // Baseline has no recency cutoff. Its end is an as-of anchor for current/evergreen context.
        if ($researchScope === 'baseline') {
            if ($windowStartedAt !== null || $windowType !== 'primary') {
                throw new InvalidArgumentException('Baseline research requires an unbounded primary request.');
            }
        } elseif ($windowStartedAt === null || ! $windowStartedAt->lessThan($windowEndedAt)) {
            throw new InvalidArgumentException('Recent-change research requires an ordered date window.');
        }
    }
}
