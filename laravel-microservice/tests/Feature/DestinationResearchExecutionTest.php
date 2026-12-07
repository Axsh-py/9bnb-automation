<?php

namespace Tests\Feature;

use App\Domain\DestinationIntelligence\BeginDestinationResearchExecution;
use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\DestinationIntelligence\CompleteDestinationResearchCycle;
use App\Domain\DestinationIntelligence\DeferDestinationResearchCycle;
use App\Domain\DestinationIntelligence\DispatchDueDestinationResearch;
use App\Domain\DestinationIntelligence\FailDestinationResearchCycle;
use App\Domain\DestinationIntelligence\FindDestinationsDueForResearch;
use App\Domain\DestinationIntelligence\RecoverDestinationResearch;
use App\Domain\DestinationIntelligence\ScheduleDestinationResearchRetry;
use App\Domain\LocalContentResearch\DestinationResearchDeferred;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\DestinationResearchResult;
use App\Domain\LocalContentResearch\ExecuteDestinationResearch;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Jobs\ExecuteClaimedDestinationResearch;
use App\Models\Destination;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use RuntimeException;
use Symfony\Component\Process\Process;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class DestinationResearchExecutionTest extends TestCase
{
    use UsesResearchTestSchema;

    private function state(string $name = 'Tulum', array $attributes = [], array $destinationAttributes = []): DestinationResearchState
    {
        $destination = Destination::create(array_replace([
            'canonical_key' => 'mx/'.Str::uuid(), 'name' => $name, 'slug' => Str::slug($name),
            'location_type' => 'city', 'country' => 'Mexico', 'country_code' => 'MX', 'status' => 'active',
        ], $destinationAttributes));

        return DestinationResearchState::create(['destination_id' => $destination->id] + $attributes)->fresh();
    }

    private function claim(DestinationResearchState $state, ?CarbonImmutable $now = null): DestinationResearchRun
    {
        return app(ClaimDestinationResearchCycle::class)->handle($state->id, $now ?? $this->researchNow);
    }

    private function begin(DestinationResearchRun $run, ?CarbonImmutable $now = null): void
    {
        $this->assertNotNull(app(BeginDestinationResearchExecution::class)->handle($run->run_token, $now ?? $this->researchNow));
    }

    public function test_due_discovery_filters_initial_recurring_retries_leases_and_scope(): void
    {
        $now = $this->researchNow;
        $initial = $this->state();
        $due = $this->state('Cancún', ['status' => 'succeeded_changed', 'initial_researched_at' => $now->subDays(8), 'next_research_at' => $now]);
        $retry = $this->state('Los Cabos', ['status' => 'failed', 'retry_at' => $now]);
        $deferred = $this->state('Mérida', ['status' => 'deferred', 'retry_at' => $now]);
        $expired = $this->state('Puerto Vallarta', ['status' => 'running', 'lease_expires_at' => $now]);
        $this->state('Playa del Carmen', ['status' => 'succeeded_no_change', 'initial_researched_at' => $now->subDays(2), 'next_research_at' => $now->addDay()]);
        $this->state(attributes: ['status' => 'failed', 'retry_at' => $now->addMinute()]);
        $this->state(attributes: ['status' => 'running', 'lease_expires_at' => $now->addMinute()]);
        $this->state(attributes: ['next_research_at' => $now->addDay()]);
        $this->state(destinationAttributes: ['status' => 'inactive']);
        $this->state(destinationAttributes: ['country_code' => 'US', 'country' => 'United States']);
        $this->state(attributes: ['status' => 'failed', 'retry_at' => $now, 'consecutive_unsuccessful_cycles' => 5]);
        $ids = app(FindDestinationsDueForResearch::class)->handle($now);
        $this->assertEqualsCanonicalizing([$initial->id, $due->id, $retry->id, $deferred->id, $expired->id], $ids->all());
        $this->assertCount(2, app(FindDestinationsDueForResearch::class)->handle($now, 2));
    }

    public function test_claim_persists_unique_ownership_window_and_audit(): void
    {
        $state = $this->state();
        $run = $this->claim($state);
        $this->assertTrue(Str::isUuid($run->run_token));
        $this->assertSame('running', $run->status);
        $this->assertSame('running', $state->fresh()->status);
        $this->assertSame($run->run_token, $state->fresh()->run_token);
        $this->assertTrue($state->fresh()->lease_expires_at->equalTo($this->researchNow->addSeconds(900)));
        $this->assertNull($run->window_started_at);
        $this->assertSame('baseline', $run->research_scope);
        $this->assertSame('initial', $run->research_mode);
        $this->assertNull(app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow));
        $this->assertSame(1, DestinationResearchRun::count());
    }

    public function test_changed_completion_sets_success_dates_and_resets_operational_state(): void
    {
        $state = $this->state(attributes: ['failure_count' => 2, 'consecutive_unsuccessful_cycles' => 2]);
        $run = $this->claim($state);
        $this->begin($run);
        $finished = $this->researchNow->addMinute();
        $this->assertTrue(app(CompleteDestinationResearchCycle::class)->handle($run->run_token, new DestinationResearchResult(2, true, 'test-provider', ['evidence:1']), $finished));
        $state->refresh();
        $this->assertSame('succeeded_changed', $state->status);
        foreach (['initial_researched_at', 'last_researched_at', 'last_meaningful_change_at'] as $field) {
            $this->assertTrue($state->$field->equalTo($finished));
        }
        $this->assertTrue($state->next_research_at->equalTo($finished->addDays(3)));
        $this->assertSame(0, $state->failure_count);
        $this->assertSame(0, $state->consecutive_unsuccessful_cycles);
        $this->assertNull($state->run_token);
        $this->assertSame(['evidence:1'], $run->fresh()->evidence_references);
        $this->assertTrue($run->fresh()->meaningful_change_detected);
    }

    public function test_no_change_preserves_meaningful_date_and_initial_age(): void
    {
        $old = $this->researchNow->subDays(10);
        $state = $this->state(attributes: ['status' => 'succeeded_changed', 'initial_researched_at' => $old,
            'last_meaningful_change_at' => $old, 'next_research_at' => $this->researchNow]);
        $run = $this->claim($state);
        $this->begin($run);
        $this->assertTrue(app(CompleteDestinationResearchCycle::class)->handle($run->run_token, new DestinationResearchResult(0, false, 'test-provider'), $this->researchNow));
        $state->refresh();
        $this->assertSame('succeeded_no_change', $state->status);
        $this->assertTrue($state->initial_researched_at->equalTo($old));
        $this->assertTrue($state->last_meaningful_change_at->equalTo($old));
        $this->assertTrue($state->last_researched_at->equalTo($this->researchNow));
        $this->assertTrue($state->next_research_at->equalTo($this->researchNow->addDays(3)));
        $this->assertFalse($run->fresh()->meaningful_change_detected);
    }

    public function test_wrong_unstarted_and_expired_tokens_cannot_complete_or_fail(): void
    {
        $state = $this->state();
        $run = $this->claim($state);
        $complete = app(CompleteDestinationResearchCycle::class);
        $result = new DestinationResearchResult(0, false, 'test-provider');
        $this->assertFalse($complete->handle('invalid', $result, $this->researchNow));
        $this->assertFalse($complete->handle((string) Str::uuid(), $result, $this->researchNow));
        $this->assertFalse($complete->handle($run->run_token, $result, $this->researchNow));
        $this->begin($run);
        $expired = $this->researchNow->addSeconds(900);
        $this->assertFalse($complete->handle($run->run_token, $result, $expired));
        $this->assertFalse(app(FailDestinationResearchCycle::class)->handle($run->run_token, $expired));
        $this->assertFalse(app(DeferDestinationResearchCycle::class)->handle($run->run_token, $expired, new DestinationResearchDeferred('quota')));
        $this->assertSame('running', $state->fresh()->status);
    }

    public function test_failure_preserves_successful_cadence_and_records_separate_retry(): void
    {
        $old = $this->researchNow->subDays(3);
        $state = $this->state(attributes: ['status' => 'succeeded_no_change', 'initial_researched_at' => $old,
            'last_researched_at' => $old, 'next_research_at' => $this->researchNow]);
        $run = $this->claim($state);
        $this->assertTrue(app(FailDestinationResearchCycle::class)->handle($run->run_token, $this->researchNow));
        $state->refresh();
        $this->assertSame('failed', $state->status);
        $this->assertSame(1, $state->failure_count);
        $this->assertTrue($state->failed_at->equalTo($this->researchNow));
        $this->assertTrue($state->last_researched_at->equalTo($old));
        $this->assertTrue($state->next_research_at->equalTo($this->researchNow));
        $this->assertTrue($state->retry_at->equalTo($this->researchNow->addMinute()));
        $this->assertNull($run->fresh()->usable_evidence_count);
        $this->assertSame('failed', $run->fresh()->status);
    }

    public function test_deferrals_back_off_to_one_day_and_never_stop_research_permanently(): void
    {
        $state = $this->state();
        $now = $this->researchNow;
        $expected = [300, 600, 1200, 2400, 4800, 9600, 19200, 38400, 76800, 86400, 86400, 86400];
        foreach ($expected as $seconds) {
            $run = $this->claim($state, $now);
            $this->assertNotNull($run, 'A deferred destination must stay schedulable.');
            $this->assertTrue(app(DeferDestinationResearchCycle::class)->handle($run->run_token, $now, new DestinationResearchDeferred('provider_authentication', 1)));
            $state->refresh();
            $this->assertSame('deferred', $state->status);
            $this->assertNull($state->last_researched_at);
            $this->assertNull($state->next_research_at);
            $this->assertSame(0, $state->failure_count);
            $this->assertSame(0, $state->consecutive_unsuccessful_cycles);
            $this->assertTrue($state->retry_at->equalTo($now->addSeconds($seconds)), "Expected a {$seconds}s backoff.");
            $this->assertCount(0, app(FindDestinationsDueForResearch::class)->handle($state->retry_at->subSecond()));
            $now = $state->retry_at;
            $this->assertSame([$state->id], app(FindDestinationsDueForResearch::class)->handle($now)->all());
        }
        // A provider's own delay is honoured when it is longer than the backoff.
        $run = $this->claim($state, $now);
        app(DeferDestinationResearchCycle::class)->handle($run->run_token, $now, new DestinationResearchDeferred('provider_rate_limited', 86400));
        $this->assertTrue($state->fresh()->retry_at->equalTo($now->addDay()));
        // Genuine execution failures keep their finite budget.
        $this->assertNull(app(ScheduleDestinationResearchRetry::class)->handle($now, 5));
    }

    public function test_expired_lease_is_reclaimed_and_old_worker_is_fenced(): void
    {
        $state = $this->state();
        $old = $this->claim($state);
        $this->begin($old);
        $now = $this->researchNow->addSeconds(900);
        $new = $this->claim($state, $now);
        $this->assertNotSame($old->run_token, $new->run_token);
        $this->assertSame('expired', $old->fresh()->status);
        $this->assertSame('lease_expired', $old->fresh()->failure_code);
        $this->assertSame('recovery', $new->research_mode);
        $this->assertSame(1, $state->fresh()->failure_count);
        $this->assertFalse(app(CompleteDestinationResearchCycle::class)->handle($old->run_token, new DestinationResearchResult(1, true, 'test-provider'), $now));
        $this->begin($new, $now);
        $this->assertTrue(app(CompleteDestinationResearchCycle::class)->handle($new->run_token, new DestinationResearchResult(0, false, 'test-provider'), $now));
        $this->assertSame(2, DestinationResearchRun::count());
        $this->assertSame('succeeded_no_change', $state->fresh()->status);
    }

    public function test_repeated_crashes_stop_at_retry_budget(): void
    {
        $state = $this->state(attributes: ['consecutive_unsuccessful_cycles' => 4]);
        $run = $this->claim($state);
        $this->assertNull(app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow->addSeconds(900)));
        $this->assertSame('expired', $run->fresh()->status);
        $this->assertSame('failed', $state->fresh()->status);
        $this->assertNull($state->fresh()->retry_at);
        $this->assertNull($state->fresh()->run_token);
    }

    public function test_audit_identity_and_terminal_rows_are_immutable(): void
    {
        $run = $this->claim($this->state());
        try {
            DB::transaction(fn () => $run->update(['window_started_at' => $this->researchNow->subDays(8)]));
            $this->fail('Requested window must be immutable.');
        } catch (QueryException) {
            $this->addToAssertionCount(1);
        }
        app(FailDestinationResearchCycle::class)->handle($run->run_token, $this->researchNow);
        foreach (['update', 'delete'] as $operation) {
            try {
                DB::transaction(fn () => $operation === 'delete' ? $run->delete() : $run->update(['failure_code' => 'changed']));
                $this->fail('Terminal history must be immutable.');
            } catch (QueryException) {
                $this->addToAssertionCount(1);
            }
        }
    }

    public function test_shared_properties_do_not_multiply_destination_dispatch(): void
    {
        Bus::fake();
        $state = $this->state();
        for ($i = 0; $i < 3; $i++) {
            app(StorePropertySnapshot::class)->handle(['source_property_id' => 'mx-'.$i, 'title' => 'Mexico property'], $state->destination_id);
        }
        $this->assertSame(1, app(DispatchDueDestinationResearch::class)->handle($this->researchNow));
        $this->assertSame(0, app(DispatchDueDestinationResearch::class)->handle($this->researchNow));
        Bus::assertDispatchedTimes(ExecuteClaimedDestinationResearch::class, 1);
        Bus::assertDispatched(ExecuteClaimedDestinationResearch::class, fn ($job) => $job->queue === 'local-content-research' && $job->connection === 'redis' && $job->tries === 1);
        $this->assertSame(1, DestinationResearchRun::count());
    }

    public function test_unavailable_provider_defers_and_duplicate_delivery_does_not_execute(): void
    {
        $state = $this->state();
        $run = $this->claim($state);
        $job = new ExecuteClaimedDestinationResearch($run->run_token);
        $job->handle(app(ExecuteDestinationResearch::class));
        $job->handle(app(ExecuteDestinationResearch::class));
        $state->refresh();
        $this->assertSame('deferred', $state->status);
        $this->assertSame('provider_unavailable', $state->failure_code);
        $this->assertNull($state->last_researched_at);
        $this->assertTrue($state->retry_at->equalTo($this->researchNow->addHour()));
        $this->assertSame(0, $state->consecutive_unsuccessful_cycles);
    }

    public function test_old_destination_uses_conditional_fallback_in_same_run(): void
    {
        $state = $this->state(attributes: ['status' => 'succeeded_no_change', 'initial_researched_at' => $this->researchNow->subDays(7), 'next_research_at' => $this->researchNow]);
        $run = $this->claim($state);
        $executor = new class implements ExecuteDestinationResearch
        {
            public array $requests = [];

            public function handle(DestinationResearchRequest $request): DestinationResearchResult
            {
                $this->requests[] = $request;

                return new DestinationResearchResult(count($this->requests) === 1 ? 0 : 1, count($this->requests) > 1, 'test-provider');
            }
        };
        (new ExecuteClaimedDestinationResearch($run->run_token))->handle($executor);
        $this->assertCount(2, $executor->requests);
        $this->assertSame('fallback', $executor->requests[1]->windowType);
        $this->assertSame('recurring', $executor->requests[1]->cycleMode);
        $this->assertSame('recent_changes', $executor->requests[1]->researchScope);
        $this->assertTrue($executor->requests[1]->windowStartedAt->equalTo($this->researchNow->subDays(7)));
        $this->assertSame($run->run_token, $executor->requests[1]->runToken);
        $this->assertSame('succeeded_changed', $state->fresh()->status);
        $this->assertSame('executed', $state->fresh()->fallback_status);
        $this->assertSame(0, $run->fresh()->primary_usable_evidence_count);
        $this->assertSame(1, DestinationResearchRun::count());
    }

    public function test_young_destination_has_no_fallback_and_empty_success_is_recorded(): void
    {
        $state = $this->state();
        $run = $this->claim($state);
        $executor = new class implements ExecuteDestinationResearch
        {
            public int $calls = 0;

            public function handle(DestinationResearchRequest $request): DestinationResearchResult
            {
                $this->calls++;

                return new DestinationResearchResult(0, false, 'test-provider');
            }
        };
        $job = new ExecuteClaimedDestinationResearch($run->run_token);
        $job->handle($executor);
        $job->handle($executor);
        $this->assertSame(1, $executor->calls);
        $this->assertSame('succeeded_no_change', $state->fresh()->status);
        $this->assertTrue($state->fresh()->initial_researched_at->equalTo($this->researchNow));
        $this->assertSame('not_eligible', $state->fresh()->fallback_status);
    }

    public function test_primary_failure_never_becomes_no_change_or_fallback(): void
    {
        $state = $this->state(attributes: ['status' => 'succeeded_no_change', 'initial_researched_at' => $this->researchNow->subDays(8), 'next_research_at' => $this->researchNow]);
        $run = $this->claim($state);
        $executor = new class implements ExecuteDestinationResearch
        {
            public int $calls = 0;

            public function handle(DestinationResearchRequest $request): DestinationResearchResult
            {
                $this->calls++;
                throw new RuntimeException('Do not persist secret provider details');
            }
        };
        (new ExecuteClaimedDestinationResearch($run->run_token))->handle($executor);
        $this->assertSame(1, $executor->calls);
        $this->assertSame('failed', $state->fresh()->status);
        $this->assertSame('not_evaluated', $state->fresh()->fallback_status);
        $this->assertSame('Research execution failed.', $run->fresh()->failure_message);
        $this->assertNull($run->fresh()->usable_evidence_count);
    }

    public function test_queue_dispatch_failure_is_recorded_with_separate_retry(): void
    {
        $state = $this->state();
        Bus::shouldReceive('dispatch')->once()->andThrow(new RuntimeException('queue unavailable'));
        $this->assertSame(0, app(DispatchDueDestinationResearch::class)->handle($this->researchNow));
        $this->assertSame('failed', $state->fresh()->status);
        $this->assertSame('queue_dispatch_failed', $state->fresh()->failure_code);
        $this->assertNull($state->fresh()->last_researched_at);
    }

    public function test_skip_locked_and_concurrent_claimants_create_exactly_one_run(): void
    {
        $state = $this->state();
        $newWorker = fn () => new Process([PHP_BINARY, base_path('tests/Support/claim_research_worker.php'),
            $this->researchSchema, (string) $state->id, $this->researchNow->toIso8601String()], base_path(), timeout: 120);
        DB::beginTransaction();
        try {
            DestinationResearchState::whereKey($state->id)->lockForUpdate()->first();
            $blocked = $newWorker();
            $blocked->mustRun();
            $this->assertSame('not_claimed', $blocked->getOutput());
        } finally {
            DB::rollBack();
        }
        $workers = [$newWorker(), $newWorker()];
        try {
            foreach ($workers as $worker) {
                $worker->start();
            }
            $claimed = 0;
            foreach ($workers as $worker) {
                $worker->wait();
                $this->assertTrue($worker->isSuccessful(), $worker->getErrorOutput().$worker->getOutput());
                $claimed += Str::isUuid($worker->getOutput()) ? 1 : 0;
            }
            $this->assertSame(1, $claimed);
            $this->assertSame(1, DestinationResearchRun::count());
        } finally {
            foreach ($workers as $worker) {
                $worker->stop();
            }
        }
    }

    public function test_mexico_destinations_keep_independent_due_times_despite_new_properties(): void
    {
        $past = $this->researchNow->subDays(10);
        $a = $this->state('Tulum', ['status' => 'succeeded_no_change', 'initial_researched_at' => $past, 'next_research_at' => $this->researchNow]);
        $b = $this->state('Cancún', ['status' => 'succeeded_no_change', 'initial_researched_at' => $past, 'next_research_at' => $this->researchNow->addDay()]);
        $c = $this->state('Los Cabos', ['status' => 'succeeded_no_change', 'initial_researched_at' => $past, 'next_research_at' => $this->researchNow->addDays(2)]);
        app(StorePropertySnapshot::class)->handle(['source_property_id' => 'new-mx-property', 'title' => 'New Mexico property'], $b->destination_id);
        $this->assertSame([$a->id], app(FindDestinationsDueForResearch::class)->handle($this->researchNow)->all());
        $this->claim($a);
        $this->assertSame([$b->id], app(FindDestinationsDueForResearch::class)->handle($this->researchNow->addDay())->filter(fn ($id) => $id !== $a->id)->values()->all());
        $this->assertTrue($c->fresh()->next_research_at->equalTo($this->researchNow->addDays(2)));
        $this->assertTrue($b->fresh()->initial_researched_at->equalTo($past));
    }

    public function test_fallback_failure_retains_primary_audit_without_advancing_success(): void
    {
        $old = $this->researchNow->subDays(8);
        $state = $this->state(attributes: ['status' => 'succeeded_no_change', 'initial_researched_at' => $old,
            'last_researched_at' => $old, 'next_research_at' => $this->researchNow]);
        $run = $this->claim($state);
        $executor = new class implements ExecuteDestinationResearch
        {
            public function handle(DestinationResearchRequest $request): DestinationResearchResult
            {
                if ($request->windowType === 'fallback') {
                    throw new RuntimeException('provider failed');
                }

                return new DestinationResearchResult(0, false, 'test-provider');
            }
        };
        (new ExecuteClaimedDestinationResearch($run->run_token))->handle($executor);
        $this->assertSame('failed', $state->fresh()->status);
        $this->assertTrue($state->fresh()->last_researched_at->equalTo($old));
        $this->assertSame('executed', $state->fresh()->fallback_status);
        $this->assertSame(0, $run->fresh()->primary_usable_evidence_count);
        $this->assertNull($run->fresh()->usable_evidence_count);
    }

    public function test_only_one_queue_delivery_can_begin_execution(): void
    {
        $run = $this->claim($this->state());
        $this->begin($run);
        $this->assertNull(app(BeginDestinationResearchExecution::class)->handle($run->run_token, $this->researchNow));
        $executor = $this->createMock(ExecuteDestinationResearch::class);
        $executor->expects($this->never())->method('handle');
        (new ExecuteClaimedDestinationResearch($run->run_token))->handle($executor);
        $this->assertSame('running', $run->fresh()->status);
    }

    public function test_operator_recovery_preserves_failed_runs_and_is_idempotent(): void
    {
        $state = $this->state(attributes: ['consecutive_unsuccessful_cycles' => 4]);
        $run = $this->claim($state);
        $this->begin($run);
        app(FailDestinationResearchCycle::class)->handle($run->run_token, $this->researchNow, 'executor_error');
        $this->assertSame(5, $state->fresh()->consecutive_unsuccessful_cycles);
        $this->assertCount(0, app(FindDestinationsDueForResearch::class)->handle($this->researchNow->addYear()));
        $history = $run->fresh()->getAttributes();
        $recover = app(RecoverDestinationResearch::class);

        $id = $recover->handle($state->id, 'operator:test', 'Investigated a worker crash during a provider outage.');
        $duplicate = $recover->handle($state->id, 'operator:test', 'Investigated a worker crash during a provider outage.');

        $this->assertSame($id, $duplicate);
        $this->assertSame($history, $run->fresh()->getAttributes());
        $this->assertSame(0, $state->fresh()->consecutive_unsuccessful_cycles);
        $this->assertSame([$state->id], app(FindDestinationsDueForResearch::class)->handle($this->researchNow)->all());
        $this->assertDatabaseCount('destination_research_recoveries', 1);
        $this->assertDatabaseCount('content_drafts', 0);
    }

    public function test_configuration_deferral_needs_no_recovery_and_recovery_never_resets_a_live_budget(): void
    {
        $state = $this->state(attributes: ['consecutive_unsuccessful_cycles' => 4]);
        $run = $this->claim($state);
        $this->begin($run);
        app(DeferDestinationResearchCycle::class)->handle($run->run_token, $this->researchNow, new DestinationResearchDeferred('provider_configuration', 86400));
        // The configuration problem pauses research with a clear reason; it neither exhausts nor stops the destination.
        $this->assertSame('provider_configuration', $state->fresh()->failure_code);
        $this->assertSame(4, $state->fresh()->consecutive_unsuccessful_cycles);
        $this->assertSame([$state->id], app(FindDestinationsDueForResearch::class)->handle($this->researchNow->addDay())->all());
        try {
            app(RecoverDestinationResearch::class)->handle($state->id, 'operator:test', 'Configuration must be fixed before retrying.');
            $this->fail('A destination that is not exhausted was reset.');
        } catch (\InvalidArgumentException $error) {
            $this->assertStringContainsString('Only exhausted transient', $error->getMessage());
        }
        $this->assertSame(4, $state->fresh()->consecutive_unsuccessful_cycles);
        $this->assertDatabaseCount('destination_research_recoveries', 0);
    }

    public function test_dispatcher_claims_nothing_during_maintenance_or_with_a_broken_provider_configuration(): void
    {
        Bus::fake();
        $state = $this->state();
        config(['destination_research.provider' => 'anthropic', 'destination_research.anthropic.api_key' => 'dispatch-test-key', 'destination_research.maintenance' => true]);
        $this->assertSame(0, app(DispatchDueDestinationResearch::class)->handle($this->researchNow));
        config(['destination_research.maintenance' => false, 'destination_research.anthropic.api_key' => '']);
        $this->assertSame(0, app(DispatchDueDestinationResearch::class)->handle($this->researchNow));
        config(['destination_research.anthropic.api_key' => 'dispatch-test-key', 'anthropic.models.research' => '']);
        $this->assertSame(0, app(DispatchDueDestinationResearch::class)->handle($this->researchNow));
        $this->assertSame(0, DestinationResearchRun::count());
        $this->assertSame('pending', $state->fresh()->status);

        config(['anthropic.models.research' => 'claude-sonnet-5']);
        $this->assertSame(1, app(DispatchDueDestinationResearch::class)->handle($this->researchNow));
    }

    public function test_database_rejects_fallback_without_successful_empty_primary(): void
    {
        $run = $this->claim($this->state(attributes: ['status' => 'succeeded_no_change',
            'initial_researched_at' => $this->researchNow->subDays(8), 'next_research_at' => $this->researchNow]));
        $this->expectException(QueryException::class);
        $run->update([
            'fallback_started_at' => $this->researchNow,
            'fallback_window_started_at' => $this->researchNow->subDays(7),
            'fallback_window_ended_at' => $this->researchNow,
            'primary_provider' => 'test-provider', 'primary_usable_evidence_count' => null,
        ]);
    }
}
