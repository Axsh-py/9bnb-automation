<?php

namespace App\Domain\ContentOpportunity;

use App\Jobs\EvaluateClaimedContentOpportunity;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Throwable;

final class DispatchContentOpportunity
{
    public function __construct(private ClaimContentOpportunity $claim, private FinishContentOpportunityAttempt $finish) {}

    public function handle(CarbonImmutable $now): int
    {
        if (! config('content_opportunity.enabled')) {
            return 0;
        }
        $ids = DB::table('destination_research_finalizations as f')
            ->leftJoin('content_opportunity_evaluations as e', 'e.finalization_id', '=', 'f.id')
            // Select destination heads before LIMIT so a waiting backlog cannot
            // crowd out ready work for other destinations.
            ->whereRaw('content_finalization_processable(f.id)')
            ->where(function ($query) use ($now) {
                $query->whereNull('e.id')->orWhere('e.status', 'pending')
                    ->orWhere(fn ($q) => $q->whereIn('e.status', ['retry_wait', 'inventory_wait'])->where('e.retry_at', '<=', $now))
                    ->orWhere(fn ($q) => $q->where('e.status', 'running')->where('e.lease_expires_at', '<=', $now));
            })->orderBy('f.completed_at')->orderBy('f.id')->orderBy('e.id')->limit(max(1, min(25, (int) config('content_opportunity.dispatch_limit'))))
            ->get(['f.id', 'e.editorial_request_id']);
        $count = 0;
        foreach ($ids as $candidate) {
            $evaluation = $this->claim->handle($candidate->id, $now, $candidate->editorial_request_id);
            if ($evaluation === null) {
                continue;
            }
            try {
                Bus::dispatch(new EvaluateClaimedContentOpportunity($evaluation->id, $evaluation->ownership_token));
                $count++;
            } catch (Throwable) {
                $this->finish->fail($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now(), 'dispatch_failed');
            }
        }

        return $count;
    }
}
