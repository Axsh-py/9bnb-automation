<?php

use App\Domain\ResearchEvidence\AdvanceAssessedResearchCycle;
use App\Domain\ResearchEvidence\AssessOwnedResearchEvidence;
use App\Domain\ResearchEvidence\ClaimAssessedResearchFallback;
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
        throw new InvalidArgumentException('Dedicated research test schema required.');
    }
    $connection = config('database.connections.pgsql');
    $connection['database'] = getenv('FOUNDATION_TEST_DATABASE') ?: '9bnb_ai_content';
    $connection['url'] = null;
    $connection['search_path'] = $schema.',public';
}
config(['database.connections.lifecycle_worker' => $connection, 'database.default' => 'lifecycle_worker']);
$now = CarbonImmutable::parse($argv[4]);
CarbonImmutable::setTestNow($now);
Http::preventStrayRequests();
$id = (int) $argv[3];
$result = match ($argv[2]) {
    'advance' => app(AdvanceAssessedResearchCycle::class)->handle($id, $now),
    'claim-fallback' => app(ClaimAssessedResearchFallback::class)->handle($id, $now)?->ownership_token,
    'assess' => (function () use ($id, $argv, $now) {
        $execute = app(AssessOwnedResearchEvidence::class);
        $owned = $execute->begin($id, $argv[5], $now);

        return $owned !== null && $execute->execute($owned) ? 'completed' : null;
    })(),
    default => throw new InvalidArgumentException('Unknown test operation.'),
};
echo $result ?? 'not_claimed';
