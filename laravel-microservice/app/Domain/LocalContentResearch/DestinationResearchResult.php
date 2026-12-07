<?php

namespace App\Domain\LocalContentResearch;

use InvalidArgumentException;

final readonly class DestinationResearchResult
{
    /** Successful results only. VERIFIED, NEW usable evidence need not represent a meaningful change. */
    public function __construct(public int $usableEvidenceCount, public bool $meaningfulChangeDetected, public string $provider, public array $evidenceReferences = [])
    {
        if ($usableEvidenceCount < 0 || ($usableEvidenceCount === 0 && $meaningfulChangeDetected)
            || ! preg_match('/^[a-zA-Z0-9_.-]{1,100}$/', $provider) || count($evidenceReferences) > 100) {
            throw new InvalidArgumentException('Invalid research result.');
        }
        foreach ($evidenceReferences as $reference) {
            if (! is_string($reference) || ! preg_match('/^[a-zA-Z0-9:_-]{1,191}$/', $reference)) {
                throw new InvalidArgumentException('Evidence references must be bounded opaque identifiers.');
            }
        }
    }
}
