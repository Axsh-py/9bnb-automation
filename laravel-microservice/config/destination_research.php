<?php

$anthropic = require __DIR__.'/anthropic.php';

return [
    'provider' => env('DESTINATION_RESEARCH_PROVIDER', 'anthropic'),
    'maintenance' => (bool) env('DESTINATION_RESEARCH_MAINTENANCE', false),
    'candidate_limit' => (int) env('DESTINATION_RESEARCH_CANDIDATE_LIMIT', 10),
    'assessment' => [
        'provider' => env('EVIDENCE_ASSESSMENT_PROVIDER', 'anthropic'),
        'model' => $anthropic['models']['assessment'],
    ],
    'anthropic' => [
        'api_key' => env('ANTHROPIC_API_KEY'),
        'workspace_id' => env('ANTHROPIC_WORKSPACE_ID'),
        'model' => $anthropic['models']['research'],
        'connect_timeout' => (int) env('ANTHROPIC_CONNECT_TIMEOUT', 5),
        'timeout' => (int) env('ANTHROPIC_REQUEST_TIMEOUT', 90),
        'search_limit' => (int) env('ANTHROPIC_SEARCH_LIMIT', 3),
        'fetch_limit' => (int) env('ANTHROPIC_FETCH_LIMIT', 2),
    ],
];
