<?php

use App\Domain\PropertyIntelligence\StorePropertySnapshot;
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
    if (! preg_match('/^foundation_test_[a-f0-9]{16}$/', $schema)) {
        throw new InvalidArgumentException('A dedicated test schema is required.');
    }
    $connection = config('database.connections.pgsql');
    $connection['database'] = getenv('FOUNDATION_TEST_DATABASE') ?: '9bnb_ai_content';
    $connection['url'] = null;
    $connection['search_path'] = $schema.',public';
}
config(['database.connections.foundation_worker' => $connection, 'database.default' => 'foundation_worker']);
$app->make(StorePropertySnapshot::class)->handle([
    'source_system' => '9bnb', 'source_property_id' => 'mx-concurrent',
    'title' => 'Casa Tulum', 'country_code' => 'MX',
]);
