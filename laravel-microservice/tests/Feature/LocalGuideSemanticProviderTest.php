<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\LocalGuideSemanticPolicy;
use App\Infrastructure\Anthropic\AnthropicSemanticGroundingVerifier;
use Illuminate\Support\Facades\Http;
use Tests\Support\LocalGuideSemanticCases;
use Tests\TestCase;

class LocalGuideSemanticProviderTest extends TestCase
{
    public function test_every_local_statement_uses_only_its_cited_sources_and_strict_verdict(): void
    {
        config(['destination_research.anthropic.api_key' => 'fixture-local-key', 'destination_research.maintenance' => false]);
        $cases = array_values(LocalGuideSemanticCases::all());
        $units = array_map(fn ($case) => ['text' => $case[0], 'cited_sources' => $case[1]], $cases);
        Http::fake(function ($request) use ($units, $cases) {
            $this->assertSame(LocalGuideSemanticPolicy::prompt(), $request['system']);
            $this->assertArrayNotHasKey('tools', $request->data());
            $unit = json_decode($request['messages'][0]['content'], true);
            $index = array_search($unit, $units, true);
            $this->assertNotFalse($index);
            $verdict = ['supported' => $cases[$index][2], 'unsupported' => $cases[$index][2] ? [] : [['span' => $unit['text'], 'category' => 'insufficient_evidence']]];

            return Http::response(['type' => 'message', 'role' => 'assistant', 'model' => 'claude-sonnet-5', 'stop_reason' => 'end_turn',
                'content' => [['type' => 'text', 'text' => json_encode($verdict)]]]);
        });
        $results = app(AnthropicSemanticGroundingVerifier::class)->verify($units, LocalGuideSemanticPolicy::definition('claude-sonnet-5'));
        foreach ($cases as $i => $case) {
            $this->assertSame($case[2] ? 'passed' : 'rejected', $results[$i]['verdict']);
        }
        Http::assertSentCount(count($cases));
    }
}
