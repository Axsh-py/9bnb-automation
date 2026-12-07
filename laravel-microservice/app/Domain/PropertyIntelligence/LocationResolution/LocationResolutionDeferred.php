<?php

namespace App\Domain\PropertyIntelligence\LocationResolution;

use RuntimeException;

final class LocationResolutionDeferred extends RuntimeException
{
    public function __construct(
        public readonly string $reason,
        public readonly int $retryAfterSeconds = 300,
    ) {
        parent::__construct($reason);
    }
}