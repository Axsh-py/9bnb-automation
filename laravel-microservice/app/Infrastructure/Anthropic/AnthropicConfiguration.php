<?php

namespace App\Infrastructure\Anthropic;

use App\Domain\ContentGeneration\EditorialCompositionPolicy;

/**
 * Validates and applies the central Anthropic settings in config/anthropic.php.
 *
 * Request shape is driven by explicit settings and a reviewed capability list, never by
 * comparing the configured model name to a single hard-coded string.
 */
final class AnthropicConfiguration
{
    public const MODEL_PATTERN = '/^claude-[a-z0-9][a-z0-9.-]{0,79}$/D';

    public const THINKING_MODES = ['default', 'adaptive', 'disabled', 'between_tools'];

    public const EFFORTS = ['low', 'medium', 'high', 'xhigh', 'max'];

    /**
     * Human-readable configuration problems; an empty list means paid work may be enabled.
     *
     * @return list<string>
     */
    public function problems(): array
    {
        $problems = [];
        $key = config('destination_research.anthropic.api_key');
        if (! is_string($key) || trim($key) === '' || preg_match('/[\x00-\x20\x7f]/', $key)) {
            $problems[] = 'ANTHROPIC_API_KEY is missing or malformed.';
        }
        $workspace = config('destination_research.anthropic.workspace_id');
        if ($workspace !== null && $workspace !== '' && (! is_string($workspace) || ! preg_match('/^wrkspc_[a-zA-Z0-9]{1,100}$/D', $workspace))) {
            $problems[] = 'ANTHROPIC_WORKSPACE_ID is malformed.';
        }
        foreach ((array) config('anthropic.models') as $route => $model) {
            if (! self::validModel($model)) {
                $problems[] = "The {$route} model is empty or not a Claude model ID.";
            }
        }
        array_push($problems, ...$this->writerProblems((string) config('anthropic.models.generation'), (array) config('anthropic.writer')));
        $grounding = (array) config('anthropic.grounding');
        if (($grounding['concurrency'] ?? 0) < 1 || ($grounding['concurrency'] ?? 0) > 8) {
            $problems[] = 'CONTENT_GROUNDING_CONCURRENCY must be between 1 and 8.';
        }
        $budget = (array) config('anthropic.daily_budget');
        if (($budget['calls'] ?? 0) < 1 || ($budget['tokens'] ?? 0) < 1000) {
            $problems[] = 'ANTHROPIC_DAILY_CALL_LIMIT and ANTHROPIC_DAILY_TOKEN_LIMIT must be positive.';
        }

        return $problems;
    }

    /**
     * Problems that block paid work on the named routes only, so a writer setting never stops research.
     *
     * @param  list<string>  $routes
     * @return list<string>
     */
    public function routeProblems(array $routes): array
    {
        $models = (array) config('anthropic.models');

        return array_values(array_filter($this->problems(), function (string $problem) use ($routes, $models): bool {
            if (str_starts_with($problem, 'ANTHROPIC_API_KEY') || str_starts_with($problem, 'ANTHROPIC_WORKSPACE_ID')) {
                return true;
            }
            foreach (array_keys($models) as $route) {
                if (str_starts_with($problem, "The {$route} model")) {
                    return in_array($route, $routes, true);
                }
            }

            return in_array('generation', $routes, true);
        }));
    }

    /**
     * @param  array<string, mixed>  $writer
     * @return list<string>
     */
    public function writerProblems(string $model, array $writer): array
    {
        $problems = [];
        $thinking = $writer['thinking'] ?? null;
        $effort = $writer['effort'] ?? null;
        if (! in_array($thinking, self::THINKING_MODES, true)) {
            $problems[] = 'CONTENT_GENERATION_THINKING must be one of: '.implode(', ', self::THINKING_MODES).'.';
        }
        if ($effort !== null && ! in_array($effort, self::EFFORTS, true)) {
            $problems[] = 'CONTENT_GENERATION_EFFORT must be one of: '.implode(', ', self::EFFORTS).'.';
        }
        $tokens = $writer['max_tokens'] ?? null;
        if (! is_int($tokens) || $tokens < 2048 || $tokens > 64000) {
            $problems[] = 'CONTENT_GENERATION_MAX_TOKENS must be between 2048 and 64000.';
        }
        if ($thinking === 'disabled' && $this->modelHas($model, 'rejects_disabled_thinking')) {
            $problems[] = "{$model} rejects disabled thinking; set CONTENT_GENERATION_THINKING to adaptive, default or between_tools.";
        }
        if ($thinking === 'between_tools' && (! $this->modelHas($model, 'accepts_between_tools_thinking') || in_array($effort, ['xhigh', 'max'], true))) {
            $problems[] = "between_tools thinking needs a model that supports it and an effort of high or lower; {$model} does not qualify.";
        }

        return $problems;
    }

    /**
     * Request fields for the article writer. A policy recorded before explicit writer settings existed
     * keeps its reviewed request shape exactly.
     *
     * @param  array<string, mixed>  $policy
     * @return array{thinking?: array<string, string>, effort?: string, max_tokens: int}
     */
    public function writerRequest(array $policy): array
    {
        $writer = $this->writerSettings($policy);
        if ($writer === null) {
            if (($policy['version'] ?? null) === EditorialCompositionPolicy::DEVELOPED_VERSION && ($policy['model'] ?? null) === 'claude-sonnet-5') {
                return ['thinking' => ['type' => 'disabled'], 'effort' => 'medium', 'max_tokens' => 12000];
            }

            return ['max_tokens' => 12000];
        }
        $request = ['max_tokens' => (int) $writer['max_tokens']];
        if (in_array($writer['thinking'], ['adaptive', 'disabled', 'between_tools'], true)) {
            $request['thinking'] = ['type' => $writer['thinking']];
        }
        if (is_string($writer['effort'] ?? null)) {
            $request['effort'] = $writer['effort'];
        }

        return $request;
    }

    /**
     * Explicit writer settings belong to the developed editorial writer, which introduced the
     * thinking and effort choice. Earlier writer versions keep their original request shape.
     *
     * @param  array<string, mixed>  $policy
     * @return array<string, mixed>|null
     */
    public function writerSettings(array $policy): ?array
    {
        return ($policy['version'] ?? null) === EditorialCompositionPolicy::DEVELOPED_VERSION && is_array($policy['writer'] ?? null)
            ? $policy['writer'] : null;
    }

    public function supportsForcedToolChoice(string $model): bool
    {
        return ! $this->modelHas($model, 'rejects_forced_tool_choice');
    }

    /**
     * The API may answer with a resolved or fallback model ID, so the returned ID is recorded for
     * audit rather than compared with the configured alias.
     */
    public static function validModel(mixed $model): bool
    {
        return is_string($model) && preg_match(self::MODEL_PATTERN, $model) === 1;
    }

    private function modelHas(string $model, string $capability): bool
    {
        return in_array($model, (array) config("anthropic.capabilities.{$capability}"), true);
    }
}
