<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationEvidenceAssessmentAttempt;
use App\Models\DestinationEvidenceAssessmentClaim;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class PersistEvidenceAssessment
{
    public function handle(OwnedEvidenceAssessment $owned, EvidenceAssessmentInput $input, array $decisions,
        ?EvidenceAssessmentClassification $classification, CarbonImmutable $now): bool
    {
        return DB::transaction(function () use ($owned, $input, $decisions, $classification, $now) {
            $original = $owned->assessment;
            $assessment = AssessOwnedResearchEvidence::lockOwned($original->verification_id, $original->ownership_token, $now);
            if ($assessment === null || $assessment->id !== $original->id || $assessment->executing_at === null) {
                return false;
            }
            $attempt = DestinationEvidenceAssessmentAttempt::whereKey($owned->attemptId)
                ->where('assessment_id', $assessment->id)->where('ownership_token', $original->ownership_token)
                ->where('attempt_number', $assessment->attempt_count)->where('input_token', $owned->inputToken)
                ->where('status', 'running')->whereNotNull('executing_at')->lockForUpdate()->first();
            if ($attempt === null) {
                return false;
            }
            DB::table('destination_evidence_assessment_inputs')->insert([
                'attempt_id' => $attempt->id, 'input_token' => $owned->inputToken,
                'input_hash' => hash('sha256', $input->json()),
                'allowed_prior_ids' => json_encode((object) $input->allowedPriorIds(), JSON_THROW_ON_ERROR),
                'assessor_version' => AssessOwnedResearchEvidence::VERSION,
            ]);
            foreach ($decisions as $decision) {
                DestinationEvidenceAssessmentClaim::create($decision + [
                    'assessment_id' => $assessment->id, 'verification_id' => $assessment->verification_id,
                    'destination_id' => $assessment->destination_id, 'attempt_id' => $attempt->id,
                    'ownership_token' => $assessment->ownership_token, 'assessed_at' => $now,
                ]);
            }
            $persisted = $assessment->claimDecisions()->get();
            $counts = $persisted->countBy('classification');
            $count = static fn ($key) => $counts->get($key, 0);
            $baseline = $assessment->researchRun->research_scope === 'baseline';
            $usable = $count('baseline_fact') + $count('new_nonmeaningful') + $count('new_meaningful');
            $meaningful = $count('new_meaningful') > 0;
            $references = DB::table('destination_source_evidence as s')
                ->join('destination_evidence_claims as c', 'c.source_evidence_id', '=', 's.id')
                ->where('c.verification_id', $assessment->verification_id)->where('s.verification_status', 'verified')
                ->select('s.canonical_url')->distinct()->orderBy('s.canonical_url')->limit(100)->pluck('s.canonical_url')->all();
            $attempt->update(['status' => 'completed', 'completed_at' => $now]);
            $assessment->update([
                'status' => 'completed', 'completed_at' => $now, 'ownership_token' => null,
                'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null, 'retry_at' => null,
                'verified_claim_count' => $persisted->sum('supporting_claim_count'), 'distinct_claim_count' => $persisted->count(),
                'baseline_claim_count' => $count('baseline_fact'), 'exact_repeat_claim_count' => $count('exact_repeat'),
                'semantic_repeat_claim_count' => $count('semantic_repeat'), 'new_nonmeaningful_claim_count' => $count('new_nonmeaningful'),
                'new_meaningful_claim_count' => $count('new_meaningful'), 'usable_evidence_count' => $usable,
                'meaningful_change_detected' => $meaningful,
                'outcome' => $baseline ? 'baseline_complete' : ($meaningful ? 'meaningful_change' : ($usable > 0 ? 'no_meaningful_change' : 'no_usable_evidence')),
                'evidence_references' => $references, 'assessor_version' => AssessOwnedResearchEvidence::VERSION,
                'model_provider' => $classification?->provider, 'model_name' => $classification?->model,
            ]);

            return true;
        }, 3);
    }
}
