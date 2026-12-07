<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationEvidenceAssessment;
use App\Models\DestinationEvidenceAssessmentAttempt;
use App\Models\DestinationEvidenceVerification;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class AssessOwnedResearchEvidence
{
    public const VERSION = 'verified-evidence-v1';

    public function __construct(
        private BuildDeterministicEvidenceAssessmentPlan $planner,
        private BuildAssessmentPriorCandidates $candidates,
        private ClassifyVerifiedEvidence $classifier,
        private PersistEvidenceAssessment $persist,
    ) {}

    public function begin(int $verificationId, string $token, CarbonImmutable $now): ?OwnedEvidenceAssessment
    {
        if (! Str::isUuid($token)) {
            return null;
        }

        return DB::transaction(function () use ($verificationId, $token, $now) {
            $assessment = self::lockOwned($verificationId, $token, $now);
            if ($assessment === null || $assessment->executing_at !== null) {
                return null;
            }
            $attempt = DestinationEvidenceAssessmentAttempt::where('assessment_id', $assessment->id)
                ->where('ownership_token', $token)->where('attempt_number', $assessment->attempt_count)
                ->where('status', 'running')->whereNull('executing_at')->lockForUpdate()->first();
            if ($attempt === null) {
                return null;
            }
            $inputToken = (string) Str::uuid();
            $assessment->update(['executing_at' => $now]);
            $attempt->update(['executing_at' => $now, 'input_token' => $inputToken]);

            return new OwnedEvidenceAssessment($assessment->fresh(['verification.discovery.researchRun']), $attempt->id, $inputToken);
        }, 3);
    }

    /** Phase B has no transaction; all decisions stay in memory until the exact successful attempt commits. */
    public function execute(OwnedEvidenceAssessment $owned): bool
    {
        if (DB::transactionLevel() !== 0) {
            throw new EvidenceAssessmentUnavailable('assessor_configuration');
        }
        $verification = $owned->assessment->verification;
        $plan = $this->planner->handle($verification);
        $input = $this->candidates->handle($plan, $verification);
        $classification = $plan->requiresModelAssessment() ? $this->classifier->handle($input) : null;
        $decisions = $plan->decisions;
        if ($classification !== null) {
            // Validate again at the domain boundary, including alternate provider implementations.
            $rows = array_map(static fn ($row) => array_intersect_key($row, array_flip([
                'evidence_claim_id', 'classification', 'matched_prior_claim_id',
            ])), array_values($classification->decisions));
            $validated = (new ValidateEvidenceAssessmentResponse)->handle(json_encode(['decisions' => $rows], JSON_THROW_ON_ERROR), $input);
            foreach ($plan->unresolvedClaims as $claim) {
                unset($claim['statement'], $claim['event_date']);
                $decisions[] = $claim + $validated[$claim['evidence_claim_id']];
            }
        }

        return $this->persist->handle($owned, $input, $decisions, $classification, CarbonImmutable::now());
    }

    /** Shared state -> verification -> assessment lock order, with both application and database lease clocks. */
    public static function lockOwned(int $verificationId, string $token, CarbonImmutable $now): ?DestinationEvidenceAssessment
    {
        $state = DestinationResearchState::where('assessment_verification_id', $verificationId)
            ->where('status', 'awaiting_assessment')->lockForUpdate()->first();
        if ($state === null) {
            return null;
        }
        $verification = DestinationEvidenceVerification::whereKey($verificationId)
            ->where('destination_id', $state->destination_id)->where('status', 'completed')->lockForUpdate()->first();
        if ($verification === null || $verification->discovery->verification_pending) {
            return null;
        }

        return DestinationEvidenceAssessment::where('verification_id', $verificationId)
            ->where('destination_id', $state->destination_id)->where('discovery_id', $verification->discovery_id)
            ->where('research_run_id', $verification->research_run_id)->where('phase', $verification->discovery->phase)
            ->where('status', 'running')->where('ownership_token', $token)
            ->where('lease_expires_at', '>', $now)->whereRaw('(`lease_expires_at` > UTC_TIMESTAMP(6))')
            ->lockForUpdate()->first();
    }
}
