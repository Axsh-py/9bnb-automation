<?php

return [
    // Enable only after the forward migrations and isolated-schema checks pass.
    'enabled' => (bool) env('LOCAL_GUIDE_ENABLED', false),
    'upgrade_existing' => (bool) env('LOCAL_GUIDE_UPGRADE_EXISTING', false),
    'version' => 'verified-local-evidence-v1',
    'fresh_days' => 7,
    'radius_meters' => 10000,
    'max_items_per_source' => 6,
];
