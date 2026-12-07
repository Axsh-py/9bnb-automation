<?php

namespace App\Infrastructure\Anthropic;

use App\Domain\ContentGeneration\LocalGuideSemanticPolicy;
use App\Domain\ContentGeneration\ParseSemanticVerdict;
use App\Domain\ContentGeneration\SemanticGroundingPolicy;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use GuzzleHttp\Psr7\StreamWrapper;
use Illuminate\Http\Client\Pool;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Psr\Http\Message\ResponseInterface;
use Throwable;

final class AnthropicSemanticGroundingVerifier implements SemanticGroundingVerifier
{
    /** A unit the provider could not check yet (rate limit, outage or spent budget). It never passes. */
    public const DEFERRED = ['verdict' => 'unavailable', 'category' => 'semantic_deferred', 'spans' => []];

    public function verify(array $units, array $policy): array
    {
        $unavailable = ['verdict' => 'unavailable', 'category' => 'semantic_unavailable', 'spans' => []];
        $results = array_fill(0, count($units), $unavailable);
        $key = config('destination_research.anthropic.api_key');
        $workspace = config('destination_research.anthropic.workspace_id');
        $prompt = ($policy['version'] ?? '') === LocalGuideSemanticPolicy::VERSION ? LocalGuideSemanticPolicy::prompt() : SemanticGroundingPolicy::PROMPT;
        if (DB::transactionLevel() !== 0 || config('destination_research.maintenance') || ! is_string($key) || $key === '' || preg_match('/[\x00-\x20\x7f]/', $key)
            || ! in_array($policy['version'] ?? '', [SemanticGroundingPolicy::VERSION, LocalGuideSemanticPolicy::VERSION], true) || ($policy['prompt_hash'] ?? '') !== hash('sha256', $prompt)
            || ($policy['provider'] ?? '') !== 'anthropic' || ! preg_match('/^claude-[a-zA-Z0-9_.-]{1,80}$/D', $policy['model'] ?? '')
            || count($units) < 1 || count($units) > 52
            || ($workspace !== null && $workspace !== '' && (! is_string($workspace) || ! preg_match('/^wrkspc_[a-zA-Z0-9]{1,100}$/D', $workspace)))) {
            return $results;
        }
        $deadline = microtime(true) + 120;
        $concurrency = max(1, min(8, (int) config('anthropic.grounding.concurrency', 3)));
        $retries = max(0, min(3, (int) config('anthropic.grounding.rate_limit_retries', 2)));
        $budget = app(AnthropicSpendBudget::class);
        $pending = $units;
        for ($round = 0; $pending !== [] && $round <= $retries; $round++) {
            $deferred = [];
            foreach (array_chunk($pending, $concurrency, true) as $chunk) {
                $remaining = (int) floor($deadline - microtime(true));
                if ($remaining < 2) {
                    break 2;
                }
                $resources = $reservations = [];
                try {
                    $responses = Http::pool(function (Pool $pool) use ($chunk, $key, $workspace, $policy, $prompt, $remaining, $budget, &$resources, &$reservations, &$deferred, &$results) {
                        foreach ($chunk as $index => $unit) {
                            // Deliberately omit all other paragraphs, titles, metadata and uncited facts.
                            $data = json_encode(['text' => $unit['text'], 'cited_sources' => $unit['cited_sources']], JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE);
                            if (strlen($data) > 131072 || str_contains($data, $key) || preg_match('/sk-ant-|api[_ -]?key/i', $data)) {
                                continue;
                            }
                            try {
                                $reservations[$index] = $budget->reserve('grounding', $policy['model'], AnthropicSpendBudget::estimate(2048, $prompt.$data));
                            } catch (AnthropicBudgetExhausted) {
                                $results[$index] = self::DEFERRED;

                                continue;
                            }
                            $sink = new BoundedContentGenerationResponseStream(32768);
                            $resource = StreamWrapper::getResource($sink);
                            $resources[] = [$resource, $sink];
                            $headers = ['x-api-key' => $key, 'anthropic-version' => '2023-06-01'];
                            if (is_string($workspace) && $workspace !== '') {
                                $headers['anthropic-workspace-id'] = $workspace;
                            }
                            $pool->as((string) $index)->acceptJson()->asJson()->withHeaders($headers)->connectTimeout(5)->timeout(min(40, $remaining))
                                ->withOptions(['allow_redirects' => false, 'verify' => true, 'sink' => $resource, 'on_headers' => static function (ResponseInterface $r) {
                                    if ((int) $r->getHeaderLine('Content-Length') > 32768) {
                                        throw new \UnexpectedValueException('Semantic response exceeds limit.');
                                    }
                                }])->post(AnthropicDestinationResearchProvider::ENDPOINT, [
                                    'model' => $policy['model'], 'max_tokens' => 2048, 'system' => $prompt,
                                    'messages' => [['role' => 'user', 'content' => $data]],
                                    'output_config' => ['format' => ['type' => 'json_schema', 'schema' => self::schema()]],
                                ]);
                        }
                    }, concurrency: $concurrency);
                    foreach ($chunk as $index => $unit) {
                        if (! isset($reservations[$index])) {
                            continue;
                        }
                        $response = $responses[$index] ?? null;
                        $budget->settle($reservations[$index], $response instanceof Response ? $response : null);
                        try {
                            if ($response instanceof Response && ($response->status() === 429 || $response->status() === 529 || $response->serverError())) {
                                // A provider throttle or outage says nothing about the paragraph; check it again later.
                                $results[$index] = self::DEFERRED;
                                $deferred[$index] = $unit;

                                continue;
                            }
                            if (! $response instanceof Response || $response->status() !== 200) {
                                continue;
                            }
                            $body = $response->body();
                            if (strlen($body) > 32768 || str_contains($body, $key)) {
                                continue;
                            }
                            $message = json_decode($body, true, 24, JSON_THROW_ON_ERROR);
                            if (! AnthropicConfiguration::validModel($message['model'] ?? null)) {
                                throw new \UnexpectedValueException;
                            }
                            $results[$index] = (new ParseSemanticVerdict)->handle(StructuredAnthropicMessage::text($message), $unit['text']);
                        } catch (Throwable) {
                            $results[$index] = ['verdict' => 'unavailable', 'category' => 'semantic_malformed', 'spans' => []];
                        }
                    }
                } catch (Throwable) {
                    // All outstanding units retain a safe fail-closed result. Never log transport bodies.
                } finally {
                    foreach ($resources as [$resource, $sink]) {
                        if (is_resource($resource)) {
                            fclose($resource);
                        }
                        $sink->close();
                    }
                }
            }
            $pending = $deferred;
            $wait = max(1, min((int) config('anthropic.grounding.rate_limit_wait_seconds', 20), (int) floor($deadline - microtime(true)) - 45));
            if ($pending !== [] && $round < $retries && $wait >= 1 && $deadline - microtime(true) > 45) {
                sleep($wait);
            }
        }

        return $results;
    }

    public static function schema(): array
    {
        return ['type' => 'object', 'additionalProperties' => false, 'required' => ['supported', 'unsupported'], 'properties' => [
            'supported' => ['type' => 'boolean'], 'unsupported' => ['type' => 'array', 'items' => [
                'type' => 'object', 'additionalProperties' => false, 'required' => ['span', 'category'],
                'properties' => ['span' => ['type' => 'string'], 'category' => ['type' => 'string', 'enum' => SemanticGroundingPolicy::CATEGORIES]],
            ]],
        ]];
    }
}
