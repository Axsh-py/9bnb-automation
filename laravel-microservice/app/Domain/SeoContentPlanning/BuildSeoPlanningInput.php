<?php

namespace App\Domain\SeoContentPlanning;

use Illuminate\Support\Facades\DB;

final class BuildSeoPlanningInput
{
    public function handle(int $evaluationId, int $policyId, int $snapshotId): PlanningInput
    {
        $json = DB::selectOne('SELECT build_seo_content_plan_input(?,?,?) AS payload', [$evaluationId, $policyId, $snapshotId])->payload;
        if (! is_string($json) || strlen($json) > 262144) {
            throw new PlanningUnavailable('planner_configuration');
        }

        return new PlanningInput(json_decode($json, true, 32, JSON_THROW_ON_ERROR));
    }
}
