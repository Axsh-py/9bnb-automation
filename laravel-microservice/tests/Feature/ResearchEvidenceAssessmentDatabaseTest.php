<?php

namespace Tests\Feature;

use App\Domain\ResearchEvidence\AssessOwnedResearchEvidence;
use App\Domain\ResearchEvidence\BuildDeterministicEvidenceAssessmentPlan;
use App\Domain\ResearchEvidence\ClaimEvidenceAssessment;
use App\Domain\ResearchEvidence\EvidenceAssessmentClassification;
use App\Domain\ResearchEvidence\EvidenceAssessmentInput;
use App\Domain\ResearchEvidence\PersistEvidenceAssessment;
use App\Models\DestinationEvidenceAssessmentClaim;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Tests\Support\EvidenceAssessmentFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ResearchEvidenceAssessmentDatabaseTest extends TestCase
{
    use EvidenceAssessmentFixtures;
    use UsesResearchTestSchema { setUp as protected schemaSetUp; }

    protected function setUp(): void
    {
        $this->schemaSetUp();
        config(['destination_research.anthropic.api_key' => 'assessment-database-secret', 'destination_research.maintenance' => false]);
    }

    private function owned($verification)
    {
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, $this->researchNow);

        return app(AssessOwnedResearchEvidence::class)->begin($verification->id, $assessment->ownership_token, $this->researchNow);
    }

    public function test_database_forbids_committing_even_deterministic_partial_decisions(): void
    {
        $verification = $this->completedVerification();
        $owned = $this->owned($verification);
        $decision = app(BuildDeterministicEvidenceAssessmentPlan::class)->handle($verification)->decisions[0];
        try {
            DB::transaction(function () use ($owned, $decision, $verification) {
                DB::table('destination_evidence_assessment_inputs')->insert(['attempt_id' => $owned->attemptId,
                    'input_token' => $owned->inputToken, 'input_hash' => hash('sha256', '{}'), 'allowed_prior_ids' => '{}',
                    'assessor_version' => AssessOwnedResearchEvidence::VERSION]);
                DestinationEvidenceAssessmentClaim::create($decision + ['assessment_id' => $owned->assessment->id,
                    'verification_id' => $verification->id, 'destination_id' => $verification->destination_id,
                    'attempt_id' => $owned->attemptId, 'ownership_token' => $owned->assessment->ownership_token, 'assessed_at' => $this->researchNow]);
            });
            $this->fail('Partial decision committed.');
        } catch (\PDOException $error) {
            $this->assertStringContainsString('must commit with their completed exact attempt', $error->getMessage());
        }
        $this->assertSame(0, $owned->assessment->claimDecisions()->count());
        $this->assertSame(0, DB::table('destination_evidence_assessment_inputs')->count());
    }

    public function test_database_rejects_fabricated_aggregates_and_model_generated_source_references(): void
    {
        $verification = $this->completedVerification();
        $owned = $this->owned($verification);
        foreach (['SET NEW.usable_evidence_count=99;', "SET NEW.evidence_references=JSON_ARRAY('https://invented.example/fact');",
            "SET NEW.model_provider='anthropic'; SET NEW.model_name='claude-fake';"] as $corrupt) {
            $first = DB::selectOne("SELECT trigger_name AS name FROM information_schema.triggers WHERE trigger_schema=DATABASE() AND event_object_table='destination_evidence_assessments' AND action_timing='BEFORE' AND event_manipulation='UPDATE' ORDER BY action_order LIMIT 1")->name;
            DB::unprepared('CREATE TRIGGER aaa_test_corrupt_result BEFORE UPDATE ON destination_evidence_assessments FOR EACH ROW PRECEDES `'.$first.'` BEGIN '
                ."IF NEW.status='completed' THEN ".$corrupt.' END IF; END');
            try {
                app(AssessOwnedResearchEvidence::class)->execute($owned);
                $this->fail('Fabricated aggregate/provenance accepted.');
            } catch (QueryException) {
                $this->assertSame(0, $owned->assessment->claimDecisions()->count());
                $this->assertNull($owned->assessment->fresh()->outcome);
            } finally {
                DB::unprepared('DROP TRIGGER aaa_test_corrupt_result');
            }
        }
        $this->assertTrue(app(AssessOwnedResearchEvidence::class)->execute($owned));
    }

    public function test_database_prevents_exact_hash_from_becoming_model_new_evidence(): void
    {
        $verification = $this->completedVerification(recent: true);
        $this->createHistoricalExactMatch($verification);
        $owned = $this->owned($verification);
        $claim = $verification->claims()->sole();
        $input = new EvidenceAssessmentInput([['evidence_claim_id' => $claim->id, 'claim_hash' => $claim->claim_hash,
            'category' => $claim->category, 'statement' => $claim->statement, 'event_date' => $claim->event_date->toDateString(), 'prior_claims' => []]]);
        $decision = ['evidence_claim_id' => $claim->id, 'claim_hash' => $claim->claim_hash, 'category' => $claim->category,
            'supporting_claim_count' => 1, 'classification' => 'new_meaningful', 'matched_prior_claim_id' => null,
            'decision_method' => 'model_assisted', 'reason_code' => 'new_material_change'];
        try {
            app(PersistEvidenceAssessment::class)->handle($owned, $input, [$decision],
                new EvidenceAssessmentClassification([$decision], 'anthropic', 'claude-test'), $this->researchNow);
            $this->fail('Exact hash promoted by model.');
        } catch (QueryException $error) {
            $this->assertStringContainsString('Exact historical evidence cannot be classified as new', $error->getMessage());
        }
        $this->assertSame(0, $owned->assessment->claimDecisions()->count());
    }

    public function test_database_rejects_cross_destination_prior_manifest(): void
    {
        $other = $this->completedVerification(text: str_replace('museum', 'gallery', $this->sourceText()));
        $foreign = $other->claims()->sole();
        $verification = $this->completedVerification(recent: true);
        $owned = $this->owned($verification);
        try {
            DB::transaction(fn () => DB::table('destination_evidence_assessment_inputs')->insert([
                'attempt_id' => $owned->attemptId, 'input_token' => $owned->inputToken,
                'input_hash' => hash('sha256', '{}'), 'assessor_version' => AssessOwnedResearchEvidence::VERSION,
                'allowed_prior_ids' => json_encode((object) [$verification->claims()->sole()->id => [$foreign->id]]),
            ]));
            $this->fail('Foreign destination history accepted.');
        } catch (QueryException $error) {
            $this->assertStringContainsString('same-destination different-hash evidence', $error->getMessage());
        }
    }
}
