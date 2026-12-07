<?php

namespace App\Domain\ResearchEvidence;

use App\Jobs\AdvanceCompletedEvidenceAssessment;
use App\Jobs\DiscoverClaimedResearchFallback;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Throwable;

final class DispatchAssessedResearchLifecycle
{
    public function __construct(private ClaimAssessedResearchFallback $claim, private FinishAssessedResearchFallbackAttempt $finish) {}

    public function handle(CarbonImmutable $now, int $limit = 25): int
    {
        $limit = max(1, min(25, $limit));
        $count = 0;
        $assessments = DB::table('destination_research_states as s')
            ->join('destination_evidence_assessments as a', 'a.verification_id', '=', 's.assessment_verification_id')
            ->where('s.status', 'awaiting_assessment')->where('a.status', 'completed')->orderBy('a.id')->limit($limit)->pluck('a.id');
        foreach ($assessments as $id) {
            try {
                Bus::dispatch(new AdvanceCompletedEvidenceAssessment($id));
                $count++;
            } catch (Throwable) {
                // Current completed handoffs remain discoverable on the next dispatch.
            }
        }
        $ids = DB::table('destination_research_fallbacks')->where(fn ($q) => $q->where('status', 'pending')
            ->orWhere(fn ($q) => $q->where('status', 'retry_wait')->where('retry_at', '<=', $now))
            ->orWhere(fn ($q) => $q->where('status', 'running')->where('lease_expires_at', '<=', $now)))
            ->orderBy('id')->limit($limit)->pluck('id');
        foreach ($ids as $id) {
            $fallback = $this->claim->handle($id, $now);
            if ($fallback === null) {
                continue;
            }
            try {
                Bus::dispatch(new DiscoverClaimedResearchFallback($id, $fallback->ownership_token));
                $count++;
            } catch (Throwable) {
                $this->finish->fail($id, $fallback->ownership_token, CarbonImmutable::now(), 'dispatch_failed');
            }
        }

        return $count;
    }
}
