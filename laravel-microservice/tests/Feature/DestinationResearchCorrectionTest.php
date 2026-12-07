<?php

namespace Tests\Feature;

use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\DestinationIntelligence\DeferDestinationResearchCycle;
use App\Domain\DestinationIntelligence\FailDestinationResearchCycle;
use App\Domain\LocalContentResearch\DestinationResearchDeferred;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\DestinationResearchResult;
use App\Domain\LocalContentResearch\ExecuteDestinationResearch;
use App\Jobs\ExecuteClaimedDestinationResearch;
use App\Models\Destination;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use InvalidArgumentException;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\Attributes\Group;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class DestinationResearchCorrectionTest extends TestCase
{
    use UsesResearchTestSchema;

    private function state(bool $researched = false): DestinationResearchState
    {
        $destination = Destination::create([
            'canonical_key' => 'mx/'.Str::uuid(), 'name' => 'Baseline fixture', 'slug' => 'baseline-fixture',
            'location_type' => 'city', 'country' => 'Mexico', 'country_code' => 'MX', 'status' => 'active',
        ]);

        return DestinationResearchState::create(['destination_id' => $destination->id] + ($researched ? [
            'status' => 'succeeded_changed', 'initial_researched_at' => $this->researchNow->subDays(10),
            'last_meaningful_change_at' => $this->researchNow->subDays(10), 'next_research_at' => $this->researchNow,
        ] : []))->fresh();
    }

    private function executor(int $count = 0, bool $meaningful = false): ExecuteDestinationResearch
    {
        return new class($count, $meaningful) implements ExecuteDestinationResearch
        {
            public array $requests = [];

            public function __construct(private int $count, private bool $meaningful) {}

            public function handle(DestinationResearchRequest $request): DestinationResearchResult
            {
                $this->requests[] = $request;

                return new DestinationResearchResult($this->count, $this->meaningful, 'test-provider');
            }
        };
    }

    public function test_initial_request_has_no_recency_cutoff_then_success_enables_three_day_recurring_scan(): void
    {
        $state = $this->state();
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
        $executor = $this->executor();
        (new ExecuteClaimedDestinationResearch($run->run_token))->handle($executor);
        $this->assertCount(1, $executor->requests);
        $request = $executor->requests[0];
        $this->assertSame('initial', $request->cycleMode);
        $this->assertSame('baseline', $request->researchScope);
        $this->assertSame('primary', $request->windowType);
        $this->assertSame($run->run_token, $request->runToken);
        $this->assertNull($request->windowStartedAt);
        $this->assertTrue($request->windowEndedAt->equalTo($this->researchNow));
        $this->assertNull($state->fresh()->window_started_at);
        $this->assertSame('not_eligible', $state->fresh()->fallback_status);
        $due = $state->fresh()->next_research_at;
        $this->assertTrue($due->equalTo($this->researchNow->addDays(3)));
        CarbonImmutable::setTestNow($due);
        $recurring = app(ClaimDestinationResearchCycle::class)->handle($state->id, $due);
        (new ExecuteClaimedDestinationResearch($recurring->run_token))->handle($executor);
        $this->assertCount(2, $executor->requests);
        $request = $executor->requests[1];
        $this->assertSame('recurring', $request->cycleMode);
        $this->assertSame('recent_changes', $request->researchScope);
        $this->assertTrue($request->windowStartedAt->equalTo($due->subDays(3)));
        $this->assertTrue($request->windowEndedAt->equalTo($due));
    }

    public static function scopeCases(): array
    {
        return ['before baseline success' => [false, 'baseline'], 'after baseline success' => [true, 'recent_changes']];
    }

    #[DataProvider('scopeCases')]
    public function test_retry_and_recovery_preserve_scope_and_expose_operational_mode(bool $researched, string $scope): void
    {
        $state = $this->state($researched);
        $first = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
        app(DeferDestinationResearchCycle::class)->handle($first->run_token, $this->researchNow, new DestinationResearchDeferred('quota'));
        $retryAt = $state->fresh()->retry_at;
        CarbonImmutable::setTestNow($retryAt);
        $retry = app(ClaimDestinationResearchCycle::class)->handle($state->id, $retryAt);
        $this->assertSame('retry', $retry->research_mode);
        $this->assertSame($scope, $retry->research_scope);
        $executor = new class implements ExecuteDestinationResearch
        {
            public array $requests = [];

            public function handle(DestinationResearchRequest $request): DestinationResearchResult
            {
                $this->requests[] = $request;
                throw new DestinationResearchDeferred('quota');
            }
        };
        (new ExecuteClaimedDestinationResearch($retry->run_token))->handle($executor);
        $this->assertSame('retry', $executor->requests[0]->cycleMode);
        $this->assertSame($scope, $executor->requests[0]->researchScope);
        $nextAt = $state->fresh()->retry_at;
        CarbonImmutable::setTestNow($nextAt);
        $lost = app(ClaimDestinationResearchCycle::class)->handle($state->id, $nextAt);
        $recoveryAt = $nextAt->addSeconds(900);
        CarbonImmutable::setTestNow($recoveryAt);
        $recovery = app(ClaimDestinationResearchCycle::class)->handle($state->id, $recoveryAt);
        (new ExecuteClaimedDestinationResearch($recovery->run_token))->handle($executor);
        $this->assertSame('expired', $lost->fresh()->status);
        $this->assertSame('recovery', $recovery->research_mode);
        $this->assertSame($scope, $recovery->research_scope);
        $request = $executor->requests[1];
        $this->assertSame('recovery', $request->cycleMode);
        $this->assertSame($scope, $request->researchScope);
        $this->assertSame('primary', $request->windowType);
        if ($researched) {
            $this->assertTrue($request->windowStartedAt->equalTo($recoveryAt->subDays(3)));
        } else {
            $this->assertNull($request->windowStartedAt);
        }
        $this->assertTrue($request->windowEndedAt->equalTo($recoveryAt));
        $this->assertSame(4, DestinationResearchRun::count());
    }

    public static function outcomes(): array
    {
        return ['empty' => [0, false], 'minor new evidence' => [2, false], 'meaningful evidence' => [2, true]];
    }

    #[DataProvider('outcomes')]
    public function test_audit_status_meaningful_timestamp_and_fallback_depend_on_separate_result_fields(int $count, bool $meaningful): void
    {
        $state = $this->state(true);
        $previousMeaningful = $state->last_meaningful_change_at;
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
        $executor = $this->executor($count, $meaningful);
        (new ExecuteClaimedDestinationResearch($run->run_token))->handle($executor);
        $state->refresh();
        $run->refresh();
        $this->assertCount($count === 0 ? 2 : 1, $executor->requests);
        $this->assertSame($count === 0 ? 'executed' : 'not_eligible', $state->fallback_status);
        $this->assertSame($meaningful ? 'succeeded_changed' : 'succeeded_no_change', $state->status);
        $this->assertSame($state->status, $run->status);
        $this->assertSame($count, $run->primary_usable_evidence_count);
        $this->assertSame($count, $run->usable_evidence_count);
        $this->assertSame($meaningful, $run->meaningful_change_detected);
        $this->assertTrue($state->last_meaningful_change_at->equalTo($meaningful ? $this->researchNow : $previousMeaningful));
        $this->assertTrue($state->next_research_at->equalTo($this->researchNow->addDays(3)));
    }

    public function test_zero_evidence_cannot_claim_meaningful_change(): void
    {
        $this->expectException(InvalidArgumentException::class);
        new DestinationResearchResult(0, true, 'test-provider');
    }

    public function test_database_also_rejects_meaningful_change_without_evidence(): void
    {
        $run = app(ClaimDestinationResearchCycle::class)->handle($this->state()->id, $this->researchNow);
        $this->expectException(QueryException::class);
        $run->update(['status' => 'succeeded_changed', 'completed_at' => $this->researchNow,
            'primary_usable_evidence_count' => 0, 'usable_evidence_count' => 0, 'meaningful_change_detected' => true]);
    }

    public function test_claim_scope_is_immutable(): void
    {
        $run = app(ClaimDestinationResearchCycle::class)->handle($this->state()->id, $this->researchNow);
        $this->expectException(QueryException::class);
        $this->expectExceptionMessage('Research claim identity, scope and requested window are immutable');
        $run->update(['research_scope' => 'recent_changes', 'window_started_at' => $this->researchNow->subDays(3)]);
    }

    public function test_request_rejects_a_baseline_with_a_fabricated_recent_cutoff(): void
    {
        $this->expectException(InvalidArgumentException::class);
        new DestinationResearchRequest($this->state()->destination, (string) Str::uuid(), 'initial', 'baseline', 'primary',
            $this->researchNow->subDays(3), $this->researchNow);
    }

    public function test_deferral_preserves_timestamp_of_last_actual_failure(): void
    {
        $state = $this->state();
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
        app(FailDestinationResearchCycle::class)->handle($run->run_token, $this->researchNow);
        $retryAt = $state->fresh()->retry_at;
        CarbonImmutable::setTestNow($retryAt);
        $retry = app(ClaimDestinationResearchCycle::class)->handle($state->id, $retryAt);
        app(DeferDestinationResearchCycle::class)->handle($retry->run_token, $retryAt, new DestinationResearchDeferred('quota'));
        $state->refresh();
        $this->assertSame('deferred', $state->status);
        $this->assertTrue($state->failed_at->equalTo($this->researchNow));
        $this->assertSame('quota', $state->failure_code);
        $this->assertSame(1, $state->failure_count);
        $this->assertSame('failed', $run->fresh()->status);
        $this->assertSame('deferred', $retry->fresh()->status);
    }

    #[Group('postgresql-migration-history')]
    public function test_forward_migration_preserves_completed_legacy_initial_window_and_outcome(): void
    {
        // All DDL and fixtures here are isolated and rolled back, including this extra schema.
        $legacySchema = 'research_legacy_'.bin2hex(random_bytes(8));
        DB::beginTransaction();
        try {
            DB::statement('CREATE SCHEMA '.$legacySchema);
            DB::statement('SET LOCAL search_path TO '.$legacySchema.',public');
            $correction = database_path('migrations/2026_09_06_000004_distinguish_research_baseline_and_meaningful_change.php');
            foreach (glob(database_path('migrations/2026*.php')) as $path) {
                if ($path !== $correction) {
                    (require $path)->up();
                }
            }
            $state = $this->state();
            $id = DB::table('destination_research_runs')->insertGetId([
                'destination_id' => $state->destination_id, 'run_token' => (string) Str::uuid(),
                'research_mode' => 'initial', 'status' => 'succeeded_no_change',
                'window_started_at' => $this->researchNow->subDays(3), 'window_ended_at' => $this->researchNow,
                'started_at' => $this->researchNow, 'completed_at' => $this->researchNow,
                'primary_usable_evidence_count' => 0, 'usable_evidence_count' => 0, 'meaningful_change_detected' => false,
            ]);
            $before = (array) DB::table('destination_research_runs')->find($id);
            (require $correction)->up();
            $after = (array) DB::table('destination_research_runs')->find($id);
            $this->assertSame('recent_changes', $after['research_scope']);
            unset($after['research_scope']);
            $this->assertSame($before, $after);
            $this->expectException(QueryException::class);
            $this->expectExceptionMessage('Completed research run history is immutable');
            DB::table('destination_research_runs')->where('id', $id)->update(['primary_provider' => 'rewritten']);
        } finally {
            DB::rollBack();
        }
    }
}
