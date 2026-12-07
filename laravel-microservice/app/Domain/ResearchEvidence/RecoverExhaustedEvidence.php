<?php

namespace App\Domain\ResearchEvidence;

use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use InvalidArgumentException;

final class RecoverExhaustedEvidence
{
    public function handle(int $verificationId, string $actor = 'operator:cli'): array
    {
        if (! preg_match('/^[a-zA-Z0-9_.:@-]{1,100}$/D', $actor)) {
            throw new InvalidArgumentException('A valid operator identity is required.');
        }

        return DB::transaction(function () use ($verificationId, $actor) {
            $verification = DB::table('destination_evidence_verifications')->where('id', $verificationId)->first();
            if ($verification === null) {
                throw new InvalidArgumentException('Evidence verification was not found.');
            }
            $state = DB::table('destination_research_states')->where('destination_id', $verification->destination_id)->lockForUpdate()->sole();
            $previous = DB::table('destination_evidence_recoveries')->where('verification_id', $verificationId)->first();
            if ($previous !== null) {
                return $this->result($previous, false, $state->status);
            }
            if ($verification->status !== 'exhausted'
                || ! DB::selectOne('SELECT evidence_failure_recoverable(?) AS eligible', [$verification->error_code])->eligible
                || $state->status !== 'awaiting_verification') {
                throw new InvalidArgumentException('Only current exhausted transient evidence failures can be recovered.');
            }
            $id = DB::table('destination_evidence_recoveries')->insertGetId([
                'verification_id' => $verificationId, 'discovery_id' => $verification->discovery_id,
                'destination_id' => $verification->destination_id, 'research_run_id' => $verification->research_run_id,
                'reason_code' => $verification->error_code, 'requested_by' => $actor,
                'state_before' => '{}', 'created_at' => CarbonImmutable::now(),
            ]);
            $recovery = DB::table('destination_evidence_recoveries')->where('id', $id)->sole();
            DB::afterCommit(fn () => Log::info('content.evidence_recovery_requested', [
                'recovery_id' => $id, 'verification_id' => $verificationId, 'destination_id' => $verification->destination_id,
                'reason_code' => $verification->error_code, 'actor' => $actor,
            ]));

            return $this->result($recovery, true, 'deferred');
        }, 3);
    }

    private function result(object $recovery, bool $occurred, string $state): array
    {
        return ['recovery_id' => $recovery->id, 'verification_id' => $recovery->verification_id,
            'destination_id' => $recovery->destination_id, 'reason' => $recovery->reason_code,
            'recovered' => $occurred, 'research_state' => $state];
    }
}
