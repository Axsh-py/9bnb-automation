<?php

namespace App\Domain\LocalContentResearch;

use InvalidArgumentException;
use RuntimeException;

final class DestinationResearchDeferred extends RuntimeException
{
    public function __construct(public readonly string $reasonCode, public readonly int $retryAfterSeconds = 3600)
    {
        if (! preg_match('/^[a-z_]{1,64}$/', $reasonCode)) {
            throw new InvalidArgumentException('Deferral reason must be a bounded machine code.');
        }
        parent::__construct('Destination research was deferred.');
    }
}
