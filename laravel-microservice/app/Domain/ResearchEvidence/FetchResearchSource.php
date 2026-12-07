<?php

namespace App\Domain\ResearchEvidence;

use App\Domain\LocalContentResearch\PublicWebSourceUrl;

interface FetchResearchSource
{
    /** One bounded provider call; never connect to the candidate URL locally. */
    public function handle(PublicWebSourceUrl $url): ResearchSourceContent;
}
