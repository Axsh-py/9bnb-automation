<?php

namespace App\Domain\ContentOpportunity;

use App\Models\ContentOpportunityAttempt;
use App\Models\ContentOpportunityEvaluation;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class ClaimContentOpportunity
{
    public function __construct(private FinishContentOpportunityAttempt $finish) {}

    public function handle(int $finalizationId, CarbonImmutable $now, ?int $editorialRequestId = null): ?ContentOpportunityEvaluation
    {
        return DB::transaction(function () use ($finalizationId, $now, $editorialRequestId) {
            $finalization = ContentOpportunityOwnership::lockDestination($finalizationId, true);
            if ($finalization === null) {
                return null;
            }
            $evaluation = ContentOpportunityEvaluation::where('finalization_id', $finalizationId)
                ->where('editorial_request_id', $editorialRequestId)->lockForUpdate()->first();
            if ($evaluation === null) {
                if ($editorialRequestId !== null) {
                    return null;
                }
                $evaluation = ContentOpportunityEvaluation::create([
                    'finalization_id' => $finalizationId, 'assessment_id' => $finalization->assessment_id,
                    'destination_id' => $finalization->destination_id,
                ])->fresh();
            }
            if (in_array($evaluation->status, ['completed', 'exhausted'], true)) {
                return null;
            }
            if ($evaluation->status === 'running') {
                if ($evaluation->lease_expires_at->lessThanOrEqualTo($now)) {
                    $this->finish->release($evaluation, $now, 'expired', 'lease_expired');
                }

                return null;
            }
            if (! ContentOpportunityOwnership::processable($finalizationId)) {
                return null;
            }
            if ($evaluation->retry_at?->greaterThan($now)) {
                return null;
            }
            $token = (string) Str::uuid();
            $evaluation->update([
                'status' => 'running', 'ownership_token' => $token, 'claimed_at' => $now, 'lease_expires_at' => $now->addMinutes(5),
                'executing_at' => null, 'retry_at' => null, 'reason_code' => null, 'attempt_count' => $evaluation->attempt_count + 1,
            ]);
            ContentOpportunityAttempt::create([
                'evaluation_id' => $evaluation->id, 'ownership_token' => $token, 'attempt_number' => $evaluation->attempt_count,
                'status' => 'running', 'claimed_at' => $now, 'lease_expires_at' => $evaluation->lease_expires_at,
            ]);

            return $evaluation->fresh();
        }, 3);
    }
}
