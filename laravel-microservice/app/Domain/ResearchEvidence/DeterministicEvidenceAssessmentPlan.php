<?php

namespace App\Domain\ResearchEvidence;

final readonly class DeterministicEvidenceAssessmentPlan
{
    public function __construct(
        public int $verificationId,
        public int $destinationId,
        public int $researchRunId,
        public string $researchScope,

        public int $verifiedClaimCount,
        public int $distinctClaimCount,

        /** @var array<int, array<string, mixed>> */
        public array $decisions,

        /** @var array<int, array<string, mixed>> */
        public array $unresolvedClaims,

        public int $exactRepeatClaimCount,
        public int $baselineClaimCount,
    ) {}

    public function requiresModelAssessment(): bool
    {
        return $this->unresolvedClaims !== [];
    }

    public function canCompleteDeterministically(): bool
    {
        return ! $this->requiresModelAssessment();
    }

    public function deterministicOutcome(): ?string
    {
        if (! $this->canCompleteDeterministically()) {
            return null;
        }

        if ($this->researchScope === 'baseline') {
            return 'baseline_complete';
        }

        return 'no_usable_evidence';
    }

    public function usableEvidenceCount(): ?int
    {
        if (! $this->canCompleteDeterministically()) {
            return null;
        }

        return $this->researchScope === 'baseline'
            ? $this->baselineClaimCount
            : 0;
    }

    public function meaningfulChangeDetected(): ?bool
    {
        return $this->canCompleteDeterministically()
            ? false
            : null;
    }
}