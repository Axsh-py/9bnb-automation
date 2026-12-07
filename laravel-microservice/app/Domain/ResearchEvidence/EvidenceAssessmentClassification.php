<?php

namespace App\Domain\ResearchEvidence;

final readonly class EvidenceAssessmentClassification
{
    public function __construct(public array $decisions, public string $provider, public string $model) {}
}
