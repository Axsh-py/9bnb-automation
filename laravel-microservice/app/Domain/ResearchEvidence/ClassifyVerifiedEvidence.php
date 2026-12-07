<?php

namespace App\Domain\ResearchEvidence;

interface ClassifyVerifiedEvidence
{
    public function handle(EvidenceAssessmentInput $input): EvidenceAssessmentClassification;
}
