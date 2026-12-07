<?php

use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\ResearchEvidence\RecoverExhaustedEvidence;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Console\Kernel;
use Illuminate\Support\Facades\DB;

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
config(['database.connections.recovery_worker' => $connection, 'database.default' => 'recovery_worker']);
$now = CarbonImmutable::parse($argv[3]);
CarbonImmutable::setTestNow($now);
$result = app(RecoverExhaustedEvidence::class)->handle((int) $argv[2]);
$stateId = DB::table('destination_research_states')->where('destination_id', $result['destination_id'])->value('id');
$result['claimed'] = app(ClaimDestinationResearchCycle::class)->handle($stateId, $now) !== null;
echo json_encode($result, JSON_THROW_ON_ERROR);
