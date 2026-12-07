<?php

namespace Tests\Feature;

use App\Domain\SeoContentPlanning\ClaimSeoContentPlan;
use App\Domain\SeoContentPlanning\DeterministicSeoStructure;
use App\Domain\SeoContentPlanning\EvaluateSeoContentPlan;
use App\Domain\SeoContentPlanning\FinishSeoPlanningAttempt;
use App\Domain\SeoContentPlanning\OwnedSeoPlanning;
use App\Domain\SeoContentPlanning\PersistSeoContentPlan;
use App\Domain\SeoContentPlanning\RecordSeoPlanningPolicy;
use App\Models\SeoContentPlan;
use App\Models\SeoContentPlanAttempt;
use App\Models\SeoContentPlanEvaluation;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Tests\Support\SeoPlanningFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class SeoContentPlanningDatabaseTest extends TestCase
{
    use SeoPlanningFixtures;
    use UsesResearchTestSchema;

    private function rejected(callable $operation, string $message = ''): void
    {
        try {
            DB::transaction($operation);
            $this->fail('Database accepted an invalid planning write: '.$message);
        } catch (\PDOException $error) {
            $this->assertContains($error->errorInfo[0], ['45000', '23000'], $error->getMessage());
        }
    }

    private function rawPlan(OwnedSeoPlanning $owned, array $override = []): int
    {
        $p = $owned->input->payload;
        $create = $p['opportunity']['action'] === 'create';
        $row = ['evaluation_id' => $owned->evaluationId, 'opportunity_id' => $p['opportunity']['id'], 'destination_id' => $p['destination']['id'],
            'attempt_id' => $owned->attemptId, 'inventory_snapshot_id' => $p['inventory']['snapshot_id'], 'policy_id' => $p['policy_id'],
            'locale' => $p['locale'], 'action' => $p['opportunity']['action'], 'content_type' => $p['opportunity']['content_type'],
            'target_content_id' => $p['target']['id'] ?? null, 'preserve_existing_slug' => ! $create,
            'slug_candidate' => $create ? DB::selectOne('SELECT seo_slug_candidate(?,?,100) AS slug', [$p['opportunity']['id'], $p['inventory']['snapshot_id']])->slug : null,
            'provider' => 'deterministic', 'model_name' => null, 'created_at' => CarbonImmutable::now(),
            'response' => json_encode(app(DeterministicSeoStructure::class)->handle($owned->input))];

        return DB::table('seo_content_plans')->insertGetId(array_replace($row, $override));
    }

    private function completeWithoutChildren(OwnedSeoPlanning $owned): void
    {
        DB::table('seo_content_plan_attempts')->where('id', $owned->attemptId)->update(['status' => 'completed', 'completed_at' => CarbonImmutable::now()]);
        DB::table('seo_content_plan_evaluations')->where('id', $owned->evaluationId)->update(['status' => 'completed', 'reason_code' => 'plan_created',
            'completed_at' => CarbonImmutable::now(), 'ownership_token' => null, 'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null]);
    }

    public function test_database_rejects_forged_plan_identity_target_locale_action_provider_and_slug(): void
    {
        $opportunity = $this->seoOpportunity();
        $foreign = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $owned = $this->ownedSeo($opportunity);
        foreach ([['opportunity_id' => $foreign->id], ['destination_id' => $foreign->destination_id], ['action' => 'update'], ['content_type' => 'article'],
            ['locale' => 'es'], ['target_content_id' => 123], ['policy_id' => 9999], ['attempt_id' => 9999], ['provider' => 'anthropic', 'model_name' => 'claude-sonnet-5'],
            ['slug_candidate' => '../../private'], ['slug_candidate' => 'https://cms.example'], ['slug_candidate' => 'forged-slug'], ['created_txid' => 1]] as $change) {
            $this->rejected(fn () => $this->rawPlan($owned, $change), json_encode($change));
            $this->assertSame(0, SeoContentPlan::count());
        }
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));
    }

    public function test_database_rejects_unsupported_schema_enums_evidence_prose_and_excess_children(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $owned = $this->ownedSeo($opportunity);
        $base = app(DeterministicSeoStructure::class)->handle($owned->input);
        foreach ([['search_intent', 'transactional'], ['update_scope', 'full_rewrite'], ['schema_intents', ['Product']], ['body', 'Article prose'],
            ['primary_topic.evidence_claim_ids', [9999]], ['outline.0.h2.evidence_claim_ids', [9999]], ['seo_title.text', '10 minutes from the airport'],
            ['supporting_topics', array_fill(0, 9, $base['primary_topic'])], ['outline', array_fill(0, 13, $base['outline'][0])],
            ['outline.0.h3', array_fill(0, 5, $base['outline'][0]['h2'])], ['faq_questions', array_fill(0, 9, $owned->input->payload['catalogue']['questions'][0])],
            ['supporting_topics', [$base['primary_topic']]], ['schema_intents', null]] as [$path, $value]) {
            $response = $base;
            data_set($response, $path, $value);
            $this->rejected(fn () => $this->rawPlan($owned, ['response' => json_encode($response)]), $path);
        }
        $this->assertSame(0, SeoContentPlan::count());
    }

    public function test_partial_plan_partial_completion_and_forged_attempt_accounting_cannot_commit(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $owned = $this->ownedSeo($opportunity);
        $this->rejected(fn () => $this->rawPlan($owned));
        $this->rejected(function () use ($owned) {
            $this->rawPlan($owned);
            $this->completeWithoutChildren($owned);
        });
        $this->rejected(fn () => $this->completeWithoutChildren($owned));
        $this->rejected(fn () => DB::table('seo_content_plan_evaluations')->where('id', $owned->evaluationId)->update(['failure_count' => 1]));
        $this->assertSame(0, SeoContentPlan::count());
        $this->assertSame('running', SeoContentPlanEvaluation::sole()->status);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));
    }

    public function test_cross_opportunity_evidence_is_rejected_even_when_claim_is_otherwise_valid(): void
    {
        $opportunity = $this->seoOpportunity();
        $foreign = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $owned = $this->ownedSeo($opportunity);
        $binding = DB::table('content_opportunity_evidence')->where('opportunity_id', $foreign->id)->first();
        $this->rejected(function () use ($owned, $opportunity, $binding) {
            $id = $this->rawPlan($owned);
            DB::table('seo_content_plan_evidence')->insert(['plan_id' => $id, 'opportunity_id' => $opportunity->id,
                'field_path' => 'source', 'evidence_claim_id' => $binding->evidence_claim_id, 'assessment_decision_id' => $binding->assessment_decision_id]);
        });
        $this->assertSame(0, DB::table('seo_content_plan_evidence')->count());
    }

    public function test_middle_child_failure_rolls_back_all_rows_then_clean_retry_succeeds(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $owned = $this->ownedSeo($opportunity);
        $response = app(DeterministicSeoStructure::class)->handle($owned->input);
        $response['outline'][] = ['h2' => $owned->input->payload['catalogue']['headings'][1], 'h3' => []];
        DB::unprepared("CREATE TRIGGER seo_test_failure BEFORE INSERT ON seo_content_plan_sections FOR EACH ROW BEGIN IF NEW.position=1 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='injected middle child failure'; END IF; END");
        try {
            app(PersistSeoContentPlan::class)->handle($owned, $response, CarbonImmutable::now());
            $this->fail('Injected child failure did not run.');
        } catch (QueryException $error) {
            $this->assertStringContainsString('injected middle child failure', $error->getMessage());
        }
        foreach (['seo_content_plans', 'seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence'] as $table) {
            $this->assertSame(0, DB::table($table)->count(), $table);
        }
        $this->assertTrue(app(FinishSeoPlanningAttempt::class)->fail($owned->evaluationId, $owned->ownershipToken, CarbonImmutable::now()));
        DB::unprepared('DROP TRIGGER seo_test_failure');
        $this->travelTo(SeoContentPlanEvaluation::sole()->retry_at);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($this->ownedSeo($opportunity)));
        $this->assertSame(1, SeoContentPlan::count());
        $this->assertSame(2, SeoContentPlanAttempt::count());
        Http::assertNothingSent();
    }

    public function test_completed_audit_children_and_input_are_immutable_and_canonical_identity_is_unique(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $owned = $this->ownedSeo($opportunity);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));
        $plan = SeoContentPlan::sole();
        foreach (['seo_content_plans', 'seo_content_plan_evaluations', 'seo_content_plan_attempts', 'seo_content_plan_inputs',
            'seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_evidence', 'seo_content_planning_policies'] as $table) {
            $row = DB::table($table)->first();
            $column = array_key_first((array) $row);
            $this->rejected(fn () => DB::table($table)->update([$column => $row->{$column}]));
            $this->rejected(fn () => DB::table($table)->delete());
        }
        $this->rejected(fn () => DB::table('seo_content_plan_topics')->insert(['plan_id' => $plan->id, 'position' => 1, 'text' => 'Forged topic', 'evidence_claim_ids' => '[]']));
        $this->rejected(fn () => DB::table('seo_content_plan_evaluations')->insert(['opportunity_id' => $opportunity->id,
            'destination_id' => $opportunity->destination_id, 'max_failures' => 3]));
        $this->rejected(fn () => $this->rawPlan($owned));
        $this->assertSame(1, SeoContentPlan::count());
    }

    public function test_forged_destination_and_upstream_owner_token_are_rejected(): void
    {
        $opportunity = $this->seoOpportunity();
        $foreign = $this->seoOpportunity();
        $this->seoPolicy();
        $this->rejected(fn () => DB::table('seo_content_plan_evaluations')->insert(['opportunity_id' => $opportunity->id,
            'destination_id' => $foreign->destination_id, 'max_failures' => 3]));
        $evaluation = SeoContentPlanEvaluation::create(['opportunity_id' => $opportunity->id, 'destination_id' => $opportunity->destination_id,
            'max_failures' => 3, 'created_at' => CarbonImmutable::now()])->fresh();
        $token = DB::table('content_opportunity_attempts')->where('id', $opportunity->attempt_id)->value('ownership_token');
        $this->rejected(fn () => DB::table('seo_content_plan_evaluations')->where('id', $evaluation->id)->update(['status' => 'running',
            'ownership_token' => $token, 'attempt_count' => 1, 'claimed_at' => CarbonImmutable::now(), 'lease_expires_at' => CarbonImmutable::now()->addMinutes(5)]));
        $this->assertTrue(Str::isUuid($token));
    }

    public function test_invalid_policy_is_rejected_by_database_without_switching_active_version(): void
    {
        $policy = $this->seoPolicy();
        foreach ([['mode', null], ['enabled', null], ['limits.title', 1000], ['max_failures', 100], ['create_locale', ''],
            ['locales.en.questions', ['An answer.']], ['locales.en.topics', ['https://cms.example/preview?token=fixture']]] as [$path, $value]) {
            $payload = $policy->payload;
            data_set($payload, $path, $value);
            $this->rejected(fn () => DB::table('seo_content_planning_policies')->insert(['payload' => json_encode($payload)]), $path);
            $this->assertSame($policy->id, DB::table('seo_content_planning_policy_state')->value('policy_id'));
        }
        $this->assertSame($policy->id, app(RecordSeoPlanningPolicy::class)->handle($policy->payload)->id);
    }

    public function test_raw_stale_attempt_cannot_write_plan_after_replacement_claim(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $old = $this->ownedSeo($opportunity);
        $this->travelTo($this->researchNow->addMinutes(6));
        app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now());
        $this->travelTo(SeoContentPlanEvaluation::sole()->retry_at);
        $replacement = $this->ownedSeo($opportunity);
        $this->rejected(fn () => $this->rawPlan($old));
        $this->assertSame(0, SeoContentPlan::count());
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($replacement));
        $this->assertSame($replacement->attemptId, SeoContentPlan::sole()->attempt_id);
    }
}
