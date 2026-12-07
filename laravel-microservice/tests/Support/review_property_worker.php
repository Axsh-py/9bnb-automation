<?php

use App\Domain\ContentAutomation\ReviewPropertyDraft;
use Carbon\CarbonImmutable;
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
        throw new InvalidArgumentException('Dedicated test schema required.');
    }
    $connection = config('database.connections.pgsql');
    $connection['database'] = getenv('FOUNDATION_TEST_DATABASE') ?: '9bnb_ai_content';
    $connection['url'] = null;
    $connection['search_path'] = $schema.',public';
}
config(['database.connections.review_worker' => $connection, 'database.default' => 'review_worker']);
CarbonImmutable::setTestNow(CarbonImmutable::parse($argv[5]));
try {
    $event = app(ReviewPropertyDraft::class)->handle((int) $argv[2], $argv[3], 'regenerate', 'Emphasize the listed kitchen.', $argv[4]);
    echo json_encode(['accepted' => true, 'event_id' => $event->id], JSON_THROW_ON_ERROR);
} catch (PDOException) {
    echo json_encode(['accepted' => false], JSON_THROW_ON_ERROR);
}
