<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\PersistContentDraft;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RemediateSemanticGrounding;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\ContentGeneration\VerifyContentGrounding;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Models\ContentDraft;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class SemanticGroundingTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    private function owned(): array
    {
        $destination = $this->finalizedResearch(0)->destination_id;
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full', 'content_generation.policy.enabled' => true,
            'content_generation.policy.create_locale' => 'en', 'content_generation.policy.limits.min_words' => 40,
            'property_ingestion.source_system' => '9bnb_main_website', 'destination_research.maintenance' => false, 'destination_research.anthropic.api_key' => 'fixture-key']);
        app(RecordContentGenerationPolicy::class)->handle(config('content_generation.policy'));
        $text = 'Casa Patio is a house in Puebla, Mexico, with three bedrooms, two bathrooms and a capacity of six guests. The kitchen includes an oven, a stove, a refrigerator, a kettle, a coffee maker and dishes. The patio has a dining table and chairs. There is a washing machine and a dedicated workspace. The description identifies a country house with a separate dining room, a living room, tiled floors and a covered terrace. The listed outdoor features include a garden, outdoor furniture and a barbecue. The bedrooms contain beds and wardrobes, and the bathrooms have showers and mirrors.';
        $p = app(StorePropertySnapshot::class)->handle(['source_system' => '9bnb_main_website', 'source_property_id' => 'semantic-test',
            'title' => 'Casa Patio', 'description' => $text, 'property_type' => 'House', 'listing_type' => 'dual', 'property_status' => 'listed',
            'bedrooms' => 3, 'bathrooms' => 2, 'guest_capacity' => 6, 'city' => 'Puebla', 'region' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'amenities' => ['Kitchen', 'Dedicated workspace']], $destination);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($p->id, 'en', $this->researchNow);
        $e = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $owned = app(EvaluateContentGeneration::class)->begin($e->id, $e->ownership_token, $this->researchNow);
        $response = ['title' => 'Casa Patio property details', 'excerpt' => 'A country house with a kitchen, patio and covered terrace.', 'sections' => [
            ['heading' => 'Property details', 'paragraphs' => [['text' => $text, 'property_fact_paths' => ['description'], 'evidence_claim_ids' => []]]],
        ]];

        return [$owned, $response];
    }

    public function test_valid_but_insufficient_citation_is_rejected_before_draft_persistence(): void
    {
        [$owned,$response] = $this->owned();
        $response['sections'][0]['paragraphs'][0]['text'] .= ' This makes the home ideal for families.';
        $response['sections'][0]['paragraphs'][0]['property_fact_paths'] = ['description', 'bedrooms'];
        $this->mock(GenerateContentDraft::class)->shouldReceive('handle')->once()->andReturn($response);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function ($request) {
            $unit = json_decode($request['messages'][0]['content'], true);
            $bad = str_contains($unit['text'], 'ideal for families');
            if ($bad) {
                $this->assertSame(['bedrooms', 'description'], array_column($unit['cited_sources'], 'reference'));
                $this->assertStringNotContainsString('Dedicated workspace', json_encode($unit));
            }
            $verdict = ['supported' => ! $bad, 'unsupported' => $bad ? [['span' => 'ideal for families', 'category' => 'unsupported_suitability']] : []];

            return Http::response(['type' => 'message', 'role' => 'assistant', 'model' => 'claude-sonnet-5', 'stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => json_encode($verdict)]]]);
        }]);
        try {
            app(EvaluateContentGeneration::class)->execute($owned);
            $this->fail('Unsupported draft persisted.');
        } catch (ContentGenerationUnavailable $e) {
            $this->assertSame('semantic_unsupported', $e->validationRule);
        }
        $this->assertSame(0, ContentDraft::count());
        $this->assertSame('rejected', DB::table('content_semantic_decisions')->sole()->verdict);
        $candidate = DB::table('content_semantic_candidates')->sole();
        $this->assertSame($owned->inputHash, $candidate->input_hash);
        $this->assertNotEmpty($candidate->scoped_input_hash);
        $this->assertStringNotContainsString('reasoning', $candidate->scoped_units);
    }

    public function test_unavailable_verifier_cannot_persist_and_defers_without_recording_a_verdict(): void
    {
        [$owned,$response] = $this->owned();
        $this->mock(GenerateContentDraft::class)->shouldReceive('handle')->once()->andReturn($response);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(['error' => 'secret provider detail'], 503)]);
        try {
            app(EvaluateContentGeneration::class)->execute($owned);
            $this->fail('Unavailable verifier was accepted.');
        } catch (ContentGenerationUnavailable $e) {
            // A provider outage is deferred work, never a recorded verdict about the article.
            $this->assertSame('generator_rate_limited', $e->reason);
            $this->assertStringNotContainsString('secret', $e->getMessage());
        }
        $this->assertSame(0, ContentDraft::count());
        $this->assertSame(0, DB::table('content_semantic_decisions')->count());
    }

    public function test_malformed_verifier_reply_is_recorded_as_unavailable_and_cannot_persist(): void
    {
        [$owned,$response] = $this->owned();
        $this->mock(GenerateContentDraft::class)->shouldReceive('handle')->once()->andReturn($response);
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(['type' => 'message', 'role' => 'assistant', 'model' => 'claude-sonnet-5',
            'stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => 'secret provider detail']]])]);
        try {
            app(EvaluateContentGeneration::class)->execute($owned);
            $this->fail('Unavailable verifier was accepted.');
        } catch (ContentGenerationUnavailable $e) {
            $this->assertSame('semantic_unavailable', $e->validationRule);
        }
        $this->assertSame(0, ContentDraft::count());
        $this->assertSame('unavailable', DB::table('content_semantic_decisions')->sole()->verdict);
        $this->assertStringNotContainsString('secret', json_encode(DB::table('content_semantic_decisions')->get()));
    }

    public function test_database_binds_semantic_pass_to_exact_text_and_citations_and_audit_is_immutable(): void
    {
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        [$owned,$response] = $this->owned();
        app(VerifyContentGrounding::class)->generation($owned, $response);
        $candidate = DB::table('content_semantic_candidates')->sole();
        $this->assertSame([], $owned->input->payload['normalized_property_facts']);
        $changed = $response;
        $changed['sections'][0]['paragraphs'][0]['property_fact_paths'][] = 'bedrooms';
        try {
            app(PersistContentDraft::class)->handle($owned, $changed, $this->researchNow);
            $this->fail('Changed citations were accepted.');
        } catch (\PDOException $e) {
            $this->assertStringContainsString('paragraph citations differ', $e->getMessage());
        }
        $this->assertSame(0, ContentDraft::count());
        $this->assertTrue(app(PersistContentDraft::class)->handle($owned, $response, $this->researchNow));
        $draft = ContentDraft::sole();
        $this->assertSame('not_published', $draft->publication_status);
        foreach (['content_semantic_candidates' => ['response_hash' => str_repeat('0', 64)], 'content_semantic_decisions' => ['verdict' => 'rejected']] as $table => $values) {
            try {
                DB::transaction(fn () => DB::table($table)->update($values));
                $this->fail('Semantic audit was mutable.');
            } catch (QueryException $e) {
                $this->assertStringContainsString('immutable content audit', $e->getMessage());
            }
        }
        $before = $draft->getAttributes();
        $this->assertSame('passed', app(VerifyContentGrounding::class)->historical($draft->id)->verdict);
        $this->assertSame($before, $draft->fresh()->getAttributes());
        $this->assertSame(2, DB::table('content_semantic_candidates')->count());
        $this->assertSame($candidate->response_hash, DB::table('content_semantic_candidates')->where('purpose', 'historical')->sole()->response_hash);
        try {
            DB::table('content_draft_groundings')->insert(['draft_id' => $draft->id, 'section_position' => 0, 'paragraph_position' => 0, 'source_kind' => 'property_fact', 'property_fact_path' => 'bedrooms']);
            $this->fail('Terminal groundings were extended.');
        } catch (QueryException $e) {
            $this->assertStringContainsString('cannot be extended', $e->getMessage());
        }
        $service = app(RemediateSemanticGrounding::class);
        $remediation = $service->handle($draft->id);
        $this->assertSame($remediation->id, $service->handle($draft->id)->id);
        $this->assertSame(1, DB::table('content_semantic_remediations')->count());
        $this->assertSame('regenerate', DB::table('content_draft_review_events')->sole()->action);
        $this->assertSame($before, $draft->fresh()->getAttributes());
        $this->assertSame(0, DB::table('content_draft_review_events')->where('action', 'approved')->count());
    }

    public function test_direct_persistence_without_independent_verifier_is_fenced(): void
    {
        [$owned,$response] = $this->owned();
        $this->expectException(QueryException::class);
        $this->expectExceptionMessage('independent semantic approval');
        app(PersistContentDraft::class)->handle($owned, $response, $this->researchNow);
    }
}
