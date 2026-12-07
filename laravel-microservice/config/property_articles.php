<?php

return [
    'enabled' => (bool) env('PROPERTY_ARTICLES_ENABLED', false),
    // Automatic selection is the default: the bot picks one supported topic and writes an unpublished draft,
    // and an editor reviews it afterwards. When editor choice is switched on, up to four verified options are
    // proposed instead, and an unanswered proposal falls back to automatic selection after the timeout.
    'admin_choice' => (bool) env('PROPERTY_ARTICLES_ADMIN_CHOICE', false),
    'admin_choice_timeout_hours' => (int) env('PROPERTY_ARTICLES_ADMIN_CHOICE_TIMEOUT_HOURS', 6),
    // Advisory AI comparison of the proposed options (bounded: two requests per property day at most).
    'ai_advice' => (bool) env('PROPERTY_ARTICLES_AI_ADVICE', true),
    // One hour after that destination's daily events & news research.
    'daily_hour' => (int) env('PROPERTY_ARTICLES_DAILY_HOUR', 1),
    'dispatch_limit' => 10,
    'daily_limit' => 25,
    'recheck_minutes' => 60,
];
