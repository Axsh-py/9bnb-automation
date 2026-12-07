<?php

return [
    'sla_days' => (int) env('CONTENT_AUTOMATION_SLA_DAYS', 3),
    'heartbeat_file' => env('CONTENT_SCHEDULER_HEARTBEAT_FILE'),
    // Server integrations only. The browser uses expiring, revocable access grants.
    'api_token' => env('CONTENT_AUTOMATION_API_TOKEN', env('PROPERTY_INGESTION_TOKEN')),
];
