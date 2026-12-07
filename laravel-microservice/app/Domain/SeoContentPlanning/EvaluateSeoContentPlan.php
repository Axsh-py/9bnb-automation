<?php

namespace App\Domain\SeoContentPlanning;

use App\Models\SeoContentPlanAttempt;
use App\Models\SeoContentPlanEvaluation;
use App\Models\SeoContentPlanInput;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class EvaluateSeoContentPlan
{
    public function __construct(private BuildSeoPlanningInput $builder, private FinishSeoPlanningAttempt $finish,
        private PlanSeoContent $planner, private ValidateSeoPlanResponse $validate, private PersistSeoContentPlan $persist,
        private DeterministicSeoStructure $deterministic) {}

    public function begin(int $id, string $token, CarbonImmutable $now): ?OwnedSeoPlanning
    {
        return DB::transaction(function () use ($id, $token, $now) {
            $evaluation = SeoPlanningOwnership::lockOwned($id, $token, $now);
            if ($evaluation === null || $evaluation->executing_at !== null) {
                return null;
            }
            $attempt = SeoContentPlanAttempt::where('evaluation_id', $id)->where('attempt_number', $evaluation->attempt_count)->lockForUpdate()->sole();
            $policyId = DB::table('seo_content_planning_policy_state')->value('policy_id');
            $snapshotId = DB::table('content_inventory_scopes')->where('destination_id', $evaluation->destination_id)->value('current_snapshot_id');
            $reason = ! config('seo_content_planning.enabled') ? 'feature_disabled'
                : ($policyId !== $attempt->policy_id ? 'policy_changed'
                    : DB::selectOne('SELECT seo_planning_reason(?,?,?,?) AS reason', [$evaluation->opportunity_id, $policyId, $snapshotId, $now])->reason);
            if ($reason !== null) {
                $this->finish->release($evaluation, $now, 'deferred', $reason);

                return null;
            }
            $input = $this->builder->handle($id, $policyId, $snapshotId);
            // Ensure at least one safe bounded structure is possible before spending
            // a provider call. Tight limits or missing usable labels require policy recovery.
            try {
                $this->validate->handle(json_encode($this->deterministic->handle($input), JSON_THROW_ON_ERROR), $input);
            } catch (PlanningUnavailable) {
                $this->finish->release($evaluation, $now, 'deferred', 'policy_unavailable');

                return null;
            }
            $inputToken = (string) Str::uuid();
            $evaluation->update(['executing_at' => $now]);
            $attempt->update(['executing_at' => $now, 'input_token' => $inputToken]);
            $manifest = SeoContentPlanInput::create(['attempt_id' => $attempt->id, 'evaluation_id' => $id, 'input_token' => $inputToken,
                'policy_id' => $policyId, 'inventory_snapshot_id' => $snapshotId, 'frozen_at' => $now, 'payload' => $input->payload])->fresh();

            return new OwnedSeoPlanning($id, $attempt->id, $token, $inputToken, $manifest->input_hash, $input);
        }, 3);
    }

    public function execute(OwnedSeoPlanning $owned): bool
    {
        if (DB::transactionLevel() !== 0) {
            throw new PlanningUnavailable('planner_configuration');
        }
        // A fabricated DTO cannot supply arbitrary facts, titles or policy to the provider.
        $manifest = SeoContentPlanInput::where('attempt_id', $owned->attemptId)->where('evaluation_id', $owned->evaluationId)
            ->where('input_token', $owned->inputToken)->where('input_hash', $owned->inputHash)->first();
        if ($manifest === null || $manifest->payload !== $owned->input->payload) {
            throw new PlanningUnavailable('planner_configuration');
        }
        if (! SeoContentPlanEvaluation::whereKey($owned->evaluationId)->where('ownership_token', $owned->ownershipToken)
            ->where('status', 'running')->where('lease_expires_at', '>', CarbonImmutable::now())->whereRaw('(`lease_expires_at` > UTC_TIMESTAMP(6))')->exists()) {
            return false;
        }
        if (! config('seo_content_planning.enabled') || ! DB::selectOne('SELECT `seo_input_current`(JSON_OBJECT(\'attempt_id\', `m`.`attempt_id`, \'evaluation_id\', `m`.`evaluation_id`, \'input_token\', `m`.`input_token`, \'policy_id\', `m`.`policy_id`, \'inventory_snapshot_id\', `m`.`inventory_snapshot_id`, \'frozen_at\', CONCAT(TRIM(TRAILING \'.\' FROM TRIM(TRAILING \'0\' FROM DATE_FORMAT(`m`.`frozen_at`, \'%Y-%m-%dT%H:%i:%s.%f\'))), \'+00:00\'), \'payload\', CAST(`m`.`payload` AS JSON), \'input_hash\', `m`.`input_hash`), ?) AS `current` FROM `seo_content_plan_inputs` AS `m` WHERE (`m`.`attempt_id` = ?)',
            [CarbonImmutable::now(), $owned->attemptId])->current) {
            return $this->persist->discardChanged($owned, CarbonImmutable::now());
        }
        $response = $owned->input->payload['policy']['mode'] === 'deterministic'
            ? $this->deterministic->handle($owned->input) : $this->planner->handle($owned->input);
        $response = $this->validate->handle(json_encode($response, JSON_THROW_ON_ERROR), $owned->input);

        return $this->persist->handle($owned, $response, CarbonImmutable::now());
    }
}
