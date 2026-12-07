<?php

return [
    /*
     * Fail closed by default. Production must explicitly enable ingestion and
     * provide a secret token through the environment.
     */
    'enabled' => env('PROPERTY_INGESTION_ENABLED', false),

    'token' => env('PROPERTY_INGESTION_TOKEN'),

    /*
     * The public endpoint is dedicated to the main 9BNB property source. The
     * caller cannot spoof this identity in the request body.
     */
    'source_system' => env('PROPERTY_INGESTION_SOURCE_SYSTEM', '9bnb_main_website'),

    /*
     * Location resolution is explicit and versioned. Google remains
     * available, while authenticated 9BNB source provenance can be used
     * without pretending the location came from Google.
     */
    'location_resolver' => env(
        'PROPERTY_INGESTION_LOCATION_RESOLVER',
        'google_places'
    ),

    'location_resolver_versions' => [
        'google_places' => 'google-places-location-v1',
        '9bnb_source' => '9bnb-source-city-v1',
    ],

    /* Maximum accepted raw JSON request size before validation. */
    'max_body_bytes' => (int) env('PROPERTY_INGESTION_MAX_BODY_BYTES', 1048576),
];
