<?php

use App\Domain\ResearchEvidence\ClaimEvidenceAssessment;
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
        throw new InvalidArgumentException(
            'Dedicated research test schema required.',
        );
    }

    $connection = config('database.connections.pgsql');

    $connection['database'] =
        getenv('FOUNDATION_TEST_DATABASE') ?: '9bnb_ai_content';

    $connection['url'] = null;
    $connection['search_path'] = $schema.',public';
}

config([
    'database.connections.assessment_worker' => $connection,
    'database.default' => 'assessment_worker',
]);

$assessment = $app
    ->make(ClaimEvidenceAssessment::class)
    ->handle(
        (int) ($argv[2] ?? 0),
        CarbonImmutable::parse($argv[3] ?? 'now'),
    );

echo $assessment?->ownership_token ?? 'not_claimed';
