<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\SemanticGroundingPolicy;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Infrastructure\Anthropic\AnthropicSemanticGroundingVerifier;
use Illuminate\Support\Facades\Http;
use Tests\Support\SemanticGroundingCases;
use Tests\TestCase;

class SemanticGroundingProviderTest extends TestCase
{
    public function test_scoped_requests_and_machine_verdicts_for_regression_corpus(): void
    {
        config(['destination_research.anthropic.api_key' => 'fixture-key', 'destination_research.maintenance' => false]);
        $policy = SemanticGroundingPolicy::definition('claude-sonnet-5');
        $cases = SemanticGroundingCases::all();
        $units = array_map(fn ($c) => ['text' => $c[0], 'cited_sources' => $c[1]], array_values($cases));
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function ($request) use ($units, $cases) {
            $this->assertArrayNotHasKey('tools', $request->data());
            $this->assertSame(SemanticGroundingPolicy::PROMPT, $request['system']);
            $input = json_decode($request['messages'][0]['content'], true);
            $index = array_search($input, $units, true);
            $this->assertNotFalse($index, 'Each request contains exactly one unit and only its sources.');
            $pass = array_values($cases)[$index][2];
            $verdict = ['supported' => $pass, 'unsupported' => $pass ? [] : [['span' => $input['text'], 'category' => 'insufficient_evidence']]];

            return Http::response(['type' => 'message', 'role' => 'assistant', 'model' => 'claude-sonnet-5', 'stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => json_encode($verdict)]]]);
        }]);
        $results = app(AnthropicSemanticGroundingVerifier::class)->verify($units, $policy);
        foreach (array_values($cases) as $i => $case) {
            $this->assertSame($case[2] ? 'passed' : 'rejected', $results[$i]['verdict']);
        }
        Http::assertSentCount(count($cases));
    }

    public function test_provider_failure_and_malformed_outputs_are_safe_and_closed(): void
    {
        config(['destination_research.anthropic.api_key' => 'fixture-key', 'destination_research.maintenance' => false]);
        Http::fakeSequence()->push(['provider_error' => 'private upstream detail'], 503)
            ->push(['type' => 'message', 'role' => 'assistant', 'model' => 'claude-sonnet-5', 'stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => '{"supported":true,"unsupported":[],"reason":"secret"}']]])
            ->push(['type' => 'message', 'role' => 'assistant', 'model' => 'wrong-model', 'stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => '{"supported":true,"unsupported":[]}']]])
            ->push(['type' => 'message', 'role' => 'assistant', 'model' => 'claude-sonnet-5', 'stop_reason' => 'max_tokens', 'content' => [['type' => 'text', 'text' => '{"supported":true,"unsupported":[]}']]]);
        $results = app(AnthropicSemanticGroundingVerifier::class)->verify(array_fill(0, 4, ['text' => 'The property has three bedrooms.', 'cited_sources' => [['kind' => 'property_fact', 'reference' => 'bedrooms', 'value' => '3']]]), SemanticGroundingPolicy::definition('claude-sonnet-5'));
        foreach ($results as $result) {
            $this->assertSame('unavailable', $result['verdict']);
            $this->assertSame([], $result['spans']);
        }
        $this->assertStringNotContainsString('private upstream', json_encode($results));
        $this->assertStringNotContainsString('secret', json_encode($results));
    }
}
