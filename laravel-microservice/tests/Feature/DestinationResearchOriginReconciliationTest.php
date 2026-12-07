<?php

namespace Tests\Feature;

use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\LocalContentResearch\ExecuteDestinationResearch;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Jobs\ExecuteClaimedDestinationResearch;
use App\Models\Destination;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\Group;
use Tests\Support\AnthropicResearchFixtures as Fixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class DestinationResearchOriginReconciliationTest extends TestCase
{
    use UsesResearchTestSchema;

    private function state(): DestinationResearchState
    {
        $destination = Destination::create(['canonical_key' => 'mx/'.Str::uuid(), 'name' => 'Oaxaca', 'slug' => 'oaxaca',
            'city' => 'Oaxaca', 'region' => 'Oaxaca', 'country' => 'Mexico', 'country_code' => 'MX',
            'location_type' => 'city', 'status' => 'active']);
        config(['destination_research.provider' => 'anthropic', 'destination_research.anthropic.api_key' => 'origin-test-secret',
            'destination_research.maintenance' => false]);

        return DestinationResearchState::create(['destination_id' => $destination->id])->fresh();
    }

    private function discover(DestinationResearchState $state): DestinationResearchRun
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(Fixtures::response())]);
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
        (new ExecuteClaimedDestinationResearch($run->run_token))->handle(app(ExecuteDestinationResearch::class));

        return $run->fresh();
    }

    private function runAttributes(int $destinationId): array
    {
        return ['destination_id' => $destinationId, 'run_token' => (string) Str::uuid(), 'status' => 'running',
            'research_mode' => 'retry', 'research_scope' => 'baseline', 'started_at' => $this->researchNow,
            'window_started_at' => null, 'window_ended_at' => $this->researchNow];
    }

    private function legacyActiveRun(int $destinationId): DestinationResearchRun
    {
        // Isolated legacy fixture only. Keep exact-origin/history guards enabled;
        // temporarily bypass the separate new-claim guard to represent an old worker.
        $this->suspendHistoricalFixtureTriggers('destination_research_runs', 'protect_destination_research_claim_during_verification');
        try {
            return DestinationResearchRun::create($this->runAttributes($destinationId));
        } finally {
            $this->restoreHistoricalFixtureTriggers('destination_research_runs');
        }
    }

    private function supersession(DestinationResearchDiscovery $discovery, string $from = 'running'): array
    {
        return ['status' => 'superseded', 'superseded_by_discovery_id' => $discovery->id,
            'superseded_from_status' => $from, 'superseded_at' => $this->researchNow, 'completed_at' => $this->researchNow];
    }

    public function test_clean_runtime_handoff_names_only_its_exact_originating_run(): void
    {
        $state = $this->state();
        $run = $this->discover($state);
        $discovery = DestinationResearchDiscovery::pendingVerification()->with('researchRun')->sole();
        $this->assertSame($run->id, $discovery->research_run_id);
        $this->assertSame($run->id, $discovery->researchRun->id);
        $this->assertSame([$run->id], DestinationResearchRun::where('status', 'awaiting_verification')->pluck('id')->all());
        $this->assertSame('awaiting_verification', $state->fresh()->status);
        $this->assertNull($run->superseded_by_discovery_id);
        $this->assertNull($run->superseded_from_status);
        $this->assertNull($run->superseded_at);
        $this->assertNull($state->fresh()->run_token);
        $this->assertNull($state->fresh()->lease_expires_at);
        $this->assertNull($state->fresh()->retry_at);
        $this->assertSame(0, $state->fresh()->failure_count);
        $this->assertSame(0, $state->fresh()->consecutive_unsuccessful_cycles);
        Http::assertSentCount(1);
    }

    public function test_database_rejects_mutating_unrelated_same_destination_run_to_awaiting(): void
    {
        $state = $this->state();
        $source = $this->discover($state);
        $unrelated = $this->legacyActiveRun($state->destination_id);
        $this->assertNotSame($source->id, $unrelated->id);
        $this->assertSame($source->id, DestinationResearchDiscovery::sole()->research_run_id);
        $this->expectException(QueryException::class);
        $this->expectExceptionMessage('Awaiting verification requires a pending discovery owned by that exact research run');
        $unrelated->update(['status' => 'awaiting_verification', 'completed_at' => $this->researchNow]);
    }

    public function test_database_rejects_inserting_a_waiting_run_for_another_runs_discovery(): void
    {
        $state = $this->state();
        $this->discover($state);
        $this->suspendHistoricalFixtureTriggers('destination_research_runs', 'protect_destination_research_claim_during_verification');
        try {
            $this->expectException(QueryException::class);
            $this->expectExceptionMessage('Awaiting verification requires a pending discovery owned by that exact research run');
            DestinationResearchRun::create(array_replace($this->runAttributes($state->destination_id),
                ['status' => 'awaiting_verification', 'completed_at' => $this->researchNow]));
        } finally {
            $this->restoreHistoricalFixtureTriggers('destination_research_runs');
        }
    }

    public function test_supersession_cannot_reference_a_different_destination(): void
    {
        $this->discover($this->state());
        $other = $this->state();
        $run = app(ClaimDestinationResearchCycle::class)->handle($other->id, $this->researchNow);
        $this->expectException(QueryException::class);
        $this->expectExceptionMessage('Supersession requires another originating run pending for the same destination');
        $run->update($this->supersession(DestinationResearchDiscovery::sole()));
    }

    public function test_supersession_cannot_claim_an_incorrect_previous_status(): void
    {
        $state = $this->state();
        $this->discover($state);
        $run = $this->legacyActiveRun($state->destination_id);
        $this->expectException(QueryException::class);
        $this->expectExceptionMessage('Supersession requires another originating run pending for the same destination');
        $run->update($this->supersession(DestinationResearchDiscovery::sole(), 'awaiting_verification'));
    }

    public function test_reconciled_run_and_its_correction_metadata_become_immutable(): void
    {
        $state = $this->state();
        $source = $this->discover($state);
        $obsolete = $this->legacyActiveRun($state->destination_id);
        $obsolete->update($this->supersession(DestinationResearchDiscovery::sole()));
        $this->assertSame($source->id, $obsolete->supersedingDiscovery->research_run_id);
        $this->expectException(QueryException::class);
        $this->expectExceptionMessage('Completed research run history is immutable');
        $obsolete->update(['superseded_from_status' => 'awaiting_verification']);
    }

    public function test_a_true_terminal_source_run_cannot_be_rewritten_as_superseded(): void
    {
        $source = $this->discover($this->state());
        $this->expectException(QueryException::class);
        $this->expectExceptionMessage('Completed research run history is immutable');
        $source->update($this->supersession(DestinationResearchDiscovery::sole(), 'awaiting_verification'));
    }

    public function test_source_provenance_cannot_be_relinked_to_an_obsolete_run(): void
    {
        $state = $this->state();
        $this->discover($state);
        $obsolete = $this->legacyActiveRun($state->destination_id);
        $this->expectException(QueryException::class);
        $this->expectExceptionMessage('Research discovery provenance is immutable');
        DestinationResearchDiscovery::sole()->update(['research_run_id' => $obsolete->id]);
    }

    #[Group('postgresql-migration-history')]
    public function test_unattributable_orphan_waiting_history_fails_closed_and_rolls_back_the_correction(): void
    {
        DB::beginTransaction();
        try {
            $schema = 'origin_legacy_'.bin2hex(random_bytes(8));
            DB::statement('CREATE SCHEMA '.$schema);
            DB::statement('SET LOCAL search_path TO '.$schema.',public');
            $correction = database_path('migrations/2026_09_07_000007_reconcile_exact_discovery_origin.php');
            foreach (glob(database_path('migrations/2026*.php')) as $path) {
                if (strcmp($path, $correction) >= 0) {
                    break;
                }
                (require $path)->up();
            }
            $state = $this->state();
            $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
            $run->update(['status' => 'awaiting_verification', 'completed_at' => $this->researchNow]);
            $before = $run->fresh()->toArray();
            $guard = DB::selectOne("SELECT pg_get_functiondef('guard_destination_research_run_history()'::regprocedure) AS definition")->definition;
            try {
                DB::transaction(fn () => (require $correction)->up());
                $this->fail('An absent originating discovery cannot be guessed.');
            } catch (QueryException $error) {
                $this->assertStringContainsString('Cannot reconcile an awaiting run without an authoritative originating discovery', $error->getMessage());
            }
            $this->assertSame($before, $run->fresh()->toArray());
            $this->assertSame($guard, DB::selectOne("SELECT pg_get_functiondef('guard_destination_research_run_history()'::regprocedure) AS definition")->definition);
            $this->assertSame(0, DestinationResearchDiscovery::count());
        } finally {
            DB::rollBack();
        }
    }
}
