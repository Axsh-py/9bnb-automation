<?php

namespace App\Domain\ResearchEvidence;

use RuntimeException;

final class EvidenceAssessmentUnavailable extends RuntimeException
{
    public function __construct(public readonly string $reason = 'assessor_invalid_response', public readonly int $retryAfter = 900)
    {
        parent::__construct($reason);
    }
}
