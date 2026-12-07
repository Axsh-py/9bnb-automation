<?php

namespace App\Domain\ContentOpportunity;

interface ClassifyContentOpportunity
{
    public function handle(OpportunityInput $input): OpportunityClassification;
}
