<?php

namespace App\Infrastructure\Anthropic;

final class AnthropicSpendReservation
{
    public function __construct(
        public readonly string $day,
        public readonly string $route,
        public readonly string $model,
        public readonly int $tokens,
    ) {}
}
