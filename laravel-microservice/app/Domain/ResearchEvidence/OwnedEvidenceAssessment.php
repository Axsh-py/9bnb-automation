<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationEvidenceAssessment;

final readonly class OwnedEvidenceAssessment
{
    public function __construct(public DestinationEvidenceAssessment $assessment, public int $attemptId, public string $inputToken) {}
}
