<?php

return [
    // Exact first-party/CDN hosts reviewed by the operator; no arbitrary image URLs.
    'allowed_hosts' => array_values(array_filter(array_map('trim', explode(',', (string) env('PROPERTY_MEDIA_ALLOWED_HOSTS', '9bnb.com,www.9bnb.com'))))),
];
