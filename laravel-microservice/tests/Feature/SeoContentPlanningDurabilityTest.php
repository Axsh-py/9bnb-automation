<?php

namespace Tests\Feature;

use App\Domain\SeoContentPlanning\ClaimSeoContentPlan;
use App\Domain\SeoContentPlanning\EvaluateSeoContentPlan;
use App\Domain\SeoContentPlanning\FinishSeoPlanningAttempt;
use App\Models\ContentOpportunity;
use App\Models\DestinationResearchFinalization;
use App\Models\SeoContentPlan;
use App\Models\SeoContentPlanEvaluation;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\Support\SeoPlanningFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class SeoContentPlanningDurabilityTest extends TestCase
{
    use SeoPlanningFixtures;
    use UsesResearchTestSchema;

    public function test_old_opportunity_survives_new_research_and_new_opportunity_without_latest_pointer_requirement(): void
    {
        $old = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $claimed = app(ClaimSeoContentPlan::class)->handle($old->id, CarbonImmutable::now());
        app(FinishSeoPlanningAttempt::class)->fail($claimed->id, $claimed->ownership_token, CarbonImmutable::now(), 'planner_unavailable');
        $oldFinalization = DestinationResearchFinalization::findOrFail($old->finalization_id);
        $next = $this->continueFinalization($oldFinalization, 'Puebla museum hours changed on '.$oldFinalization->next_research_at->subDay()->toDateString().'.', 'new_meaningful');
        $this->inventory($next);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article')]);
        $newEvaluation = $this->evaluate($next);
        $new = ContentOpportunity::where('evaluation_id', $newEvaluation->id)->sole();
        $audit = $this->upstreamAudit();
        $oldOwned = $this->ownedSeo($old);
        $newOwned = $this->ownedSeo($new);
        $this->assertSame($old->finalization_id, $oldOwned->input->payload['opportunity']['finalization_id']);
        $this->assertSame($old->evidence_claim_ids, array_column($oldOwned->input->payload['claims'], 'evidence_claim_id'));
        $this->assertNotSame($oldOwned->input->payload['claims'], $newOwned->input->payload['claims']);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($newOwned));
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($oldOwned));
        $this->assertSame(2, SeoContentPlan::count());
        $this->assertSame('completed', SeoContentPlanEvaluation::where('opportunity_id', $old->id)->sole()->status);
        $this->assertEquals($audit, $this->upstreamAudit());
    }

    public function test_two_article_subjects_from_same_finalization_receive_independent_plans_and_exact_evidence(): void
    {
        $finalization = $this->distinctMeaningfulFinalization();
        $this->inventory($finalization);
        $this->fakeOpportunities(function ($input) {
            $decisions = [];
            foreach (array_slice($input['claims'], 0, 2) as $claim) {
                $row = $this->decision($input, 'article');
                $row['evidence_claim_ids'] = [$claim['evidence_claim_id']];
                $decisions[] = $row;
            }

            return $decisions;
        });
        $upstream = $this->evaluate($finalization);
        $this->seoPolicy(['mode' => 'deterministic']);
        $opportunities = ContentOpportunity::where('evaluation_id', $upstream->id)->orderBy('id')->get();
        $this->assertCount(2, $opportunities);
        foreach ($opportunities as $opportunity) {
            $owned = $this->ownedSeo($opportunity);
            $this->assertSame($opportunity->evidence_claim_ids, array_column($owned->input->payload['claims'], 'evidence_claim_id'));
            $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));
        }
        $plans = SeoContentPlan::orderBy('id')->get();
        $this->assertCount(2, $plans);
        $this->assertNotSame($plans[0]->response['primary_topic'], $plans[1]->response['primary_topic']);
        $this->assertNotSame($plans[0]->slug_candidate, $plans[1]->slug_candidate);
        $this->assertSame(2, DB::table('seo_content_plan_evidence')->where('field_path', 'source')->count());
    }

    public function test_faq_plan_has_questions_only_and_keeps_upstream_singleton_semantics(): void
    {
        $opportunity = $this->seoOpportunity(type: 'faq');
        $this->seoPolicy(['mode' => 'deterministic']);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($this->ownedSeo($opportunity)));
        $plan = SeoContentPlan::sole();
        $this->assertSame('faq', $plan->content_type);
        $this->assertSame(['FAQPage'], $plan->response['schema_intents']);
        $this->assertNotEmpty($plan->response['faq_questions']);
        $this->assertSame(1, DB::table('seo_content_plan_faq_questions')->count());
        foreach ($plan->response['faq_questions'] as $question) {
            $this->assertSame(['text', 'evidence_claim_ids'], array_keys($question));
            $this->assertStringEndsWith('?', $question['text']);
        }
        try {
            DB::transaction(fn () => DB::table('seo_content_plan_faq_questions')->where('plan_id', $plan->id)->update(['text' => 'Changed question?']));
            $this->fail('Completed FAQ question was mutable.');
        } catch (\PDOException $error) {
            $this->assertSame('45000', $error->errorInfo[0]);
        }
        $this->assertSame('create', $opportunity->fresh()->action);
        Http::assertNothingSent();
    }
}
