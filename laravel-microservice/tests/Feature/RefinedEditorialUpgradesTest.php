<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;

class RefinedEditorialUpgradesTest extends EditorialLocalGuideUpgradesTest
{
    protected function editorialVersion(): string
    {
        return SharedEditorialWritingPolicy::REFINED_VERSION;
    }
}
