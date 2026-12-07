<?php

use App\Infrastructure\Anthropic\AnthropicBudgetExhausted;
use App\Infrastructure\Anthropic\AnthropicSpendBudget;
use Illuminate\Contracts\Console\Kernel;

require __DIR__.'/../../vendor/autoload.php';
$app = require __DIR__.'/../../bootstrap/app.php';
$app->make(Kernel::class)->bootstrap();
$database = $argv[1] ?? '';
if (! preg_match('/^mysql_test_[a-f0-9]{12}$/D', $database)) {
    throw new InvalidArgumentException('Dedicated MySQL test database required.');
}
$connection = config('database.connections.mysql');
$connection['enforce_content_contracts'] = false;
$connection['database'] = $database;
$connection['username'] = getenv('MYSQL_TEST_ADMIN_USERNAME');
$connection['password'] = getenv('MYSQL_TEST_ADMIN_PASSWORD');
config(['database.connections.budget_worker' => $connection, 'database.default' => 'budget_worker',
    'anthropic.daily_budget.calls' => (int) $argv[2], 'anthropic.daily_budget.tokens' => 1000000]);
$reserved = 0;
for ($i = 0; $i < (int) $argv[3]; $i++) {
    try {
        $app->make(AnthropicSpendBudget::class)->reserve('grounding', 'claude-sonnet-5', 100);
        $reserved++;
    } catch (AnthropicBudgetExhausted) {
        // Expected once the shared limit is reached.
    }
}
echo $reserved;
