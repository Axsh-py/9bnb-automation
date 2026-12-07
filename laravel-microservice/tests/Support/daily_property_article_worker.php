<?php

use App\Domain\ContentGeneration\DailyPropertyArticles;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Console\Kernel;
use Illuminate\Support\Facades\Http;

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
config(['database.connections.article_worker' => $connection, 'database.default' => 'article_worker',
    'content_generation.enabled' => true, 'content_generation.scope' => 'full', 'property_articles.enabled' => true,
    'property_articles.daily_hour' => 0, 'destination_research.maintenance' => false,
    'property_ingestion.source_system' => '9bnb_main_website',
    'timely_research.destinations.puebla' => ['timezone' => 'America/Mexico_City']]);
$at = CarbonImmutable::parse($argv[3]);
CarbonImmutable::setTestNow($at);
Http::preventStrayRequests();
echo app(DailyPropertyArticles::class)->reserve((int) $argv[2], $at) === null ? 'not_reserved' : 'reserved';
