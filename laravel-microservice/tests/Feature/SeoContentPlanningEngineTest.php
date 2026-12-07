<?php

namespace Tests\Feature;

use App\Domain\SeoContentPlanning\ClaimSeoContentPlan;
use App\Domain\SeoContentPlanning\DeterministicSeoStructure;
use App\Domain\SeoContentPlanning\EvaluateSeoContentPlan;
use App\Models\SeoContentPlan;
use App\Models\SeoContentPlanEvaluation;
use App\Models\SeoContentPlanInput;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\Support\SeoPlanningFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class SeoContentPlanningEngineTest extends TestCase
{
    use SeoPlanningFixtures;
    use UsesResearchTestSchema;

    public function test_exact_baseline_opportunity_produces_one_immutable_grounded_plan(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy();
        $owned = $this->ownedSeo($opportunity);
        $audit = $this->upstreamAudit();
        $response = app(DeterministicSeoStructure::class)->handle($owned->input);
        $this->assertSame(1, DB::selectOne('SELECT `seo_validate_response`(CAST(? AS JSON), CAST(? AS JSON)) AS `valid`', [$owned->input->json(), json_encode($response)])->valid);
        $this->fakeSeo();
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));
        $plan = SeoContentPlan::sole();
        $this->assertSame($opportunity->id, $plan->opportunity_id);
        $this->assertSame('create', $plan->action);
        $this->assertSame('en', $plan->locale);
        $this->assertSame('initial_structure', $plan->response['update_scope']);
        $this->assertMatchesRegularExpression('/^[a-z0-9]+(-[a-z0-9]+)*$/', $plan->slug_candidate);
        $this->assertFalse($plan->preserve_existing_slug);
        $this->assertSame('completed', SeoContentPlanEvaluation::sole()->status);
        $this->assertSame($owned->input->payload, SeoContentPlanInput::sole()->payload);
        $this->assertSame($opportunity->evidence_claim_ids, DB::table('seo_content_plan_evidence')->where('field_path', 'source')->orderBy('evidence_claim_id')->pluck('evidence_claim_id')->all());
        $this->assertEquals($audit, $this->upstreamAudit());
        $this->assertFalse(app(EvaluateSeoContentPlan::class)->execute($owned));
        $this->assertNull(app(ClaimSeoContentPlan::class)->handle($opportunity->id, $this->researchNow));
        Http::assertSentCount(1);
    }

    public function test_missing_create_locale_waits_without_ai_or_inferred_mexico_language(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['create_locale' => null]);
        $evaluation = app(ClaimSeoContentPlan::class)->handle($opportunity->id, $this->researchNow);
        $this->assertNull(app(EvaluateSeoContentPlan::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow));
        $this->assertSame('policy_wait', $evaluation->fresh()->status);
        $this->assertSame('locale_policy_unavailable', $evaluation->fresh()->reason_code);
        $this->assertSame(0, $evaluation->fresh()->failure_count);
        $this->assertSame(0, SeoContentPlanInput::count());
        $this->assertSame(0, SeoContentPlan::count());
        Http::assertNothingSent();
    }

    public function test_explicit_deterministic_mode_completes_without_paid_calls(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($this->ownedSeo($opportunity)));
        $this->assertSame('deterministic', SeoContentPlan::sole()->provider);
        $this->assertNull(SeoContentPlan::sole()->model_name);
        Http::assertNothingSent();
    }

    public function test_nested_h3_topics_and_questions_persist_with_exact_order_and_readable_relations(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy();
        $owned = $this->ownedSeo($opportunity);
        $this->fakeSeo(function ($input) {
            $response = app(DeterministicSeoStructure::class)->handle($input);
            $response['supporting_topics'] = [$input->payload['catalogue']['phrases'][1]];
            $response['outline'][0]['h3'] = [$input->payload['catalogue']['headings'][1]];
            $response['outline'][] = ['h2' => $input->payload['catalogue']['headings'][2], 'h3' => []];
            $response['faq_questions'] = [$input->payload['catalogue']['questions'][0]];

            return $response;
        });
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));
        $plan = SeoContentPlan::sole();
        $this->assertSame($opportunity->id, $plan->opportunity->id);
        $this->assertCount(2, $plan->topics);
        $this->assertCount(1, $plan->faqQuestions);
        $this->assertCount(3, $plan->sections);
        $this->assertSame([2, 3, 2], $plan->sections->pluck('level')->all());
        $this->assertSame(0, $plan->sections[1]->parent_position);
        $this->assertSame('Verified information', $plan->sections[1]->text);
        $this->assertNotEmpty($plan->evidence);
    }
}
