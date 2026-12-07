<?php

namespace App\Domain\SeoContentPlanning;

use App\Models\SeoContentPlanEvaluation;
use App\Models\SeoContentPlanningPolicy;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

/** Explicit editorial command only; completed legacy plans remain immutable. */
final class RequestSeoEditorialCorrection
{
    public function handle(int $revisionId): void
    {
        DB::transaction(function () use ($revisionId) {
            $parent = DB::table('content_editorial_revisions as r')->join('content_drafts as d', 'd.id', '=', 'r.parent_draft_id')
                ->where('r.id', $revisionId)->sole(['d.opportunity_id', 'd.destination_id']);
            SeoPlanningOwnership::lockOpportunity($parent->opportunity_id);
            $latest = SeoContentPlanEvaluation::where('editorial_revision_id', $revisionId)->orderByDesc('id')->lockForUpdate()->first();
            $policy = SeoContentPlanningPolicy::find(DB::table('seo_content_planning_policy_state')->value('policy_id'));
            if ($latest === null || $latest->status !== 'completed' || $latest->supersedes_evaluation_id !== null
                || ($policy?->payload['version'] ?? null) !== 'seo-planning-v2' || ! ($policy?->payload['enabled'] ?? false)
                || DB::table('content_generation_requests')->where('editorial_revision_id', $revisionId)->exists()) {
                return;
            }
            $planPolicyId = DB::table('seo_content_plans')->where('evaluation_id', $latest->id)->value('policy_id');
            if ((SeoContentPlanningPolicy::find($planPolicyId)?->payload['version'] ?? null) !== 'seo-planning-v1') {
                return;
            }
            SeoContentPlanEvaluation::create([
                'opportunity_id' => $parent->opportunity_id, 'destination_id' => $parent->destination_id,
                'editorial_revision_id' => $revisionId, 'supersedes_evaluation_id' => $latest->id,
                'max_failures' => $policy->payload['max_failures'], 'created_at' => CarbonImmutable::now(),
            ]);
        }, 3);
    }
}
