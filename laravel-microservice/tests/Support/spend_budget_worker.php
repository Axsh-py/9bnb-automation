<?php

use App\Infrastructure\Anthropic\AnthropicBudgetExhausted;
use App\Infrastructure\Anthropic\AnthropicSpendBudget;
use Illuminate\Contracts\Console\Kernel;

require __DIR__.'/../../vendor/autoload.php';
$app = require __DIR__.'/../../bootstrap/app.php';
$app->make(Kernel::class)->bootstrap();
$schema = $argv[1] ?? '';
if (config('database.default') === 'mysql') {
    if (! preg_match('/^mysql_test_[a-f0-9]{24}$/D', $schema) || ! getenv('MYSQL_TEST_ADMIN_USERNAME')) {
        throw new InvalidArgumentException('Dedicated isolated MySQL test database required.');
    }
    $connection = config('database.connections.mysql');
    $connection['url'] = null;
    $connection['database'] = $schema;
    $connection['username'] = getenv('MYSQL_TEST_ADMIN_USERNAME');
    $connection['password'] = getenv('MYSQL_TEST_ADMIN_PASSWORD');
    $connection['enforce_content_contracts'] = true;
} else {
    if (! preg_match('/^research_test_[a-f0-9]{16}$/D', $schema)) {
        throw new InvalidArgumentException('Dedicated research test schema required.');
    }
    $connection = config('database.connections.pgsql');
    $connection['database'] = getenv('FOUNDATION_TEST_DATABASE') ?: '9bnb_ai_content';
    $connection['url'] = null;
    $connection['search_path'] = $schema.',public';
}
config(['database.connections.budget_worker' => $connection, 'database.default' => 'budget_worker',
    'anthropic.daily_budget.calls' => (int) $argv[2], 'anthropic.daily_budget.tokens' => (int) $argv[3]]);
$reserved = 0;
for ($i = 0; $i < (int) $argv[4]; $i++) {
    try {
        $app->make(AnthropicSpendBudget::class)->reserve('grounding', 'claude-sonnet-5', 100);
        $reserved++;
    } catch (AnthropicBudgetExhausted) {
        // Expected once the shared limit is reached.
    }
}
echo $reserved;
