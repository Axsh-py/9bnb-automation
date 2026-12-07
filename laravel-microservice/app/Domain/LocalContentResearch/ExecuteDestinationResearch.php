<?php

namespace App\Domain\LocalContentResearch;

interface ExecuteDestinationResearch
{
    public function handle(DestinationResearchRequest $request): DestinationResearchResult|DestinationResearchHandoff;
}
