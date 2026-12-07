<?php

namespace App\Domain\ContentOpportunity;

use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class BuildContentOpportunityInput
{
    // The SQL builder reads at most 101 claims (reject overflow) and 8 candidates per
    // controlled surface, with the same canonical projection enforced by DB triggers.
    public function handle(int $evaluationId, ?int $snapshotId, CarbonImmutable $now): OpportunityInput
    {
        $result = DB::selectOne('SELECT `build_content_opportunity_input`(?, ?, app_timestamp(?)) AS `payload`', [$evaluationId, $snapshotId, $now]);
        $payload = json_decode($result->payload, true, 24, JSON_THROW_ON_ERROR);
        if (count($payload['claims']) > 100 || count($payload['candidates']) > 32) {
            throw new OpportunityUnavailable;
        }

        return new OpportunityInput($payload);
    }
}
