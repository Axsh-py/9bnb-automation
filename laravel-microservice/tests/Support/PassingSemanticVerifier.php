<?php

namespace Tests\Support;

use App\Domain\ContentGeneration\SemanticGroundingVerifier;

/** Explicit test double for lifecycle tests; semantic correctness has separate provider/real-model regressions. */
final class PassingSemanticVerifier implements SemanticGroundingVerifier
{
    public function verify(array $units, array $policy): array
    {
        return array_fill(0, count($units), ['verdict' => 'passed', 'category' => null, 'spans' => []]);
    }
}
