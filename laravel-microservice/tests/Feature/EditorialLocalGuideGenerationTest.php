<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;

/** Run the existing grounding, research, history and retry contracts against V4 too. */
class EditorialLocalGuideGenerationTest extends LocalGuideGenerationTest
{
    protected function activate(): void
    {
        parent::activate();
        app(RecordContentGenerationPolicy::class)->handle(SharedEditorialWritingPolicy::apply(config('content_generation.policy'), $this->editorialVersion()));
    }

    protected function editorialVersion(): string
    {
        return SharedEditorialWritingPolicy::VERSION;
    }
}
