<?php

namespace Tests\Feature;

use App\Domain\ResearchEvidence\BuildDeterministicEvidenceAssessmentPlan;
use Illuminate\Support\Facades\Http;
use Tests\Support\EvidenceAssessmentFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ResearchEvidenceAssessmentPlannerTest extends TestCase
{
    use EvidenceAssessmentFixtures;
    use UsesResearchTestSchema {
        setUp as protected setUpResearchSchema;
    }

    protected function setUp(): void
    {
        $this->setUpResearchSchema();

        config([
            'destination_research.anthropic.api_key' => 'assessment-planner-test-secret',
            'destination_research.maintenance' => false,
        ]);
    }

    public function test_zero_claim_baseline_can_complete_deterministically(): void
    {
        $verification =
            $this->completedVerification(0);

        $plan = app(
            BuildDeterministicEvidenceAssessmentPlan::class,
        )->handle($verification);

        $this->assertSame(
            'baseline',
            $plan->researchScope,
        );

        $this->assertSame(
            0,
            $plan->verifiedClaimCount,
        );

        $this->assertSame(
            0,
            $plan->distinctClaimCount,
        );

        $this->assertSame(
            [],
            $plan->decisions,
        );

        $this->assertSame(
            [],
            $plan->unresolvedClaims,
        );

        $this->assertTrue(
            $plan->canCompleteDeterministically(),
        );

        $this->assertFalse(
            $plan->requiresModelAssessment(),
        );

        $this->assertSame(
            'baseline_complete',
            $plan->deterministicOutcome(),
        );

        $this->assertSame(
            0,
            $plan->usableEvidenceCount(),
        );

        $this->assertFalse(
            $plan->meaningfulChangeDetected(),
        );
        Http::assertNothingSent();
    }

    public function test_baseline_claims_are_policy_classified_as_baseline_facts(): void
    {
        $verification =
            $this->completedVerification();

        $plan = app(
            BuildDeterministicEvidenceAssessmentPlan::class,
        )->handle($verification);

        $this->assertSame(
            'baseline',
            $plan->researchScope,
        );

        $this->assertGreaterThan(
            0,
            $plan->verifiedClaimCount,
        );

        $this->assertSame(
            $plan->distinctClaimCount,
            $plan->baselineClaimCount,
        );

        $this->assertSame(
            [],
            $plan->unresolvedClaims,
        );

        foreach ($plan->decisions as $decision) {
            $this->assertSame(
                'baseline_fact',
                $decision['classification'],
            );

            $this->assertSame(
                'baseline_policy',
                $decision['decision_method'],
            );

            $this->assertSame(
                'baseline_scope',
                $decision['reason_code'],
            );

            $this->assertNull(
                $decision['matched_prior_claim_id'],
            );
        }

        $this->assertTrue(
            $plan->canCompleteDeterministically(),
        );

        $this->assertSame(
            'baseline_complete',
            $plan->deterministicOutcome(),
        );

        $this->assertSame(
            $plan->baselineClaimCount,
            $plan->usableEvidenceCount(),
        );

        $this->assertFalse(
            $plan->meaningfulChangeDetected(),
        );
        Http::assertNothingSent();
    }

    public function test_unseen_recent_hash_stays_unresolved_and_is_not_auto_promoted_to_new(): void
    {
        $verification =
            $this->completedVerification(recent: true);

        $plan = app(
            BuildDeterministicEvidenceAssessmentPlan::class,
        )->handle(
            $verification->fresh(),
        );

        $this->assertSame(
            'recent_changes',
            $plan->researchScope,
        );

        $this->assertSame(
            0,
            $plan->exactRepeatClaimCount,
        );

        $this->assertSame(
            [],
            $plan->decisions,
        );

        $this->assertSame(
            $plan->distinctClaimCount,
            count($plan->unresolvedClaims),
        );

        $this->assertTrue(
            $plan->requiresModelAssessment(),
        );

        $this->assertFalse(
            $plan->canCompleteDeterministically(),
        );

        $this->assertNull(
            $plan->deterministicOutcome(),
        );

        $this->assertNull(
            $plan->usableEvidenceCount(),
        );

        $this->assertNull(
            $plan->meaningfulChangeDetected(),
        );

        foreach ($plan->unresolvedClaims as $claim) {
            $this->assertArrayNotHasKey(
                'classification',
                $claim,
            );

            $this->assertArrayNotHasKey(
                'matched_prior_claim_id',
                $claim,
            );
        }
        Http::assertNothingSent();
    }

    public function test_recent_exact_historical_hash_is_classified_deterministically_as_repeat(): void
    {
        $verification =
            $this->completedVerification(recent: true);

        $oldClaim =
            $this->createHistoricalExactMatch(
                $verification->fresh(),
            );

        $plan = app(
            BuildDeterministicEvidenceAssessmentPlan::class,
        )->handle(
            $verification->fresh(),
        );

        $this->assertSame(
            'recent_changes',
            $plan->researchScope,
        );

        $this->assertSame(
            1,
            $plan->distinctClaimCount,
        );

        $this->assertSame(
            1,
            $plan->exactRepeatClaimCount,
        );

        $this->assertSame(
            [],
            $plan->unresolvedClaims,
        );

        $this->assertCount(
            1,
            $plan->decisions,
        );

        $decision =
            $plan->decisions[0];

        $this->assertSame(
            'exact_repeat',
            $decision['classification'],
        );

        $this->assertSame(
            'exact_hash',
            $decision['decision_method'],
        );

        $this->assertSame(
            'exact_prior_hash',
            $decision['reason_code'],
        );

        $this->assertSame(
            $oldClaim->id,
            $decision['matched_prior_claim_id'],
        );

        $this->assertSame(
            1,
            $decision['supporting_claim_count'],
        );

        $this->assertTrue(
            $plan->canCompleteDeterministically(),
        );

        $this->assertSame(
            'no_usable_evidence',
            $plan->deterministicOutcome(),
        );

        $this->assertSame(
            0,
            $plan->usableEvidenceCount(),
        );

        $this->assertFalse(
            $plan->meaningfulChangeDetected(),
        );
        Http::assertNothingSent();
    }

    public function test_duplicate_current_hash_collapses_to_one_representative_with_exact_support_count(): void
    {
        $verification =
            $this->completedVerification(2);

        $original =
            $verification->claims()
                ->orderBy('id')
                ->firstOrFail();

        $duplicate =
            $verification->claims()->orderBy('id')->get()[1];
        $this->assertNotSame($original->source_evidence_id, $duplicate->source_evidence_id);

        $this->assertGreaterThan(
            $original->id,
            $duplicate->id,
        );

        $plan = app(
            BuildDeterministicEvidenceAssessmentPlan::class,
        )->handle(
            $verification->fresh(),
        );

        $this->assertSame(
            2,
            $plan->verifiedClaimCount,
        );

        $this->assertSame(
            1,
            $plan->distinctClaimCount,
        );

        $this->assertCount(
            1,
            $plan->decisions,
        );

        $decision =
            $plan->decisions[0];

        $this->assertSame(
            $original->id,
            $decision['evidence_claim_id'],
        );

        $this->assertSame(
            $original->claim_hash,
            $decision['claim_hash'],
        );

        $this->assertSame(
            2,
            $decision['supporting_claim_count'],
        );

        $this->assertSame(
            'baseline_fact',
            $decision['classification'],
        );

        $this->assertSame(
            'baseline_policy',
            $decision['decision_method'],
        );
        Http::assertNothingSent();
    }
}
