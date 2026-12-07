<?php

namespace App\Domain\SeoContentPlanning;

final readonly class OwnedSeoPlanning
{
    public function __construct(public int $evaluationId, public int $attemptId, public string $ownershipToken,
        public string $inputToken, public string $inputHash, public PlanningInput $input) {}
}
