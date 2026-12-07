<?php

namespace Tests\Feature;

use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\DispatchContentOpportunity;
use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use App\Domain\ContentOpportunity\FinishContentOpportunityAttempt;
use App\Domain\ContentOpportunity\OpportunityUnavailable;
use App\Domain\ContentOpportunity\RequestArticleEditorialReview;
use App\Domain\ContentOpportunity\ValidateContentOpportunityResponse;
use App\Jobs\EvaluateClaimedContentOpportunity;
use App\Models\ContentOpportunity;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityEditorialRequestTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    private function generalGuide(): array
    {
        $finalization = $this->finalizedResearch();
        $this->inventory($finalization);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input)]);

        return [$finalization, $this->evaluate($finalization)];
    }

    public function test_explicit_article_intent_preserves_completed_guide_and_research_history(): void
    {
        [$finalization, $parent] = $this->generalGuide();
        $original = $parent->getRawOriginal();
        $guide = ContentOpportunity::sole()->getRawOriginal();
        $request = app(RequestArticleEditorialReview::class)->handle($finalization->id);
        $this->assertSame($request->id, app(RequestArticleEditorialReview::class)->handle($finalization->id)->id);
        $this->assertNull(app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now()));
        $claim = app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now(), $request->editorial_request_id);
        $engine = app(EvaluateContentOpportunity::class);
        $owned = $engine->begin($claim->id, $claim->ownership_token, CarbonImmutable::now());
        $this->assertSame(['article'], $owned->input->payload['policy']['content_types']);
        $this->assertSame(['create'], $owned->input->payload['policy']['actions']);
        $this->assertSame(1, $owned->input->payload['policy']['maximum_opportunities']);
        $this->assertSame($parent->id, $owned->input->payload['editorial_request']['parent_evaluation_id']);
        $this->assertContains('destination_guide', $owned->input->payload['policy']['create_blocked_types']);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article', priority: 'low')]);
        $this->assertTrue($engine->execute($owned));
        $this->assertSame('completed', $request->fresh()->status);
        $this->assertSame(2, ContentOpportunity::count());
        $article = ContentOpportunity::where('evaluation_id', $request->id)->sole();
        $this->assertSame('article', $article->content_type);
        $this->assertSame($guide, ContentOpportunity::findOrFail($guide['id'])->getRawOriginal());
        $this->assertSame($original, $parent->fresh()->getRawOriginal());
        $this->assertFalse($finalization->fresh()->meaningful_change_detected);
        $this->assertSame($request->id, app(RequestArticleEditorialReview::class)->handle($finalization->id)->id);
        $this->rejectSql(fn () => DB::table('content_article_editorial_requests')->where('id', $request->editorial_request_id)->update(['reason_code' => 'editorial_article_review']));
        $this->rejectSql(fn () => DB::table('content_opportunity_evaluations')->where('id', $parent->id)->update(['status' => 'pending']));
    }

    public function test_model_can_decline_article_and_completed_scope_cannot_be_reopened(): void
    {
        [$finalization] = $this->generalGuide();
        $request = app(RequestArticleEditorialReview::class)->handle($finalization->id);
        $claim = app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now(), $request->editorial_request_id);
        $engine = app(EvaluateContentOpportunity::class);
        $owned = $engine->begin($claim->id, $claim->ownership_token, CarbonImmutable::now());
        $this->fakeOpportunities(fn () => []);
        $this->assertTrue($engine->execute($owned));
        $this->assertSame('no_content_action', $request->fresh()->outcome);
        $this->assertSame($request->id, app(RequestArticleEditorialReview::class)->handle($finalization->id)->id);
        $this->assertNull(app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now(), $request->editorial_request_id));
        $this->assertSame(1, ContentOpportunity::count());
    }

    public function test_scoped_evaluation_retains_finite_retry_budget_and_backoff(): void
    {
        [$finalization] = $this->generalGuide();
        $request = app(RequestArticleEditorialReview::class)->handle($finalization->id);
        for ($failure = 1; $failure <= 3; $failure++) {
            $claim = app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now(), $request->editorial_request_id);
            $this->assertNotNull($claim);
            app(FinishContentOpportunityAttempt::class)->fail($claim->id, $claim->ownership_token, CarbonImmutable::now(), 'classifier_timeout');
            $same = app(RequestArticleEditorialReview::class)->handle($finalization->id);
            $this->assertSame($request->id, $same->id);
            $this->assertSame($failure, $same->failure_count);
            $this->assertNull(app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now(), $request->editorial_request_id));
            if ($failure < 3) {
                $this->travelTo($same->retry_at);
            }
        }
        $this->assertSame('exhausted', $request->fresh()->status);
        $this->assertSame(1, DB::table('content_article_editorial_requests')->count());
    }

    public function test_dispatcher_claims_requested_scope_once_without_reopening_parent(): void
    {
        [$finalization,$parent] = $this->generalGuide();
        $request = app(RequestArticleEditorialReview::class)->handle($finalization->id);
        Bus::fake();
        $this->assertSame(1, app(DispatchContentOpportunity::class)->handle(CarbonImmutable::now()));
        $this->assertSame(0, app(DispatchContentOpportunity::class)->handle(CarbonImmutable::now()));
        Bus::assertDispatchedTimes(EvaluateClaimedContentOpportunity::class, 1);
        $this->assertSame('completed', $parent->fresh()->status);
        $this->assertSame('running', $request->fresh()->status);
    }

    public function test_general_pending_or_exhausted_evaluation_cannot_be_bypassed_with_editorial_intent(): void
    {
        $finalization = $this->finalizedResearch();
        $this->inventory($finalization);
        for ($failure = 1; $failure <= 3; $failure++) {
            $claim = app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now());
            try {
                app(RequestArticleEditorialReview::class)->handle($finalization->id);
                $this->fail('Running parent bypassed.');
            } catch (OpportunityUnavailable) {
                $this->assertSame(0, DB::table('content_article_editorial_requests')->count());
            }
            app(FinishContentOpportunityAttempt::class)->fail($claim->id, $claim->ownership_token, CarbonImmutable::now(), 'classifier_timeout');
            if ($failure < 3) {
                $this->travelTo($claim->fresh()->retry_at);
            }
        }
        $this->rejectSql(fn () => DB::table('content_article_editorial_requests')->insert(['parent_evaluation_id' => $claim->id, 'finalization_id' => $finalization->id, 'destination_id' => $finalization->destination_id, 'created_at' => CarbonImmutable::now()]));
        $this->assertSame('exhausted', $claim->fresh()->status);
    }

    public function test_model_and_database_cannot_substitute_a_guide_for_requested_article(): void
    {
        [$finalization] = $this->generalGuide();
        $request = app(RequestArticleEditorialReview::class)->handle($finalization->id);
        $claim = app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now(), $request->editorial_request_id);
        $owned = app(EvaluateContentOpportunity::class)->begin($claim->id, $claim->ownership_token, CarbonImmutable::now());
        $decision = $this->decision($owned->input->payload, 'destination_page');
        try {
            app(ValidateContentOpportunityResponse::class)->handle(json_encode(['decisions' => [$decision]]), $owned->input);
            $this->fail('Guide substitution accepted.');
        } catch (OpportunityUnavailable) {
            $this->assertSame(1, ContentOpportunity::count());
        }
        $this->rejectSql(fn () => DB::table('content_opportunities')->insert([
            'evaluation_id' => $claim->id, 'finalization_id' => $finalization->id, 'destination_id' => $finalization->destination_id,
            'attempt_id' => $owned->attemptId, 'inventory_snapshot_id' => $owned->input->payload['inventory']['snapshot_id'],
            'locale' => null, 'action' => 'create', 'content_type' => 'destination_page', 'priority' => 'low',
            'evidence_claim_ids' => json_encode($decision['evidence_claim_ids']), 'subject_fingerprint' => str_repeat('a', 64),
            'reason_code' => 'baseline_initial_surface_missing', 'created_at' => CarbonImmutable::now(),
        ]));
        $this->assertSame(1, ContentOpportunity::count());
    }

    private function rejectSql(callable $write): void
    {
        try {
            DB::transaction($write);
            $this->fail('Raw audit bypass accepted.');
        } catch (\PDOException $error) {
            $this->assertSame('45000', $error->errorInfo[0]);
        }
    }

    public function test_existing_article_and_foreign_destination_cannot_gain_another_editorial_scope(): void
    {
        $finalization = $this->finalizedResearch();
        $this->inventory($finalization);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article')]);
        $parent = $this->evaluate($finalization);
        try {
            app(RequestArticleEditorialReview::class)->handle($finalization->id);
            $this->fail('Existing article received another intent.');
        } catch (OpportunityUnavailable) {
            $this->assertSame(0, DB::table('content_article_editorial_requests')->count());
        }
        $this->rejectSql(fn () => DB::table('content_article_editorial_requests')->insert([
            'parent_evaluation_id' => $parent->id, 'finalization_id' => $finalization->id,
            'destination_id' => $finalization->destination_id, 'created_at' => CarbonImmutable::now(),
        ]));
        [$other, $guideParent] = $this->generalGuide();
        $this->rejectSql(fn () => DB::table('content_article_editorial_requests')->insert([
            'parent_evaluation_id' => $guideParent->id, 'finalization_id' => $other->id,
            'destination_id' => $finalization->destination_id, 'created_at' => CarbonImmutable::now(),
        ]));
    }
}
