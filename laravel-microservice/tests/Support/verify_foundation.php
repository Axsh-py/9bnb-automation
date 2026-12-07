<?php

use Illuminate\Contracts\Console\Kernel;
use Symfony\Component\Process\Process;

require __DIR__.'/../../vendor/autoload.php';
$app = require __DIR__.'/../../bootstrap/app.php';
$app->make(Kernel::class)->bootstrap();

$files = [
    'app/Domain/PropertyIntelligence/NormalizeIncomingProperty.php',
    'app/Domain/PropertyIntelligence/DetectPropertySnapshotChange.php',
    'app/Domain/PropertyIntelligence/StorePropertySnapshot.php',
    'app/Domain/DestinationIntelligence/DetermineDestinationResearchWindow.php',
    'app/Models/Destination.php', 'app/Models/DestinationResearchState.php',
    'database/migrations/2026_09_06_000001_allow_property_snapshot_recurrence.php',
    'database/migrations/2026_09_06_000002_create_destination_research_states_table.php',
    'tests/Unit/PropertyNormalizationTest.php', 'tests/Unit/DestinationResearchWindowTest.php',
    'tests/Feature/PropertySnapshotPersistenceTest.php',
    'tests/Support/store_snapshot_worker.php', 'tests/Support/verify_foundation.php',
];
foreach ($files as $file) {
    $process = new Process([PHP_BINARY, '-l', base_path($file)]);
    $process->mustRun();
}
echo 'Syntax checks passed: '.count($files).PHP_EOL;
$retryAfter = config('queue.connections.redis.retry_after');
echo 'Queue connection: '.config('queue.default').PHP_EOL;
echo 'Redis retry_after: '.$retryAfter.PHP_EOL;
foreach (config('horizon.defaults') as $name => $supervisor) {
    if ($supervisor['timeout'] >= $retryAfter) {
        throw new RuntimeException('Horizon timeout must be below Redis retry_after.');
    }
    echo $name.': timeout='.$supervisor['timeout'].' queues='.implode(',', $supervisor['queue']).PHP_EOL;
}
echo 'Laravel: '.$app->version().PHP_EOL;
