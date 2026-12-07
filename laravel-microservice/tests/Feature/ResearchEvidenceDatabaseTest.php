<?php

namespace Tests\Feature;

use App\Domain\ResearchEvidence\ClaimEvidenceVerification;
use App\Domain\ResearchEvidence\VerifyOwnedResearchEvidence;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Jobs\VerifyClaimedResearchEvidence;
use App\Models\DestinationEvidenceClaim;
use App\Models\DestinationEvidenceVerification;
use App\Models\DestinationEvidenceVerificationAttempt;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationSourceEvidence;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\EvidenceVerificationFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ResearchEvidenceDatabaseTest extends TestCase
{
    use EvidenceVerificationFixtures, UsesResearchTestSchema;

    private function completed(): DestinationEvidenceVerification
    {
        config([
            'destination_research.anthropic.api_key' => 'evidence-test-secret',
            'destination_research.maintenance' => false,
        ]);

        $discovery = $this->discovery();

        Http::fake([
            AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse()),
        ]);

        $verification = app(ClaimEvidenceVerification::class)
            ->handle($discovery->id, $this->researchNow);

        (new VerifyClaimedResearchEvidence(
            $discovery->id,
            $verification->ownership_token,
        ))->handle(app(VerifyOwnedResearchEvidence::class));

        $this->assertSame('completed', $verification->fresh()->status);

        return $verification->fresh();
    }

    /**
     * Build one truthful historical verification for the SAME destination
     * without pretending that the future assessment engine already exists.
     *
     * Only fixture construction bypasses state-dependent runtime triggers.
     * Foreign keys remain enabled.
     *
     * Every trigger is restored before the caller performs the attack being
     * tested, so the actual assertion exercises the production DB contract.
     */
    private function historicalCompletedVerificationForSameDestination(
        DestinationResearchDiscovery $currentDiscovery,
        DestinationEvidenceVerification $templateVerification,
    ): DestinationEvidenceVerification {
        $tables = [
            'destination_research_runs',
            'destination_research_discoveries',
            'destination_evidence_verifications',
        ];

        $disabled = [];

        try {
            foreach ($tables as $table) {
                $this->suspendHistoricalFixtureTriggers($table);

                $disabled[] = $table;
            }

            /*
             * Historical Run A.
             *
             * Clone the real current run shape so the fixture cannot drift
             * away from newly-added required run columns.
             */
            $oldRun = $currentDiscovery->researchRun->replicate();

            $oldRun->run_token = (string) Str::uuid();
            $oldRun->started_at = $this->researchNow->subDays(10);
            $oldRun->window_ended_at = $this->researchNow->subDays(10);
            $oldRun->completed_at = $this->researchNow->subDays(10);

            if ($oldRun->window_started_at !== null) {
                $oldRun->window_started_at =
                    $oldRun->window_started_at->subDays(10);
            }

            $oldRun->save();

            /*
             * Historical Discovery A.
             *
             * It is already acknowledged, which is the critical distinction
             * from the currently pending Discovery B.
             */
            $oldDiscovery = $currentDiscovery->replicate();

            $oldDiscovery->research_run_id = $oldRun->id;
            $oldDiscovery->discovered_at = $this->researchNow->subDays(10);
            $oldDiscovery->verification_pending = false;

            $oldDiscovery->save();

            /*
             * Historical completed Verification A.
             *
             * Clone the real verification schema so new required verification
             * columns remain represented automatically.
             */
            $oldVerification = $templateVerification->replicate();

            $oldVerification->discovery_id = $oldDiscovery->id;
            $oldVerification->destination_id =
                $currentDiscovery->destination_id;
            $oldVerification->research_run_id = $oldRun->id;

            $oldVerification->status = 'completed';
            $oldVerification->ownership_token = null;
            $oldVerification->claimed_at = null;
            $oldVerification->lease_expires_at = null;
            $oldVerification->executing_at = null;
            $oldVerification->retry_at = null;
            $oldVerification->error_code = null;

            $oldVerification->verified_source_count = 0;
            $oldVerification->rejected_source_count = 0;
            $oldVerification->verified_claim_count = 0;

            $oldVerification->completed_at =
                $this->researchNow->subDays(10);

            $oldVerification->save();

            return $oldVerification->fresh();
        } finally {
            foreach (array_reverse($disabled) as $table) {
                $this->restoreHistoricalFixtureTriggers($table);
            }
        }
    }

    public static function immutableRecords(): array
    {
        return [
            ['source_url'],
            ['source_origin'],
            ['source_delete'],
            ['claim_statement'],
            ['claim_destination'],
            ['claim_delete'],
            ['verification_reopen'],
            ['attempt_reopen'],
            ['verification_delete'],
            ['ack_reopen'],
        ];
    }

    #[DataProvider('immutableRecords')]
    public function test_database_rejects_finalized_audit_mutation(
        string $kind,
    ): void {
        $verification = $this->completed();

        $this->expectException(QueryException::class);

        match ($kind) {
            'source_url' => DestinationSourceEvidence::sole()->update([
                'canonical_url' => 'https://other.example/',
            ]),

            'source_origin' => DestinationSourceEvidence::sole()->update([
                'research_run_id' => 999999,
            ]),

            'source_delete' => DestinationSourceEvidence::sole()->delete(),

            'claim_statement' => DestinationEvidenceClaim::sole()->update([
                'statement' => 'Invented source statement.',
            ]),

            'claim_destination' => DestinationEvidenceClaim::sole()->update([
                'destination_id' => 999999,
            ]),

            'claim_delete' => DestinationEvidenceClaim::sole()->delete(),

            'verification_reopen' => $verification->update([
                'status' => 'pending',
            ]),

            'attempt_reopen' => DestinationEvidenceVerificationAttempt::sole()
                ->update([
                    'status' => 'running',
                    'completed_at' => null,
                ]),

            'verification_delete' => $verification->delete(),

            'ack_reopen' => $verification->discovery->update([
                'verification_pending' => true,
            ]),
        };
    }

    public static function assessmentMutations(): array
    {
        return [
            ['initial_researched_at'],
            ['last_researched_at'],
            ['next_research_at'],
            ['last_meaningful_change_at'],
            ['failure_count'],
            ['consecutive_unsuccessful_cycles'],
            ['status'],
        ];
    }

    #[DataProvider('assessmentMutations')]
    public function test_assessment_wait_cannot_advance_cadence_consume_budget_or_restart_research(
        string $field,
    ): void {
        $verification = $this->completed();

        $state = $verification->discovery->destination->researchState;

        $this->expectException(QueryException::class);

        $state->update([
            $field => match ($field) {
                'status' => 'pending',

                'failure_count',
                'consecutive_unsuccessful_cycles' => 1,

                default => $this->researchNow,
            },
        ]);
    }

    /**
     * Security proof #1:
     *
     * A discovery cannot be acknowledged when no verification row exists at
     * all. This closes the pre-000009 acknowledgement loophole directly.
     */
    public function test_discovery_cannot_be_acknowledged_without_any_evidence_verification(): void
    {
        $discovery = $this->discovery(0);

        $this->assertSame(
            0,
            DestinationEvidenceVerification::where(
                'discovery_id',
                $discovery->id,
            )->count(),
        );

        $this->expectException(QueryException::class);

        $this->expectExceptionMessage(
            'Research discovery must be handed off before acknowledgement',
        );

        $discovery->update([
            'verification_pending' => false,
        ]);
    }

    public function test_verifier_cannot_acknowledge_pending_input_before_evidence_completion(): void
    {
        $discovery = $this->discovery();

        app(ClaimEvidenceVerification::class)
            ->handle($discovery->id, $this->researchNow);

        $this->expectException(QueryException::class);

        $this->expectExceptionMessage(
            'Research discovery must be handed off before acknowledgement',
        );

        $discovery->update([
            'verification_pending' => false,
        ]);
    }

    /**
     * Security proof #2:
     *
     * A completed verification for Destination Y cannot become the assessment
     * identity for Destination X.
     */
    public function test_wrong_destination_verification_cannot_unlock_assessment(): void
    {
        $currentDiscovery = $this->discovery(0);
        $otherVerification = $this->completed();

        $state = $currentDiscovery->destination->researchState;

        $this->assertNotSame(
            $currentDiscovery->destination_id,
            $otherVerification->destination_id,
        );

        $this->expectException(QueryException::class);

        $this->expectExceptionMessage(
            'Assessment handoff requires the exact currently pending discovery verification',
        );

        $state->update([
            'status' => 'awaiting_assessment',
            'assessment_verification_id' => $otherVerification->id,
        ]);
    }

    /**
     * Security proof #3 — the important old-cycle attack:
     *
     * Same Destination:
     *
     *   Run A -> Discovery A -> Verification A (completed, already acknowledged)
     *
     * Later/current:
     *
     *   Run B -> Discovery B (pending) -> Verification B
     *
     * Verification A MUST NOT unlock Discovery B.
     */
    public function test_old_completed_verification_for_same_destination_cannot_unlock_current_discovery(): void
    {
        $currentDiscovery = $this->discovery(0);

        $currentVerification = app(ClaimEvidenceVerification::class)
            ->handle($currentDiscovery->id, $this->researchNow);

        $oldVerification =
            $this->historicalCompletedVerificationForSameDestination(
                $currentDiscovery,
                $currentVerification,
            );

        $this->assertSame(
            $currentDiscovery->destination_id,
            $oldVerification->destination_id,
        );

        $this->assertNotSame(
            $currentDiscovery->id,
            $oldVerification->discovery_id,
        );

        $this->assertFalse(
            $oldVerification->discovery->verification_pending,
        );

        $this->assertTrue(
            $currentDiscovery->fresh()->verification_pending,
        );

        $state = $currentDiscovery->destination->researchState;

        $this->expectException(QueryException::class);

        $this->expectExceptionMessage(
            'Assessment handoff requires the exact currently pending discovery verification',
        );

        $state->update([
            'status' => 'awaiting_assessment',
            'assessment_verification_id' => $oldVerification->id,
        ]);
    }

    /**
     * Security proof #4:
     *
     * The normal production verifier is allowed to bind exactly its own
     * completed verification and acknowledge exactly its own discovery.
     */
    public function test_exact_current_verification_is_the_only_assessment_handoff_identity(): void
    {
        $verification = $this->completed();

        $state = $verification->discovery
            ->destination
            ->researchState
            ->fresh();

        $discovery = $verification->discovery->fresh();

        $this->assertSame(
            'awaiting_assessment',
            $state->status,
        );

        $this->assertSame(
            $verification->id,
            (int) $state->assessment_verification_id,
        );

        $this->assertFalse(
            $discovery->verification_pending,
        );

        $this->assertSame(
            $discovery->id,
            $verification->discovery_id,
        );

        $this->assertSame(
            $discovery->research_run_id,
            $verification->research_run_id,
        );
    }

    /**
     * Security proof #5:
     *
     * Once assessment waits on Verification B, its identity cannot later be
     * swapped to historical Verification A for the same destination.
     */
    public function test_assessment_verification_identity_is_immutable_while_waiting(): void
    {
        $currentVerification = $this->completed();

        $oldVerification =
            $this->historicalCompletedVerificationForSameDestination(
                $currentVerification->discovery,
                $currentVerification,
            );

        $state = $currentVerification->discovery
            ->destination
            ->researchState;

        $this->assertSame(
            $currentVerification->id,
            (int) $state->fresh()->assessment_verification_id,
        );

        $this->assertSame(
            $currentVerification->destination_id,
            $oldVerification->destination_id,
        );

        $this->expectException(QueryException::class);

        $this->expectExceptionMessage(
            'Assessment verification identity is immutable while waiting',
        );

        $state->update([
            'assessment_verification_id' => $oldVerification->id,
        ]);
    }

    public function test_mismatched_discovery_destination_and_origin_fail_composite_foreign_key(): void
    {
        $first = $this->discovery();
        $other = $this->discovery();

        $this->expectException(QueryException::class);

        $this->expectExceptionMessage(
            'foreign key constraint',
        );

        DestinationEvidenceVerification::create([
            'discovery_id' => $first->id,
            'destination_id' => $other->destination_id,
            'research_run_id' => $other->research_run_id,

            'geography_context' => $other->destination->only([
                'name',
                'city',
                'region',
                'country',
                'country_code',
            ]),
        ]);
    }

    public function test_atomic_completion_requires_acknowledgement_and_assessment_state_in_same_commit(): void
    {
        $discovery = $this->discovery(0);

        $verification = app(ClaimEvidenceVerification::class)
            ->handle($discovery->id, $this->researchNow);

        app(VerifyOwnedResearchEvidence::class)->begin(
            $discovery->id,
            $verification->ownership_token,
            $this->researchNow,
        );

        try {
            DB::transaction(function () use ($verification) {
                DestinationEvidenceVerificationAttempt::where(
                    'verification_id',
                    $verification->id,
                )->update([
                    'status' => 'completed',
                    'completed_at' => $this->researchNow,
                ]);

                $verification->fresh()->update([
                    'status' => 'completed',
                    'completed_at' => $this->researchNow,
                    'ownership_token' => null,
                    'claimed_at' => null,
                    'lease_expires_at' => null,
                    'executing_at' => null,
                    'verified_source_count' => 0,
                    'rejected_source_count' => 0,
                    'verified_claim_count' => 0,
                ]);
            });

            $this->fail(
                'Expected atomic commit guard.',
            );
        } catch (\PDOException $error) {
            $this->assertStringContainsString(
                'must atomically acknowledge',
                $error->getMessage(),
            );
        }

        $this->assertSame(
            'running',
            $verification->fresh()->status,
        );

        $this->assertTrue(
            $discovery->fresh()->verification_pending,
        );
    }

    public static function invalidSourceRows(): array
    {
        return [
            ['destination'],
            ['origin'],
            ['candidate'],
            ['canonical_url'],
            ['url_hash'],
            ['ownership'],
            ['missing_claims'],
            ['claim_destination'],
            ['claim_hash'],
        ];
    }

    #[DataProvider('invalidSourceRows')]
    public function test_database_rejects_mismatched_source_claim_or_ownership(
        string $case,
    ): void {
        config([
            'destination_research.anthropic.api_key' => 'evidence-test-secret',
            'destination_research.maintenance' => false,
        ]);

        $discovery = $this->discovery();

        $verification = app(ClaimEvidenceVerification::class)
            ->handle($discovery->id, $this->researchNow);

        $service = app(VerifyOwnedResearchEvidence::class);

        $started = $service->begin(
            $discovery->id,
            $verification->ownership_token,
            $this->researchNow,
        );

        Http::fake([
            AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse()),
        ]);

        $result = $service->result($started);

        switch ($case) {
            case 'destination':
                $result['destination_id'] = 999999;
                break;

            case 'origin':
                $result['research_run_id'] = 999999;
                break;

            case 'candidate':
                $result['canonical_url'] =
                    'https://puebla.gob.mx/news/1';

                $result['url_hash'] =
                    hash('sha256', $result['canonical_url']);
                break;

            case 'canonical_url':
                $result['canonical_url'] =
                    'http://127.0.0.1/';
                break;

            case 'url_hash':
                $result['url_hash'] =
                    str_repeat('0', 64);
                break;

            case 'ownership':
                $result['ownership_token'] =
                    '00000000-0000-4000-8000-000000000001';
                break;

            case 'missing_claims':
                $result['claims'] = [];
                break;

            case 'claim_destination':
                $result['claims'][0]['destination_id'] = 999999;
                break;

            case 'claim_hash':
                $result['claims'][0]['claim_hash'] =
                    str_repeat('0', 64);
                break;
        }

        try {
            $service->persist(
                $discovery->id,
                $verification->ownership_token,
                $result,
                $this->researchNow,
            );

            $this->fail(
                'Expected a PostgreSQL invariant rejection.',
            );
        } catch (\PDOException $error) {
            $this->assertNotEmpty(
                $error->getMessage(),
            );
        }

        $this->assertSame(
            0,
            DestinationSourceEvidence::count(),
        );

        $this->assertSame(
            0,
            DestinationEvidenceClaim::count(),
        );

        $this->assertTrue(
            $discovery->fresh()->verification_pending,
        );
    }
}
