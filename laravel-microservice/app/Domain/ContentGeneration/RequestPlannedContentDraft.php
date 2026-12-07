<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentGenerationRequest;
use App\Models\SeoContentPlan;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

/**
 * Bind a completed SEO plan and optional current property to one immutable request.
 * Retries reuse this context; they never silently swap a property or plan.
 */
final class RequestPlannedContentDraft
{
    public function handle(int $planId, ?int $propertySnapshotId = null, ?int $editorialRevisionId = null): ContentGenerationRequest
    {
        return DB::transaction(function () use ($planId, $propertySnapshotId, $editorialRevisionId) {
            $plan = SeoContentPlan::findOrFail($planId);
            DB::table('destinations')->where('id', $plan->destination_id)->lockForUpdate()->sole();
            $request = ContentGenerationRequest::where('opportunity_id', $plan->opportunity_id)->where('editorial_revision_id', $editorialRevisionId)->lockForUpdate()->first();
            if ($request !== null) {
                $context = DB::table('content_generation_contexts')->where('request_id', $request->id)->first();
                if ($context === null || (int) $context->seo_plan_id !== $planId
                    || $context->property_snapshot_id !== $propertySnapshotId) {
                    throw new ContentGenerationUnavailable('source_changed');
                }

                return $request;
            }
            $request = ContentGenerationRequest::create([
                'request_kind' => 'opportunity', 'destination_id' => $plan->destination_id,
                'opportunity_id' => $plan->opportunity_id, 'locale' => $plan->locale,
                'editorial_revision_id' => $editorialRevisionId,
                'created_at' => CarbonImmutable::now(),
                'action' => $plan->action, 'content_type' => $plan->content_type,
                'target_content_id' => $plan->target_content_id,
                'generation_mode' => $plan->action === 'update' ? 'update_patch' : 'full_draft',
            ]);
            DB::table('content_generation_contexts')->insert([
                'request_id' => $request->id, 'seo_plan_id' => $planId,
                'property_snapshot_id' => $propertySnapshotId,
            ]);

            return $request;
        }, 3);
    }
}
