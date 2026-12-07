<?php

return [
    // Explicit kill switch. Adding credentials alone must never enable paid calls.
    'enabled' => (bool) env('GOOGLE_PLACES_ENABLED', false),

    'api_key' => env('GOOGLE_PLACES_API_KEY'),

    'connect_timeout' => (int) env('GOOGLE_PLACES_CONNECT_TIMEOUT', 5),
    'timeout' => (int) env('GOOGLE_PLACES_TIMEOUT', 15),

    // Keep destination resolution tightly bounded.
    'candidate_limit' => (int) env('GOOGLE_PLACES_CANDIDATE_LIMIT', 5),

    // Distributed lock prevents duplicate paid resolutions for the same property.
    'lock_store' => env('GOOGLE_PLACES_LOCK_STORE', 'redis'),
    'lock_seconds' => (int) env('GOOGLE_PLACES_LOCK_SECONDS', 60),

    'country_code' => 'MX',
];