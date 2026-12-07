<?php

namespace App\Domain\DestinationIntelligence;

use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

final class RecoverDestinationResearch
{
    /**
     * Operational failures say nothing about the destination's sources, so an operator may recover them once
     * investigated. Content and provenance rejections (malformed, unsafe or unproven sources) are never listed.
     */
    public const RECOVERABLE_REASONS = [
        'provider_upstream_unavailable', 'provider_connection_unavailable', 'provider_timeout', 'provider_rate_limited',
        'provider_maintenance', 'provider_unavailable', 'provider_configuration', 'provider_authentication',
        'lease_expired', 'executor_error', 'queue_dispatch_failed', 'job_failed',
    ];

    /** Explicit operator recovery; never resets terminal runs or evidence history. */
    public function handle(int $stateId, string $actor, string $reason): int
    {
        $reason = trim($reason);
        if (! preg_match('/^[a-zA-Z0-9_.:@-]{1,100}$/D', $actor) || mb_strlen($reason) < 10 || mb_strlen($reason) > 1000) {
            throw new InvalidArgumentException('Provide an operator identity and a 10-1000 character investigation reason.');
        }

        return DB::transaction(function () use ($stateId, $actor, $reason): int {
            $state = DestinationResearchState::query()->whereKey($stateId)->lockForUpdate()->firstOrFail();
            $run = DB::table('destination_research_runs')->where('destination_id', $state->destination_id)->orderByDesc('id')->first();
            if ($run !== null && ($prior = DB::table('destination_research_recoveries')->where('research_run_id', $run->id)->value('id')) !== null) {
                return (int) $prior;
            }
            if (! in_array($state->status, ['failed', 'deferred'], true)
                || (int) $state->consecutive_unsuccessful_cycles < ScheduleDestinationResearchRetry::MAX_UNSUCCESSFUL_CYCLES
                || ! in_array($state->failure_code, self::RECOVERABLE_REASONS, true)
                || $run === null || ! in_array($run->status, ['failed', 'deferred'], true)
                || ! DB::table('destinations')->where('id', $state->destination_id)->where('status', 'active')->where('country_code', 'MX')->exists()
                || DB::table('destination_research_discoveries')->where('destination_id', $state->destination_id)->where('verification_pending', true)->exists()) {
                throw new InvalidArgumentException('Only exhausted transient research failures with no pending verification can be recovered.');
            }
            $now = CarbonImmutable::now('UTC');
            $id = DB::table('destination_research_recoveries')->insertGetId([
                'state_id' => $stateId, 'research_run_id' => $run->id, 'requested_by' => $actor,
                'reason' => $reason, 'state_before' => json_encode($state->getAttributes(), JSON_THROW_ON_ERROR), 'created_at' => $now,
            ]);
            $state->update(['status' => 'deferred', 'retry_at' => $now, 'consecutive_unsuccessful_cycles' => 0,
                'failure_count' => 0, 'failure_code' => null, 'failed_at' => null, 'run_token' => null, 'lease_expires_at' => null]);

            return $id;
        }, 3);
    }
}
