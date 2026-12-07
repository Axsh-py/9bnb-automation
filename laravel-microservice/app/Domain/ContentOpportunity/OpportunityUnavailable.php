<?php

namespace App\Domain\ContentOpportunity;

use RuntimeException;

final class OpportunityUnavailable extends RuntimeException
{
    public function __construct(public readonly string $reason = 'classifier_invalid_response', public readonly int $retryAfter = 900)
    {
        parent::__construct('Content opportunity evaluation unavailable.');
    }
}
