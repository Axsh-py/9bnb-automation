<?php

namespace App\Domain\ResearchEvidence;

use RuntimeException;

final class EvidenceVerificationUnavailable extends RuntimeException
{
    public function __construct(public readonly string $reason, public readonly int $retryAfter = 900)
    {
        parent::__construct('Evidence verification temporarily unavailable.');
    }
}
