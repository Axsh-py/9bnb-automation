<?php

namespace App\Domain\LocalContentResearch;

interface SearchDestinationWebSources
{
    public function handle(DestinationResearchRequest $request): DestinationResearchCandidateSet;
}
