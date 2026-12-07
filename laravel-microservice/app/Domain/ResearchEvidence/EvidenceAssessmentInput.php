<?php

namespace App\Domain\ResearchEvidence;

/** Constructed exclusively from completed verified evidence; never from model output. */
final readonly class EvidenceAssessmentInput
{
    public const MAX_CURRENT = 100;

    public const MAX_PRIOR = 12;

    public function __construct(public array $claims)
    {
        if (! array_is_list($claims) || count($claims) > self::MAX_CURRENT) {
            throw new EvidenceAssessmentUnavailable;
        }
        $ids = [];
        foreach ($claims as $claim) {
            $id = $claim['evidence_claim_id'];
            if (isset($ids[$id]) || count($claim['prior_claims']) > self::MAX_PRIOR) {
                throw new EvidenceAssessmentUnavailable;
            }
            $ids[$id] = true;
        }
    }

    public function json(): string
    {
        return json_encode(['claims' => $this->claims], JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    }

    public function allowedPriorIds(): array
    {
        $allowed = [];
        foreach ($this->claims as $claim) {
            $allowed[(string) $claim['evidence_claim_id']] = array_column($claim['prior_claims'], 'evidence_claim_id');
        }

        return $allowed;
    }
}
