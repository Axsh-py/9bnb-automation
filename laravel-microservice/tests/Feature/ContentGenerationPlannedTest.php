<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\FinishContentGenerationAttempt;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RequestEditorialRevision;
use App\Domain\ContentGeneration\RequestPlannedContentDraft;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Domain\SeoContentPlanning\ClaimSeoContentPlan;
use App\Domain\SeoContentPlanning\EvaluateSeoContentPlan;
use App\Domain\SeoContentPlanning\FinishSeoPlanningAttempt;
use App\Domain\SeoContentPlanning\RequestSeoEditorialCorrection;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Jobs\EvaluateClaimedSeoContentPlan;
use App\Jobs\GenerateClaimedContentDraft;
use App\Models\ContentDraft;
use App\Models\ContentGenerationInput;
use App\Models\ContentGenerationRequest;
use App\Models\SeoContentPlan;
use Carbon\CarbonImmutable;
use Illuminate\Http\Client\Factory;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\URL;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\SeoPlanningFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentGenerationPlannedTest extends TestCase
{
    use SeoPlanningFixtures;
    use UsesResearchTestSchema;

    private function sources(): array
    {
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->seoPolicy();
        $opportunity = $this->seoOpportunity('article');
        $this->fakeSeo();
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($this->ownedSeo($opportunity)));
        $plan = SeoContentPlan::sole();
        $property = app(StorePropertySnapshot::class)->handle([
            'source_system' => 'fixture-cms', 'source_property_id' => 'planned-property',
            'title' => 'Casa del Patio', 'description' => 'A country house with a kitchen and outdoor dining area.',
            'property_type' => 'House', 'listing_type' => 'entire', 'bedrooms' => 4, 'bathrooms' => 5,
            'guest_capacity' => 12, 'nightly_price' => 5500, 'currency' => 'MXN',
            'city' => 'Puebla', 'region' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'amenities' => ['Kitchen', 'Outdoor dining area'],
        ], $opportunity->destination_id);
        config(['content_generation.enabled' => true, 'content_generation.policy.enabled' => true, 'content_generation.policy.create_locale' => 'en']);
        app(RecordContentGenerationPolicy::class)->handle(config('content_generation.policy'));

        return [$plan, $property];
    }

    private function begin($request)
    {
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);

        return app(EvaluateContentGeneration::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
    }

    public function test_exact_property_evidence_and_seo_are_frozen_and_persisted_atomically(): void
    {
        [$plan, $property] = $this->sources();
        $before = $this->upstreamAudit();
        $request = app(RequestPlannedContentDraft::class)->handle($plan->id, $property->id);
        $this->assertSame($request->id, app(RequestPlannedContentDraft::class)->handle($plan->id, $property->id)->id);
        $owned = $this->begin($request);
        $this->assertSame($plan->id, $owned->input->payload['seo_plan']['id']);
        $this->assertEquals($plan->response, $owned->input->payload['seo_plan']['response']);
        $this->assertSame($property->id, $owned->input->payload['property']['snapshot_id']);
        $this->assertSame($plan->opportunity_id, $owned->input->payload['opportunity']['id']);
        $this->assertSame('5500.00', collect($owned->input->payload['property']['facts'])->firstWhere('path', 'nightly_price')['value']);
        $writer = new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                $propertyText = 'Casa del Patio is a house with a kitchen and an outdoor dining area. Guests can consider these listed features when deciding whether the accommodation meets their needs. Planning meals around a kitchen and choosing how to use an outdoor dining area are personal choices, so the listing details provide a starting point for a thoughtful stay. The property description introduces a country house, while the practical details help guests think about their own accommodation preferences before making a booking. A kitchen can matter when choosing accommodation for a trip, and the outdoor dining area gives readers another listed feature to consider as they compare their preferences with the property description.';
                $contextText = $input->payload['claims'][0]['statement'].' This destination information provides a separate piece of context for readers considering a stay. The accommodation description and the destination information serve different purposes: one describes the listed house, while the other describes the destination. Together they offer a starting point for reading about the stay without assuming a particular relationship between the property and the verified destination information.';

                return ['title' => 'Considering a stay at Casa del Patio', 'excerpt' => 'A house with a kitchen and outdoor dining, with verified destination context for a thoughtful stay.',
                    'sections' => [
                        ['heading' => 'The house', 'paragraphs' => [['text' => $propertyText, 'evidence_claim_ids' => [], 'property_fact_paths' => ['title', 'description', 'amenities.0', 'amenities.1']], ['text' => $propertyText, 'evidence_claim_ids' => [], 'property_fact_paths' => ['title', 'description', 'amenities.0', 'amenities.1']]]],
                        ['heading' => 'Destination context', 'paragraphs' => [['text' => $contextText, 'evidence_claim_ids' => [$input->payload['claims'][0]['evidence_claim_id']], 'property_fact_paths' => []], ['text' => $contextText, 'evidence_claim_ids' => [$input->payload['claims'][0]['evidence_claim_id']], 'property_fact_paths' => []]]],
                    ]];
            }
        };
        Http::swap(new Factory);
        Http::preventStrayRequests();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function ($request) use ($writer, $owned) {
            $this->assertSame($owned->input->payload, json_decode($request['messages'][0]['content'], true));
            $limits = $owned->input->payload['policy']['limits'];
            $this->assertStringContainsString(
                'between '.$limits['min_words'].' and '.$limits['max_words'].' grounded words',
                $request['system']
            );
            $this->assertStringContainsString(
                'hard acceptance range',
                $request['system']
            );
            $this->assertStringContainsString('Do not include an optional FAQ section', $request['system']);
            $this->assertStringContainsString('description property_fact_path in that same paragraph', $request['system']);
            $this->assertStringContainsString('section headings count as ZERO body words', $request['system']);
            $this->assertArrayNotHasKey('tools', $request->data());

            return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
                'content' => [['type' => 'thinking', 'thinking' => '', 'signature' => 'opaque-fixture'],
                    ['type' => 'text', 'text' => json_encode($writer->handle($owned->input))]]]);
        }]);
        $this->assertTrue(app(EvaluateContentGeneration::class)->execute($owned));
        $draft = ContentDraft::sole();
        $this->assertSame('needs_review', $draft->review_status);
        $this->assertSame('not_published', $draft->publication_status);
        $this->assertSame($request->id, $draft->request_id);
        $this->assertSame('completed', DB::table('content_generation_evaluations')->value('status'));
        $this->assertGreaterThan(0, $draft->groundings()->where('source_kind', 'property_fact')->count());
        $this->assertGreaterThan(0, $draft->groundings()->where('source_kind', 'evidence_claim')->count());
        $this->assertSame(json_encode($before), json_encode($this->upstreamAudit()));
        $this->assertNull(app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow));
        $this->travelTo($this->researchNow);
        $url = URL::temporarySignedRoute('content-studio.show', $this->researchNow->addHour(), ['draft' => $draft->id], absolute: false);
        $page = $this->get($url)->assertOk()->assertSee($draft->title)->assertSee($property->title)->assertSee('Ready for review')->assertSee('Not published');
        $page->assertHeader('X-Robots-Tag', 'noindex, nofollow, noarchive');
        $page->assertDontSee('ownership_token')->assertDontSee('opportunity-test-secret')->assertDontSee('input_hash');
        $this->get('/content-studio/drafts/'.$draft->id)->assertForbidden();
        $this->get(str_replace('/'.$draft->id.'?', '/999999?', $url))->assertForbidden();
        $expired = URL::temporarySignedRoute('content-studio.show', $this->researchNow->subMinute(), ['draft' => $draft->id], absolute: false);
        $this->get($expired)->assertForbidden();
        $this->get($url.'&extra=1')->assertForbidden();
        $this->get(URL::signedRoute('content-studio.show', ['draft' => $draft->id], absolute: false))->assertForbidden();
        $this->get(URL::temporarySignedRoute('content-studio.show', $this->researchNow->addDays(8), ['draft' => $draft->id], absolute: false))->assertForbidden();
        $download = URL::temporarySignedRoute('content-studio.download', $this->researchNow->addHour(), ['draft' => $draft->id], absolute: false);
        $this->get($download)->assertOk()->assertHeader('Content-Type', 'text/markdown; charset=UTF-8')
            ->assertHeader('X-Robots-Tag', 'noindex, nofollow, noarchive')->assertSee($draft->body_markdown, false);
        $this->get('/content-studio/drafts/'.$draft->id.'/download')->assertForbidden();
        $this->get($download.'&extra=1')->assertForbidden();
        $this->get(URL::signedRoute('content-studio.download', ['draft' => $draft->id], absolute: false))->assertForbidden();
        $this->get(URL::temporarySignedRoute('content-studio.download', $this->researchNow->subMinute(), ['draft' => $draft->id], absolute: false))->assertForbidden();
        $this->assertStringContainsString('no-store', $page->headers->get('Cache-Control'));
        $page->assertHeader('Referrer-Policy', 'no-referrer');
    }

    public function test_request_cannot_change_property_or_skip_completed_seo_context(): void
    {
        [$plan, $property] = $this->sources();
        $this->rejectDb(fn () => ContentGenerationRequest::create([
            'request_kind' => 'opportunity', 'destination_id' => $plan->destination_id, 'opportunity_id' => $plan->opportunity_id,
            'locale' => 'en', 'action' => 'create', 'content_type' => 'article', 'generation_mode' => 'full_draft',
        ]), 'atomic SEO plan context');
        $request = app(RequestPlannedContentDraft::class)->handle($plan->id, $property->id);
        $this->rejectDb(fn () => DB::table('content_generation_contexts')->where('request_id', $request->id)->update(['property_snapshot_id' => null]), 'immutable');
    }

    public function test_raw_manifest_cannot_forge_property_facts_or_seo_metadata(): void
    {
        [$plan, $property] = $this->sources();
        $request = app(RequestPlannedContentDraft::class)->handle($plan->id, $property->id);
        // Insert interception simulates a raw caller changing the canonical input before PostgreSQL sees it.
        foreach (['property' => 'changed or outlived property facts', 'seo' => 'changed exact SEO context', 'claims' => 'changed exact opportunity claims', 'policy' => 'changed immutable policy'] as $mode => $message) {
            ContentGenerationInput::creating(function ($manifest) use ($mode) {
                $payload = $manifest->payload;
                if ($mode === 'property') {
                    $payload['property']['facts'][0]['value'] = 'Forged luxury resort';
                }
                if ($mode === 'seo') {
                    $payload['seo_plan']['response']['seo_title']['text'] = 'Forged SEO title';
                }
                if ($mode === 'claims') {
                    $payload['claims'][0]['statement'] = 'An invented destination fact.';
                }
                if ($mode === 'policy') {
                    $payload['policy']['limits']['min_words'] = 1;
                }
                $manifest->payload = $payload;
            });
            try {
                $this->rejectDb(fn () => $this->begin($request), $message);
            } finally {
                ContentGenerationInput::flushEventListeners();
            }
        }
        $this->assertSame(0, ContentGenerationInput::count());
        $this->assertSame(0, ContentDraft::count());
    }

    public function test_stale_property_before_provider_call_cannot_be_sent_or_committed(): void
    {
        [$plan, $property] = $this->sources();
        $request = app(RequestPlannedContentDraft::class)->handle($plan->id, $property->id);
        $owned = $this->begin($request);
        app(StorePropertySnapshot::class)->handle(array_replace($property->toArray(), ['title' => 'Updated property name']), $property->destination_id);
        $this->assertFalse(app(EvaluateContentGeneration::class)->execute($owned));
        $this->assertSame('stale', DB::table('content_generation_evaluations')->value('status'));
        $this->assertSame(0, ContentDraft::count());
    }

    public function test_operator_command_queues_only_the_exact_planned_article_once(): void
    {
        [$plan, $property] = $this->sources();
        $finalizationId = DB::table('content_opportunities')->where('id', $plan->opportunity_id)->value('finalization_id');
        Bus::fake();
        $arguments = ['finalization' => $finalizationId, '--property-snapshot' => $property->id];
        $this->artisan('content:advance-finalization', $arguments)->assertExitCode(0);
        $this->artisan('content:advance-finalization', $arguments)->assertExitCode(0);
        Bus::assertDispatched(GenerateClaimedContentDraft::class, 1);
        $this->assertSame($plan->opportunity_id, ContentGenerationRequest::sole()->opportunity_id);
        $this->assertSame($property->id, DB::table('content_generation_contexts')->value('property_snapshot_id'));
    }

    private function rejectDb(callable $write, string $message): void
    {
        try {
            DB::transaction($write);
            $this->fail('Invalid provenance accepted.');
        } catch (\PDOException $e) {
            $this->assertStringContainsString($message, $e->getMessage());
        }
    }

    private function fixtureResponse(bool $revision = false): array
    {
        $text = $revision
            ? 'A kitchen and an outdoor dining area are among the recorded features at Casa del Patio. These details can help guests think through their own accommodation preferences. The country house description offers a starting point for choosing a stay. Readers can consider the listed facilities in relation to their travel plans, without assuming extra services or amenities. The accommodation information describes the house itself and does not establish anything about nearby destinations. Guests can use these supplied details when deciding what they would like to ask about before arranging a visit.'
            : 'Casa del Patio is a country house with a kitchen and an outdoor dining area. The listing gives guests a useful basis for considering this accommodation. Cooking preferences and shared dining plans may inform a decision about a stay. The recorded property details support that practical comparison without assuming any other features. People planning a visit can review the description and consider whether the house matches their requirements. The available information describes the accommodation, while questions about other arrangements should be checked before deciding how to organize a stay at the property.';
        $paragraph = ['text' => $text, 'evidence_claim_ids' => [], 'property_fact_paths' => ['title', 'description', 'amenities.0', 'amenities.1']];

        return ['title' => $revision ? 'Considering Casa del Patio for a stay' : 'A stay at Casa del Patio',
            'excerpt' => 'A country house with a kitchen and outdoor dining area, based on recorded property details.',
            'sections' => [
                ['heading' => 'The accommodation', 'paragraphs' => [$paragraph, $paragraph]],
                ['heading' => 'Considering the listed facilities', 'paragraphs' => [$paragraph, $paragraph]],
            ]];
    }

    private function parentDraft(): array
    {
        [$plan, $property] = $this->sources();
        $request = app(RequestPlannedContentDraft::class)->handle($plan->id, $property->id);
        $owned = $this->begin($request);
        $this->mock(GenerateContentDraft::class)->shouldReceive('handle')->once()->andReturn($this->fixtureResponse());
        $this->assertTrue(app(EvaluateContentGeneration::class)->execute($owned));

        return [ContentDraft::sole(), $plan, $property];
    }

    public function test_revision_uses_normal_queues_preserves_parent_and_is_idempotent(): void
    {
        [$parent, $oldPlan, $property] = $this->parentDraft();
        $parentHash = $parent->body_hash;
        $upstream = $this->upstreamAudit();
        Bus::fake();
        $this->artisan('content:revise-draft', ['draft' => $parent->id])->assertExitCode(0);
        $this->artisan('content:revise-draft', ['draft' => $parent->id])->assertExitCode(0);
        Bus::assertDispatched(EvaluateClaimedSeoContentPlan::class, 1);
        $revision = DB::table('content_editorial_revisions')->sole();
        $this->assertSame($revision->id, app(RequestEditorialRevision::class)->handle($parent->id, 'editorial_quality')->id);
        $evaluation = DB::table('seo_content_plan_evaluations')->where('editorial_revision_id', $revision->id)->sole();
        $this->fakeSeo();
        $seo = app(EvaluateSeoContentPlan::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($seo));
        $plan = SeoContentPlan::where('evaluation_id', $evaluation->id)->sole();
        $this->assertNotSame($oldPlan->id, $plan->id);
        $this->assertSame($oldPlan->opportunity_id, $plan->opportunity_id);
        $this->artisan('content:revise-draft', ['draft' => $parent->id])->assertExitCode(0);
        $this->artisan('content:revise-draft', ['draft' => $parent->id])->assertExitCode(0);
        Bus::assertDispatched(GenerateClaimedContentDraft::class, 1);
        $request = ContentGenerationRequest::where('editorial_revision_id', $revision->id)->sole();
        $claim = DB::table('content_generation_evaluations')->where('request_id', $request->id)->sole();
        $owned = app(EvaluateContentGeneration::class)->begin($claim->id, $claim->ownership_token, $this->researchNow);
        $this->mock(GenerateContentDraft::class)->shouldReceive('handle')->once()->andReturn($this->fixtureResponse(true));
        $this->assertTrue(app(EvaluateContentGeneration::class)->execute($owned));
        $this->assertFalse(app(EvaluateContentGeneration::class)->execute($owned));
        $draft = ContentDraft::where('request_id', $request->id)->sole();
        $this->assertSame('not_published', $draft->publication_status);
        $this->assertSame('needs_review', $draft->review_status);
        $this->assertSame($property->id, DB::table('content_generation_contexts')->where('request_id', $request->id)->value('property_snapshot_id'));
        $this->assertSame($parentHash, $parent->fresh()->body_hash);
        $this->assertSame(json_encode($upstream), json_encode($this->upstreamAudit()));
        $this->assertSame(2, ContentDraft::count());
        $this->artisan('content:revise-draft', ['draft' => $parent->id])->assertExitCode(0);
        Bus::assertDispatched(GenerateClaimedContentDraft::class, 1);
        $this->rejectDb(fn () => DB::table('content_editorial_revisions')->where('id', $revision->id)->update(['reason_code' => 'seo_quality']), 'immutable');
        $this->rejectDb(fn () => DB::table('seo_content_plans')->where('id', $oldPlan->id)->update(['slug_candidate' => 'changed']), 'immutable');
    }

    public function test_revision_cannot_reset_exhausted_planning_or_bypass_backoff(): void
    {
        [$parent] = $this->parentDraft();
        $revision = app(RequestEditorialRevision::class)->handle($parent->id, 'editorial_quality');
        for ($attempt = 0; $attempt < 3; $attempt++) {
            $claim = app(ClaimSeoContentPlan::class)->handle($parent->opportunity_id, CarbonImmutable::now(), $revision->id);
            $this->assertNotNull($claim);
            app(FinishSeoPlanningAttempt::class)->fail($claim->id, $claim->ownership_token, CarbonImmutable::now(), 'planner_invalid_response');
            $this->assertNull(app(ClaimSeoContentPlan::class)->handle($parent->opportunity_id, CarbonImmutable::now(), $revision->id));
            if ($attempt < 2) {
                $this->travelTo($claim->fresh()->retry_at);
            }
        }
        $this->assertSame('exhausted', $claim->fresh()->status);
        $this->assertSame($revision->id, app(RequestEditorialRevision::class)->handle($parent->id, 'seo_quality')->id);
        $this->assertNull(app(ClaimSeoContentPlan::class)->handle($parent->opportunity_id, CarbonImmutable::now(), $revision->id));
        $this->assertSame(1, ContentDraft::count());
    }

    public function test_provider_and_configuration_failures_defer_without_using_the_content_failure_budget(): void
    {
        [$parent, , $property] = $this->parentDraft();
        $revision = app(RequestEditorialRevision::class)->handle($parent->id, 'editorial_quality');
        $seoClaim = app(ClaimSeoContentPlan::class)->handle($parent->opportunity_id, CarbonImmutable::now(), $revision->id);
        $this->fakeSeo();
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute(app(EvaluateSeoContentPlan::class)->begin($seoClaim->id, $seoClaim->ownership_token, $this->researchNow)));
        $plan = SeoContentPlan::where('evaluation_id', $seoClaim->id)->sole();
        $request = app(RequestPlannedContentDraft::class)->handle($plan->id, $property->id, $revision->id);
        $fail = function (string $reason) use ($request) {
            $claim = app(ClaimContentGeneration::class)->handle($request->id, CarbonImmutable::now());
            $this->assertNotNull($claim);
            app(FinishContentGenerationAttempt::class)->fail($claim->id, $claim->ownership_token, CarbonImmutable::now(), $reason);
            $claim = $claim->fresh();
            if ($claim->retry_at !== null) {
                $this->travelTo($claim->retry_at);
            }

            return $claim;
        };

        // Maintenance, missing credentials and configuration never consume the content budget.
        foreach (['generator_unavailable', 'generator_configuration', 'feature_disabled', 'generator_unavailable'] as $reason) {
            $claim = $fail($reason);
            $this->assertSame('retry_wait', $claim->status);
            $this->assertSame(0, $claim->failure_count);
        }
        // Provider throttling is deferred too, but only a bounded number of times because retries can repeat paid calls.
        $claim = $fail('generator_rate_limited');
        $this->assertSame(0, $claim->failure_count);
        $claim = $fail('generator_timeout');
        $this->assertSame(0, $claim->failure_count);
        $claim = $fail('generator_upstream_unavailable');
        $this->assertSame(1, $claim->failure_count, 'Deferrals past the cap must count as failures.');
        // Genuine content rejections keep their original budget and terminal history.
        $fail('thin_content');
        $claim = $fail('grounding_failed');
        $this->assertSame('exhausted', $claim->status);
        $this->assertSame(3, $claim->failure_count);
        $this->assertSame(9, $claim->attempt_count);
    }

    public function test_revision_cannot_borrow_original_plan_or_drop_property_context(): void
    {
        [$parent, $oldPlan] = $this->parentDraft();
        $revision = app(RequestEditorialRevision::class)->handle($parent->id, 'editorial_quality');
        $this->rejectDb(fn () => app(RequestPlannedContentDraft::class)->handle($oldPlan->id, null, $revision->id), 'exact revision SEO plan');
        $claim = app(ClaimSeoContentPlan::class)->handle($parent->opportunity_id, $this->researchNow, $revision->id);
        $this->fakeSeo();
        $owned = app(EvaluateSeoContentPlan::class)->begin($claim->id, $claim->ownership_token, $this->researchNow);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));
        $plan = SeoContentPlan::where('evaluation_id', $claim->id)->sole();
        $this->rejectDb(fn () => app(RequestPlannedContentDraft::class)->handle($plan->id, null, $revision->id), 'preserve exact property context');
        $this->assertSame(1, ContentGenerationRequest::count());
    }

    public function test_terminal_thin_content_creates_next_versioned_revision_without_mutating_history(): void
    {
        [$parent, , $property] = $this->parentDraft();

        $revisionOne = app(RequestEditorialRevision::class)->handle(
            $parent->id,
            'editorial_quality'
        );

        $this->assertSame(1, (int) $revisionOne->revision_number);

        $seoClaim = app(ClaimSeoContentPlan::class)->handle(
            $parent->opportunity_id,
            CarbonImmutable::now(),
            $revisionOne->id
        );

        $this->assertNotNull($seoClaim);

        $this->fakeSeo();

        $seo = app(EvaluateSeoContentPlan::class)->begin(
            $seoClaim->id,
            $seoClaim->ownership_token,
            $this->researchNow
        );

        $this->assertTrue(
            app(EvaluateSeoContentPlan::class)->execute($seo)
        );

        $plan = SeoContentPlan::where(
            'evaluation_id',
            $seoClaim->id
        )->sole();

        $request = app(RequestPlannedContentDraft::class)->handle(
            $plan->id,
            $property->id,
            $revisionOne->id
        );

        for ($attempt = 1; $attempt <= 3; $attempt++) {
            $claim = app(ClaimContentGeneration::class)->handle(
                $request->id,
                CarbonImmutable::now()
            );

            $this->assertNotNull($claim);

            app(FinishContentGenerationAttempt::class)->fail(
                $claim->id,
                $claim->ownership_token,
                CarbonImmutable::now(),
                'thin_content'
            );

            if ($attempt < 3) {
                $this->travelTo($claim->fresh()->retry_at);
            }
        }

        $exhausted = $claim->fresh();

        $this->assertSame('exhausted', $exhausted->status);
        $this->assertSame(3, $exhausted->failure_count);
        $this->assertSame(3, $exhausted->attempt_count);

        $revisionTwo = app(RequestEditorialRevision::class)->handle(
            $parent->id,
            'editorial_quality'
        );

        $this->assertNotSame($revisionOne->id, $revisionTwo->id);
        $this->assertSame(2, (int) $revisionTwo->revision_number);

        $sameRevisionTwo = app(RequestEditorialRevision::class)->handle(
            $parent->id,
            'seo_quality'
        );

        $this->assertSame($revisionTwo->id, $sameRevisionTwo->id);
        $this->assertSame(2, DB::table('content_editorial_revisions')->count());

        $this->assertSame(
            'exhausted',
            DB::table('content_generation_evaluations')
                ->where('id', $exhausted->id)
                ->value('status')
        );

        $this->assertSame(
            3,
            DB::table('content_generation_attempts')
                ->where('evaluation_id', $exhausted->id)
                ->count()
        );

        $this->assertSame(1, ContentDraft::count());
    }

    private function legacyRevisionPlan(): array
    {
        [$parent, , $property] = $this->parentDraft();
        $this->seoPolicy(['version' => 'seo-planning-v1']);
        $revision = app(RequestEditorialRevision::class)->handle($parent->id, 'editorial_quality');
        $claim = app(ClaimSeoContentPlan::class)->handle($parent->opportunity_id, CarbonImmutable::now(), $revision->id);
        $this->fakeSeo();
        $owned = app(EvaluateSeoContentPlan::class)->begin($claim->id, $claim->ownership_token, CarbonImmutable::now());
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));

        return [$parent, $property, $revision, SeoContentPlan::where('evaluation_id', $claim->id)->sole()];
    }

    private function insertSeoCorrection(object $revision, SeoContentPlan $plan): void
    {
        DB::table('seo_content_plan_evaluations')->insert([
            'opportunity_id' => $plan->opportunity_id, 'destination_id' => $plan->destination_id,
            'editorial_revision_id' => $revision->id, 'supersedes_evaluation_id' => $plan->evaluation_id,
            'max_failures' => 3, 'created_at' => CarbonImmutable::now(),
        ]);
    }

    public function test_legacy_completed_seo_is_corrected_once_in_same_revision_before_generation(): void
    {
        [$parent, $property, $revision, $legacy] = $this->legacyRevisionPlan();
        $oldEvaluation = DB::table('seo_content_plan_evaluations')->where('id', $legacy->evaluation_id)->sole();
        $oldPlan = $legacy->toArray();
        app(RequestSeoEditorialCorrection::class)->handle($revision->id);
        $this->rejectDb(fn () => $this->insertSeoCorrection($revision, $legacy), 'unbound completed legacy revision plan');
        $this->seoPolicy();
        $this->rejectDb(fn () => app(RequestPlannedContentDraft::class)->handle($legacy->id, $property->id, $revision->id), 'current locale-safe revision SEO plan');
        Bus::fake();
        $this->artisan('content:revise-draft', ['draft' => $parent->id])->assertExitCode(0);
        $this->artisan('content:revise-draft', ['draft' => $parent->id])->assertExitCode(0);
        Bus::assertDispatched(EvaluateClaimedSeoContentPlan::class, 1);
        $latest = DB::table('seo_content_plan_evaluations')->where('editorial_revision_id', $revision->id)->orderByDesc('id')->first();
        $this->assertSame($legacy->evaluation_id, $latest->supersedes_evaluation_id);
        $this->assertSame(1, DB::table('content_editorial_revisions')->count());
        $this->assertEquals($oldEvaluation, DB::table('seo_content_plan_evaluations')->where('id', $legacy->evaluation_id)->sole());
        $this->assertSame($oldPlan, $legacy->fresh()->toArray());
        $this->fakeSeo();
        $owned = app(EvaluateSeoContentPlan::class)->begin($latest->id, $latest->ownership_token, CarbonImmutable::now());
        $this->assertSame('seo-planning-v2', $owned->input->payload['policy']['version']);
        $this->assertNotContains($owned->input->payload['claims'][0]['statement'], array_column($owned->input->payload['catalogue']['phrases'], 'text'));
        $this->assertCount(1, $owned->input->payload['catalogue']['questions']);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));
        $newPlan = SeoContentPlan::where('evaluation_id', $latest->id)->sole();
        $this->artisan('content:revise-draft', ['draft' => $parent->id])->assertExitCode(0);
        $this->artisan('content:revise-draft', ['draft' => $parent->id])->assertExitCode(0);
        Bus::assertDispatched(GenerateClaimedContentDraft::class, 1);
        $request = ContentGenerationRequest::where('editorial_revision_id', $revision->id)->sole();
        $context = DB::table('content_generation_contexts')->where('request_id', $request->id)->sole();
        $this->assertSame($newPlan->id, $context->seo_plan_id);
        $this->assertSame($property->id, $context->property_snapshot_id);
        $this->assertSame(2, DB::table('seo_content_plan_evaluations')->where('editorial_revision_id', $revision->id)->count());
        $this->rejectDb(fn () => DB::table('seo_content_plan_evaluations')->where('id', $legacy->evaluation_id)->update(['status' => 'pending']), 'immutable planning');
    }

    public function test_seo_correction_retains_backoff_and_exhaustion_without_another_revision(): void
    {
        [$parent, , $revision, $legacy] = $this->legacyRevisionPlan();
        $this->seoPolicy();
        app(RequestSeoEditorialCorrection::class)->handle($revision->id);
        for ($attempt = 1; $attempt <= 3; $attempt++) {
            $claim = app(ClaimSeoContentPlan::class)->handle($parent->opportunity_id, CarbonImmutable::now(), $revision->id);
            $this->assertNotNull($claim);
            $this->assertSame($legacy->evaluation_id, $claim->supersedes_evaluation_id);
            app(FinishSeoPlanningAttempt::class)->fail($claim->id, $claim->ownership_token, CarbonImmutable::now(), 'planner_invalid_response');
            $this->assertNull(app(ClaimSeoContentPlan::class)->handle($parent->opportunity_id, CarbonImmutable::now(), $revision->id));
            if ($attempt < 3) {
                $this->travelTo($claim->fresh()->retry_at);
            }
        }
        Bus::fake();
        $this->artisan('content:revise-draft', ['draft' => $parent->id])->assertExitCode(0);
        Bus::assertNothingDispatched();
        $this->assertSame('exhausted', $claim->fresh()->status);
        $this->assertSame(3, $claim->fresh()->failure_count);
        $this->assertSame(2, DB::table('seo_content_plan_evaluations')->where('editorial_revision_id', $revision->id)->count());
        $this->assertSame(1, DB::table('content_editorial_revisions')->count());
    }

    public function test_seo_correction_cannot_replace_a_plan_already_bound_to_generation(): void
    {
        [, $property, $revision, $legacy] = $this->legacyRevisionPlan();
        $request = app(RequestPlannedContentDraft::class)->handle($legacy->id, $property->id, $revision->id);
        $this->seoPolicy();
        app(RequestSeoEditorialCorrection::class)->handle($revision->id);
        $this->rejectDb(fn () => $this->insertSeoCorrection($revision, $legacy), 'unbound completed legacy revision plan');
        $this->assertSame(1, DB::table('seo_content_plan_evaluations')->where('editorial_revision_id', $revision->id)->count());
        $this->assertSame($legacy->id, DB::table('content_generation_contexts')->where('request_id', $request->id)->value('seo_plan_id'));
    }

    public function test_operator_dispatch_failure_records_backoff_without_transport_details(): void
    {
        [$plan, $property] = $this->sources();
        $finalizationId = DB::table('content_opportunities')->where('id', $plan->opportunity_id)->value('finalization_id');
        Bus::shouldReceive('dispatch')->once()->andThrow(new \RuntimeException('private transport detail'));
        $this->artisan('content:advance-finalization', ['finalization' => $finalizationId, '--property-snapshot' => $property->id])
            ->expectsOutput('Queue dispatch failed. Retry accounting was recorded.')->assertExitCode(1);
        $evaluation = DB::table('content_generation_evaluations')->sole();
        $this->assertSame('retry_wait', $evaluation->status);
        $this->assertSame('dispatch_failed', $evaluation->reason_code);
        $this->assertSame(1, $evaluation->failure_count);
        $this->assertSame(0, ContentDraft::count());
    }
}
