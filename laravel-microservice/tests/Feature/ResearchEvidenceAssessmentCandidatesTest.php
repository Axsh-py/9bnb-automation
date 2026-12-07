<?php

namespace Tests\Feature;

use App\Domain\ResearchEvidence\BuildAssessmentPriorCandidates;
use App\Domain\ResearchEvidence\BuildDeterministicEvidenceAssessmentPlan;
use App\Domain\ResearchEvidence\EvidenceAssessmentInput;
use App\Models\DestinationEvidenceClaim;
use App\Models\DestinationEvidenceVerification;
use Tests\Support\EvidenceAssessmentFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ResearchEvidenceAssessmentCandidatesTest extends TestCase
{
    use EvidenceAssessmentFixtures;
    use UsesResearchTestSchema { setUp as protected schemaSetUp; }

    protected function setUp(): void
    {
        $this->schemaSetUp();
        config(['destination_research.anthropic.api_key' => 'candidate-test-secret', 'destination_research.maintenance' => false]);
    }

    public function test_history_is_deterministic_bounded_relevant_and_same_destination_only(): void
    {
        $foreign = $this->completedVerification(text: str_replace('museum', 'gallery', $this->sourceText()));
        $verification = $this->completedVerification(recent: true);
        for ($i = 0; $i < 16; $i++) {
            $this->createHistoricalExactMatch($verification, 'Puebla gallery '.$i.' opened on '.$this->sourceDate().'.');
        }
        for ($i = 0; $i < 6; $i++) {
            $this->createHistoricalExactMatch($verification, 'Puebla announced visitor update '.$i.' on '.$this->sourceDate().'.', 'destination_update');
        }
        $plan = app(BuildDeterministicEvidenceAssessmentPlan::class)->handle($verification);
        $builder = app(BuildAssessmentPriorCandidates::class);
        $input = $builder->handle($plan, $verification);
        $this->assertSame($input->json(), $builder->handle($plan, $verification)->json());
        $prior = $input->claims[0]['prior_claims'];
        $this->assertCount(EvidenceAssessmentInput::MAX_PRIOR, $prior);
        $this->assertCount(8, array_filter($prior, fn ($claim) => $claim['category'] === 'opening'));
        $this->assertCount(4, array_filter($prior, fn ($claim) => $claim['category'] === 'destination_update'));
        $this->assertNotContains($foreign->claims()->sole()->id, array_column($prior, 'evidence_claim_id'));
        foreach ($prior as $candidate) {
            $claim = DestinationEvidenceClaim::findOrFail($candidate['evidence_claim_id']);
            $priorVerification = DestinationEvidenceVerification::findOrFail($claim->verification_id);
            $this->assertSame($verification->destination_id, $claim->destination_id);
            $this->assertSame('completed', $priorVerification->status);
            $this->assertTrue($priorVerification->completed_at->lessThan($verification->completed_at)
                || ($priorVerification->completed_at->equalTo($verification->completed_at) && $priorVerification->id < $verification->id));
            $this->assertNotSame($plan->unresolvedClaims[0]['claim_hash'], $claim->claim_hash);
            $this->assertSame(['evidence_claim_id', 'category', 'statement', 'event_date'], array_keys($candidate));
        }
    }
}
