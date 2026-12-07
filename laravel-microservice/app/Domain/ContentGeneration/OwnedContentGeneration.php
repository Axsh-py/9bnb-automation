<?php

namespace App\Domain\ContentGeneration;

final readonly class OwnedContentGeneration
{
    public function __construct(
        public int $evaluationId,
        public int $attemptId,
        public string $ownershipToken,
        public string $inputToken,
        public string $inputHash,
        public GenerationInput $input,
    ) {}
}
