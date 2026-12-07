<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationEvidenceClaim;
use App\Models\DestinationEvidenceVerification;
use Illuminate\Support\Collection;
use RuntimeException;

final class BuildDeterministicEvidenceAssessmentPlan
{
    public function handle(
        DestinationEvidenceVerification $verification,
    ): DeterministicEvidenceAssessmentPlan {
        $verification->loadMissing([
            'discovery.researchRun',
        ]);

        if (
            $verification->status !== 'completed'
            || $verification->completed_at === null
        ) {
            throw new RuntimeException(
                'Assessment planning requires completed verification.',
            );
        }

        $discovery = $verification->discovery;
        $run = $discovery?->researchRun;

        if (
            $discovery === null
            || $run === null
            || $discovery->destination_id !== $verification->destination_id
            || $discovery->research_run_id !== $verification->research_run_id
        ) {
            throw new RuntimeException(
                'Assessment planning lost exact verification origin.',
            );
        }

        if (
            ! in_array(
                $run->research_scope,
                ['baseline', 'recent_changes'],
                true,
            )
        ) {
            throw new RuntimeException(
                'Unknown assessment research scope.',
            );
        }

        $claims = DestinationEvidenceClaim::query()
            ->where('verification_id', $verification->id)
            ->where('destination_id', $verification->destination_id)
            ->orderBy('id')
            ->get();

        if ($claims->count() !== $verification->verified_claim_count) {
            throw new RuntimeException(
                'Verified claim accounting mismatch.',
            );
        }

        /** @var Collection<string, Collection<int, DestinationEvidenceClaim>> $groups */
        $groups = $claims->groupBy('claim_hash');

        foreach ($groups as $group) {
            if ($group->pluck('category')->unique()->count() !== 1) {
                throw new RuntimeException(
                    'Equal verified claim hashes have conflicting categories.',
                );
            }
        }

        if ($run->research_scope === 'baseline') {
            return $this->baselinePlan($verification, $groups);
        }

        return $this->recentPlan($verification, $groups);
    }

    /**
     * @param  Collection<string, Collection<int, DestinationEvidenceClaim>>  $groups
     */
    private function baselinePlan(
        DestinationEvidenceVerification $verification,
        Collection $groups,
    ): DeterministicEvidenceAssessmentPlan {
        $decisions = [];

        foreach ($groups as $claimHash => $group) {
            /** @var DestinationEvidenceClaim $representative */
            $representative = $group->first();

            $decisions[] = [
                'evidence_claim_id' => $representative->id,
                'claim_hash' => $claimHash,
                'category' => $representative->category,
                'classification' => 'baseline_fact',
                'matched_prior_claim_id' => null,
                'supporting_claim_count' => $group->count(),
                'decision_method' => 'baseline_policy',
                'reason_code' => 'baseline_scope',
            ];
        }

        return new DeterministicEvidenceAssessmentPlan(
            verificationId: $verification->id,
            destinationId: $verification->destination_id,
            researchRunId: $verification->research_run_id,
            researchScope: 'baseline',
            verifiedClaimCount: (int) $verification->verified_claim_count,
            distinctClaimCount: $groups->count(),
            decisions: $decisions,
            unresolvedClaims: [],
            exactRepeatClaimCount: 0,
            baselineClaimCount: $groups->count(),
        );
    }

    /**
     * @param  Collection<string, Collection<int, DestinationEvidenceClaim>>  $groups
     */
    private function recentPlan(
        DestinationEvidenceVerification $verification,
        Collection $groups,
    ): DeterministicEvidenceAssessmentPlan {
        $hashes = $groups->keys()->values()->all();

        $historicalByHash = collect();

        if ($hashes !== []) {
            $historicalQuery = DestinationEvidenceClaim::query()
                ->select('destination_evidence_claims.*')
                ->selectRaw('ROW_NUMBER() OVER (PARTITION BY destination_evidence_claims.claim_hash ORDER BY previous_verification.completed_at DESC, previous_verification.id DESC, destination_evidence_claims.id) AS evidence_rank')
                ->join(
                    'destination_evidence_verifications as previous_verification',
                    'previous_verification.id',
                    '=',
                    'destination_evidence_claims.verification_id',
                )
                ->where(
                    'destination_evidence_claims.destination_id',
                    $verification->destination_id,
                )
                ->whereIn('destination_evidence_claims.claim_hash', $hashes)
                ->where('previous_verification.status', 'completed')
                ->where('previous_verification.id', '<>', $verification->id)
                ->where(function ($query) use ($verification) {
                    $query->where(
                        'previous_verification.completed_at',
                        '<',
                        $verification->completed_at,
                    )->orWhere(function ($query) use ($verification) {
                        $query->where(
                            'previous_verification.completed_at',
                            '=',
                            $verification->completed_at,
                        )->where(
                            'previous_verification.id',
                            '<',
                            $verification->id,
                        );
                    });
                });

            $historical = DestinationEvidenceClaim::query()->fromSub($historicalQuery, 'eligible_claims')
                ->where('evidence_rank', 1)->orderBy('claim_hash')->get();

            $historicalByHash = $historical
                ->groupBy('claim_hash')
                ->map(fn (Collection $matches) => $matches->first());
        }

        $decisions = [];
        $unresolved = [];

        foreach ($groups as $claimHash => $group) {
            /** @var DestinationEvidenceClaim $representative */
            $representative = $group->first();

            /** @var DestinationEvidenceClaim|null $prior */
            $prior = $historicalByHash->get($claimHash);

            if ($prior !== null) {
                $decisions[] = [
                    'evidence_claim_id' => $representative->id,
                    'claim_hash' => $claimHash,
                    'category' => $representative->category,
                    'classification' => 'exact_repeat',
                    'matched_prior_claim_id' => $prior->id,
                    'supporting_claim_count' => $group->count(),
                    'decision_method' => 'exact_hash',
                    'reason_code' => 'exact_prior_hash',
                ];

                continue;
            }

            $unresolved[] = [
                'evidence_claim_id' => $representative->id,
                'claim_hash' => $claimHash,
                'category' => $representative->category,
                'statement' => $representative->statement,
                'event_date' => $representative->event_date?->toDateString(),
                'supporting_claim_count' => $group->count(),
            ];
        }

        return new DeterministicEvidenceAssessmentPlan(
            verificationId: $verification->id,
            destinationId: $verification->destination_id,
            researchRunId: $verification->research_run_id,
            researchScope: 'recent_changes',
            verifiedClaimCount: (int) $verification->verified_claim_count,
            distinctClaimCount: $groups->count(),
            decisions: $decisions,
            unresolvedClaims: $unresolved,
            exactRepeatClaimCount: count($decisions),
            baselineClaimCount: 0,
        );
    }
}
