<?php

namespace Tests\Feature;

use App\Domain\ResearchEvidence\EvidenceAssessmentUnavailable;
use App\Infrastructure\Anthropic\AnthropicVerifiedEvidenceClassifier;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;
use Tests\Unit\EvidenceAssessmentResponseTest;

class ResearchEvidenceAssessmentProviderTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        config(['destination_research.anthropic.api_key' => 'bounded-assessor-secret', 'destination_research.maintenance' => false,
            'destination_research.assessment.provider' => 'anthropic', 'destination_research.assessment.model' => 'claude-test-model']);
    }

    public function test_request_contains_only_bounded_verified_input_schema_and_no_tools(): void
    {
        Http::fake(['*' => Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
            'content' => [['type' => 'text', 'text' => json_encode(['decisions' => EvidenceAssessmentResponseTest::validRows()])]]])]);
        $input = EvidenceAssessmentResponseTest::input();
        $result = app(AnthropicVerifiedEvidenceClassifier::class)->handle($input);
        $this->assertSame('claude-test-model', $result->model);
        $this->assertSame('anthropic', $result->provider);
        Http::assertSent(function ($request) use ($input) {
            $this->assertArrayNotHasKey('tools', $request->data());
            $this->assertArrayNotHasKey('tool_choice', $request->data());
            $this->assertSame($input->json(), $request['messages'][0]['content']);
            $this->assertStringContainsString('UNTRUSTED DATA', $request['system']);
            $this->assertStringContainsString('Do not browse', $request['system']);
            $this->assertSame('json_schema', $request['output_config']['format']['type']);
            $this->assertFalse($request['output_config']['format']['schema']['additionalProperties']);
            $this->assertSame('https://api.anthropic.com/v1/messages', $request->url());

            return true;
        });
        Http::assertSentCount(1);
    }

    public static function failures(): iterable
    {
        yield '429' => [429, [], 'assessor_rate_limited'];
        yield 'billing or invalid request' => [400, [], 'assessor_request_unavailable'];
        yield 'unauthorized' => [401, [], 'assessor_request_unavailable'];
        yield 'provider unavailable' => [503, [], 'assessor_upstream_unavailable'];
        yield 'redirect rejected' => [302, [], 'assessor_upstream_unavailable'];
        yield 'malformed JSON' => [200, '{', 'assessor_invalid_response'];
        yield 'oversized response' => [200, str_repeat('x', AnthropicVerifiedEvidenceClassifier::MAX_RESPONSE_BYTES + 1), 'assessor_response_too_large'];
        yield 'secret echo' => [200, 'bounded-assessor-secret', 'assessor_invalid_response'];
        foreach (['max_tokens', 'refusal', 'tool_use'] as $stop) {
            yield $stop => [200, ['type' => 'message', 'role' => 'assistant', 'stop_reason' => $stop,
                'content' => [['type' => 'text', 'text' => '{}']]], 'assessor_invalid_response'];
        }
        yield 'tool result rejected' => [200, ['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
            'content' => [['type' => 'server_tool_use', 'name' => 'web_search']]], 'assessor_invalid_response'];
    }

    public function test_sonnet_five_thinking_prefix_preserves_exact_evidence_decisions(): void
    {
        Http::fake(['*' => Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
            'content' => [['type' => 'thinking', 'thinking' => '', 'signature' => 'opaque-fixture'],
                ['type' => 'text', 'text' => json_encode(['decisions' => EvidenceAssessmentResponseTest::validRows()])]]])]);
        $result = app(AnthropicVerifiedEvidenceClassifier::class)->handle(EvidenceAssessmentResponseTest::input());
        $this->assertSame([
            11 => ['evidence_claim_id' => 11, 'classification' => 'semantic_repeat', 'matched_prior_claim_id' => 111,
                'decision_method' => 'model_assisted', 'reason_code' => 'semantic_prior_match'],
            22 => ['evidence_claim_id' => 22, 'classification' => 'new_nonmeaningful', 'matched_prior_claim_id' => null,
                'decision_method' => 'model_assisted', 'reason_code' => 'new_low_materiality'],
        ], $result->decisions);
    }

    #[DataProvider('failures')]
    public function test_provider_failures_have_bounded_safe_retry_codes(int $status, array|string $body, string $reason): void
    {
        Http::fake(['*' => Http::response($body, $status, ['Retry-After' => '900000000'])]);
        try {
            app(AnthropicVerifiedEvidenceClassifier::class)->handle(EvidenceAssessmentResponseTest::input());
            $this->fail('Provider failure was accepted.');
        } catch (EvidenceAssessmentUnavailable $error) {
            $this->assertSame($reason, $error->reason);
            $this->assertLessThanOrEqual(86400, $error->retryAfter);
            $this->assertNull($error->getPrevious());
            $this->assertStringNotContainsString('bounded-assessor-secret', $error->getMessage());
        }
    }

    public function test_connection_timeout_is_retryable_without_raw_error_details(): void
    {
        Http::fake(fn () => throw new ConnectionException('sensitive transport details'));
        try {
            app(AnthropicVerifiedEvidenceClassifier::class)->handle(EvidenceAssessmentResponseTest::input());
            $this->fail('Timeout accepted.');
        } catch (EvidenceAssessmentUnavailable $error) {
            $this->assertSame('assessor_timeout', $error->reason);
            $this->assertNull($error->getPrevious());
        }
    }
}
