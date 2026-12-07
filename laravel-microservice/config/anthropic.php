<?php

/*
 * Single source of truth for Anthropic model selection, request shape and spend limits.
 *
 * Laravel's env('X', 'default') returns '' for a variable that is set but empty, so every value
 * here treats an empty string as missing. Other config files read their model from this file.
 */
$value = static fn (string $name): ?string => is_string($raw = env($name)) && trim($raw) !== '' ? trim($raw) : null;

$default = $value('ANTHROPIC_MODEL') ?? 'claude-sonnet-5';
$generation = $value('CONTENT_GENERATION_MODEL') ?? $default;

return [
    'model' => $default,

    // Optional per-route overrides. A blank override falls back to ANTHROPIC_MODEL.
    'models' => [
        'research' => $default,
        'assessment' => $value('EVIDENCE_ASSESSMENT_MODEL') ?? $default,
        'opportunity' => $value('CONTENT_OPPORTUNITY_MODEL') ?? $default,
        'seo' => $value('SEO_CONTENT_PLANNING_MODEL') ?? $default,
        'generation' => $generation,
        'grounding' => $value('CONTENT_GROUNDING_MODEL') ?? $generation,
    ],

    // Explicit writer request settings, recorded in a newly configured generation policy.
    // thinking: default (omit the parameter), adaptive, disabled or between_tools. The defaults keep the
    // reviewed claude-sonnet-5 behaviour: the bounded output is reserved for the article itself.
    'writer' => [
        'thinking' => $value('CONTENT_GENERATION_THINKING') ?? 'disabled',
        'effort' => $value('CONTENT_GENERATION_EFFORT') ?? 'medium',
        'max_tokens' => (int) ($value('CONTENT_GENERATION_MAX_TOKENS') ?? 12000),
    ],

    'grounding' => [
        // Paragraph-to-source isolation is preserved: every unit is still verified in its own call.
        'concurrency' => (int) ($value('CONTENT_GROUNDING_CONCURRENCY') ?? 3),
        'rate_limit_retries' => (int) ($value('CONTENT_GROUNDING_RATE_LIMIT_RETRIES') ?? 2),
        'rate_limit_wait_seconds' => (int) ($value('CONTENT_GROUNDING_RATE_LIMIT_WAIT_SECONDS') ?? 20),
    ],

    // Shared across research, fetching, writing, rewrites and verification; enforced in the database.
    'daily_budget' => [
        'calls' => (int) ($value('ANTHROPIC_DAILY_CALL_LIMIT') ?? 1500),
        'tokens' => (int) ($value('ANTHROPIC_DAILY_TOKEN_LIMIT') ?? 12000000),
    ],

    // Reviewed capability notes from the Claude API reference (checked 26 Nov 2026). A model listed
    // here returns HTTP 400 for the named request feature, so configuration validation rejects it.
    'capabilities' => [
        'rejects_disabled_thinking' => ['claude-sonnet-5-5', 'claude-opus-5-5', 'claude-haiku-5-5', 'claude-fable-5', 'claude-fable-5-1', 'claude-fable-5-2'],
        'accepts_between_tools_thinking' => ['claude-sonnet-5-5'],
        'rejects_forced_tool_choice' => ['claude-sonnet-5-5', 'claude-opus-5-5', 'claude-fable-5-1', 'claude-fable-5-2'],
    ],
];
