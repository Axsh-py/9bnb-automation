<?php

namespace App\Domain\SeoContentPlanning;

use App\Models\SeoContentPlan;
use App\Models\SeoContentPlanAttempt;
use App\Models\SeoContentPlanEvaluation;
use App\Models\SeoContentPlanInput;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class PersistSeoContentPlan
{
    public function __construct(private FinishSeoPlanningAttempt $finish, private ValidateSeoPlanResponse $validate) {}

    public function discardChanged(OwnedSeoPlanning $owned, CarbonImmutable $now): bool
    {
        return DB::transaction(function () use ($owned, $now) {
            $evaluation = SeoPlanningOwnership::lockOwned($owned->evaluationId, $owned->ownershipToken, $now);
            if ($evaluation !== null) {
                $this->discard($evaluation, $owned, $now);
            }

            return false;
        }, 3);
    }

    private function discard(SeoContentPlanEvaluation $evaluation, OwnedSeoPlanning $owned, CarbonImmutable $now): void
    {
        $reason = ! config('seo_content_planning.enabled') ? 'feature_disabled'
            : (DB::table('seo_content_planning_policy_state')->value('policy_id') !== $owned->input->payload['policy_id'] ? 'policy_changed' : 'inventory_changed');
        $this->finish->release($evaluation, $now, 'discarded', $reason);
    }

    public function handle(OwnedSeoPlanning $owned, array $response, CarbonImmutable $now): bool
    {
        return DB::transaction(function () use ($owned, $response, $now) {
            $evaluation = SeoPlanningOwnership::lockOwned($owned->evaluationId, $owned->ownershipToken, $now);
            if ($evaluation === null) {
                return false;
            }
            $manifest = SeoContentPlanInput::where('attempt_id', $owned->attemptId)->where('evaluation_id', $evaluation->id)
                ->where('input_token', $owned->inputToken)->where('input_hash', $owned->inputHash)->first();
            if ($manifest === null || $manifest->payload !== $owned->input->payload) {
                throw new PlanningUnavailable('planner_configuration');
            }
            if (! config('seo_content_planning.enabled') || ! DB::selectOne('SELECT `seo_input_current`(JSON_OBJECT(\'attempt_id\', `m`.`attempt_id`, \'evaluation_id\', `m`.`evaluation_id`, \'input_token\', `m`.`input_token`, \'policy_id\', `m`.`policy_id`, \'inventory_snapshot_id\', `m`.`inventory_snapshot_id`, \'frozen_at\', CONCAT(TRIM(TRAILING \'.\' FROM TRIM(TRAILING \'0\' FROM DATE_FORMAT(`m`.`frozen_at`, \'%Y-%m-%dT%H:%i:%s.%f\'))), \'+00:00\'), \'payload\', CAST(`m`.`payload` AS JSON), \'input_hash\', `m`.`input_hash`), ?) AS `current` FROM `seo_content_plan_inputs` AS `m` WHERE (`m`.`attempt_id` = ?)', [$now, $owned->attemptId])->current) {
                $this->discard($evaluation, $owned, $now);

                return false;
            }
            $response = $this->validate->handle(json_encode($response, JSON_THROW_ON_ERROR), $owned->input);
            $p = $manifest->payload;
            $opportunity = $p['opportunity'];
            $create = $opportunity['action'] === 'create';
            $plan = SeoContentPlan::create(['evaluation_id' => $evaluation->id, 'opportunity_id' => $evaluation->opportunity_id,
                'destination_id' => $evaluation->destination_id, 'attempt_id' => $owned->attemptId, 'inventory_snapshot_id' => $manifest->inventory_snapshot_id,
                'policy_id' => $manifest->policy_id, 'locale' => $p['locale'], 'action' => $opportunity['action'], 'content_type' => $opportunity['content_type'],
                'target_content_id' => $p['target']['id'] ?? null, 'preserve_existing_slug' => ! $create,
                'slug_candidate' => $create ? DB::selectOne('SELECT seo_slug_candidate(?,?,?) AS slug', [$evaluation->opportunity_id, $manifest->inventory_snapshot_id, $p['policy']['limits']['slug']])->slug : null,
                'provider' => $p['policy']['mode'] === 'deterministic' ? 'deterministic' : 'anthropic',
                'model_name' => $p['policy']['mode'] === 'deterministic' ? null : $p['policy']['model'], 'response' => $response, 'created_at' => $now]);
            $claims = array_column($p['claims'], null, 'evidence_claim_id');
            foreach (ValidateSeoPlanResponse::fields($response) as $field) {
                $row = ['plan_id' => $plan->id, 'position' => $field['position'], 'text' => $field['node']['text'],
                    'evidence_claim_ids' => json_encode($field['node']['evidence_claim_ids'], JSON_THROW_ON_ERROR)];
                if ($field['kind'] === 'topic') {
                    DB::table('seo_content_plan_topics')->insert($row);
                } elseif (in_array($field['kind'], ['h2', 'h3'], true)) {
                    DB::table('seo_content_plan_sections')->insert($row + ['level' => $field['kind'] === 'h2' ? 2 : 3, 'parent_position' => $field['parent_position']]);
                } elseif ($field['kind'] === 'faq') {
                    DB::table('seo_content_plan_faq_questions')->insert($row);
                }
                foreach ($field['node']['evidence_claim_ids'] as $claimId) {
                    $this->bind($plan, $field['path'], $claims[$claimId]);
                }
            }
            foreach ($claims as $claim) {
                $this->bind($plan, 'source', $claim);
            }
            SeoContentPlanAttempt::findOrFail($owned->attemptId)->update(['status' => 'completed', 'completed_at' => $now]);
            $evaluation->update(['status' => 'completed', 'reason_code' => 'plan_created', 'completed_at' => $now,
                'ownership_token' => null, 'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null]);

            return true;
        }, 3);
    }

    private function bind(SeoContentPlan $plan, string $path, array $claim): void
    {
        DB::table('seo_content_plan_evidence')->insert(['plan_id' => $plan->id, 'opportunity_id' => $plan->opportunity_id,
            'field_path' => $path, 'evidence_claim_id' => $claim['evidence_claim_id'], 'assessment_decision_id' => $claim['assessment_decision_id']]);
    }
}
