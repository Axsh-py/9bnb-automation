<?php

namespace Tests\Feature;

use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Domain\ResearchEvidence\EvidenceVerificationUnavailable;
use App\Domain\ResearchEvidence\ResearchSourceContent;
use App\Domain\ResearchEvidence\ResolveResearchSourceContent;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Infrastructure\Anthropic\AnthropicResearchSourceFetcher;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Http;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\EvidenceVerificationFixtures;
use Tests\TestCase;

class AnthropicResearchSourceFetcherTest extends TestCase
{
    use EvidenceVerificationFixtures;

    protected function setUp(): void
    {
        parent::setUp();
        CarbonImmutable::setTestNow(CarbonImmutable::parse('2026-09-20T12:00:00Z'));
        config(['destination_research.anthropic.api_key' => 'evidence-test-secret', 'destination_research.maintenance' => false]);
    }

    protected function tearDown(): void
    {
        CarbonImmutable::setTestNow();
        parent::tearDown();
    }

    private function fetch(): ResearchSourceContent
    {
        return app(AnthropicResearchSourceFetcher::class)->handle(new PublicWebSourceUrl('https://puebla.gob.mx/news/0'));
    }

    public function test_fetch_uses_only_fixed_provider_endpoint_and_one_bounded_server_tool(): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse())]);
        $result = $this->fetch();
        $this->assertSame($this->sourceText(), $result->text);
        $this->assertSame('anthropic_web_fetch', $result->representation);
        Http::assertSent(fn ($request) => $request->url() === AnthropicDestinationResearchProvider::ENDPOINT
            && count($request['tools']) === 1 && $request['tools'][0]['max_uses'] === 1
            && $request['tools'][0]['type'] === 'web_fetch_20260309' && $request['tools'][0]['use_cache'] === false
            && ! isset($request['tool_choice'])
            && $request['tools'][0]['allowed_domains'] === ['puebla.gob.mx']
            && $request['tools'][0]['max_content_tokens'] === 4000);
        Http::assertSentCount(1);
    }

    public function test_provider_code_execution_blocks_are_ignored_and_never_become_source_text(): void
    {
        $response = $this->fetchedResponse();
        array_unshift($response['content'], ['type' => 'server_tool_use', 'id' => 'srvtoolu_code', 'name' => 'code_execution', 'input' => ['code' => 'print(1)']]);
        $response['content'][] = ['type' => 'code_execution_tool_result', 'tool_use_id' => 'srvtoolu_code',
            'content' => ['type' => 'code_execution_result', 'stdout' => 'Filtered provider output.', 'stderr' => '', 'return_code' => 0]];
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response)]);

        $source = $this->fetch();

        $this->assertSame($this->sourceText(), $source->text);
        $this->assertStringNotContainsString('Filtered provider output', $source->text);
    }

    public function test_complete_fetch_with_many_assistant_text_blocks_retains_only_exact_tool_page(): void
    {
        $response = $this->fetchedResponse();
        $response['content'] = array_merge($response['content'], array_fill(0, 31, ['type' => 'text', 'text' => 'Untrusted assistant narration.']));
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response)]);
        $source = $this->fetch();
        $this->assertSame($this->sourceText(), $source->text);
        $this->assertStringNotContainsString('Untrusted assistant', $source->text);
    }

    public function test_excessive_response_blocks_remain_bounded(): void
    {
        $response = $this->fetchedResponse();
        $response['content'] = array_merge($response['content'], array_fill(0, 101, ['type' => 'text', 'text' => 'Ignored']));
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response)]);
        $this->expectException(EvidenceVerificationUnavailable::class);
        $this->fetch();
    }

    public static function temporaryStatuses(): array
    {
        return [[429, 'provider_rate_limited', 3600], [503, 'provider_upstream_unavailable', 900],
            [408, 'provider_upstream_unavailable', 900], [400, 'provider_request_unavailable', 86400],
            [401, 'provider_request_unavailable', 86400], [302, 'provider_upstream_unavailable', 900]];
    }

    #[DataProvider('temporaryStatuses')]
    public function test_temporary_failures_never_become_rejected_evidence_or_leak_provider_body(int $status, string $reason, int $delay): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response('authorization: secret internal body', $status)]);
        try {
            $this->fetch();
            $this->fail('Expected temporary failure.');
        } catch (EvidenceVerificationUnavailable $error) {
            $this->assertSame($reason, $error->reason);
            $this->assertSame($delay, $error->retryAfter);
            $this->assertNull($error->getPrevious());
            $this->assertStringNotContainsString('secret', $error->getMessage());
        }
        Http::assertSentCount(1);
    }

    public function test_timeout_is_retryable_and_no_transport_exception_is_chained(): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::failedConnection()]);
        try {
            $this->fetch();
            $this->fail('Expected timeout.');
        } catch (EvidenceVerificationUnavailable $error) {
            $this->assertSame('provider_timeout', $error->reason);
            $this->assertNull($error->getPrevious());
        }
    }

    public function test_retry_after_is_clamped_without_inline_retries(): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response('', 429, ['Retry-After' => '999999999'])]);
        try {
            $this->fetch();
            $this->fail('Expected rate limit.');
        } catch (EvidenceVerificationUnavailable $error) {
            $this->assertSame(86400, $error->retryAfter);
        }
        Http::assertSentCount(1);
    }

    public static function malformedResponses(): array
    {
        return [['wrong_result_url'], ['wrong_call_url'], ['missing_tool'], ['mismatched_tool'],
            ['key_echo'], ['oversize_content'], ['future_fetch'], ['invalid_json'], ['partial_response']];
    }

    #[DataProvider('malformedResponses')]
    public function test_untrusted_or_unproven_provider_content_cannot_become_source_evidence(string $case): void
    {
        $response = $this->fetchedResponse();
        switch ($case) {
            case 'wrong_result_url':
                $response['content'][1]['content']['url'] = 'http://127.0.0.1/admin';
                break;
            case 'wrong_call_url':
                $response['content'][0]['input']['url'] = 'https://elsewhere.example/page';
                break;
            case 'missing_tool':
                array_shift($response['content']);
                break;
            case 'mismatched_tool':
                $response['content'][1]['tool_use_id'] = 'srvtoolu_other';
                break;
            case 'key_echo':
                $response['content'][1]['content']['content']['source']['data'] = 'evidence-test-secret';
                break;
            case 'oversize_content':
                $response['content'][1]['content']['content']['source']['data'] = str_repeat('a', 65537);
                break;
            case 'future_fetch':
                $response['content'][1]['content']['retrieved_at'] = '2027-01-01T00:00:00Z';
                break;
            case 'invalid_json':
                $response = 'not JSON';
                break;
            case 'partial_response':
                $response['stop_reason'] = 'max_tokens';
                break;
        }
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response)]);
        $this->expectException(EvidenceVerificationUnavailable::class);
        $this->fetch();
    }

    public function test_tool_http_fetch_error_remains_temporary_but_unsupported_pdf_is_auditable_rejection(): void
    {
        $response = $this->fetchedResponse();
        $response['content'][1]['content'] = ['type' => 'web_fetch_tool_result_error', 'error_code' => 'url_not_accessible'];
        $sequence = Http::fakeSequence()->push($response);
        try {
            $this->fetch();
            $this->fail('Fetch failure must remain temporary.');
        } catch (EvidenceVerificationUnavailable $error) {
            $this->assertSame('source_fetch_unavailable', $error->reason);
        }
        $response = $this->fetchedResponse();
        $response['content'][1]['content']['content']['source'] = ['type' => 'base64', 'media_type' => 'application/pdf', 'data' => 'unused'];
        $sequence->push($response);
        $this->assertSame('unsupported_source', $this->fetch()->rejectionReason);
    }

    public function test_malformed_tool_call_the_provider_refused_is_temporary_not_a_crash(): void
    {
        // Observed live: the model wrapped the URL as {"params":{"url":...}} and the tool fetched nothing.
        $response = $this->fetchedResponse();
        $response['content'][0]['input'] = ['params' => ['url' => 'https://puebla.gob.mx/news/0']];
        $response['content'][1]['content'] = ['type' => 'web_fetch_tool_result_error', 'error_code' => 'invalid_tool_input'];
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response)]);
        try {
            $this->fetch();
            $this->fail('A refused tool call must remain temporary.');
        } catch (EvidenceVerificationUnavailable $error) {
            $this->assertSame('source_fetch_unavailable', $error->reason);
        }
    }

    public function test_successful_fetch_without_the_exact_requested_url_is_still_unproven(): void
    {
        $response = $this->fetchedResponse();
        $response['content'][0]['input'] = ['params' => ['url' => 'https://puebla.gob.mx/news/0']];
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response)]);
        try {
            $this->fetch();
            $this->fail('A fetch without the exact requested URL must not become source evidence.');
        } catch (EvidenceVerificationUnavailable $error) {
            $this->assertSame('provider_missing_provenance', $error->reason);
        }
    }

    public function test_structurally_valid_persisted_web_fetch_extract_is_used_without_a_paid_call(): void
    {
        $candidate = ['source_url' => 'https://puebla.gob.mx/news/0', 'provider' => 'anthropic', 'source_type' => 'web_fetch',
            'source_reference' => 'srvtoolu_original:0', 'summary_origin' => 'extracted_text',
            'summary' => $this->sourceText(), 'title' => 'Original source',
            'fetched_at' => CarbonImmutable::now()->toIso8601String(), 'discovered_at' => CarbonImmutable::now()->toIso8601String()];
        $result = app(ResolveResearchSourceContent::class)->handle($candidate);
        $this->assertSame('persisted_web_fetch_extract', $result->representation);
        $this->assertSame($this->sourceText(), $result->text);
        Http::assertNothingSent();
    }

    public function test_provider_generated_summary_and_invalid_extract_provenance_require_actual_fetch(): void
    {
        foreach (['provider_cited_summary', 'extracted_text'] as $origin) {
            Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse())]);
            $result = app(ResolveResearchSourceContent::class)->handle([
                'source_url' => 'https://puebla.gob.mx/news/0', 'provider' => 'anthropic', 'source_type' => 'web_search',
                'source_reference' => 'srvtoolu_search:0', 'summary_origin' => $origin, 'summary' => 'Unsupported model assertion.',
                'published_at' => '2026-09-19', 'source_date_hint' => 'yesterday', 'geography_context' => 'Puebla']);
            $this->assertSame($this->sourceText(), $result->text);
            Http::assertSentCount(1);
        }
    }
}
