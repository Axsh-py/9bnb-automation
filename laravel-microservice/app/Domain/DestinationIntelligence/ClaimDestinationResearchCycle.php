<?php

namespace App\Domain\DestinationIntelligence;

use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchRun;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;

final class ClaimDestinationResearchCycle
{
    public function __construct(private FindDestinationsDueForResearch $due, private DetermineDestinationResearchWindow $window) {}

    public function handle(int $stateId, CarbonImmutable $now): ?DestinationResearchRun
    {
        return DB::transaction(function () use ($stateId, $now) {
            $state = $this->due->query($now)->whereKey($stateId)->lock('FOR UPDATE SKIP LOCKED')->first();
            if ($state === null) {
                return null;
            }
            // Recheck after acquiring the shared destination-state lock, before any
            // expiry accounting or new run. Candidate persistence takes this lock too.
            if (DestinationResearchDiscovery::where('destination_id', $state->destination_id)->pendingVerification()->exists()) {
                return null;
            }

            $mode = match ($state->status) {
                'pending' => 'initial', 'failed', 'deferred' => 'retry', 'running' => 'recovery', default => 'recurring',
            };
            if ($state->status === 'running') {
                // Seal any legacy/current expired run before creating the replacement.
                DestinationResearchRun::query()->where('destination_id', $state->destination_id)->where('status', 'running')
                    ->update(['status' => 'expired', 'completed_at' => $now, 'failure_code' => 'lease_expired', 'failure_message' => 'Worker lease expired.']);
                $state->failure_count++;
                $state->consecutive_unsuccessful_cycles++;
                $state->fill(['status' => 'failed', 'failed_at' => $now, 'failure_code' => 'lease_expired',
                    'run_token' => null, 'lease_expires_at' => null, 'retry_at' => null]);
                $state->save();
                if ($state->consecutive_unsuccessful_cycles >= ScheduleDestinationResearchRetry::MAX_UNSUCCESSFUL_CYCLES) {
                    return null;
                }
            }

            // Retry/recovery retains baseline semantics until the first successful research.
            $scope = $state->initial_researched_at === null ? 'baseline' : 'recent_changes';
            $window = $scope === 'baseline'
                ? ['window_started_at' => null, 'window_ended_at' => $now]
                : $this->window->handle($state, $now);
            $token = (string) Str::uuid();
            $run = DestinationResearchRun::create([
                'destination_id' => $state->destination_id, 'run_token' => $token, 'research_mode' => $mode, 'status' => 'running',
                'window_started_at' => $window['window_started_at'], 'window_ended_at' => $window['window_ended_at'],
                'started_at' => $now, 'research_scope' => $scope,
            ]);
            $state->update([
                'status' => 'running', 'run_token' => $token, 'started_at' => $now,
                'lease_expires_at' => $now->addSeconds(ScheduleDestinationResearchRetry::LEASE_SECONDS),
                'window_started_at' => $window['window_started_at'], 'window_ended_at' => $window['window_ended_at'],
                'fallback_status' => 'not_evaluated', 'retry_at' => null,
            ]);

            $run->refresh(); // Includes database-bound recovery lineage, when present.
            DB::afterCommit(fn () => Log::info('content.research_cycle_created', [
                'destination_id' => $run->destination_id, 'research_run_id' => $run->id,
                'mode' => $run->research_mode, 'evidence_recovery_id' => $run->evidence_recovery_id,
            ]));

            return $run;
        }, 3);
    }
}
