<?php

namespace Tests\Feature;

use App\Domain\ResearchEvidence\AdvanceAssessedResearchCycle;
use App\Domain\ResearchEvidence\AssessOwnedResearchEvidence;
use App\Domain\ResearchEvidence\ClaimEvidenceAssessment;
use App\Domain\ResearchEvidence\FinishEvidenceAssessmentAttempt;
use App\Jobs\AssessClaimedResearchEvidence;
use App\Models\DestinationEvidenceAssessment;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Http\Client\Factory;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\Support\EvidenceAssessmentFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ResearchEvidenceAssessmentEngineTest extends TestCase
{
    use EvidenceAssessmentFixtures;
    use UsesResearchTestSchema { setUp as protected schemaSetUp; }

    protected function setUp(): void
    {
        $this->schemaSetUp();
        config(['destination_research.anthropic.api_key' => 'assessment-test-secret', 'destination_research.maintenance' => false]);
    }

    private function assess($verification): DestinationEvidenceAssessment
    {
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, CarbonImmutable::now());
        $owned = app(AssessOwnedResearchEvidence::class)->begin($verification->id, $assessment->ownership_token, CarbonImmutable::now());
        $this->assertNotNull($owned);
        $this->assertTrue(app(AssessOwnedResearchEvidence::class)->execute($owned));

        return $assessment->fresh();
    }

    private function fakeClassification(string $classification, ?int $prior = null): void
    {
        Http::swap(new Factory);
        Http::preventStrayRequests();
        Http::fake(function ($request) use ($classification, $prior) {
            $this->assertSame(0, DB::transactionLevel());
            $this->assertArrayNotHasKey('tools', $request->data());
            $this->assertArrayNotHasKey('tool_choice', $request->data());
            $input = json_decode($request['messages'][0]['content'], true);
            $this->assertSame(['claims'], array_keys($input));
            $rows = array_map(fn ($claim) => ['evidence_claim_id' => $claim['evidence_claim_id'],
                'classification' => $classification, 'matched_prior_claim_id' => $prior], $input['claims']);

            return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
                'content' => [['type' => 'text', 'text' => json_encode(['decisions' => $rows])]]]);
        });
    }

    public function test_baseline_zero_and_duplicate_support_complete_without_model_even_during_cooldown(): void
    {
        foreach ([0, 2] as $sources) {
            $verification = $this->completedVerification($sources);
            DB::table('evidence_provider_cooldowns')->insert(['provider' => 'anthropic', 'paused_until' => $this->researchNow->addDay()]);
            $assessment = $this->assess($verification);
            $this->assertSame('baseline_complete', $assessment->outcome);
            $this->assertSame($sources, $assessment->verified_claim_count);
            $this->assertSame(min(1, $sources), $assessment->distinct_claim_count);
            $this->assertFalse($assessment->meaningful_change_detected);
            $this->assertNull($assessment->model_name);
            $this->assertNotNull($assessment->assessor_version);
            Http::assertNothingSent();
            DB::table('evidence_provider_cooldowns')->delete();
        }
    }

    public function test_exact_repeat_never_reaches_model(): void
    {
        $verification = $this->completedVerification(recent: true);
        $prior = $this->createHistoricalExactMatch($verification);
        $assessment = $this->assess($verification);
        $this->assertSame('no_usable_evidence', $assessment->outcome);
        $this->assertSame(1, $assessment->exact_repeat_claim_count);
        $this->assertSame($prior->id, $assessment->claimDecisions()->sole()->matched_prior_claim_id);
        Http::assertNothingSent();
    }

    public function test_multiple_baseline_facts_are_not_new_changes(): void
    {
        $verification = $this->completedVerification(text: $this->sourceText()."\nPuebla festival begins on ".$this->sourceDate().'.');
        $assessment = $this->assess($verification);
        $this->assertSame(2, $assessment->baseline_claim_count);
        $this->assertSame(2, $assessment->usable_evidence_count);
        $this->assertFalse($assessment->meaningful_change_detected);
        Http::assertNothingSent();
    }

    public function test_semantic_repeat_only_has_zero_new_evidence_and_is_fallback_eligible(): void
    {
        $verification = $this->completedVerification(recent: true);
        $prior = $this->createHistoricalExactMatch($verification, 'Puebla museum officially opened on '.$this->sourceDate().'.');
        $this->fakeClassification('semantic_repeat', $prior->id);
        $assessment = $this->assess($verification);
        $this->assertSame(1, $assessment->semantic_repeat_claim_count);
        $this->assertSame(0, $assessment->usable_evidence_count);
        $this->assertFalse($assessment->meaningful_change_detected);
        $this->assertSame('fallback_authorized', app(AdvanceAssessedResearchCycle::class)
            ->handle($assessment->id, $this->researchNow));
    }

    public function test_mixed_meaningful_and_nonmeaningful_evidence_counts_both_as_new(): void
    {
        $verification = $this->completedVerification(recent: true, text: $this->sourceText()."\nPuebla announced visitor information on ".$this->sourceDate().'.');
        Http::fake(function ($request) {
            $claims = json_decode($request['messages'][0]['content'], true)['claims'];
            $rows = array_map(fn ($claim) => ['evidence_claim_id' => $claim['evidence_claim_id'],
                'classification' => $claim['category'] === 'opening' ? 'new_meaningful' : 'new_nonmeaningful', 'matched_prior_claim_id' => null], $claims);

            return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
                'content' => [['type' => 'text', 'text' => json_encode(['decisions' => $rows])]]]);
        });
        $assessment = $this->assess($verification);
        $this->assertSame(1, $assessment->new_nonmeaningful_claim_count);
        $this->assertSame(1, $assessment->new_meaningful_claim_count);
        $this->assertSame(2, $assessment->usable_evidence_count);
        $this->assertTrue($assessment->meaningful_change_detected);
    }

    public function test_model_materiality_accounting_is_derived_from_persisted_decisions(): void
    {
        foreach (['new_nonmeaningful', 'new_meaningful'] as $classification) {
            $verification = $this->completedVerification(recent: true);
            $this->fakeClassification($classification);
            $assessment = $this->assess($verification);
            $this->assertSame(1, $assessment->usable_evidence_count);
            $this->assertSame($classification === 'new_meaningful', $assessment->meaningful_change_detected);
            $this->assertSame($classification, $assessment->claimDecisions()->sole()->classification);
            $this->assertSame('anthropic', $assessment->model_provider);
            $this->assertSame(['https://puebla.gob.mx/news/0'], $assessment->evidence_references);
            Http::assertSentCount(1);
        }
    }

    public function test_provider_failure_leaves_no_decisions_and_retry_starts_cleanly(): void
    {
        $verification = $this->completedVerification(recent: true);
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, $this->researchNow);
        $oldToken = $assessment->ownership_token;
        Http::fake(['*' => Http::response([], 429, ['Retry-After' => '300'])]);
        $job = new AssessClaimedResearchEvidence($verification->id, $oldToken);
        $job->handle(app(AssessOwnedResearchEvidence::class));
        $assessment->refresh();
        $this->assertSame('retry_wait', $assessment->status);
        $this->assertSame(0, $assessment->claimDecisions()->count());
        $this->assertSame(0, DB::table('destination_evidence_assessment_inputs')->count());
        $state = $verification->discovery->destination->researchState->fresh();
        $this->assertSame('awaiting_assessment', $state->status);
        $this->assertSame(0, $state->failure_count);
        CarbonImmutable::setTestNow($assessment->retry_at);
        $replacement = app(ClaimEvidenceAssessment::class)->handle($verification->id, CarbonImmutable::now());
        $this->assertNotSame($oldToken, $replacement->ownership_token);
        $this->assertFalse(app(FinishEvidenceAssessmentAttempt::class)->fail($verification->id, $oldToken, CarbonImmutable::now()));
        $this->fakeClassification('new_meaningful');
        (new AssessClaimedResearchEvidence($verification->id, $replacement->ownership_token))->handle(app(AssessOwnedResearchEvidence::class));
        $this->assertSame('completed', $assessment->fresh()->status);
        $this->assertSame(1, $assessment->claimDecisions()->count());
    }

    public function test_expiry_during_model_call_discards_output_and_duplicate_execution_is_harmless(): void
    {
        $verification = $this->completedVerification(recent: true);
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, $this->researchNow);
        $executor = app(AssessOwnedResearchEvidence::class);
        $owned = $executor->begin($verification->id, $assessment->ownership_token, $this->researchNow);
        $this->assertNull($executor->begin($verification->id, $assessment->ownership_token, $this->researchNow));
        Http::fake(function ($request) use ($assessment) {
            CarbonImmutable::setTestNow($assessment->lease_expires_at->addSecond());
            $claim = json_decode($request['messages'][0]['content'], true)['claims'][0];

            return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
                'content' => [['type' => 'text', 'text' => json_encode(['decisions' => [
                    ['evidence_claim_id' => $claim['evidence_claim_id'], 'classification' => 'new_meaningful', 'matched_prior_claim_id' => null],
                ]])]]]);
        });
        $this->assertFalse($executor->execute($owned));
        $this->assertSame(0, $assessment->claimDecisions()->count());
        $this->assertNull($assessment->fresh()->outcome);
    }

    public function test_completed_assessment_and_decisions_are_immutable(): void
    {
        $assessment = $this->assess($this->completedVerification());
        foreach ([fn () => $assessment->update(['usable_evidence_count' => 99]),
            fn () => $assessment->claimDecisions()->update(['classification' => 'new_meaningful'])] as $mutate) {
            try {
                DB::transaction($mutate);
                $this->fail('Immutable audit mutation was accepted.');
            } catch (QueryException) {
                $this->assertTrue(true);
            }
        }
    }

    public function test_mixed_exact_semantic_and_new_evidence_uses_only_unresolved_ids_and_correct_prior(): void
    {
        $date = $this->sourceDate();
        $text = "Location: Puebla, Puebla, Mexico\nPublished: {$date}\nPuebla museum opened on {$date}.\nPuebla festival begins on {$date}.\nPuebla bus route operates on {$date}.";
        $verification = $this->completedVerification(recent: true, text: $text);
        $current = $verification->claims()->orderBy('id')->get();
        $this->assertCount(3, $current);
        $exact = $this->createHistoricalExactMatch($verification);
        $semantic = $this->createHistoricalExactMatch($verification, "Puebla festival starts on {$date}.", 'event', $current[1]->id);
        Http::fake(function ($request) use ($current, $semantic) {
            $claims = json_decode($request['messages'][0]['content'], true)['claims'];
            $this->assertSame([$current[1]->id, $current[2]->id], array_column($claims, 'evidence_claim_id'));
            $this->assertContains($semantic->id, array_column($claims[0]['prior_claims'], 'evidence_claim_id'));
            $this->assertSame(0, DB::transactionLevel());

            return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn', 'content' => [
                ['type' => 'text', 'text' => json_encode(['decisions' => [
                    ['evidence_claim_id' => $current[1]->id, 'classification' => 'semantic_repeat', 'matched_prior_claim_id' => $semantic->id],
                    ['evidence_claim_id' => $current[2]->id, 'classification' => 'new_meaningful', 'matched_prior_claim_id' => null],
                ]])],
            ]]);
        });
        $assessment = $this->assess($verification);
        $this->assertSame(3, $assessment->distinct_claim_count);
        $this->assertSame(1, $assessment->exact_repeat_claim_count);
        $this->assertSame(1, $assessment->semantic_repeat_claim_count);
        $this->assertSame(1, $assessment->new_meaningful_claim_count);
        $this->assertSame(1, $assessment->usable_evidence_count);
        $this->assertTrue($assessment->meaningful_change_detected);
        $this->assertSame($exact->id, $assessment->claimDecisions()->where('classification', 'exact_repeat')->sole()->matched_prior_claim_id);
        Http::assertSentCount(1);
    }

    public function test_mixed_failure_and_final_transaction_rollback_leave_no_partial_decisions(): void
    {
        $verification = $this->completedVerification(recent: true, text: $this->sourceText()."\nPuebla festival begins on ".$this->sourceDate().'.');
        $this->createHistoricalExactMatch($verification);
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, $this->researchNow);
        Http::fake(['*' => Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
            'content' => [['type' => 'text', 'text' => '{"decisions":[]}']]])]);
        (new AssessClaimedResearchEvidence($verification->id, $assessment->ownership_token))->handle(app(AssessOwnedResearchEvidence::class));
        $this->assertSame('retry_wait', $assessment->fresh()->status);
        $this->assertSame(0, $assessment->claimDecisions()->count());
        CarbonImmutable::setTestNow($assessment->fresh()->retry_at);
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, CarbonImmutable::now());
        $this->fakeClassification('new_nonmeaningful');
        // Inject a database failure on the second (model) decision after the deterministic insert succeeds.
        DB::unprepared("CREATE TRIGGER test_fail_model_decision BEFORE INSERT ON destination_evidence_assessment_claims FOR EACH ROW BEGIN
            IF NEW.decision_method='model_assisted' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='injected final commit failure'; END IF; END");
        try {
            (new AssessClaimedResearchEvidence($verification->id, $assessment->ownership_token))->handle(app(AssessOwnedResearchEvidence::class));
        } finally {
            DB::unprepared('DROP TRIGGER test_fail_model_decision');
        }
        $this->assertSame('retry_wait', $assessment->fresh()->status);
        $this->assertSame(0, $assessment->claimDecisions()->count());
        $this->assertSame(0, DB::table('destination_evidence_assessment_inputs')->count());
        CarbonImmutable::setTestNow($assessment->fresh()->retry_at);
        $replacement = app(ClaimEvidenceAssessment::class)->handle($verification->id, CarbonImmutable::now());
        (new AssessClaimedResearchEvidence($verification->id, $replacement->ownership_token))->handle(app(AssessOwnedResearchEvidence::class));
        $this->assertSame('completed', $assessment->fresh()->status);
        $this->assertSame(2, $assessment->claimDecisions()->count());
        $this->assertSame(1, $assessment->fresh()->usable_evidence_count);
        $this->assertFalse($assessment->fresh()->meaningful_change_detected);
    }
}
