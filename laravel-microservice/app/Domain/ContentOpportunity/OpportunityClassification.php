<?php

namespace App\Domain\ContentOpportunity;

final readonly class OpportunityClassification
{
    public function __construct(public array $decisions, public string $provider, public string $model) {}
}
