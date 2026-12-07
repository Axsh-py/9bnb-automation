<?php

namespace App\Domain\SeoContentPlanning;

use App\Models\ContentInventoryScope;
use App\Models\ContentOpportunity;
use App\Models\Destination;
use App\Models\SeoContentPlanEvaluation;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class SeoPlanningOwnership
{
    /** Shared policy pointer -> destination -> inventory -> evaluation. No upstream lifecycle locks. */
    public static function lockOpportunity(int $id, bool $skip = false): ?ContentOpportunity
    {
        DB::table('seo_content_planning_policy_state')->where('id', true)->sharedLock()->first();
        $opportunity = ContentOpportunity::find($id);
        if ($opportunity === null || Destination::whereKey($opportunity->destination_id)
            ->lock($skip ? 'FOR UPDATE SKIP LOCKED' : 'FOR UPDATE')->first() === null) {
            return null;
        }
        ContentInventoryScope::where('destination_id', $opportunity->destination_id)->lockForUpdate()->first();

        return $opportunity;
    }

    public static function lockOwned(int $id, string $token, CarbonImmutable $now): ?SeoContentPlanEvaluation
    {
        if (! Str::isUuid($token)) {
            return null;
        }
        $identity = SeoContentPlanEvaluation::find($id);
        if ($identity === null || self::lockOpportunity($identity->opportunity_id) === null) {
            return null;
        }

        return SeoContentPlanEvaluation::whereKey($id)->where('status', 'running')->where('ownership_token', $token)
            ->where('lease_expires_at', '>', $now)->whereRaw('(`lease_expires_at` > UTC_TIMESTAMP(6))')->lockForUpdate()->first();
    }
}
