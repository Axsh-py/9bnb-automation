<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\SemanticGroundingPolicy;
use App\Infrastructure\Anthropic\AnthropicBudgetExhausted;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Infrastructure\Anthropic\AnthropicSemanticGroundingVerifier;
use App\Infrastructure\Anthropic\AnthropicSpendBudget;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Symfony\Component\Process\Process;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ProviderSpendBudgetTest extends TestCase
{
    use UsesResearchTestSchema {
        setUp as createResearchSchema;
    }

    protected function setUp(): void
    {
        $this->createResearchSchema();
        // This test exercises the real database-backed budget, not the pass-through test double.
        $this->app->instance(AnthropicSpendBudget::class, new AnthropicSpendBudget);
        config(['anthropic.daily_budget.calls' => 3, 'anthropic.daily_budget.tokens' => 100000]);
    }

    public function test_call_limit_is_shared_and_exhaustion_defers_until_the_next_utc_day(): void
    {
        $budget = app(AnthropicSpendBudget::class);
        for ($i = 0; $i < 3; $i++) {
            $budget->reserve('writer', 'claude-sonnet-5', 1000);
        }

        try {
            $budget->reserve('grounding', 'claude-sonnet-5', 1000);
            $this->fail('A fourth call was allowed past the shared daily limit.');
        } catch (AnthropicBudgetExhausted $exhausted) {
            $this->assertGreaterThanOrEqual(60, $exhausted->retryAfter);
            $this->assertLessThanOrEqual(86400, $exhausted->retryAfter);
        }
        $this->assertSame(3, (int) DB::table('provider_usage_days')->value('calls'));
    }

    public function test_token_limit_counts_outstanding_reservations_and_settling_records_actual_usage(): void
    {
        config(['anthropic.daily_budget.calls' => 100, 'anthropic.daily_budget.tokens' => 10000]);
        $budget = app(AnthropicSpendBudget::class);
        $first = $budget->reserve('writer', 'claude-sonnet-5', 6000);

        try {
            $budget->reserve('writer', 'claude-sonnet-5', 6000);
            $this->fail('Outstanding reservations were ignored.');
        } catch (AnthropicBudgetExhausted) {
            // Expected: 6000 reserved + 6000 requested exceeds 10000.
        }
        Http::fake(['*' => Http::response(['model' => 'claude-sonnet-5-20260115', 'usage' => ['input_tokens' => 900, 'output_tokens' => 300, 'cache_read_input_tokens' => 100]])]);
        $budget->settle($first, Http::post('https://example.test'));

        $day = DB::table('provider_usage_days')->sole();
        $this->assertSame(0, (int) $day->reserved_tokens);
        $this->assertSame(1300, (int) $day->used_tokens);
        $call = DB::table('provider_calls')->sole();
        $this->assertSame('claude-sonnet-5', $call->configured_model);
        $this->assertSame('claude-sonnet-5-20260115', $call->response_model);
        $this->assertSame(1000, (int) $call->input_tokens);
        $this->assertSame(300, (int) $call->output_tokens);
        // With the reservation released, the next request fits again.
        $budget->reserve('writer', 'claude-sonnet-5', 6000);
    }

    public function test_call_ledger_is_append_only(): void
    {
        Http::fake(['*' => Http::response(['usage' => ['input_tokens' => 1, 'output_tokens' => 1]])]);
        $budget = app(AnthropicSpendBudget::class);
        $budget->settle($budget->reserve('fetch', 'claude-sonnet-5', 10), Http::post('https://example.test'));

        $this->expectException(QueryException::class);
        DB::table('provider_calls')->update(['output_tokens' => 0]);
    }

    public function test_concurrent_workers_never_exceed_the_shared_call_limit(): void
    {
        $command = [PHP_BINARY, base_path('tests/Support/spend_budget_worker.php'), $this->researchSchema, '15', '1000000', '10'];
        $workers = [];
        for ($i = 0; $i < 4; $i++) {
            $workers[$i] = new Process($command, base_path(), timeout: 120);
            $workers[$i]->start();
        }
        $reserved = 0;
        foreach ($workers as $worker) {
            $worker->wait();
            $this->assertTrue($worker->isSuccessful(), $worker->getErrorOutput());
            $reserved += (int) trim($worker->getOutput());
        }

        $this->assertSame(15, $reserved);
        $this->assertSame(15, (int) DB::table('provider_usage_days')->value('calls'));
    }

    public function test_throttled_paragraphs_are_rechecked_alone_and_never_pass_unchecked(): void
    {
        config(['destination_research.anthropic.api_key' => 'budget-test-key', 'destination_research.maintenance' => false,
            'anthropic.daily_budget.calls' => 100, 'anthropic.grounding.concurrency' => 2, 'anthropic.grounding.rate_limit_wait_seconds' => 1]);
        $units = [['text' => 'First paragraph.', 'cited_sources' => []], ['text' => 'Second paragraph.', 'cited_sources' => []]];
        $passed = ['type' => 'message', 'role' => 'assistant', 'model' => 'claude-sonnet-5', 'stop_reason' => 'end_turn',
            'content' => [['type' => 'text', 'text' => json_encode(['supported' => true, 'unsupported' => []])]],
            'usage' => ['input_tokens' => 10, 'output_tokens' => 5]];
        Http::fakeSequence(AnthropicDestinationResearchProvider::ENDPOINT)
            ->push($passed)->push(['type' => 'error'], 429)
            ->push($passed);

        $results = app(AnthropicSemanticGroundingVerifier::class)->verify($units, SemanticGroundingPolicy::definition('claude-sonnet-5'));

        $this->assertSame(['passed', 'passed'], array_column($results, 'verdict'));
        // Two first-round calls plus one recheck of only the throttled paragraph.
        Http::assertSentCount(3);
        $this->assertSame(3, DB::table('provider_calls')->count());
    }

    public function test_paragraph_still_throttled_after_bounded_rechecks_is_deferred_not_passed(): void
    {
        config(['destination_research.anthropic.api_key' => 'budget-test-key', 'destination_research.maintenance' => false,
            'anthropic.daily_budget.calls' => 100, 'anthropic.grounding.rate_limit_retries' => 1, 'anthropic.grounding.rate_limit_wait_seconds' => 1]);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(['type' => 'error'], 429)]);

        $results = app(AnthropicSemanticGroundingVerifier::class)->verify([['text' => 'Only paragraph.', 'cited_sources' => []]], SemanticGroundingPolicy::definition('claude-sonnet-5'));

        $this->assertSame([AnthropicSemanticGroundingVerifier::DEFERRED], $results);
        Http::assertSentCount(2);
    }
}
