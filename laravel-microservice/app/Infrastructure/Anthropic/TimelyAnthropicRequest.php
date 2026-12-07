<?php

namespace App\Infrastructure\Anthropic;

use GuzzleHttp\Psr7\StreamWrapper;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Psr\Http\Message\ResponseInterface;
use RuntimeException;
use Throwable;

final class TimelyAnthropicRequest
{
    public function send(string $prompt, array $context, ?array $schema = null, array $tools = [], int $tokens = 4096): array
    {
        $key = config('destination_research.anthropic.api_key');
        $model = config('destination_research.anthropic.model');
        $workspace = config('destination_research.anthropic.workspace_id');
        if (DB::transactionLevel() !== 0 || config('destination_research.maintenance')
            || ! is_string($key) || $key === '' || preg_match('/[\x00-\x20\x7f]/', $key)
            || ! is_string($model) || ! preg_match('/^claude-[a-zA-Z0-9_.-]{1,80}$/D', $model)
            || ($workspace && (! is_string($workspace) || ! preg_match('/^wrkspc_[a-zA-Z0-9]{1,100}$/D', $workspace)))) {
            throw new RuntimeException('provider_unavailable');
        }
        $json = json_encode($context, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE);
        if (strlen($json) > 131072 || str_contains($json, $key)) {
            throw new RuntimeException('unsafe_input');
        }
        $sink = new BoundedAnthropicResponseStream(2097152);
        $resource = StreamWrapper::getResource($sink);
        $failure = 'timely_provider_unavailable';
        try {
            $headers = ['x-api-key' => $key, 'anthropic-version' => '2023-06-01'];
            if ($workspace) {
                $headers['anthropic-workspace-id'] = $workspace;
            }
            $body = ['model' => $model, 'max_tokens' => $tokens, 'system' => $prompt,
                'messages' => [['role' => 'user', 'content' => $json]]];
            if ($schema !== null) {
                $body['output_config'] = ['format' => ['type' => 'json_schema', 'schema' => $schema]];
            }
            if ($tools !== []) {
                $body['tools'] = $tools;
                // Models that reject a forced tool still receive only the search tool; discovery keeps only observed tool results.
                $body['tool_choice'] = app(AnthropicConfiguration::class)->supportsForcedToolChoice($model) ? ['type' => 'tool', 'name' => 'web_search'] : ['type' => 'auto'];
            }
            // Searched pages count as input tokens; reserve for every allowed search result.
            $estimate = AnthropicSpendBudget::estimate($tokens, $prompt.$json) + ($tools !== [] ? 20000 : 0);
            try {
                $response = app(AnthropicSpendBudget::class)->send('timely', $model, $estimate, fn () => Http::acceptJson()->asJson()->withHeaders($headers)->connectTimeout(5)->timeout(75)
                    ->withOptions(['allow_redirects' => false, 'verify' => true, 'sink' => $resource,
                        'on_headers' => static function (ResponseInterface $response): void {
                            if ((int) $response->getHeaderLine('Content-Length') > 2097152) {
                                throw new RuntimeException('response_too_large');
                            }
                        }])->post(AnthropicDestinationResearchProvider::ENDPOINT, $body));
            } catch (AnthropicBudgetExhausted) {
                // Reported exactly like a provider 429 so the task is deferred, not failed as a source problem.
                $failure = 'timely_provider_http_429';
                throw new RuntimeException;
            }
            $raw = $response->body();
            if ($response->status() !== 200) {
                $failure = 'timely_provider_http_'.$response->status();
                throw new RuntimeException;
            }
            if (strlen($raw) > 2097152 || str_contains($raw, $key)) {
                throw new RuntimeException('provider_unavailable');
            }
            $message = json_decode($raw, true, 32, JSON_THROW_ON_ERROR);
            if (($message['type'] ?? null) !== 'message' || ($message['role'] ?? null) !== 'assistant' || ! AnthropicConfiguration::validModel($message['model'] ?? null)) {
                throw new RuntimeException('invalid_provider_message');
            }
            if ($schema !== null) {
                return json_decode(StructuredAnthropicMessage::text($message), true, 24, JSON_THROW_ON_ERROR);
            }
            // Discovery consumes complete server-tool results only, never assistant prose.
            // A truncated closing summary does not invalidate those observed URLs.
            $stops = $tools !== [] ? ['end_turn', 'pause_turn', 'max_tokens'] : ['end_turn', 'pause_turn'];
            if (! in_array($message['stop_reason'] ?? null, $stops, true)) {
                $failure = 'incomplete_discovery';
                throw new RuntimeException('incomplete_discovery');
            }

            return $message;
        } catch (Throwable) {
            // Never retain provider bodies, keys or transport exceptions.
            throw new RuntimeException($failure);
        } finally {
            if (is_resource($resource)) {
                fclose($resource);
            }
            $sink->close();
        }
    }
}
