<?php

namespace Tests\Feature;

use App\Domain\LocalContentResearch\BuildDestinationSourceResearchPrompt;
use App\Domain\LocalContentResearch\DestinationResearchCandidate;
use App\Domain\LocalContentResearch\DestinationResearchCandidateSet;
use App\Domain\LocalContentResearch\DestinationResearchDeferred;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\DestinationSourceDiscoveryFailed;
use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Infrastructure\Anthropic\BoundedAnthropicResponseStream;
use App\Models\Destination;
use Carbon\CarbonImmutable;
use GuzzleHttp\Psr7\Response;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use InvalidArgumentException;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\AnthropicResearchFixtures as Fixtures;
use Tests\TestCase;

class AnthropicDestinationResearchProviderTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        CarbonImmutable::setTestNow('2026-09-20T12:00:00Z');
        config(['destination_research.anthropic.api_key' => 'test-only-secret', 'destination_research.maintenance' => false,
            'destination_research.candidate_limit' => 3, 'destination_research.anthropic.model' => 'claude-sonnet-5']);
    }

    protected function tearDown(): void
    {
        CarbonImmutable::setTestNow();
        parent::tearDown();
    }

    private function request(string $scope = 'baseline', string $phase = 'primary', array $destination = []): DestinationResearchRequest
    {
        return new DestinationResearchRequest(new Destination($destination + [
            'name' => 'Mérida', 'city' => 'Mérida', 'region' => 'Yucatán', 'country' => 'Mexico',
            'country_code' => 'MX', 'location_type' => 'city', 'status' => 'active',
        ]), (string) Str::uuid(), $scope === 'baseline' ? 'initial' : 'recurring', $scope, $phase,
            $scope === 'baseline' ? null : CarbonImmutable::now()->subDays($phase === 'fallback' ? 7 : 3), CarbonImmutable::now());
    }

    private function discover(?array $response = null, ?DestinationResearchRequest $request = null): DestinationResearchCandidateSet
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response ?? Fixtures::response())]);

        return app(AnthropicDestinationResearchProvider::class)->handle($request ?? $this->request());
    }

    public function test_baseline_request_uses_persisted_geography_without_cutoff_or_internal_metadata(): void
    {
        $request = $this->request(destination: ['latitude' => '20.967', 'longitude' => '-89.623', 'metadata' => ['secret' => 'must-not-be-sent']]);
        $builder = app(BuildDestinationSourceResearchPrompt::class);
        $first = $builder->user($request, 3);
        $this->assertSame($first, $builder->user($request, 3));
        $context = json_decode($first, true);
        $this->assertSame('baseline', $context['research_scope']);
        $this->assertNull($context['window_start']);
        $this->assertSame('Yucatán', $context['destination']['region']);
        $this->assertSame(20.967, $context['destination']['latitude']);
        $this->assertStringContainsString('NO recency cutoff', $context['objective']);
        $this->assertStringNotContainsString('must-not-be-sent', $first);
        $this->assertStringNotContainsString($request->runToken, $first);
        $this->discover(request: $request);
        Http::assertSent(function ($http) use ($first) {
            $this->assertSame($first, $http['messages'][0]['content']);
            $this->assertSame('web_search_20250305', $http['tools'][0]['type']);
            $this->assertSame('web_fetch_20250910', $http['tools'][1]['type']);
            $this->assertSame('MX', $http['tools'][0]['user_location']['country']);

            return $http->url() === AnthropicDestinationResearchProvider::ENDPOINT;
        });
        Http::assertSentCount(1);
    }

    public function test_recent_and_fallback_requests_preserve_exact_boundaries_and_phase(): void
    {
        foreach (['primary', 'fallback'] as $phase) {
            $request = $this->request('recent_changes', $phase);
            $payload = json_decode(app(BuildDestinationSourceResearchPrompt::class)->user($request, 3), true);
            $this->assertSame($request->windowStartedAt->toIso8601String(), $payload['window_start']);
            $this->assertSame($request->windowEndedAt->toIso8601String(), $payload['window_end']);
            $this->assertSame($phase, $payload['phase']);
            $this->assertSame('recent_changes', $payload['research_scope']);
            $this->assertStringContainsString('Do not expand or replace the window', $payload['objective']);
        }
    }

    public function test_different_mexico_destinations_and_missing_optional_fields_are_data_driven(): void
    {
        $builder = app(BuildDestinationSourceResearchPrompt::class);
        foreach ([['name' => 'Tulum', 'region' => 'Quintana Roo'], ['name' => 'La Paz', 'region' => 'Baja California Sur']] as $place) {
            $request = $this->request(destination: $place + ['city' => null]);
            $context = $builder->context($request);
            $this->assertSame($place['name'], $context['name']);
            $this->assertSame($place['region'], $context['region']);
            $this->assertNull($context['city']);
            $this->assertArrayNotHasKey('latitude', $context);
        }
    }

    public function test_inactive_or_non_mexico_destination_does_not_call_provider(): void
    {
        Http::fake();
        $this->expectException(DestinationResearchDeferred::class);
        try {
            app(AnthropicDestinationResearchProvider::class)->handle($this->request(destination: ['country_code' => 'US']));
        } finally {
            Http::assertNothingSent();
        }
    }

    public function test_real_tool_url_and_title_are_retained_but_page_age_is_not_publication_or_verified_evidence(): void
    {
        $set = $this->discover();
        $this->assertCount(1, $set->candidates);
        $candidate = $set->candidates[0]->jsonSerialize();
        $this->assertSame('https://www.gob.mx/sectur', $candidate['source_url']);
        $this->assertSame('www.gob.mx', $candidate['site_name']);
        $this->assertSame('Tourism source fixture', $candidate['title']);
        $this->assertSame('anthropic', $candidate['provider']);
        $this->assertSame('srvtoolu_search_01:0', $candidate['source_reference']);
        $this->assertNull($candidate['published_at']);
        $this->assertSame('2026-09-19T00:00:00+00:00', $candidate['source_updated_at']);
        $this->assertSame('unverified', $candidate['verification_status']);
        $this->assertStringNotContainsString('encrypted_content', json_encode($set));
        $this->assertArrayNotHasKey('usableEvidenceCount', get_object_vars($set));
    }

    public function test_unknown_and_missing_dates_remain_unknown(): void
    {
        $one = Fixtures::source('https://example.com/one');
        unset($one['page_age']);
        $two = Fixtures::source('https://example.com/two');
        $two['page_age'] = 'yesterday';
        $three = Fixtures::source('https://example.com/three');
        $three['page_age'] = '2026-02-30';
        $set = $this->discover(Fixtures::response([$one, $two, $three]));
        $this->assertCount(3, $set->candidates);
        foreach ($set->candidates as $candidate) {
            $this->assertNull($candidate->publishedAt);
            $this->assertNull($candidate->sourceUpdatedAt);
        }
    }

    public function test_local_guide_selection_retains_later_searches_and_fetched_pages_within_the_same_limit(): void
    {
        $response = Fixtures::response(array_map(fn ($i) => Fixtures::source('https://news.example/item-'.$i), range(1, 10)));
        $response['content'][] = ['type' => 'server_tool_use', 'id' => 'srvtoolu_local', 'name' => 'web_search', 'input' => ['query' => 'local visitor sources']];
        $response['content'][] = ['type' => 'web_search_tool_result', 'tool_use_id' => 'srvtoolu_local',
            'content' => [Fixtures::source('https://tourism.example/museums'), Fixtures::source('https://tourism.example/food')]];
        $response['content'] = array_merge($response['content'], Fixtures::fetchBlocks());
        config(['local_guide.enabled' => true]);
        $set = $this->discover($response, $this->request('recent_changes'));
        $this->assertCount(3, $set->candidates);
        $this->assertSame(['https://www.gob.mx/sectur', 'https://news.example/item-1', 'https://tourism.example/museums'],
            array_map(fn ($candidate) => $candidate->sourceUrl->value, $set->candidates));
        $this->assertSame('web_fetch', $set->candidates[0]->sourceType);
        $context = json_decode(app(BuildDestinationSourceResearchPrompt::class)->user($this->request('recent_changes'), 3), true);
        $this->assertStringContainsString('FIRST TWO web_search', $context['objective']);
        $this->assertStringContainsString('Date-window restrictions still apply exactly', $context['objective']);
        config(['local_guide.enabled' => false]);
        $legacy = $this->discover($response);
        $this->assertSame('https://news.example/item-1', $legacy->candidates[0]->sourceUrl->value);
        $this->assertSame('https://news.example/item-3', $legacy->candidates[2]->sourceUrl->value);
    }

    public function test_fetch_provenance_and_bounded_extract_replace_same_url_search_candidate(): void
    {
        $response = Fixtures::response();
        $response['content'] = array_merge($response['content'], Fixtures::fetchBlocks());
        $set = $this->discover($response);
        $this->assertCount(1, $set->candidates);
        $candidate = $set->candidates[0];
        $this->assertSame('web_fetch', $candidate->sourceType);
        $this->assertSame('Fetched tourism source fixture', $candidate->title);
        $this->assertSame('2026-09-20T11:59:00+00:00', $candidate->fetchedAt->toIso8601String());
        $this->assertSame(500, mb_strlen($candidate->summary));
        $this->assertSame('extracted_text', $candidate->summaryOrigin);
        $this->assertSame('September 19, 2026', $candidate->sourceDateHint);
        $this->assertNull($candidate->publisher);
    }

    public function test_only_citations_matching_tool_sources_can_attach_provider_summary(): void
    {
        $response = Fixtures::response();
        $response['content'][] = ['type' => 'text', 'text' => 'Unverified short source-backed note.', 'citations' => [
            ['type' => 'web_search_result_location', 'url' => 'https://www.gob.mx/sectur'],
            ['type' => 'web_search_result_location', 'url' => 'https://invented.example.com/unsupported'],
        ]];
        $set = $this->discover($response);
        $this->assertCount(1, $set->candidates);
        $this->assertSame('Unverified short source-backed note.', $set->candidates[0]->summary);
        $this->assertSame('provider_cited_summary', $set->candidates[0]->summaryOrigin);
    }

    public function test_uncited_prose_and_model_generated_urls_do_not_become_candidates(): void
    {
        $response = Fixtures::response([]);
        $response['content'][] = ['type' => 'text', 'text' => '{"url":"https://invented.example.com","usableEvidenceCount":3}'];
        $set = $this->discover($response);
        $this->assertSame([], $set->candidates);
        $this->assertFalse($set->partial);
    }

    public static function unsafeUrls(): array
    {
        return array_map(fn ($url) => [$url], [
            'file:///etc/passwd', 'javascript:alert(1)', 'data:text/plain,abc', 'ftp://example.com/a',
            'http://localhost/a', 'http://localhost.example.local/a', 'http://127.0.0.1/a', 'http://10.1.1.1/',
            'http://169.254.169.254/latest/meta-data/', 'http://192.168.1.1/', 'http://172.16.1.1/',
            'http://[::1]/', 'http://[::ffff:127.0.0.1]/', 'http://2130706433/', 'http://0x7f000001/',
            'http://0177.0.0.1/', 'https://user:password@example.com/', 'https://example.com:8443/',
            'https://example.com./', 'https://example.com/%0d%0aHeader', 'https://example.com\\@localhost/',
            'https://metadata.google.internal/', 'https://singlelabel/', 'https://exa mple.com/',
            'https://example.com/?api_key=secret', 'https://example.com/?access_token=secret',
            'https://example.com/?%61pi_key=secret', 'https://example.com/?X-Amz-Signature=secret',
        ]);
    }

    #[DataProvider('unsafeUrls')]
    public function test_unsafe_source_urls_are_rejected(string $url): void
    {
        $this->expectException(InvalidArgumentException::class);
        new PublicWebSourceUrl($url);
    }

    public function test_safe_http_https_urls_preserve_path_query_and_source_reference(): void
    {
        $this->assertSame('https://example.com/Path?q=one%2Ftwo#section', (new PublicWebSourceUrl('https://EXAMPLE.com:443/Path?q=one%2Ftwo#section'))->value);
        $this->assertSame('http://example.com/page', (new PublicWebSourceUrl('http://example.com/page'))->value);
    }

    public function test_bad_individual_sources_are_discarded_without_fetching_them_locally(): void
    {
        $oversizedTitle = Fixtures::source('https://example.com/long');
        $oversizedTitle['title'] = str_repeat('x', 501);
        $set = $this->discover(Fixtures::response([Fixtures::source('http://127.0.0.1/'), $oversizedTitle, Fixtures::source()]));
        $this->assertCount(1, $set->candidates);
        $this->assertSame(2, $set->discardedCount);
        $this->assertTrue($set->partial);
        Http::assertSentCount(1);
        Http::assertSent(fn ($http) => $http->url() === AnthropicDestinationResearchProvider::ENDPOINT);
    }

    public function test_candidate_limit_caps_normalized_results(): void
    {
        $sources = array_map(fn ($i) => Fixtures::source('https://example.com/'.$i), range(1, 15));
        $set = $this->discover(Fixtures::response($sources));
        $this->assertCount(3, $set->candidates);
        $this->assertSame(12, $set->discardedCount);
        $this->assertTrue($set->partial);
    }

    public function test_extreme_source_lists_fail_closed(): void
    {
        $this->expectException(DestinationSourceDiscoveryFailed::class);
        $this->discover(Fixtures::response(array_fill(0, 201, Fixtures::source())));
    }

    public function test_no_valid_sources_cannot_be_treated_as_successful_empty_discovery(): void
    {
        $this->expectException(DestinationSourceDiscoveryFailed::class);
        $this->expectExceptionMessage('provider_unsafe_or_malformed_sources');
        $this->discover(Fixtures::response([Fixtures::source('javascript:alert(1)')]));
    }

    public function test_missing_credentials_and_maintenance_are_safe_deferrals_without_network(): void
    {
        Http::fake();
        foreach (['provider_unavailable' => ['destination_research.anthropic.api_key' => null],
            'provider_maintenance' => ['destination_research.maintenance' => true]] as $code => $settings) {
            config($settings);
            try {
                app(AnthropicDestinationResearchProvider::class)->handle($this->request());
                $this->fail('Expected safe provider deferral.');
            } catch (DestinationResearchDeferred $reason) {
                $this->assertSame($code, $reason->reasonCode);
            }
        }
        Http::assertNothingSent();
    }

    public static function deferredStatuses(): array
    {
        return [[429, 'provider_rate_limited', 120], [503, 'provider_upstream_unavailable', 3600],
            [529, 'provider_upstream_unavailable', 3600], [408, 'provider_timeout', 3600],
            [401, 'provider_authentication', 86400], [403, 'provider_authentication', 86400]];
    }

    #[DataProvider('deferredStatuses')]
    public function test_temporary_http_conditions_are_sanitized_deferred_and_never_retried_internally(int $status, string $code, int $delay): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(['error' => 'test-only-secret in provider body'], $status, ['Retry-After' => '120'])]);
        try {
            app(AnthropicDestinationResearchProvider::class)->handle($this->request());
            $this->fail('Expected deferral.');
        } catch (DestinationResearchDeferred $reason) {
            $this->assertSame($code, $reason->reasonCode);
            $this->assertSame($delay, $reason->retryAfterSeconds);
            $this->assertStringNotContainsString('test-only-secret', $reason->getMessage());
            $this->assertNull($reason->getPrevious());
        }
        Http::assertSentCount(1);
    }

    public function test_timeout_has_no_raw_exception_or_retry_loop(): void
    {
        $calls = 0;
        Http::fake(function () use (&$calls) {
            $calls++;
            throw new ConnectionException('timeout with test-only-secret');
        });
        try {
            app(AnthropicDestinationResearchProvider::class)->handle($this->request());
            $this->fail('Expected connection deferral.');
        } catch (DestinationResearchDeferred $reason) {
            $this->assertSame('provider_connection_unavailable', $reason->reasonCode);
            $this->assertNull($reason->getPrevious());
            $this->assertStringNotContainsString('test-only-secret', $reason->getMessage());
        }
        $this->assertSame(1, $calls);
    }

    public static function failedResponses(): array
    {
        $missingProvenance = Fixtures::response();
        $missingProvenance['content'][1]['tool_use_id'] = 'srvtoolu_not_called';

        return [[200, 'not-json', 'provider_malformed_response'], [200, ['content' => []], 'provider_malformed_response'],
            [200, $missingProvenance, 'provider_missing_provenance'], [400, ['error' => 'secret'], 'provider_request_rejected'],
            [302, '', 'provider_redirect_rejected']];
    }

    #[DataProvider('failedResponses')]
    public function test_malformed_or_rejected_responses_fail_without_following_redirects(int $status, mixed $body, string $code): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($body, $status, ['Location' => 'http://127.0.0.1/'])]);
        $this->expectException(DestinationSourceDiscoveryFailed::class);
        $this->expectExceptionMessage($code);
        try {
            app(AnthropicDestinationResearchProvider::class)->handle($this->request());
        } finally {
            Http::assertSentCount(1);
        }
    }

    public function test_http_200_tool_rate_limit_is_not_a_success_result(): void
    {
        $response = Fixtures::response();
        $response['content'][1]['content'] = ['type' => 'web_search_tool_result_error', 'error_code' => 'too_many_requests'];
        try {
            $this->discover($response);
            $this->fail('Expected tool rate limit.');
        } catch (DestinationResearchDeferred $reason) {
            $this->assertSame('provider_rate_limited', $reason->reasonCode);
        }
        Http::assertSentCount(1);
    }

    public function test_pause_turn_keeps_partial_sources_without_another_paid_call(): void
    {
        $response = Fixtures::response();
        $response['stop_reason'] = 'pause_turn';
        $set = $this->discover($response);
        $this->assertTrue($set->partial);
        $this->assertCount(1, $set->candidates);
        Http::assertSentCount(1);
    }

    public function test_network_configuration_is_clamped_and_response_stream_is_bounded(): void
    {
        config(['destination_research.anthropic.timeout' => 10000, 'destination_research.anthropic.connect_timeout' => 10000]);
        Http::fake(function ($request, $options) {
            $this->assertSame(90, $options['timeout']);
            $this->assertSame(10, $options['connect_timeout']);
            $this->assertFalse($options['allow_redirects']);
            $this->assertTrue($options['verify']);

            return Http::response(Fixtures::response());
        });
        app(AnthropicDestinationResearchProvider::class)->handle($this->request());
        $stream = new BoundedAnthropicResponseStream(10);
        $this->assertSame(10, $stream->write('0123456789'));
        $this->expectException(DestinationSourceDiscoveryFailed::class);
        $stream->write('x');
    }

    public function test_oversized_response_is_rejected_before_normalization(): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(str_repeat('x', AnthropicDestinationResearchProvider::MAX_RESPONSE_BYTES + 1))]);
        $this->expectException(DestinationSourceDiscoveryFailed::class);
        $this->expectExceptionMessage('provider_response_too_large');
        app(AnthropicDestinationResearchProvider::class)->handle($this->request());
    }

    public function test_content_length_guard_rejects_oversized_transfer(): void
    {
        Http::fake(function ($request, $options) {
            ($options['on_headers'])(new Response(200, ['Content-Length' => (string) (AnthropicDestinationResearchProvider::MAX_RESPONSE_BYTES + 1)]));
        });
        $this->expectException(DestinationSourceDiscoveryFailed::class);
        $this->expectExceptionMessage('provider_response_too_large');
        app(AnthropicDestinationResearchProvider::class)->handle($this->request());
    }

    public function test_candidate_dto_preserves_optional_publisher_and_rejects_unbounded_text(): void
    {
        $candidate = new DestinationResearchCandidate(new PublicWebSourceUrl('https://example.com/source'), 'anthropic', 'srvtoolu_example:0', 'web_search',
            'Source title', 'Source publisher', CarbonImmutable::now()->subDay(), null, null, CarbonImmutable::now(), null, null, null, 'Mexico');
        $this->assertSame('Source publisher', $candidate->jsonSerialize()['publisher']);
        $this->assertNotNull($candidate->jsonSerialize()['published_at']);
        $this->expectException(InvalidArgumentException::class);
        new DestinationResearchCandidate(new PublicWebSourceUrl('https://example.com/source'), 'anthropic', 'srvtoolu_example:0', 'web_search',
            str_repeat('x', 501), null, null, null, null, CarbonImmutable::now(), null, null, null, 'Mexico');
    }
}
