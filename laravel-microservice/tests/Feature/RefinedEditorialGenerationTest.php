<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;

class RefinedEditorialGenerationTest extends EditorialLocalGuideGenerationTest
{
    protected function editorialVersion(): string
    {
        return SharedEditorialWritingPolicy::REFINED_VERSION;
    }
}
