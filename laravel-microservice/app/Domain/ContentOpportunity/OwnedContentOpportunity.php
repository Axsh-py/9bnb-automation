<?php

namespace App\Domain\ContentOpportunity;

final readonly class OwnedContentOpportunity
{
    public function __construct(
        public int $evaluationId,
        public int $attemptId,
        public string $ownershipToken,
        public string $inputToken,
        public string $inputHash,
        public OpportunityInput $input,
    ) {}
}
