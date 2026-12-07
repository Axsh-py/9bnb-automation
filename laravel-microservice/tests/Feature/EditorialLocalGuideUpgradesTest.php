<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;

/** Exercise the existing upgrade/deduplication contract across the V3-to-V4 boundary. */
class EditorialLocalGuideUpgradesTest extends LocalGuideUpgradesTest
{
    protected function existingArticle(bool $local, string $sourceId = 'upgrade-property', string $name = 'Casa Patio'): array
    {
        $existing = parent::existingArticle($local, $sourceId, $name);
        app(RecordContentGenerationPolicy::class)->handle(SharedEditorialWritingPolicy::apply(config('content_generation.policy'), $this->editorialVersion()));

        return $existing;
    }

    protected function editorialVersion(): string
    {
        return SharedEditorialWritingPolicy::VERSION;
    }
}
