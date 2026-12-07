<?php

namespace App\Domain\ResearchEvidence;

use App\Models\DestinationEvidenceVerification;
use Illuminate\Database\Query\Builder;
use Illuminate\Support\Facades\DB;

final class BuildAssessmentPriorCandidates
{
    /** Index-supported pools bound memory, ranking work, and model input independently of history size. */
    public function handle(DeterministicEvidenceAssessmentPlan $plan, DestinationEvidenceVerification $verification): EvidenceAssessmentInput
    {
        $claims = [];
        foreach ($plan->unresolvedClaims as $current) {
            $base = DB::table('destination_evidence_claims as c')
                ->join('destination_evidence_verifications as v', 'v.id', '=', 'c.verification_id')
                ->where('c.destination_id', $verification->destination_id)
                ->where('v.destination_id', $verification->destination_id)
                ->where('v.status', 'completed')->where('c.claim_hash', '<>', $current['claim_hash'])
                ->whereRaw('(v.completed_at, v.id) < (?, ?)', [$verification->completed_at, $verification->id]);
            $recent = fn (Builder $query) => $query->select('c.*', 'v.completed_at as prior_completed_at')
                ->orderByDesc('c.verified_at')->orderByDesc('c.id')->limit(32)->get();
            $same = $recent((clone $base)->where('c.category', $current['category']));
            $cross = $recent((clone $base)->where('c.category', '<>', $current['category']));
            $dated = $current['event_date'] === null ? collect() : $recent((clone $base)->where('c.event_date', $current['event_date']));
            $rank = static fn ($c) => [
                $c->event_date === $current['event_date'] && $current['event_date'] !== null ? 0 : 1,
                -strtotime($c->prior_completed_at), -$c->verification_id, $c->id,
            ];
            $same = $same->merge($dated->where('category', $current['category']))
                ->unique('claim_hash')->sortBy($rank)->take(8);
            $cross = $cross->merge($dated->where('category', '<>', $current['category']))
                ->unique('claim_hash')->sortBy($rank)->take(4);
            unset($current['supporting_claim_count']);
            $current['prior_claims'] = $same->concat($cross)->map(static fn ($c) => [
                'evidence_claim_id' => $c->id, 'category' => $c->category,
                'statement' => $c->statement, 'event_date' => $c->event_date,
            ])->values()->all();
            $claims[] = $current;
        }

        return new EvidenceAssessmentInput($claims);
    }
}
