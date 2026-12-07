<?php

use App\Domain\DestinationIntelligence\BeginDestinationResearchExecution;
use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\DestinationIntelligence\CompleteDestinationResearchCycle;
use App\Domain\DestinationIntelligence\FindDestinationsDueForResearch;
use App\Domain\LocalContentResearch\DestinationResearchResult;
use App\Models\Destination;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Console\Kernel;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Symfony\Component\Process\Process;

require __DIR__.'/../../vendor/autoload.php';
$app = require __DIR__.'/../../bootstrap/app.php';
$app->make(Kernel::class)->bootstrap();

$files = array_merge(
    glob(base_path('app/Domain/DestinationIntelligence/*.php')),
    glob(base_path('app/Domain/LocalContentResearch/*.php')),
    array_map(fn ($file) => base_path($file), [
        'app/Models/DestinationResearchState.php', 'app/Models/DestinationResearchRun.php',
        'app/Jobs/ExecuteClaimedDestinationResearch.php', 'app/Providers/AppServiceProvider.php', 'routes/console.php',
        'database/migrations/2026_09_06_000003_create_destination_research_runs_table.php',
        'database/migrations/2026_09_06_000004_distinguish_research_baseline_and_meaningful_change.php',
        'tests/Feature/DestinationResearchCorrectionTest.php',
        'tests/Feature/DestinationResearchExecutionTest.php', 'tests/Support/UsesResearchTestSchema.php',
        'tests/Support/claim_research_worker.php', 'tests/Support/verify_research_execution.php',
    ]),
);
foreach ($files as $file) {
    (new Process([PHP_BINARY, '-l', $file]))->mustRun();
}
echo 'Syntax passed: '.count($files).' files (includes unchanged window policy).'.PHP_EOL;
if (in_array('--syntax-only', $argv, true)) {
    exit(0);
}

$ensure = static function (bool $condition, string $message): void {
    if (! $condition) {
        throw new RuntimeException($message);
    }
};
$now = CarbonImmutable::parse('2026-10-01T12:00:00Z');
DB::beginTransaction();
try {
    $destination = Destination::create(['canonical_key' => 'verification/'.Str::uuid(),
        'name' => 'Cancún', 'slug' => 'verification', 'location_type' => 'city', 'country' => 'Mexico', 'country_code' => 'MX']);
    $state = DestinationResearchState::create(['destination_id' => $destination->id]);
    $ensure(app(FindDestinationsDueForResearch::class)->query($now)->whereKey($state->id)->exists(), 'Initial state not due');
    $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $now);
    $ensure($run !== null, 'Claim failed');
    $ensure($run->research_scope === 'baseline' && $run->window_started_at === null, 'Initial research is not a baseline');
    $ensure(app(BeginDestinationResearchExecution::class)->handle($run->run_token, $now) !== null, 'Execution start failed');
    // Synthetic successful result is confined to this explicit rollback verification.
    $ensure(app(CompleteDestinationResearchCycle::class)->handle($run->run_token, new DestinationResearchResult(0, false, 'verification-only'), $now), 'Completion failed');
    $ensure($state->fresh()->next_research_at->equalTo($now->addDays(3)), 'Cadence mismatch');
    $ensure($run->fresh()->status === 'succeeded_no_change', 'Audit completion mismatch');
    echo 'PASS: due -> claim -> run audit -> no-change completion -> +3 days.'.PHP_EOL;

    $due = $now->addDays(3);
    $old = app(ClaimDestinationResearchCycle::class)->handle($state->id, $due);
    $ensure($old->research_scope === 'recent_changes' && $old->window_started_at->equalTo($due->subDays(3)), 'Recurring window mismatch');
    app(BeginDestinationResearchExecution::class)->handle($old->run_token, $due);
    $expired = $due->addSeconds(900);
    $replacement = app(ClaimDestinationResearchCycle::class)->handle($state->id, $expired);
    $ensure($replacement !== null && $old->fresh()->status === 'expired', 'Lease recovery failed');
    $ensure(! app(CompleteDestinationResearchCycle::class)->handle($old->run_token, new DestinationResearchResult(1, true, 'verification-only'), $expired), 'Old worker was not fenced');
    $ensure($state->fresh()->run_token === $replacement->run_token, 'Replacement ownership corrupted');
    echo 'PASS: lease expiry -> auditable reclaim -> stale completion rejected.'.PHP_EOL;
} finally {
    DB::rollBack();
    echo 'Verification transaction rolled back; no fixtures or runs persisted.'.PHP_EOL;
}
