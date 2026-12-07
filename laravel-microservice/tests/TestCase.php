<?php

namespace Tests;

use App\Infrastructure\Anthropic\AnthropicSpendBudget;
use Illuminate\Foundation\Testing\TestCase as BaseTestCase;
use Illuminate\Support\Facades\Http;
use Tests\Support\UnlimitedSpendBudget;

abstract class TestCase extends BaseTestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Http::preventStrayRequests();
        $this->app->instance(AnthropicSpendBudget::class, new UnlimitedSpendBudget);
    }
}
