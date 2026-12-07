<?php

namespace App\Domain\ContentOpportunity;

use App\Models\ContentOpportunityEvaluation;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

/** A bounded new editorial intent, never a reset of a completed or exhausted evaluation. */
final class RequestArticleEditorialReview
{
    public function handle(int $finalizationId): ContentOpportunityEvaluation
    {
        return DB::transaction(function () use ($finalizationId) {
            $finalization = DB::table('destination_research_finalizations')->where('id', $finalizationId)->sole();
            DB::table('destinations')->where('id', $finalization->destination_id)->lockForUpdate()->sole();
            $parent = ContentOpportunityEvaluation::where('finalization_id', $finalizationId)->whereNull('editorial_request_id')->lockForUpdate()->sole();
            $existing = DB::table('content_article_editorial_requests')->where('parent_evaluation_id', $parent->id)->first();
            if ($existing !== null) {
                return ContentOpportunityEvaluation::where('editorial_request_id', $existing->id)->sole();
            }
            if ($parent->status !== 'completed' || DB::table('content_opportunities')->where('finalization_id', $finalizationId)->where('content_type', 'article')->exists()) {
                throw new OpportunityUnavailable('classifier_configuration');
            }
            $id = DB::table('content_article_editorial_requests')->insertGetId([
                'parent_evaluation_id' => $parent->id, 'finalization_id' => $finalizationId,
                'destination_id' => $finalization->destination_id, 'created_at' => CarbonImmutable::now(),
            ]);

            return ContentOpportunityEvaluation::create([
                'finalization_id' => $finalizationId, 'assessment_id' => $finalization->assessment_id,
                'destination_id' => $finalization->destination_id, 'editorial_request_id' => $id, 'created_at' => CarbonImmutable::now(),
            ])->fresh();
        }, 3);
    }
}
