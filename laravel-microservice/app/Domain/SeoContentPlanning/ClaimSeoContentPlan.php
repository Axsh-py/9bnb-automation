<?php

namespace App\Domain\SeoContentPlanning;

use App\Models\SeoContentPlanAttempt;
use App\Models\SeoContentPlanEvaluation;
use App\Models\SeoContentPlanningPolicy;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class ClaimSeoContentPlan
{
    public function __construct(private FinishSeoPlanningAttempt $finish) {}

    public function handle(int $opportunityId, CarbonImmutable $now, ?int $editorialRevisionId = null): ?SeoContentPlanEvaluation
    {
        if (! config('seo_content_planning.enabled')) {
            return null;
        }

        return DB::transaction(function () use ($opportunityId, $now, $editorialRevisionId) {
            $opportunity = SeoPlanningOwnership::lockOpportunity($opportunityId, true);
            if ($opportunity === null || ! DB::selectOne('SELECT seo_plan_due(?,?,?) AS due', [$opportunityId, $now, $editorialRevisionId])->due) {
                return null;
            }
            $policy = SeoContentPlanningPolicy::findOrFail(DB::table('seo_content_planning_policy_state')->value('policy_id'));
            $evaluation = SeoContentPlanEvaluation::where('opportunity_id', $opportunityId)->where('editorial_revision_id', $editorialRevisionId)->orderByDesc('id')->lockForUpdate()->first()
                ?? SeoContentPlanEvaluation::create(['opportunity_id' => $opportunityId, 'destination_id' => $opportunity->destination_id,
                    'editorial_revision_id' => $editorialRevisionId, 'max_failures' => $policy->payload['max_failures'], 'created_at' => $now])->fresh();
            if ($evaluation->status === 'running') {
                $this->finish->release($evaluation, $now, 'expired', 'lease_expired');

                return null;
            }
            $token = (string) Str::uuid();
            $evaluation->update(['status' => 'running', 'ownership_token' => $token, 'claimed_at' => $now,
                'lease_expires_at' => $now->addSeconds($policy->payload['lease_seconds']), 'executing_at' => null,
                'retry_at' => null, 'reason_code' => null, 'waiting_policy_id' => null, 'waiting_snapshot_id' => null,
                'attempt_count' => $evaluation->attempt_count + 1]);
            SeoContentPlanAttempt::create(['evaluation_id' => $evaluation->id, 'policy_id' => $policy->id,
                'ownership_token' => $token, 'attempt_number' => $evaluation->attempt_count, 'status' => 'running',
                'claimed_at' => $now, 'lease_expires_at' => $evaluation->lease_expires_at]);

            return $evaluation->fresh();
        }, 3);
    }
}
