<?php

namespace Tests\Support;

use App\Infrastructure\Anthropic\AnthropicSpendBudget;
use App\Infrastructure\Anthropic\AnthropicSpendReservation;
use Illuminate\Http\Client\Response;

/**
 * Provider tests fake every HTTP call, so they do not need the database-backed spend ledger.
 * Budget behaviour itself is covered against a real database in ProviderSpendBudgetTest.
 */
final class UnlimitedSpendBudget extends AnthropicSpendBudget
{
    public function reserve(string $route, string $model, int $estimatedTokens): AnthropicSpendReservation
    {
        return new AnthropicSpendReservation('test', $route, $model, max(1, $estimatedTokens));
    }

    public function settle(AnthropicSpendReservation $reservation, ?Response $response): void {}
}
