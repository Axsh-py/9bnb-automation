<?php

namespace App\Domain\ResearchEvidence;

use App\Jobs\AssessClaimedResearchEvidence;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Throwable;

final class DispatchEvidenceAssessment
{
    public function __construct(private ClaimEvidenceAssessment $claim, private FinishEvidenceAssessmentAttempt $finish) {}

    public function handle(CarbonImmutable $now, int $limit = 25): int
    {
        // No provider cooldown here: deterministic assessments always remain dispatchable.
        $ids = DB::table('destination_research_states as s')
            ->leftJoin('destination_evidence_assessments as a', 'a.verification_id', '=', 's.assessment_verification_id')
            ->where('s.status', 'awaiting_assessment')
            ->where(fn ($q) => $q->whereNull('a.id')->orWhere('a.status', 'pending')
                ->orWhere(fn ($q) => $q->where('a.status', 'retry_wait')->where('a.retry_at', '<=', $now))
                ->orWhere(fn ($q) => $q->where('a.status', 'running')->where('a.lease_expires_at', '<=', $now)))
            ->orderBy('s.id')->limit(max(1, min(25, $limit)))->pluck('s.assessment_verification_id');
        $count = 0;
        foreach ($ids as $id) {
            $assessment = $this->claim->handle($id, $now);
            if ($assessment === null) {
                continue;
            }
            try {
                Bus::dispatch(new AssessClaimedResearchEvidence($id, $assessment->ownership_token));
                $count++;
            } catch (Throwable) {
                $this->finish->fail($id, $assessment->ownership_token, CarbonImmutable::now(), 'dispatch_failed');
            }
        }

        return $count;
    }
}
