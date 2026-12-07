<?php

namespace App\Domain\SeoContentPlanning;

use RuntimeException;

final class PlanningUnavailable extends RuntimeException
{
    public function __construct(public readonly string $reason = 'planner_invalid_response', public readonly int $retryAfter = 900)
    {
        parent::__construct($reason);
    }
}
