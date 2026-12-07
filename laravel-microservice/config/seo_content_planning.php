<?php

$anthropic = require __DIR__.'/anthropic.php';

return [
    // Local kill switch; publishing a policy is a separate explicit operator action.
    'enabled' => (bool) env('SEO_CONTENT_PLANNING_ENABLED', false),
    'timeout' => (int) env('SEO_CONTENT_PLANNING_TIMEOUT', 60),
    'connect_timeout' => 5,
    'max_response_bytes' => 65536,
    'policy' => [
        'version' => 'seo-planning-v2',
        'enabled' => (bool) env('SEO_CONTENT_PLANNING_ENABLED', false),
        // No geography-based or implicit language default.
        'create_locale' => env('SEO_CONTENT_PLANNING_CREATE_LOCALE') ?: null,
        'allowed_types' => ['destination_guide', 'destination_page', 'article', 'faq'],
        // Explicit neutral vocabulary, selected by exact locale only. Operators
        // must supply/review a pack for any other locale; no automatic translation.
        'locales' => [
            'en' => [
                'topics' => ['{destination} visitor information', '{destination} travel context', 'Plan a stay in {destination} with verified destination context and information for a thoughtful visit.'],
                'headings' => ['Overview', 'Verified information', 'What to know', 'Frequently asked questions'],
                'questions' => ['What should visitors know about {destination}?'],
            ],
        ],
        'limits' => ['title' => 65, 'meta' => 160, 'meta_target_min' => 150, 'h1' => 120, 'topic' => 120,
            'heading' => 160, 'question' => 160, 'topics' => 8, 'sections' => 12, 'h3' => 4, 'faqs' => 8, 'slug' => 100],
        'search_intents' => ['informational', 'navigational'],
        'schema_intents' => ['WebPage', 'Article', 'BlogPosting', 'FAQPage', 'BreadcrumbList'],
        'provider' => 'anthropic',
        'model' => $anthropic['models']['seo'],
        'mode' => 'anthropic',
        'lease_seconds' => 300, 'retry_seconds' => 900, 'max_failures' => 3, 'dispatch_limit' => 25,
    ],
];
