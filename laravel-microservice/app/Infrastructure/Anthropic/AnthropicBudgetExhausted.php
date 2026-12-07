<?php

namespace App\Infrastructure\Anthropic;

use RuntimeException;

/**
 * The shared daily provider budget is spent. Callers defer the work until the next UTC day as a
 * rate limit; it never counts as a content or source failure.
 */
final class AnthropicBudgetExhausted extends RuntimeException
{
    public function __construct(public readonly int $retryAfter)
    {
        parent::__construct('provider_budget_exhausted');
    }
}
