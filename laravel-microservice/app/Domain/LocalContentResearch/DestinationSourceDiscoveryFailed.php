<?php

namespace App\Domain\LocalContentResearch;

use InvalidArgumentException;
use RuntimeException;

final class DestinationSourceDiscoveryFailed extends RuntimeException
{
    public function __construct(public readonly string $reasonCode)
    {
        if (! preg_match('/^[a-z_]{1,64}$/D', $reasonCode)) {
            throw new InvalidArgumentException('Invalid discovery failure code.');
        }
        // No provider message, previous exception, request, response, or credential is retained.
        parent::__construct('Destination source discovery failed: '.$reasonCode);
    }
}
