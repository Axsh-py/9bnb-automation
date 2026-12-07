<?php

namespace App\Infrastructure\Anthropic;

use Carbon\CarbonImmutable;
use Closure;
use Illuminate\Database\QueryException;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\DB;
use Throwable;

/**
 * Shared daily call and token budget for every paid Anthropic request.
 *
 * Each call reserves one call plus its worst-case tokens with a single conditional UPDATE, so
 * concurrent workers and retries can never exceed the limits together. Settling releases the
 * reservation and records the tokens the provider actually reported.
 */
class AnthropicSpendBudget
{
    /**
     * Send one paid request inside the budget.
     *
     * @param  Closure(): Response  $send
     *
     * @throws AnthropicBudgetExhausted when the day's budget cannot cover the request
     */
    public function send(string $route, string $model, int $estimatedTokens, Closure $send): Response
    {
        $reservation = $this->reserve($route, $model, $estimatedTokens);
        $response = null;
        try {
            return $response = $send();
        } finally {
            $this->settle($reservation, $response);
        }
    }

    /**
     * @throws AnthropicBudgetExhausted
     */
    public function reserve(string $route, string $model, int $estimatedTokens): AnthropicSpendReservation
    {
        $now = CarbonImmutable::now('UTC');
        $day = $now->toDateString();
        $tokens = max(1, $estimatedTokens);
        try {
            DB::table('provider_usage_days')->insertOrIgnore(['day' => $day, 'updated_at' => $now]);
            $reserved = DB::table('provider_usage_days')->where('day', $day)
                ->where('calls', '<', max(0, (int) config('anthropic.daily_budget.calls')))
                ->whereRaw('used_tokens + reserved_tokens + ? <= ?', [$tokens, max(0, (int) config('anthropic.daily_budget.tokens'))])
                ->update(['calls' => DB::raw('calls + 1'), 'reserved_tokens' => DB::raw('reserved_tokens + '.$tokens), 'updated_at' => $now]);
        } catch (QueryException) {
            // Fail closed: no paid call is made while the budget cannot be recorded (for example a pending migration).
            throw new AnthropicBudgetExhausted(3600);
        }
        if ($reserved !== 1) {
            throw new AnthropicBudgetExhausted(max(60, (int) $now->diffInSeconds($now->addDay()->startOfDay(), true)));
        }

        return new AnthropicSpendReservation($day, $route, $model, $tokens);
    }

    public function settle(AnthropicSpendReservation $reservation, ?Response $response): void
    {
        $message = null;
        try {
            // Callers read the body after settling, so it is only inspected when it can be rewound for them.
            $body = $response?->toPsrResponse()->getBody();
            if ($body !== null && $body->isSeekable()) {
                $message = json_decode((string) $body, true, 32);
                $body->rewind();
            }
        } catch (Throwable) {
            // An unparseable body still settles the reservation; its tokens are unknown.
        }
        $usage = is_array($message['usage'] ?? null) ? $message['usage'] : [];
        $count = static fn (string $key): int => is_int($usage[$key] ?? null) && $usage[$key] >= 0 ? $usage[$key] : 0;
        $input = $count('input_tokens') + $count('cache_creation_input_tokens') + $count('cache_read_input_tokens');
        $output = $count('output_tokens');
        $now = CarbonImmutable::now('UTC');
        DB::table('provider_usage_days')->where('day', $reservation->day)->update([
            'reserved_tokens' => DB::raw('CASE WHEN reserved_tokens >= '.$reservation->tokens.' THEN reserved_tokens - '.$reservation->tokens.' ELSE 0 END'),
            'used_tokens' => DB::raw('used_tokens + '.($input + $output)),
            'updated_at' => $now,
        ]);
        $returned = $message['model'] ?? null;
        DB::table('provider_calls')->insert([
            'day' => $reservation->day,
            'route' => $reservation->route,
            'configured_model' => substr($reservation->model, 0, 100),
            'response_model' => AnthropicConfiguration::validModel($returned) ? $returned : null,
            'http_status' => $response?->status(),
            'reserved_tokens' => $reservation->tokens,
            'input_tokens' => $usage === [] ? null : $input,
            'output_tokens' => $usage === [] ? null : $output,
            'created_at' => $now,
        ]);
    }

    /**
     * Worst-case tokens for one request: the full output allowance plus a conservative input estimate.
     */
    public static function estimate(int $maxTokens, string $input): int
    {
        return $maxTokens + intdiv(strlen($input), 3) + 1000;
    }
}
