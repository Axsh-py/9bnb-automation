<?php

namespace Tests\Feature;

use App\Domain\DestinationIntelligence\BeginDestinationResearchExecution;
use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\DestinationIntelligence\CompleteDestinationResearchCycle;
use App\Domain\DestinationIntelligence\DeferDestinationResearchCycle;
use App\Domain\DestinationIntelligence\DispatchDueDestinationResearch;
use App\Domain\DestinationIntelligence\FailDestinationResearchCycle;
use App\Domain\DestinationIntelligence\FindDestinationsDueForResearch;
use App\Domain\LocalContentResearch\DestinationResearchDeferred;
use App\Domain\LocalContentResearch\DestinationResearchHandoff;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\DestinationResearchResult;
use App\Domain\LocalContentResearch\DiscoverDestinationSourcesAwaitingVerification;
use App\Domain\LocalContentResearch\ExecuteDestinationResearch;
use App\Domain\LocalContentResearch\RecordDestinationResearchDiscovery;
use App\Domain\LocalContentResearch\SearchDestinationWebSources;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Jobs\ExecuteClaimedDestinationResearch;
use App\Models\Destination;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use PDOException;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\Attributes\Group;
use RuntimeException;
use Symfony\Component\Process\Process;
use Tests\Support\AnthropicResearchFixtures as Fixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class DestinationVerificationHandoffTest extends TestCase
{
    use UsesResearchTestSchema;

    private function state(array $attributes = []): DestinationResearchState
    {
        $destination = Destination::create([
            'canonical_key' => 'mx/'.Str::uuid(),
            'name' => 'Puebla',
            'slug' => 'puebla',
            'city' => 'Puebla',
            'region' => 'Puebla',
            'country' => 'Mexico',
            'country_code' => 'MX',
            'location_type' => 'city',
            'status' => 'active',
        ]);

        config([
            'destination_research.provider' => 'anthropic',
            'destination_research.anthropic.api_key' => 'handoff-test-secret',
            'destination_research.maintenance' => false,
        ]);

        return DestinationResearchState::create([
            'destination_id' => $destination->id,
        ] + $attributes)->fresh();
    }

    private function claim(
        DestinationResearchState $state,
    ): DestinationResearchRun {
        return app(ClaimDestinationResearchCycle::class)
            ->handle(
                $state->id,
                CarbonImmutable::now(),
            );
    }

    private function request(
        DestinationResearchRun $run,
    ): DestinationResearchRequest {
        return new DestinationResearchRequest(
            $run->destination,
            $run->run_token,
            $run->research_mode,
            $run->research_scope,
            'primary',
            $run->window_started_at,
            $run->window_ended_at,
        );
    }

    private function discover(
        DestinationResearchState $state,
    ): DestinationResearchRun {
        Http::fake([
            AnthropicDestinationResearchProvider::ENDPOINT => Http::response(Fixtures::response()),
        ]);

        $run = $this->claim($state);

        (new ExecuteClaimedDestinationResearch(
            $run->run_token,
        ))->handle(
            app(ExecuteDestinationResearch::class),
        );

        return $run->fresh();
    }

    private function rawDiscovery(
        DestinationResearchRun $run,
    ): array {
        return [
            'research_run_id' => $run->id,
            'destination_id' => $run->destination_id,
            'provider' => 'anthropic',
            'phase' => 'primary',
            'discovered_at' => CarbonImmutable::now(),
            'candidate_count' => 0,
            'candidates' => [],
            'provider_metadata' => [
                'schema_version' => 1,
            ],
            'verification_pending' => true,
        ];
    }

    public function test_waiting_preserves_prior_failure_history_and_budget_across_repeated_dispatches(): void
    {
        Bus::fake();

        $failedAt = $this->researchNow->subHour();

        $state = $this->state([
            'status' => 'failed',
            'failure_count' => 2,
            'consecutive_unsuccessful_cycles' => 4,
            'failed_at' => $failedAt,
            'failure_code' => 'executor_error',
            'retry_at' => $this->researchNow,
        ]);

        $run = $this->discover($state);

        for ($day = 1; $day <= 42; $day++) {
            CarbonImmutable::setTestNow(
                $this->researchNow->addDays($day),
            );

            $this->assertSame(
                0,
                app(DispatchDueDestinationResearch::class)
                    ->handle(CarbonImmutable::now()),
            );
        }

        $state->refresh();

        $this->assertSame(
            'awaiting_verification',
            $state->status,
        );

        $this->assertSame(
            2,
            $state->failure_count,
        );

        $this->assertSame(
            4,
            $state->consecutive_unsuccessful_cycles,
        );

        $this->assertTrue(
            $state->failed_at->equalTo($failedAt),
        );

        $this->assertSame(
            'executor_error',
            $state->failure_code,
        );

        $this->assertNull(
            $run->failure_code,
        );

        $this->assertNull(
            $state->retry_at,
        );

        $this->assertSame(
            1,
            DestinationResearchRun::count(),
        );

        $this->assertSame(
            1,
            DestinationResearchDiscovery::count(),
        );

        $handoff = app(ExecuteDestinationResearch::class)
            ->handle(
                $this->request($run),
            );

        $this->assertInstanceOf(
            DestinationResearchHandoff::class,
            $handoff,
        );

        $this->assertSame(
            DestinationResearchDiscovery::sole()->id,
            $handoff->discoveryId,
        );

        Bus::assertNothingDispatched();

        Http::assertSentCount(1);
    }

    public function test_duplicate_delivery_during_discovery_and_after_handoff_never_repeats_http(): void
    {
        $state = $this->state();

        $run = $this->claim($state);

        $job = new ExecuteClaimedDestinationResearch(
            $run->run_token,
        );

        Http::fake(function () use ($job) {
            $job->handle(
                app(ExecuteDestinationResearch::class),
            );

            return Http::response(
                Fixtures::response(),
            );
        });

        $job->handle(
            app(ExecuteDestinationResearch::class),
        );

        $job->handle(
            app(ExecuteDestinationResearch::class),
        );

        $job->failed(
            new RuntimeException(
                'Late worker shutdown.',
            ),
        );

        $this->assertSame(
            'awaiting_verification',
            $run->fresh()->status,
        );

        $this->assertSame(
            0,
            $state->fresh()->failure_count,
        );

        $this->assertSame(
            0,
            $state->fresh()->consecutive_unsuccessful_cycles,
        );

        $this->assertSame(
            1,
            DestinationResearchDiscovery::count(),
        );

        Http::assertSentCount(1);
    }

    public function test_handoff_fences_every_late_transition_from_the_source_worker(): void
    {
        $state = $this->state();

        $run = $this->discover($state);

        $before = [
            $state->fresh()->toArray(),
            $run->toArray(),
            DestinationResearchDiscovery::sole()->toArray(),
        ];

        $this->assertFalse(
            app(FailDestinationResearchCycle::class)
                ->handle(
                    $run->run_token,
                    $this->researchNow,
                ),
        );

        $this->assertFalse(
            app(DeferDestinationResearchCycle::class)
                ->handle(
                    $run->run_token,
                    $this->researchNow,
                    new DestinationResearchDeferred('late'),
                ),
        );

        $this->assertFalse(
            app(CompleteDestinationResearchCycle::class)
                ->handle(
                    $run->run_token,
                    new DestinationResearchResult(
                        1,
                        true,
                        'test',
                    ),
                    $this->researchNow,
                ),
        );

        $this->assertNull(
            app(BeginDestinationResearchExecution::class)
                ->handle(
                    $run->run_token,
                    $this->researchNow,
                ),
        );

        $this->assertSame(
            $before,
            [
                $state->fresh()->toArray(),
                $run->fresh()->toArray(),
                DestinationResearchDiscovery::sole()->toArray(),
            ],
        );
    }

    public function test_stale_source_output_cannot_create_a_handoff_after_reclaim(): void
    {
        Http::fake([
            AnthropicDestinationResearchProvider::ENDPOINT => Http::response(Fixtures::response()),
        ]);

        $state = $this->state();

        $run = $this->claim($state);

        app(BeginDestinationResearchExecution::class)
            ->handle(
                $run->run_token,
                $this->researchNow,
            );

        $request = $this->request($run);

        $set = app(SearchDestinationWebSources::class)
            ->handle($request);

        CarbonImmutable::setTestNow(
            $this->researchNow->addSeconds(900),
        );

        $replacement = $this->claim($state);

        $before = $state->fresh()->toArray();

        $this->assertNull(
            app(RecordDestinationResearchDiscovery::class)
                ->handle(
                    $request,
                    $set,
                ),
        );

        $this->assertSame(
            $before,
            $state->fresh()->toArray(),
        );

        $this->assertSame(
            $replacement->run_token,
            $state->fresh()->run_token,
        );

        $this->assertSame(
            0,
            DestinationResearchDiscovery::count(),
        );
    }

    public function test_failed_wait_transition_rolls_back_candidate_and_run_changes_together(): void
    {
        Http::fake([
            AnthropicDestinationResearchProvider::ENDPOINT => Http::response(Fixtures::response()),
        ]);

        $state = $this->state();

        $run = $this->claim($state);

        app(BeginDestinationResearchExecution::class)
            ->handle(
                $run->run_token,
                $this->researchNow,
            );

        $request = $this->request($run);

        $set = app(SearchDestinationWebSources::class)
            ->handle($request);

        $event =
            'eloquent.updating: '.
            DestinationResearchState::class;

        Event::listen(
            $event,
            static function ($state) {
                if (
                    $state->status
                    === 'awaiting_verification'
                ) {
                    throw new RuntimeException(
                        'Simulated failure before ownership release.',
                    );
                }
            },
        );

        try {
            app(RecordDestinationResearchDiscovery::class)
                ->handle(
                    $request,
                    $set,
                );

            $this->fail(
                'Expected a failed transition.',
            );
        } catch (RuntimeException $error) {
            $this->assertSame(
                'Simulated failure before ownership release.',
                $error->getMessage(),
            );
        } finally {
            Event::forget($event);
        }

        $this->assertSame(
            0,
            DestinationResearchDiscovery::count(),
        );

        $this->assertSame(
            'running',
            $run->fresh()->status,
        );

        $this->assertNull(
            $run->fresh()->completed_at,
        );

        $this->assertSame(
            $run->run_token,
            $state->fresh()->run_token,
        );

        $this->assertSame(
            0,
            $state->fresh()->consecutive_unsuccessful_cycles,
        );
    }

    public function test_database_rejects_candidate_commit_without_atomic_lease_release(): void
    {
        $run = $this->claim(
            $this->state(),
        );

        app(BeginDestinationResearchExecution::class)
            ->handle(
                $run->run_token,
                $this->researchNow,
            );

        try {
            DB::transaction(
                fn () => DestinationResearchDiscovery::create(
                    $this->rawDiscovery($run),
                ),
            );

            $this->fail(
                'Expected the deferred commit constraint.',
            );
        } catch (PDOException $error) {
            $this->assertStringContainsString(
                'must atomically release execution',
                $error->getMessage(),
            );
        }

        $this->assertSame(
            0,
            DestinationResearchDiscovery::count(),
        );

        $this->assertSame(
            'running',
            $run->fresh()->status,
        );
    }

    public static function forbiddenWaitUpdates(): array
    {
        return [
            ['initial_researched_at'],
            ['last_researched_at'],
            ['next_research_at'],
            ['last_meaningful_change_at'],
            ['failure_count'],
            ['consecutive_unsuccessful_cycles'],
            ['failed_at'],
        ];
    }

    #[DataProvider('forbiddenWaitUpdates')]
    public function test_database_protects_cadence_and_budgets_while_waiting(
        string $field,
    ): void {
        $state = $this->state();

        $this->discover($state);

        $this->expectException(
            QueryException::class,
        );

        $this->expectExceptionMessage(
            'Verification waiting cannot change research cadence or retry budgets',
        );

        $state->fresh()->update([
            $field => in_array(
                $field,
                [
                    'failure_count',
                    'consecutive_unsuccessful_cycles',
                ],
            )
                ? 1
                : $this->researchNow,
        ]);
    }

    public function test_database_prevents_rearming_a_destination_with_pending_verification(): void
    {
        $state = $this->state();

        $this->discover($state);

        $this->expectException(
            QueryException::class,
        );

        $this->expectExceptionMessage(
            'Pending verification prevents another research state transition',
        );

        $state->fresh()->update([
            'status' => 'pending',
        ]);
    }

    public function test_database_prevents_a_new_run_while_handoff_is_waiting(): void
    {
        $state = $this->state();

        $run = $this->discover($state);

        $this->expectException(
            QueryException::class,
        );

        $this->expectExceptionMessage(
            'Verification waiting prevents a new source-discovery run',
        );

        $copy = $run->replicate();

        $copy->run_token =
            (string) Str::uuid();

        $copy->save();
    }

    public function test_pending_uniqueness_also_applies_inside_an_uncommitted_handoff(): void
    {
        $run = $this->claim(
            $this->state(),
        );

        app(BeginDestinationResearchExecution::class)
            ->handle(
                $run->run_token,
                $this->researchNow,
            );

        $this->expectException(
            QueryException::class,
        );

        $this->expectExceptionMessage(
            'destination_discovery_run_phase_unique',
        );

        DB::transaction(
            function () use ($run) {
                DestinationResearchDiscovery::create(
                    $this->rawDiscovery($run),
                );

                DestinationResearchDiscovery::create(
                    $this->rawDiscovery($run),
                );
            },
        );
    }

    public function test_waiting_source_run_remains_immutable(): void
    {
        $run = $this->discover(
            $this->state(),
        );

        $this->expectException(
            QueryException::class,
        );

        $this->expectExceptionMessage(
            'Completed research run history is immutable',
        );

        $run->update([
            'status' => 'succeeded_no_change',
            'primary_usable_evidence_count' => 0,
            'usable_evidence_count' => 0,
            'meaningful_change_detected' => false,
        ]);
    }

    public function test_future_handoff_query_contains_original_context_without_logs(): void
    {
        $state = $this->state();

        $run = $this->discover($state);

        $pending =
            DestinationResearchDiscovery::pendingVerification()
                ->with([
                    'researchRun',
                    'destination',
                ])
                ->sole();

        $this->assertSame(
            $state->destination_id,
            $pending->destination->id,
        );

        $this->assertSame(
            $run->id,
            $pending->researchRun->id,
        );

        $this->assertSame(
            'baseline',
            $pending->researchRun->research_scope,
        );

        $this->assertNull(
            $pending->researchRun->window_started_at,
        );

        $this->assertSame(
            'primary',
            $pending->phase,
        );

        $this->assertSame(
            'anthropic',
            $pending->provider,
        );

        $this->assertCount(
            1,
            $pending->candidates,
        );

        $this->assertTrue(
            $pending->discovered_at->equalTo(
                $this->researchNow,
            ),
        );
    }

    public function test_concurrent_premature_acknowledgement_consumers_fail_closed(): void
    {
        $state = $this->state();

        $this->discover($state);

        $discovery =
            DestinationResearchDiscovery::sole();

        $command = [
            PHP_BINARY,
            base_path(
                'tests/Support/acknowledge_handoff_worker.php',
            ),
            $this->researchSchema,
            (string) $discovery->id,
        ];

        $first = new Process(
            $command,
            base_path(),
            timeout: 60,
        );

        $second = new Process(
            $command,
            base_path(),
            timeout: 60,
        );

        $first->start();
        $second->start();

        $first->wait();
        $second->wait();

        $this->assertTrue(
            $first->isSuccessful(),
            $first->getErrorOutput(),
        );

        $this->assertTrue(
            $second->isSuccessful(),
            $second->getErrorOutput(),
        );

        $outcomes = [
            trim($first->getOutput()),
            trim($second->getOutput()),
        ];

        sort($outcomes);

        /*
         * Before the exact completed evidence verification has
         * been bound to the destination assessment state,
         * every direct acknowledgement consumer must fail closed.
         *
         * There is intentionally no compare-and-set winner
         * at this stage anymore.
         */
        $this->assertSame(
            [
                'blocked',
                'blocked',
            ],
            $outcomes,
        );

        $this->assertTrue(
            $discovery
                ->fresh()
                ->verification_pending,
        );

        $this->assertSame(
            'awaiting_verification',
            $state->fresh()->status,
        );

        $this->assertNull(
            $state
                ->fresh()
                ->assessment_verification_id,
        );

        /*
         * A premature acknowledgement attempt cannot
         * accidentally make the destination eligible
         * for another research cycle.
         */
        $this->assertNull(
            app(
                ClaimDestinationResearchCycle::class,
            )->handle(
                $state->id,
                $this->researchNow->addYear(),
            ),
        );

        $this->assertNull(
            $state->fresh()->last_researched_at,
        );

        Http::assertSentCount(1);
    }

    public function test_premature_acknowledgement_is_rejected_without_mutating_handoff(): void
    {
        $state = $this->state();

        $this->discover($state);

        $discovery =
            DestinationResearchDiscovery::sole();

        try {
            $discovery->update([
                'verification_pending' => false,
            ]);

            $this->fail(
                'Expected premature acknowledgement to be rejected.',
            );
        } catch (QueryException $error) {
            $this->assertStringContainsString(
                'Research discovery must be handed off before acknowledgement',
                $error->getMessage(),
            );
        }

        /*
         * Rejected premature acknowledgement must
         * be completely non-mutating.
         */
        $this->assertTrue(
            $discovery
                ->fresh()
                ->verification_pending,
        );

        $this->assertSame(
            'awaiting_verification',
            $state->fresh()->status,
        );

        $this->assertNull(
            $state
                ->fresh()
                ->assessment_verification_id,
        );

        $this->assertNull(
            $state->fresh()->last_researched_at,
        );
    }

    public function test_concurrent_scheduler_claims_cannot_restart_a_waiting_destination(): void
    {
        $state = $this->state();

        $this->discover($state);

        $command = [
            PHP_BINARY,
            base_path(
                'tests/Support/claim_research_worker.php',
            ),
            $this->researchSchema,
            (string) $state->id,
            $this->researchNow
                ->addYear()
                ->toIso8601String(),
        ];

        $first = new Process(
            $command,
            base_path(),
            timeout: 60,
        );

        $second = new Process(
            $command,
            base_path(),
            timeout: 60,
        );

        $first->start();
        $second->start();

        $first->wait();
        $second->wait();

        foreach (
            [
                $first,
                $second,
            ] as $worker
        ) {
            $this->assertTrue(
                $worker->isSuccessful(),
                $worker->getErrorOutput(),
            );

            $this->assertSame(
                'not_claimed',
                trim($worker->getOutput()),
            );
        }

        $this->assertSame(
            1,
            DestinationResearchRun::count(),
        );

        $this->assertSame(
            1,
            DestinationResearchDiscovery::count(),
        );

        $this->assertSame(
            0,
            $state
                ->fresh()
                ->consecutive_unsuccessful_cycles,
        );

        Http::assertSentCount(1);
    }

    public function test_fallback_candidate_handoff_preserves_the_original_scope_and_cadence(): void
    {
        Http::fake([
            AnthropicDestinationResearchProvider::ENDPOINT => Http::response(Fixtures::response()),
        ]);

        $old =
            $this->researchNow->subDays(10);

        $state = $this->state([
            'status' => 'succeeded_no_change',
            'initial_researched_at' => $old,
            'last_researched_at' => $old,
            'last_meaningful_change_at' => $old,
            'next_research_at' => $this->researchNow,
        ]);

        $before = $state->toArray();

        $run = $this->claim($state);

        $executor = new class implements ExecuteDestinationResearch
        {
            public function handle(
                DestinationResearchRequest $request,
            ): DestinationResearchResult|DestinationResearchHandoff {
                return $request->windowType === 'primary'
                    ? new DestinationResearchResult(
                        0,
                        false,
                        'verified-test-primary',
                    )
                    : app(
                        DiscoverDestinationSourcesAwaitingVerification::class,
                    )->handle($request);
            }
        };

        (new ExecuteClaimedDestinationResearch(
            $run->run_token,
        ))->handle($executor);

        $discovery =
            DestinationResearchDiscovery::sole();

        $run->refresh();

        $this->assertSame(
            'fallback',
            $discovery->phase,
        );

        $this->assertSame(
            'recent_changes',
            $discovery->researchRun->research_scope,
        );

        $this->assertSame(
            'awaiting_verification',
            $run->status,
        );

        $this->assertSame(
            0,
            $run->primary_usable_evidence_count,
        );

        $this->assertTrue(
            $run->fallback_window_started_at
                ->equalTo(
                    $this->researchNow->subDays(7),
                ),
        );

        $this->assertTrue(
            $run->fallback_window_ended_at
                ->equalTo(
                    $this->researchNow,
                ),
        );

        $this->assertNull(
            $run->usable_evidence_count,
        );

        $this->assertNull(
            $run->meaningful_change_detected,
        );

        foreach (
            [
                'initial_researched_at',
                'last_researched_at',
                'next_research_at',
                'last_meaningful_change_at',
            ] as $field
        ) {
            $this->assertSame(
                $before[$field],
                $state
                    ->fresh()
                    ->toArray()[$field],
            );
        }

        Http::assertSentCount(1);
    }

    public static function legacyStates(): array
    {
        return [
            ['running'],
            ['deferred'],
            ['retry_running'],
            ['recovery_running'],
            ['retry_unreconciled'],
            ['recovery_unreconciled'],
        ];
    }

    #[DataProvider('legacyStates')]
    #[Group('postgresql-migration-history')]
    public function test_forward_migrations_preserve_exact_source_and_explicitly_supersede_unrelated_legacy_runs(
        string $legacyStatus,
    ): void {
        DB::beginTransaction();

        try {
            $schema =
                'handoff_legacy_'.
                bin2hex(random_bytes(8));

            DB::statement(
                'CREATE SCHEMA '.$schema,
            );

            DB::statement(
                'SET LOCAL search_path TO '.
                $schema.
                ',public',
            );

            $migration = database_path(
                'migrations/2026_09_07_000006_make_destination_verification_handoff_a_normal_wait.php',
            );

            $originCorrection = database_path(
                'migrations/2026_09_07_000007_reconcile_exact_discovery_origin.php',
            );

            foreach (
                glob(
                    database_path(
                        'migrations/2026*.php',
                    ),
                ) as $path
            ) {
                if (
                    strcmp(
                        $path,
                        $migration,
                    ) >= 0
                ) {
                    break;
                }

                (require $path)->up();
            }

            $state = $this->state();

            $run = $this->claim($state);

            app(BeginDestinationResearchExecution::class)
                ->handle(
                    $run->run_token,
                    $this->researchNow,
                );

            $discovery =
                DestinationResearchDiscovery::create(
                    $this->rawDiscovery($run),
                );

            if (
                $legacyStatus !== 'running'
            ) {
                app(
                    DeferDestinationResearchCycle::class,
                )->handle(
                    $run->run_token,
                    $this->researchNow,
                    new DestinationResearchDeferred(
                        'verification_pending',
                        86400,
                    ),
                );
            }

            $retry = null;

            $createObsoleteRun =
                function () use (
                    $state,
                    $legacyStatus,
                ) {
                    /*
                     * Simulate the pre-correction dispatcher
                     * reclaiming despite retained output.
                     */
                    $retry =
                        DestinationResearchRun::create([
                            'destination_id' => $state->destination_id,

                            'run_token' => (string) Str::uuid(),

                            'research_mode' => str_starts_with(
                                $legacyStatus,
                                'recovery',
                            )
                                    ? 'recovery'
                                    : 'retry',

                            'research_scope' => 'baseline',

                            'status' => 'running',

                            'window_started_at' => null,

                            'window_ended_at' => $this->researchNow,

                            'started_at' => $this->researchNow,
                        ]);

                    $state
                        ->refresh()
                        ->update([
                            'status' => 'running',
                            'run_token' => $retry->run_token,

                            'lease_expires_at' => $this->researchNow
                                ->addMinutes(15),
                        ]);

                    return $retry;
                };

            if (
                in_array(
                    $legacyStatus,
                    [
                        'retry_running',
                        'recovery_running',
                    ],
                )
            ) {
                $retry =
                    $createObsoleteRun();
            }

            $beforeDiscovery =
                $discovery
                    ->fresh()
                    ->toArray();

            $beforeRun =
                $run
                    ->fresh()
                    ->toArray();

            $beforeState =
                $state
                    ->fresh()
                    ->toArray();

            (require $migration)->up();

            if (
                str_ends_with(
                    $legacyStatus,
                    '_unreconciled',
                )
            ) {
                /*
                 * Isolated upgrade fixture:
                 * retain an obsolete active worker/state
                 * from legacy data.
                 *
                 * Only fixture insertion bypasses these
                 * two guards.
                 */
                DB::statement(
                    'ALTER TABLE destination_research_runs DISABLE TRIGGER protect_destination_research_claim_during_verification',
                );

                DB::statement(
                    'ALTER TABLE destination_research_states DISABLE TRIGGER protect_destination_research_wait',
                );

                try {
                    $retry =
                        $createObsoleteRun();
                } finally {
                    DB::statement(
                        'ALTER TABLE destination_research_states ENABLE TRIGGER protect_destination_research_wait',
                    );

                    DB::statement(
                        'ALTER TABLE destination_research_runs ENABLE TRIGGER protect_destination_research_claim_during_verification',
                    );
                }
            }

            if (
                $retry !== null
                && ! str_ends_with(
                    $legacyStatus,
                    '_unreconciled',
                )
            ) {
                /*
                 * Reproduce the independently identified
                 * 000006 defect before repair.
                 */
                $this->assertSame(
                    'awaiting_verification',
                    $retry->fresh()->status,
                );

                $this->assertNotSame(
                    $retry->id,
                    $discovery->research_run_id,
                );
            }

            $retryBeforeCorrection =
                $retry
                    ?->fresh()
                    ->toArray();

            $guardBeforeCorrection =
                DB::selectOne(
                    "SELECT pg_get_functiondef('guard_destination_research_run_history()'::regprocedure) AS definition",
                )->definition;

            (require $originCorrection)->up();

            $this->assertSame(
                $beforeDiscovery,
                $discovery
                    ->fresh()
                    ->toArray(),
            );

            $this->assertSame(
                $run->id,
                $discovery
                    ->fresh()
                    ->research_run_id,
            );

            if (
                $legacyStatus !== 'running'
            ) {
                $this->assertSame(
                    $beforeRun,
                    array_diff_key(
                        $run
                            ->fresh()
                            ->toArray(),
                        array_flip([
                            'superseded_by_discovery_id',
                            'superseded_from_status',
                            'superseded_at',
                        ]),
                    ),
                );

                $this->assertSame(
                    'deferred',
                    $run->fresh()->status,
                );
            } else {
                $this->assertSame(
                    'awaiting_verification',
                    $run->fresh()->status,
                );
            }

            $this->assertSame(
                $guardBeforeCorrection,
                DB::selectOne(
                    "SELECT pg_get_functiondef('guard_destination_research_run_history()'::regprocedure) AS definition",
                )->definition,
            );

            if (
                $retry !== null
            ) {
                $retry->refresh();

                $this->assertSame(
                    'superseded',
                    $retry->status,
                );

                $this->assertNotSame(
                    'awaiting_verification',
                    $retry->status,
                );

                $this->assertSame(
                    $discovery->id,
                    $retry->superseded_by_discovery_id,
                );

                $this->assertSame(
                    $run->id,
                    $retry
                        ->supersedingDiscovery
                        ->research_run_id,
                );

                $this->assertSame(
                    $retryBeforeCorrection['status'],
                    $retry->superseded_from_status,
                );

                $this->assertNotNull(
                    $retry->completed_at,
                );

                $this->assertNotNull(
                    $retry->superseded_at,
                );

                foreach (
                    [
                        'run_token',
                        'destination_id',
                        'research_mode',
                        'research_scope',
                        'started_at',
                        'executing_at',
                        'window_started_at',
                        'window_ended_at',
                        'failure_code',
                        'failure_message',
                        'usable_evidence_count',
                        'evidence_references',
                    ] as $field
                ) {
                    $this->assertSame(
                        $retryBeforeCorrection[$field],
                        $retry
                            ->toArray()[$field],
                    );
                }

                if (
                    $retryBeforeCorrection[
                        'completed_at'
                    ] !== null
                ) {
                    $this->assertSame(
                        $retryBeforeCorrection[
                            'completed_at'
                        ],
                        $retry
                            ->toArray()[
                                'completed_at'
                            ],
                    );
                }

                Http::fake();

                (new ExecuteClaimedDestinationResearch(
                    $retry->run_token,
                ))->handle(
                    app(
                        ExecuteDestinationResearch::class,
                    ),
                );

                (new ExecuteClaimedDestinationResearch(
                    $retry->run_token,
                ))->failed(null);

                Http::assertNothingSent();
            }

            $this->assertSame(
                'awaiting_verification',
                $state->fresh()->status,
            );

            foreach (
                [
                    'failure_count',
                    'consecutive_unsuccessful_cycles',
                    'failed_at',
                    'initial_researched_at',
                    'last_researched_at',
                    'next_research_at',
                    'last_meaningful_change_at',
                ] as $field
            ) {
                $this->assertSame(
                    $beforeState[$field],
                    $state
                        ->fresh()
                        ->toArray()[$field],
                );
            }

            $this->assertNull(
                $state->fresh()->run_token,
            );

            $this->assertNull(
                $state
                    ->fresh()
                    ->lease_expires_at,
            );

            $this->assertNull(
                $state->fresh()->retry_at,
            );

            $this->assertSame(
                0,
                DestinationResearchRun::where(
                    'status',
                    'running',
                )->count(),
            );

            $this->assertSame(
                $legacyStatus === 'running'
                    ? [$run->id]
                    : [],
                DestinationResearchRun::where(
                    'status',
                    'awaiting_verification',
                )
                    ->pluck('id')
                    ->all(),
            );

            $this->assertNull(
                app(
                    ClaimDestinationResearchCycle::class,
                )->handle(
                    $state->id,
                    $this->researchNow->addYear(),
                ),
            );

            $this->assertTrue(
                app(
                    FindDestinationsDueForResearch::class,
                )->handle(
                    $this->researchNow->addYear(),
                )->isEmpty(),
            );

            /*
             * This isolated fixture intentionally runs
             * against the historical 000006/000007 schema.
             *
             * At that historical point acknowledgement
             * remained compare-and-set based.
             *
             * Keeping this assertion preserves migration
             * history coverage without weakening the current
             * 000009-000011 production contract.
             */
            $this->assertSame(
                1,
                DestinationResearchDiscovery::whereKey(
                    $discovery->id,
                )
                    ->pendingVerification()
                    ->update([
                        'verification_pending' => false,
                    ]),
            );

            $this->assertSame(
                0,
                DestinationResearchDiscovery::whereKey(
                    $discovery->id,
                )
                    ->pendingVerification()
                    ->update([
                        'verification_pending' => false,
                    ]),
            );
        } finally {
            DB::rollBack();
        }
    }
}
