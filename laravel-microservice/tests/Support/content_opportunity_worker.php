<?php

use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Console\Kernel;
use Illuminate\Support\Facades\DB;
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
config(['database.connections.opportunity_worker' => $connection, 'database.default' => 'opportunity_worker',
    'destination_research.anthropic.api_key' => 'opportunity-worker-fixture', 'destination_research.maintenance' => false,
    'content_opportunity.provider' => 'anthropic', 'content_opportunity.model' => 'claude-sonnet-5']);
$now = CarbonImmutable::parse($argv[4]);
CarbonImmutable::setTestNow($now);
Http::preventStrayRequests();
Http::fake(function ($request) {
    if (DB::transactionLevel() !== 0) {
        throw new RuntimeException('Provider call inside transaction.');
    }
    $input = json_decode($request['messages'][0]['content'], true);
    $decisions = [['action' => 'create', 'content_type' => 'destination_guide', 'target_existing_content_id' => null,
        'priority' => 'medium', 'evidence_claim_ids' => array_column($input['claims'], 'evidence_claim_id')]];

    return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
        'content' => [['type' => 'text', 'text' => json_encode(['decisions' => $decisions])]]]);
});
$id = (int) $argv[3];
$result = match ($argv[2]) {
    'claim' => app(ClaimContentOpportunity::class)->handle($id, $now)?->ownership_token,
    'evaluate' => (function () use ($id, $argv, $now) {
        $engine = app(EvaluateContentOpportunity::class);
        $owned = $engine->begin($id, $argv[5], $now);

        return $owned !== null && $engine->execute($owned) ? 'completed' : null;
    })(),
    default => throw new InvalidArgumentException('Invalid test operation.'),
};
echo $result ?? 'not_claimed';
