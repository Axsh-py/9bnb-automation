<?php

namespace App\Domain\ContentGeneration;

use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class EnsureLocalGuideResearch
{
    public function ready(object $property, CarbonImmutable $now): bool
    {
        if (! config('local_guide.enabled') || ! in_array(DB::table('content_generation_policy_state as s')->join('content_generation_policies as p', 'p.id', '=', 's.policy_id')->value('p.version'), LocalGuidePolicy::supportedVersions(), true)) {
            return true;
        }
        // A recent complete destination check is reusable even when no venue qualified.
        $checked = DB::table('destination_local_evidence_checks as c')->join('destination_source_evidence as s', 's.id', '=', 'c.source_evidence_id')
            ->join('destination_evidence_verifications as v', 'v.id', '=', 's.verification_id')
            ->where('s.destination_id', $property->destination_id)->where('v.status', 'completed')->where('c.created_at', '>=', $now->subDays(7))
            ->whereExists(fn ($q) => $q->selectRaw('1')->from('destination_research_finalizations as f')->whereColumn('f.research_run_id', 's.research_run_id'))->exists();
        if ($checked) {
            return true;
        }
        DB::table('content_local_research_demands')->insertOrIgnore(['property_snapshot_id' => $property->id,
            'destination_id' => $property->destination_id, 'requested_at' => $now, 'fallback_after' => $now->addMinutes(45)]);
        $demand = DB::table('content_local_research_demands')->where('property_snapshot_id', $property->id)->sole();

        // Provider outages may delay research; after a bounded wait the factual fallback is allowed.
        return CarbonImmutable::parse($demand->fallback_after)->lessThanOrEqualTo($now)
            || DB::table('destination_research_finalizations')->where('destination_id', $property->destination_id)->where('completed_at', '>=', $demand->requested_at)->exists();
    }
}
