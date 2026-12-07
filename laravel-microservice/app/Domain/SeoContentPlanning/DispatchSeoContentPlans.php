<?php

namespace App\Domain\SeoContentPlanning;

use App\Jobs\EvaluateClaimedSeoContentPlan;
use App\Models\SeoContentPlanningPolicy;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Throwable;

final class DispatchSeoContentPlans
{
    public function __construct(private ClaimSeoContentPlan $claim, private FinishSeoPlanningAttempt $finish) {}

    public function handle(CarbonImmutable $now): int
    {
        if (! config('seo_content_planning.enabled')) {
            return 0;
        }
        $policy = SeoContentPlanningPolicy::find(DB::table('seo_content_planning_policy_state')->value('policy_id'));
        if ($policy === null || ! $policy->payload['enabled']) {
            return 0;
        }
        $initial = DB::table('content_opportunities')->whereRaw('`seo_plan_due`(`id`, ?, NULL)', [$now])
            ->selectRaw('`id` AS `opportunity_id`, `destination_id` AS `destination_id`, `created_at` AS `created_at`, app_integer(NULL, \'bigint\') AS `editorial_revision_id`');
        $revisions = DB::table('seo_content_plan_evaluations')->whereNotNull('editorial_revision_id')
            ->whereRaw('id = (SELECT max(latest.id) FROM seo_content_plan_evaluations latest WHERE latest.editorial_revision_id = seo_content_plan_evaluations.editorial_revision_id)')
            ->whereRaw('seo_plan_due(opportunity_id,?,editorial_revision_id)', [$now])
            ->select('opportunity_id', 'destination_id', 'created_at', 'editorial_revision_id');
        $candidates = $initial->unionAll($revisions)->orderBy('destination_id')->orderBy('created_at')
            ->orderBy('opportunity_id')->limit($policy->payload['dispatch_limit'])->get();
        $count = 0;
        foreach ($candidates as $candidate) {
            $evaluation = $this->claim->handle($candidate->opportunity_id, $now, $candidate->editorial_revision_id);
            if ($evaluation === null) {
                continue;
            }
            try {
                Bus::dispatch(new EvaluateClaimedSeoContentPlan($evaluation->id, $evaluation->ownership_token));
                $count++;
            } catch (Throwable) {
                $this->finish->fail($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now(), 'dispatch_failed');
            }
        }

        return $count;
    }
}
