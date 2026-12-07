<?php

namespace App\Domain\DestinationIntelligence;

use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use InvalidArgumentException;

final class FailDestinationResearchCycle
{
    public function __construct(private UpdateOwnedDestinationResearchCycle $owned, private ScheduleDestinationResearchRetry $retry) {}

    public function handle(string $token, CarbonImmutable $now, string $code = 'executor_error'): bool
    {
        if (! in_array($code, ['executor_error', 'queue_dispatch_failed', 'job_failed'], true)) {
            throw new InvalidArgumentException('Unsupported research failure code.');
        }

        return $this->owned->handle($token, $now, function (DestinationResearchState $state, DestinationResearchRun $run) use ($now, $code) {
            $attempts = $state->consecutive_unsuccessful_cycles + 1;
            $run->update(['status' => 'failed', 'completed_at' => $now, 'failure_code' => $code, 'failure_message' => 'Research execution failed.']);
            $state->update([
                'status' => 'failed', 'failure_count' => $state->failure_count + 1, 'consecutive_unsuccessful_cycles' => $attempts,
                'failed_at' => $now, 'failure_code' => $code, 'retry_at' => $this->retry->handle($now, $attempts),
                'run_token' => null, 'lease_expires_at' => null,
            ]);
        });
    }
}
