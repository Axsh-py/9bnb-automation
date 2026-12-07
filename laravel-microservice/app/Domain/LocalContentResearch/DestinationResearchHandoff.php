<?php

namespace App\Domain\LocalContentResearch;

use InvalidArgumentException;

/** A durable pipeline handoff, never a verified research result or retry signal. */
final readonly class DestinationResearchHandoff
{
    public function __construct(public int $discoveryId)
    {
        if ($discoveryId < 1) {
            throw new InvalidArgumentException('A persisted discovery is required.');
        }
    }
}
