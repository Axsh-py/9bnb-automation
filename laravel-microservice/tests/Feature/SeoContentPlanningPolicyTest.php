<?php

namespace Tests\Feature;

use App\Domain\SeoContentPlanning\ClaimSeoContentPlan;
use App\Domain\SeoContentPlanning\DeterministicSeoStructure;
use App\Domain\SeoContentPlanning\DispatchSeoContentPlans;
use App\Domain\SeoContentPlanning\EvaluateSeoContentPlan;
use App\Domain\SeoContentPlanning\PlanningInput;
use App\Domain\SeoContentPlanning\PlanningUnavailable;
use App\Domain\SeoContentPlanning\RecordSeoPlanningPolicy;
use App\Domain\SeoContentPlanning\ValidateSeoPlanResponse;
use App\Models\SeoContentPlan;
use App\Models\SeoContentPlanEvaluation;
use App\Models\SeoContentPlanningPolicy;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\Support\SeoPlanningFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class SeoContentPlanningPolicyTest extends TestCase
{
    use SeoPlanningFixtures;
    use UsesResearchTestSchema;

    public function test_same_policy_replays_without_new_version_and_changed_policy_discards_inflight_output(): void
    {
        $opportunity = $this->seoOpportunity();
        $original = $this->seoPolicy();
        $this->assertSame($original->id, app(RecordSeoPlanningPolicy::class)->handle(array_reverse($original->payload, true))->id);
        $this->assertSame(1, SeoContentPlanningPolicy::count());
        $owned = $this->ownedSeo($opportunity);
        $this->fakeSeo(function (PlanningInput $input) use ($original) {
            $next = $original->payload;
            $next['limits']['title'] = 60;
            app(RecordSeoPlanningPolicy::class)->handle($next);

            return app(DeterministicSeoStructure::class)->handle($input);
        });
        $this->assertFalse(app(EvaluateSeoContentPlan::class)->execute($owned));
        $evaluation = SeoContentPlanEvaluation::sole();
        $this->assertSame('policy_changed', $evaluation->reason_code);
        $this->assertSame(0, $evaluation->failure_count);
        $this->assertSame(0, SeoContentPlan::count());
        $this->travelTo($evaluation->retry_at);
        $next = $this->ownedSeo($opportunity);
        $this->assertNotSame($owned->input->payload['policy_fingerprint'], $next->input->payload['policy_fingerprint']);
        $this->fakeSeo();
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($next));
    }

    public function test_locale_wait_is_not_redispatched_until_relevant_policy_changes(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['create_locale' => null]);
        $evaluation = app(ClaimSeoContentPlan::class)->handle($opportunity->id, $this->researchNow);
        app(EvaluateSeoContentPlan::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->travelTo($evaluation->fresh()->retry_at);
        Bus::fake();
        $this->assertSame(0, app(DispatchSeoContentPlans::class)->handle(CarbonImmutable::now()));
        $this->assertNull(app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now()));
        $this->seoPolicy(['mode' => 'deterministic']);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($this->ownedSeo($opportunity)));
        $this->assertSame('en', SeoContentPlan::sole()->locale);
        Http::assertNothingSent();
    }

    public function test_unknown_exact_target_locale_waits_for_explicit_pack_without_translation(): void
    {
        $opportunity = $this->seoOpportunity(action: 'update', item: array_replace($this->inventoryItem(), ['locale' => 'en-GB']));
        $policy = $this->seoPolicy(['mode' => 'deterministic']);
        $evaluation = app(ClaimSeoContentPlan::class)->handle($opportunity->id, $this->researchNow);
        $this->assertNull(app(EvaluateSeoContentPlan::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow));
        $this->assertSame('locale_policy_unavailable', $evaluation->fresh()->reason_code);
        $updated = $policy->payload;
        $updated['locales']['en-GB'] = $updated['locales']['en'];
        app(RecordSeoPlanningPolicy::class)->handle($updated);
        $this->travelTo($evaluation->fresh()->retry_at);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($this->ownedSeo($opportunity)));
        $this->assertSame('en-GB', SeoContentPlan::sole()->locale);
        Http::assertNothingSent();
    }

    public function test_nonmeaningful_only_update_cannot_become_full_rewrite(): void
    {
        $opportunity = $this->seoOpportunity(action: 'update', classification: 'new_nonmeaningful');
        $this->seoPolicy(['mode' => 'deterministic']);
        $owned = $this->ownedSeo($opportunity);
        $this->assertNotContains('full_rewrite', $owned->input->payload['allowed_update_scopes']);
        $response = app(DeterministicSeoStructure::class)->handle($owned->input);
        $response['update_scope'] = 'full_rewrite';
        $this->assertSame(0, DB::selectOne('SELECT `seo_validate_response`(CAST(? AS JSON), CAST(? AS JSON)) AS `valid`', [$owned->input->json(), json_encode($response)])->valid);
        try {
            app(ValidateSeoPlanResponse::class)->handle(json_encode($response), $owned->input);
            $this->fail('Unsupported full rewrite accepted.');
        } catch (PlanningUnavailable) {
            $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));
            $this->assertSame('metadata_refresh', SeoContentPlan::sole()->response['update_scope']);
        }
    }

    public function test_disabled_feature_and_invalid_identity_make_zero_calls(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy();
        config(['seo_content_planning.enabled' => false]);
        Bus::fake();
        $this->assertNull(app(ClaimSeoContentPlan::class)->handle($opportunity->id, $this->researchNow));
        $this->assertSame(0, app(DispatchSeoContentPlans::class)->handle($this->researchNow));
        config(['seo_content_planning.enabled' => true]);
        $this->assertNull(app(ClaimSeoContentPlan::class)->handle(PHP_INT_MAX, $this->researchNow));
        $this->assertSame(0, SeoContentPlanEvaluation::count());
        Bus::assertNothingDispatched();
        Http::assertNothingSent();
    }

    public function test_impossible_text_limits_defer_before_creating_manifest_or_calling_ai(): void
    {
        $opportunity = $this->seoOpportunity();
        $policy = config('seo_content_planning.policy');
        $policy['limits']['title'] = 1;
        $this->seoPolicy(['limits' => $policy['limits']]);
        $evaluation = app(ClaimSeoContentPlan::class)->handle($opportunity->id, $this->researchNow);
        $this->assertNull(app(EvaluateSeoContentPlan::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow));
        $this->assertSame('policy_wait', $evaluation->fresh()->status);
        $this->assertSame('policy_unavailable', $evaluation->fresh()->reason_code);
        $this->assertSame(0, DB::table('seo_content_plan_inputs')->count());
        Http::assertNothingSent();
    }
}
