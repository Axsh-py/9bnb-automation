<?php

namespace App\Infrastructure\Anthropic;

use App\Domain\LocalContentResearch\BuildDestinationSourceResearchPrompt;
use App\Domain\LocalContentResearch\DestinationResearchCandidateSet;
use App\Domain\LocalContentResearch\DestinationResearchDeferred;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\DestinationSourceDiscoveryFailed;
use App\Domain\LocalContentResearch\SearchDestinationWebSources;
use GuzzleHttp\Psr7\StreamWrapper;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use JsonException;
use Psr\Http\Message\ResponseInterface;
use Throwable;

final class AnthropicDestinationResearchProvider implements SearchDestinationWebSources
{
    public const ENDPOINT = 'https://api.anthropic.com/v1/messages';

    public const MAX_RESPONSE_BYTES = 2097152;

    public function __construct(private BuildDestinationSourceResearchPrompt $prompt, private ParseAnthropicSourceCandidates $parser) {}

    public function handle(DestinationResearchRequest $request): DestinationResearchCandidateSet
    {
        if (config('destination_research.maintenance')) {
            throw new DestinationResearchDeferred('provider_maintenance');
        }
        $key = config('destination_research.anthropic.api_key');
        if (! is_string($key) || trim($key) === '') {
            throw new DestinationResearchDeferred('provider_unavailable');
        }
        $model = config('destination_research.anthropic.model');
        $workspace = config('destination_research.anthropic.workspace_id');
        if (! is_string($model) || ! preg_match('/^claude-[a-zA-Z0-9_.-]{1,80}$/D', $model)
            || preg_match('/[\x00-\x20\x7f]/', $key)
            || ($workspace !== null && $workspace !== '' && (! is_string($workspace) || ! preg_match('/^wrkspc_[a-zA-Z0-9]{1,100}$/D', $workspace)))) {
            throw new DestinationResearchDeferred('provider_configuration', 86400);
        }
        $limit = max(1, min(DestinationResearchCandidateSet::MAX_CANDIDATES, (int) config('destination_research.candidate_limit')));
        $payload = [
            'model' => $model, 'max_tokens' => 4096,
            'system' => $this->prompt->system(),
            'messages' => [['role' => 'user', 'content' => $this->prompt->user($request, $limit)]],
            // Documented basic server tools: no code execution, client tools or automatic continuation.
            'tools' => [
                ['type' => 'web_search_20250305', 'name' => 'web_search',
                    'max_uses' => max(1, min(5, (int) config('destination_research.anthropic.search_limit'))),
                    'user_location' => array_filter(['type' => 'approximate', 'country' => $request->destination->country_code,
                        'city' => $request->destination->city, 'region' => $request->destination->region], fn ($value) => $value !== null && $value !== '')],
                ['type' => 'web_fetch_20250910', 'name' => 'web_fetch',
                    'max_uses' => max(1, min(3, (int) config('destination_research.anthropic.fetch_limit'))),
                    'max_content_tokens' => 4000, 'citations' => ['enabled' => true]],
            ],
        ];
        $sink = new BoundedAnthropicResponseStream(self::MAX_RESPONSE_BYTES);
        $sinkResource = StreamWrapper::getResource($sink);
        try {
            $headers = ['x-api-key' => $key, 'anthropic-version' => '2023-06-01'];
            if (is_string($workspace) && $workspace !== '') {
                $headers['anthropic-workspace-id'] = $workspace;
            }
            // Searched and fetched pages count as input tokens, so the estimate includes every allowed fetch.
            $estimate = AnthropicSpendBudget::estimate(4096, $payload['messages'][0]['content']) + 4000 * 3 + 8000;
            $response = app(AnthropicSpendBudget::class)->send('research', $model, $estimate, fn () => Http::acceptJson()->asJson()->withHeaders($headers)
                ->connectTimeout(max(1, min(10, (int) config('destination_research.anthropic.connect_timeout'))))
                ->timeout(max(1, min(90, (int) config('destination_research.anthropic.timeout'))))
                ->withOptions([
                    'allow_redirects' => false, 'verify' => true, 'sink' => $sinkResource,
                    'on_headers' => static function (ResponseInterface $response): void {
                        if ((int) $response->getHeaderLine('Content-Length') > self::MAX_RESPONSE_BYTES) {
                            throw new DestinationSourceDiscoveryFailed('provider_response_too_large');
                        }
                    },
                ])->post(self::ENDPOINT, $payload));
            // Intentionally no Http::retry, SDK retries, redirects, or follow-up paid calls.
            if ($response->status() === 429) {
                $retryAfter = $response->header('Retry-After');
                $delay = is_string($retryAfter) && preg_match('/^\d{1,9}$/D', $retryAfter)
                    ? max(60, min(86400, (int) $retryAfter)) : 3600;
                throw new DestinationResearchDeferred('provider_rate_limited', $delay);
            }
            if (in_array($response->status(), [401, 403], true)) {
                throw new DestinationResearchDeferred('provider_authentication', 86400);
            }
            if ($response->status() === 408) {
                throw new DestinationResearchDeferred('provider_timeout');
            }
            if ($response->serverError()) {
                throw new DestinationResearchDeferred('provider_upstream_unavailable');
            }
            if ($response->redirect()) {
                throw new DestinationSourceDiscoveryFailed('provider_redirect_rejected');
            }
            if ($response->status() !== 200) {
                throw new DestinationSourceDiscoveryFailed('provider_request_rejected');
            }
            $body = $response->body();
            if (strlen($body) > self::MAX_RESPONSE_BYTES) {
                throw new DestinationSourceDiscoveryFailed('provider_response_too_large');
            }
            $data = json_decode($body, true, 32, JSON_THROW_ON_ERROR);
            if (! is_array($data)) {
                throw new DestinationSourceDiscoveryFailed('provider_malformed_response');
            }
            // An unexpected credential echo must never enter normalized/persisted candidates.
            if (str_contains(json_encode($data, JSON_THROW_ON_ERROR), $key)) {
                throw new DestinationSourceDiscoveryFailed('provider_sensitive_response');
            }

            return $this->parser->handle($data, $request, $limit);
        } catch (ConnectionException) {
            throw new DestinationResearchDeferred('provider_connection_unavailable');
        } catch (AnthropicBudgetExhausted $exhausted) {
            throw new DestinationResearchDeferred('provider_rate_limited', $exhausted->retryAfter);
        } catch (JsonException) {
            throw new DestinationSourceDiscoveryFailed('provider_malformed_response');
        } catch (DestinationResearchDeferred|DestinationSourceDiscoveryFailed $reason) {
            throw $reason;
        } catch (Throwable) {
            // Guzzle exceptions may contain auth headers/body: never retain or chain them.
            throw new DestinationSourceDiscoveryFailed('provider_transport_failed');
        } finally {
            if (is_resource($sinkResource)) {
                fclose($sinkResource);
            }
            $sink->close();
        }
    }
}
