<?php

namespace App\Domain\LocalContentResearch;

final class UnavailableDestinationResearchExecutor implements ExecuteDestinationResearch
{
    public function handle(DestinationResearchRequest $request): DestinationResearchResult
    {
        throw new DestinationResearchDeferred('provider_unavailable');
    }
}
