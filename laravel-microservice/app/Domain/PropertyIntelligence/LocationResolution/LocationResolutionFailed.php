<?php

namespace App\Domain\PropertyIntelligence\LocationResolution;

use RuntimeException;

final class LocationResolutionFailed extends RuntimeException
{
    public function __construct(public readonly string $reason)
    {
        parent::__construct($reason);
    }
}