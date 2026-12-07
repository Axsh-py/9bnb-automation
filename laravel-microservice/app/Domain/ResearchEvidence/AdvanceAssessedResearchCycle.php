<?php

namespace App\Domain\ResearchEvidence;

use App\Domain\DestinationIntelligence\DetermineDestinationResearchWindow;
use App\Models\DestinationEvidenceAssessment;
use App\Models\DestinationResearchFallback;
use App\Models\DestinationResearchFinalization;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class AdvanceAssessedResearchCycle
{
    public function __construct(private DetermineDestinationResearchWindow $policy) {}

    /** Only the exact current completed assessment can authorize fallback or close the cycle. */
    public function handle(int $assessmentId, CarbonImmutable $now): ?string
    {
        return DB::transaction(function () use ($assessmentId, $now) {
            $identity = DestinationEvidenceAssessment::find($assessmentId);
            if ($identity === null) {
                return null;
            }
            $state = DestinationResearchState::where('destination_id', $identity->destination_id)
                ->where('status', 'awaiting_assessment')->where('assessment_verification_id', $identity->verification_id)
                ->lockForUpdate()->first();
            if ($state === null) {
                return null;
            }
            $assessment = DestinationEvidenceAssessment::whereKey($assessmentId)->where('status', 'completed')->lockForUpdate()->first();
            if ($assessment === null) {
                return null;
            }
            $run = DestinationResearchRun::whereKey($assessment->research_run_id)->where('destination_id', $state->destination_id)
                ->where('started_at', $state->started_at)->where('status', 'awaiting_verification')->lockForUpdate()->first();
            if ($run === null || DestinationResearchFinalization::where('research_run_id', $run->id)->exists()
                || $assessment->discovery->fallback_execution_id !== $state->fallback_execution_id) {
                return null;
            }
            $window = $assessment->phase === 'primary' && $run->research_scope === 'recent_changes'
                ? $this->policy->fallbackWindow($state, $run->started_at, true, $assessment->usable_evidence_count) : null;
            if ($window !== null) {
                $fallback = DestinationResearchFallback::create([
                    'destination_id' => $state->destination_id, 'research_run_id' => $run->id,
                    'primary_assessment_id' => $assessment->id, 'authorized_at' => $now,
                    'window_started_at' => $window['window_started_at'], 'window_ended_at' => $window['window_ended_at'],
                ]);
                $state->update(['status' => 'awaiting_fallback', 'assessment_verification_id' => null,
                    'fallback_execution_id' => $fallback->id, 'fallback_status' => 'eligible']);

                return 'fallback_authorized';
            }
            $changed = $assessment->meaningful_change_detected;
            $status = $changed ? 'succeeded_changed' : 'succeeded_no_change';
            $finalization = DestinationResearchFinalization::create([
                'destination_id' => $state->destination_id, 'research_run_id' => $run->id,
                'assessment_id' => $assessment->id, 'verification_id' => $assessment->verification_id,
                'fallback_execution_id' => $state->fallback_execution_id, 'status' => $status,
                'usable_evidence_count' => $assessment->usable_evidence_count, 'meaningful_change_detected' => $changed,
                'evidence_references' => $assessment->evidence_references, 'completed_at' => $now,
                'initial_researched_at' => $state->initial_researched_at ?? $now,
                'next_research_at' => $this->policy->nextResearchAt($now),
                'last_meaningful_change_at' => $changed ? $now : $state->last_meaningful_change_at,
            ]);
            $state->update([
                'status' => $status, 'assessment_verification_id' => null, 'fallback_execution_id' => null,
                'initial_researched_at' => $finalization->initial_researched_at, 'last_researched_at' => $now,
                'next_research_at' => $finalization->next_research_at,
                'last_meaningful_change_at' => $finalization->last_meaningful_change_at,
                'failure_count' => 0, 'consecutive_unsuccessful_cycles' => 0, 'failed_at' => null, 'failure_code' => null,
                'retry_at' => null, 'fallback_status' => $finalization->fallback_execution_id === null ? 'not_eligible' : 'executed',
            ]);

            return 'finalized';
        }, 3);
    }
}
