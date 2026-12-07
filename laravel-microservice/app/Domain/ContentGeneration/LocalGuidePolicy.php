<?php

namespace App\Domain\ContentGeneration;

final class LocalGuidePolicy
{
    public const VERSION = 'content-generation-v3-local-guide';

    public static function supportedVersions(): array
    {
        return [self::VERSION, SharedEditorialWritingPolicy::VERSION, SharedEditorialWritingPolicy::REFINED_VERSION,
            EditorialCompositionPolicy::VERSION, EditorialCompositionPolicy::COMPACT_VERSION,
            EditorialCompositionPolicy::GROUNDED_VERSION, EditorialCompositionPolicy::NATURAL_VERSION, EditorialCompositionPolicy::DEVELOPED_VERSION];
    }

    public static function apply(array $policy): array
    {
        $policy['version'] = self::VERSION;
        unset($policy['editorial_writing'], $policy['editorial_composition']);
        $policy['local_guide'] = ['version' => 'verified-local-evidence-v1', 'fresh_days' => 7, 'radius_meters' => 10000,
            'rich_min_words' => 600, 'rich_max_words' => 1300];
        $policy['semantic_grounding'] = LocalGuideSemanticPolicy::definition($policy['semantic_grounding']['model']);

        return $policy;
    }
}
