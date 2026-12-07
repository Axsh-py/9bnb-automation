<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentGenerationAttempt;
use App\Models\ContentGenerationEvaluation;
use App\Models\ContentGenerationRequest;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class ClaimContentGeneration
{
    public function handle(int $requestId, CarbonImmutable $now): ?ContentGenerationEvaluation
    {
        return DB::transaction(function () use ($requestId, $now) {
            $destinationId = ContentGenerationRequest::whereKey($requestId)->value('destination_id');
            if ($destinationId === null) {
                return null;
            }
            // Serialize different requests for one destination before taking request locks.
            DB::table('destinations')->where('id', $destinationId)->lockForUpdate()->first();
            $request = ContentGenerationRequest::whereKey($requestId)->lockForUpdate()->first();
            if ($request === null) {
                return null;
            }
            $evaluation = ContentGenerationEvaluation::firstOrCreate(
                ['request_id' => $request->id],
                ['destination_id' => $request->destination_id, 'status' => 'pending', 'created_at' => $now],
            );
            $evaluation = ContentGenerationEvaluation::whereKey($evaluation->id)->lockForUpdate()->firstOrFail();
            if ($evaluation->status === 'running' && $evaluation->lease_expires_at?->isAfter($now)) {
                return null;
            }
            if (in_array($evaluation->status, ['completed', 'stale', 'exhausted'], true)) {
                return null;
            }
            if ($evaluation->status === 'retry_wait' && $evaluation->retry_at?->isAfter($now)) {
                return null;
            }
            if (ContentGenerationEvaluation::where('destination_id', $request->destination_id)->where('status', 'running')->whereKeyNot($evaluation->id)->exists()) {
                return null;
            }
            if ($evaluation->status === 'running') {
                ContentGenerationAttempt::where('evaluation_id', $evaluation->id)->where('status', 'running')
                    ->update(['status' => 'expired', 'completed_at' => $now, 'reason_code' => 'lease_expired']);
                $failures = $evaluation->failure_count + 1;
                $exhausted = $failures >= 3;
                $evaluation->update([
                    'status' => $exhausted ? 'exhausted' : 'retry_wait', 'failure_count' => $failures,
                    'reason_code' => 'lease_expired', 'retry_at' => $exhausted ? null : $now->addSeconds(max(60, (int) config('content_generation.policy.retry_seconds', 900))),
                    'completed_at' => $exhausted ? $now : null, 'ownership_token' => null, 'claimed_at' => null,
                    'lease_expires_at' => null, 'executing_at' => null,
                ]);

                return null;
            }
            $token = (string) Str::uuid();
            $lease = $now->addSeconds(max(30, min(600, (int) config('content_generation.policy.lease_seconds', 540))));
            $attemptNumber = $evaluation->attempt_count + 1;
            $evaluation->update([
                'status' => 'running', 'ownership_token' => $token, 'claimed_at' => $now, 'lease_expires_at' => $lease,
                'executing_at' => null, 'attempt_count' => $attemptNumber, 'retry_at' => null, 'reason_code' => null,
            ]);
            ContentGenerationAttempt::create([
                'evaluation_id' => $evaluation->id, 'ownership_token' => $token, 'attempt_number' => $attemptNumber,
                'status' => 'running', 'claimed_at' => $now, 'lease_expires_at' => $lease,
            ]);

            return $evaluation->fresh();
        }, 3);
    }
}
