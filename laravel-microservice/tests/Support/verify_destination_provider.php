<?php

use Symfony\Component\Process\Process;

require __DIR__.'/../../vendor/autoload.php';
$root = dirname(__DIR__, 2);
$files = array_merge(
    glob($root.'/app/Domain/LocalContentResearch/*.php'),
    glob($root.'/app/Infrastructure/Anthropic/*.php'),
    array_map(fn ($file) => $root.'/'.$file, [
        'app/Models/DestinationResearchDiscovery.php', 'app/Jobs/ExecuteClaimedDestinationResearch.php',
        'app/Providers/AppServiceProvider.php', 'config/destination_research.php',
        'database/migrations/2026_09_06_000005_create_destination_research_discoveries_table.php',
        'tests/Feature/AnthropicDestinationResearchProviderTest.php', 'tests/Feature/DestinationSourceDiscoveryIntegrationTest.php',
        'tests/Support/AnthropicResearchFixtures.php', 'tests/Support/verify_destination_provider.php', 'tests/TestCase.php',
    ]),
);
foreach ($files as $file) {
    (new Process([PHP_BINARY, '-l', $file]))->mustRun();
}
echo 'Syntax passed: '.count($files).' files. No provider API call was made.'.PHP_EOL;
