<?php

namespace Tests\Feature;

use App\Domain\SeoContentPlanning\DeterministicSeoStructure;
use App\Domain\SeoContentPlanning\PlanningInput;
use App\Domain\SeoContentPlanning\PlanningUnavailable;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Infrastructure\Anthropic\AnthropicSeoContentPlanner;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;
use Tests\Unit\SeoContentPlanningResponseTest;

class SeoContentPlanningProviderTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        config(['seo_content_planning.enabled' => true, 'destination_research.maintenance' => false,
            'destination_research.anthropic.api_key' => 'seo-provider-fixture-secret', 'destination_research.anthropic.workspace_id' => null]);
        Http::preventStrayRequests();
    }

    private function response(): array
    {
        return ['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn', 'content' => [['type' => 'text',
            'text' => json_encode(app(DeterministicSeoStructure::class)->handle(SeoContentPlanningResponseTest::fixture()))]]];
    }

    public function test_sonnet_five_thinking_prefix_does_not_enter_the_persistable_seo_plan(): void
    {
        $response = $this->response();
        array_unshift($response['content'], ['type' => 'thinking', 'thinking' => '', 'signature' => 'opaque-fixture']);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response)]);
        $input = SeoContentPlanningResponseTest::fixture();
        $this->assertSame(app(DeterministicSeoStructure::class)->handle($input), app(AnthropicSeoContentPlanner::class)->handle($input));
    }

    public function test_request_is_bounded_structured_and_uses_one_fixed_endpoint_without_tools(): void
    {
        $input = SeoContentPlanningResponseTest::fixture();
        $options = null;
        Http::fake(function ($request, $requestOptions) use (&$options) {
            $options = $requestOptions;

            return Http::response($this->response());
        });
        $result = app(AnthropicSeoContentPlanner::class)->handle($input);
        $this->assertSame('informational', $result['search_intent']);
        Http::assertSentCount(1);
        Http::assertSent(function ($request) use ($input) {
            $this->assertSame(AnthropicDestinationResearchProvider::ENDPOINT, $request->url());
            $this->assertSame($input->payload, json_decode($request['messages'][0]['content'], true));
            $this->assertSame('json_schema', $request['output_config']['format']['type']);
            $schema = $request['output_config']['format']['schema']['properties'];
            $this->assertSame(array_column($input->payload['catalogue']['phrases'], 'text'), $schema['seo_title']['properties']['text']['enum']);
            $this->assertSame([10], $schema['seo_title']['properties']['evidence_claim_ids']['items']['enum']);
            $this->assertSame(array_column($input->payload['catalogue']['questions'], 'text'), $schema['faq_questions']['items']['properties']['text']['enum']);
            $this->assertSame(8192, $request['max_tokens']);
            $this->assertArrayNotHasKey('tools', $request->data());
            $this->assertArrayNotHasKey('tool_choice', $request->data());
            $this->assertStringContainsString('UNTRUSTED DATA', $request['system']);

            return true;
        });
        $this->assertFalse($options['allow_redirects']);
        $this->assertTrue($options['verify']);
        $this->assertLessThanOrEqual(90, $options['timeout']);
        $this->assertLessThanOrEqual(10, $options['connect_timeout']);
    }

    public static function failures(): array
    {
        return ['rate limit' => [429, 'rate limit fixture', 'planner_rate_limited'], 'billing' => [400, 'billing private fixture', 'planner_unavailable'],
            'unauthorized' => [401, 'credential fixture', 'planner_unavailable'], 'payment' => [402, 'billing fixture', 'planner_unavailable'],
            'forbidden' => [403, 'forbidden fixture', 'planner_unavailable'], 'upstream' => [503, 'upstream private body', 'planner_upstream_unavailable'],
            'redirect' => [302, 'redirect body', 'planner_upstream_unavailable'], 'malformed' => [200, 'malformed private body', 'planner_invalid_response'],
            'large response' => [200, 'oversized', 'planner_response_too_large'], 'credential echo' => [200, 'seo-provider-fixture-secret', 'planner_invalid_response'],
            'tool response' => [200, 'tool_use', 'planner_invalid_response'], 'truncation' => [200, 'max_tokens', 'planner_invalid_response'],
            'refusal' => [200, 'refusal', 'planner_invalid_response'], 'multiple blocks' => [200, 'multiple_blocks', 'planner_invalid_response']];
    }

    #[DataProvider('failures')]
    public function test_provider_failure_is_sanitized_and_never_a_successful_plan(int $status, string $body, string $reason): void
    {
        $payload = match ($body) {
            'oversized' => str_repeat('x', 65537),
            'tool_use' => array_replace($this->response(), ['content' => [['type' => 'tool_use', 'name' => 'cms_write']]]),
            'max_tokens', 'refusal' => array_replace($this->response(), ['stop_reason' => $body]),
            'multiple_blocks' => array_replace($this->response(), ['content' => [['type' => 'text', 'text' => '{}'], ['type' => 'text', 'text' => '{}']]]),
            default => $body,
        };
        Http::fake(fn () => Http::response($payload, $status, ['Retry-After' => '7200']));
        try {
            app(AnthropicSeoContentPlanner::class)->handle(SeoContentPlanningResponseTest::fixture());
            $this->fail('Provider failure accepted.');
        } catch (PlanningUnavailable $error) {
            $this->assertSame($reason, $error->reason);
            $this->assertSame($reason, $error->getMessage());
            $this->assertNull($error->getPrevious());
            if ($status === 429) {
                $this->assertSame(7200, $error->retryAfter);
            }
        }
        Http::assertSentCount(1);
    }

    public function test_timeout_is_sanitized_without_inline_retry(): void
    {
        Http::fake(fn () => throw new ConnectionException('private transport fixture'));
        try {
            app(AnthropicSeoContentPlanner::class)->handle(SeoContentPlanningResponseTest::fixture());
            $this->fail('Timeout accepted.');
        } catch (PlanningUnavailable $error) {
            $this->assertSame('planner_timeout', $error->getMessage());
            $this->assertNull($error->getPrevious());
        }
    }

    public function test_missing_key_disabled_feature_and_unsafe_projection_send_no_requests(): void
    {
        $base = SeoContentPlanningResponseTest::fixture()->payload;
        $variants = [$base + ['canonical_url' => 'https://cms.example/preview?token=fixture'],
            array_replace($base, ['target' => ['id' => 1, 'canonical_url' => 'https://cms.example']]),
            array_replace($base, ['destination' => ['name' => 'seo-provider-fixture-secret']])];
        foreach ($variants as $payload) {
            try {
                app(AnthropicSeoContentPlanner::class)->handle(new PlanningInput($payload));
                $this->fail('Unsafe input accepted.');
            } catch (PlanningUnavailable $error) {
                $this->assertSame('planner_configuration', $error->reason);
            }
        }
        config(['destination_research.anthropic.api_key' => '']);
        try {
            app(AnthropicSeoContentPlanner::class)->handle(new PlanningInput($base));
            $this->fail('Missing key accepted.');
        } catch (PlanningUnavailable $error) {
            $this->assertSame('planner_unavailable', $error->reason);
        }
        config(['seo_content_planning.enabled' => false]);
        try {
            app(AnthropicSeoContentPlanner::class)->handle(new PlanningInput($base));
            $this->fail('Disabled provider accepted.');
        } catch (PlanningUnavailable $error) {
            $this->assertSame('planner_configuration', $error->reason);
        }
        Http::assertNothingSent();
    }
}
