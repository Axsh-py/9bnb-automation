<?php

namespace Tests\Feature;

use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Domain\ResearchEvidence\LocalEvidenceContract;
use App\Domain\ResearchEvidence\LocalEvidencePage;
use App\Domain\ResearchEvidence\ResearchSourceContent;
use App\Infrastructure\Anthropic\AnthropicLocalEvidenceExtractor;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Http;
use Tests\Support\LocalGuideFixtures;
use Tests\TestCase;

class LocalEvidenceProviderTest extends TestCase
{
    use LocalGuideFixtures;

    private function source(?CarbonImmutable $at = null, string $status = 'fetched'): ResearchSourceContent
    {
        return new ResearchSourceContent(new PublicWebSourceUrl('https://puebla.gob.mx/visitor-guide'), 'anthropic_web_fetch',
            "Location: Puebla, Puebla, Mexico\nPatio Restaurant in Puebla serves regional dishes in its dining room.", 'Puebla visitor guide', $at ?? CarbonImmutable::now(), $status);
    }

    private function response(array $data): array
    {
        if (isset($data['items'])) {
            $chunks = LocalEvidencePage::chunks($this->source()->text);
            foreach ($data['items'] as &$item) {
                $item['geography_chunk_id'] = array_search($item['geography_excerpt'], $chunks, true);
                $item['excerpt_chunk_ids'] = array_map(fn ($quote) => array_search($quote, $chunks, true), $item['excerpts']);
                unset($item['geography_excerpt'], $item['excerpts']);
            }
        }

        return ['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn', 'model' => 'claude-sonnet-5',
            'content' => [['type' => 'text', 'text' => json_encode($data)]]];
    }

    private function runExtraction(): array
    {
        config(['destination_research.anthropic.api_key' => 'local-fixture-key', 'destination_research.maintenance' => false,
            'destination_research.anthropic.model' => 'claude-sonnet-5']);

        return app(AnthropicLocalEvidenceExtractor::class)->handle($this->source(), ['city' => 'Puebla', 'country' => 'Mexico', 'region' => null]);
    }

    public function test_only_exact_fetched_excerpts_and_independently_supported_items_are_accepted(): void
    {
        $item = $this->localItem(['description' => 'Patio Restaurant in Puebla serves regional dishes in its dining room.']);
        Http::fakeSequence()->push($this->response(['items' => [$item]]))->push($this->response(['supported' => [true]]));
        $result = $this->runExtraction();
        $this->assertSame('completed', $result['status']);
        $this->assertSame([$item], $result['items']);
        Http::assertSentCount(2);
        Http::assertSent(function ($request) {
            $this->assertArrayNotHasKey('tools', $request->data());
            $input = json_decode($request['messages'][0]['content'], true);
            $this->assertSame('https://puebla.gob.mx/visitor-guide', $input['source_url']);
            $this->assertNull($input['destination']['region']);

            return $request['system'] === AnthropicLocalEvidenceExtractor::VERIFY_PROMPT;
        });
    }

    public function test_independent_rejection_omits_unverified_venue(): void
    {
        Http::fakeSequence()->push($this->response(['items' => [$this->localItem()]]))->push($this->response(['supported' => [false]]));
        $this->assertSame([], $this->runExtraction()['items']);
        Http::assertSentCount(2);
    }

    public function test_fabricated_url_or_excerpt_fails_closed_before_independent_verification(): void
    {
        Http::fakeSequence()->push($this->response(['items' => [$this->localItem(['source_url' => 'https://invented.example.com/'])]]))
            ->push($this->response(['items' => [$this->localItem(['excerpts' => ['This sentence is not in the fetched page.']])]]));
        $this->assertSame('unavailable', $this->runExtraction()['status']);
        $this->assertSame('unavailable', $this->runExtraction()['status']);
        Http::assertSentCount(2);
    }

    public function test_stale_and_dead_sources_are_not_sent_for_enrichment(): void
    {
        Http::fake();
        $extractor = app(AnthropicLocalEvidenceExtractor::class);
        $this->assertSame('ineligible', $extractor->handle($this->source(CarbonImmutable::now()->subDays(8)), [])['status']);
        $this->assertSame('ineligible', $extractor->handle($this->source(status: 'unavailable'), [])['status']);
        Http::assertNothingSent();
    }

    public function test_private_and_credential_bearing_urls_are_rejected(): void
    {
        foreach (['http://localhost/a', 'http://127.0.0.1/', 'https://internal.local/a', 'https://site.com/?token=secret', 'javascript:alert(1)'] as $url) {
            try {
                new PublicWebSourceUrl($url);
                $this->fail('Unsafe URL accepted.');
            } catch (\InvalidArgumentException) {
                $this->addToAssertionCount(1);
            }
        }
    }

    public function test_expired_worker_budget_omits_optional_enrichment_without_provider_calls(): void
    {
        Http::fake();
        config(['destination_research.anthropic.api_key' => 'local-fixture-key']);
        $result = app(AnthropicLocalEvidenceExtractor::class)->handle($this->source(), [], microtime(true) - 1);
        $this->assertSame('unavailable', $result['status']);
        $this->assertSame([], $result['items']);
        Http::assertNothingSent();
    }

    public function test_server_copies_original_markdown_fragments_without_allowing_model_links(): void
    {
        $page = "Location: Puebla, Puebla, Mexico\n[Patio Restaurant](https://restaurant.example/menu) serves regional dishes.";
        $chunks = LocalEvidencePage::chunks($page);
        $item = $this->localItem();
        unset($item['geography_excerpt'], $item['excerpts']);
        $item['geography_chunk_id'] = 0;
        $item['excerpt_chunk_ids'] = [1];
        $bound = LocalEvidencePage::bind(['items' => [$item]], $chunks);
        $this->assertSame([$chunks[1]], $bound['items'][0]['excerpts']);
        $this->assertStringContainsString($bound['items'][0]['excerpts'][0], $page);
        $source = new ResearchSourceContent(new PublicWebSourceUrl('https://puebla.gob.mx/guide'), 'anthropic_web_fetch', $page, 'Visitor guide', CarbonImmutable::now());
        $this->assertCount(1, app(LocalEvidenceContract::class)->validate($bound, $source));
        $item['excerpt_chunk_ids'] = [999];
        $this->expectException(\InvalidArgumentException::class);
        LocalEvidencePage::bind(['items' => [$item]], $chunks);
    }
}
