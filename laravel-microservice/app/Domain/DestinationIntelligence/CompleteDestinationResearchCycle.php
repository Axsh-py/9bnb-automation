<?php

namespace App\Domain\DestinationIntelligence;

use App\Domain\LocalContentResearch\DestinationResearchResult;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;

final class CompleteDestinationResearchCycle
{
    public function __construct(private UpdateOwnedDestinationResearchCycle $owned, private DetermineDestinationResearchWindow $policy) {}

    public function handle(string $token, DestinationResearchResult $result, CarbonImmutable $now): bool
    {
        return $this->owned->handle($token, $now, function (DestinationResearchState $state, DestinationResearchRun $run) use ($result, $now) {
            if ($run->executing_at === null) {
                return false;
            }
            $changed = $result->meaningfulChangeDetected;
            $status = $changed ? 'succeeded_changed' : 'succeeded_no_change';
            $fallback = $run->fallback_started_at !== null;
            $run->update([
                'status' => $status, 'completed_at' => $now,
                'primary_usable_evidence_count' => $fallback ? $run->primary_usable_evidence_count : $result->usableEvidenceCount,
                'primary_provider' => $fallback ? $run->primary_provider : $result->provider,
                'fallback_provider' => $fallback ? $result->provider : null,
                'usable_evidence_count' => $result->usableEvidenceCount, 'meaningful_change_detected' => $changed,
                'evidence_references' => $result->evidenceReferences,
            ]);
            $state->update([
                'status' => $status, 'initial_researched_at' => $state->initial_researched_at ?? $now,
                'last_researched_at' => $now, 'next_research_at' => $this->policy->nextResearchAt($now),
                'last_meaningful_change_at' => $changed ? $now : $state->last_meaningful_change_at,
                'run_token' => null, 'lease_expires_at' => null, 'failure_count' => 0,
                'consecutive_unsuccessful_cycles' => 0, 'failed_at' => null, 'failure_code' => null, 'retry_at' => null,
                'fallback_status' => $fallback ? 'executed' : ($this->policy->fallbackEligible($state, $run->started_at, true, $result->usableEvidenceCount) ? 'eligible' : 'not_eligible'),
            ]);
        });
    }
}
