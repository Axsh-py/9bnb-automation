<?php

namespace App\Domain\ContentOpportunity;

use App\Models\ContentInventoryScope;
use App\Models\ContentOpportunityEvaluation;
use App\Models\Destination;
use App\Models\DestinationResearchFinalization;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class ContentOpportunityOwnership
{
    /** Destination -> inventory scope -> evaluation; no research-state dependency. */
    public static function lockDestination(int $finalizationId, bool $skip = false): ?DestinationResearchFinalization
    {
        $finalization = DestinationResearchFinalization::find($finalizationId);
        if ($finalization === null) {
            return null;
        }
        $destination = Destination::whereKey($finalization->destination_id)
            ->lock($skip ? 'FOR UPDATE SKIP LOCKED' : 'FOR UPDATE')->first();
        if ($destination === null) {
            return null;
        }
        ContentInventoryScope::where('destination_id', $finalization->destination_id)->lockForUpdate()->first();

        return $finalization;
    }

    public static function processable(int $finalizationId): bool
    {
        return (bool) DB::selectOne('SELECT content_finalization_processable(?) AS processable', [$finalizationId])->processable;
    }

    public static function lockOwned(int $evaluationId, string $token, CarbonImmutable $now): ?ContentOpportunityEvaluation
    {
        if (! Str::isUuid($token)) {
            return null;
        }
        $identity = ContentOpportunityEvaluation::find($evaluationId);
        if ($identity === null || self::lockDestination($identity->finalization_id) === null) {
            return null;
        }

        return ContentOpportunityEvaluation::whereKey($evaluationId)->where('status', 'running')->where('ownership_token', $token)
            ->where('lease_expires_at', '>', $now)->whereRaw('(`lease_expires_at` > UTC_TIMESTAMP(6))')->lockForUpdate()->first();
    }
}
