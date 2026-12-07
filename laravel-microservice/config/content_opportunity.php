<?php

$anthropic = require __DIR__.'/anthropic.php';

return [
    // Activation is explicit; no existing paid research schedule silently gains calls.
    'enabled' => (bool) env('CONTENT_OPPORTUNITY_ENABLED', false),
    'provider' => env('CONTENT_OPPORTUNITY_PROVIDER', 'anthropic'),
    'model' => $anthropic['models']['opportunity'],
    'timeout' => (int) env('CONTENT_OPPORTUNITY_TIMEOUT', 60),
    'connect_timeout' => (int) env('CONTENT_OPPORTUNITY_CONNECT_TIMEOUT', 5),
    'max_response_bytes' => (int) env('CONTENT_OPPORTUNITY_MAX_RESPONSE_BYTES', 65536),
    'max_opportunities' => (int) env('CONTENT_OPPORTUNITY_MAX_OPPORTUNITIES', 4),
    'dispatch_limit' => (int) env('CONTENT_OPPORTUNITY_DISPATCH_LIMIT', 25),
    'inventory_freshness_seconds' => (int) env('CONTENT_INVENTORY_FRESHNESS_SECONDS', 86400),
];
