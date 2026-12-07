<?php

use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\LocalGuidePolicy;
use App\Domain\ContentGeneration\SemanticGroundingPolicy;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;

$anthropic = require __DIR__.'/anthropic.php';

$configuration = [
    'enabled' => (bool) env('CONTENT_GENERATION_ENABLED', false),
    'timeout' => (int) env('CONTENT_GENERATION_TIMEOUT', 90),
    'connect_timeout' => (int) env('CONTENT_GENERATION_CONNECT_TIMEOUT', 5),
    'max_response_bytes' => (int) env('CONTENT_GENERATION_MAX_RESPONSE_BYTES', 131072),
    'scope' => env('CONTENT_GENERATION_SCOPE', 'pilot'),
    'pilot' => [
        'property_source_system' => env('CONTENT_GENERATION_PILOT_PROPERTY_SOURCE_SYSTEM'),
        'property_source_id' => env('CONTENT_GENERATION_PILOT_PROPERTY_SOURCE_ID'),
        'opportunity_id' => env('CONTENT_GENERATION_PILOT_OPPORTUNITY_ID'),
    ],
    'policy' => [
        'version' => 'content-generation-v2-semantic',
        'semantic_grounding' => SemanticGroundingPolicy::definition($anthropic['models']['grounding']),
        'property_only_limits' => ['min_words' => 80, 'max_words' => 220],
        'enabled' => (bool) env('CONTENT_GENERATION_ENABLED', false),
        'create_locale' => env('CONTENT_GENERATION_CREATE_LOCALE') ?: null,
        'provider' => env('CONTENT_GENERATION_PROVIDER', 'anthropic'),
        'model' => $anthropic['models']['generation'],
        'writer' => $anthropic['writer'],
        'lease_seconds' => 540,
        'retry_seconds' => 900,
        'max_failures' => 3,
        'dispatch_limit' => 20,
        'related_property_limit' => 4,
        'claim_limit' => 24,
        'similarity_threshold' => 0.82,
        'limits' => [
            'title' => 140,
            'excerpt' => 320,
            'heading' => 160,
            'paragraph' => 1800,
            'sections' => 10,
            'paragraphs_per_section' => 4,
            'faq_answers' => 8,
            'faq_question' => 180,
            'faq_answer' => 1200,
            'min_words' => 320,
            'max_words' => 1800,
        ],
    ],
];

if (env('CONTENT_GENERATION_POLICY_VERSION') === LocalGuidePolicy::VERSION) {
    $configuration['policy'] = LocalGuidePolicy::apply($configuration['policy']);
} elseif (in_array(env('CONTENT_GENERATION_POLICY_VERSION'), [
    SharedEditorialWritingPolicy::VERSION,
    SharedEditorialWritingPolicy::REFINED_VERSION,
    EditorialCompositionPolicy::VERSION,
    EditorialCompositionPolicy::COMPACT_VERSION,
    EditorialCompositionPolicy::GROUNDED_VERSION,
    EditorialCompositionPolicy::NATURAL_VERSION,
    EditorialCompositionPolicy::DEVELOPED_VERSION,
], true)) {
    $configuration['policy'] = SharedEditorialWritingPolicy::apply(
        $configuration['policy'],
        env('CONTENT_GENERATION_POLICY_VERSION')
    );

    if (in_array($configuration['policy']['version'], [
        EditorialCompositionPolicy::VERSION,
        EditorialCompositionPolicy::COMPACT_VERSION,
        EditorialCompositionPolicy::GROUNDED_VERSION,
        EditorialCompositionPolicy::NATURAL_VERSION,
        EditorialCompositionPolicy::DEVELOPED_VERSION,
    ], true)) {
        $configuration['policy']['editorial_composition'] =
            EditorialCompositionPolicy::definition(
                (int) env('CONTENT_EDITORIAL_MAX_REWRITES', 1),
                $configuration['policy']['version']
            );
    }
}

return $configuration;
