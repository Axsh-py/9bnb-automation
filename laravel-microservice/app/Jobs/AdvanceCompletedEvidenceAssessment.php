<?php

namespace App\Jobs;

use App\Domain\ResearchEvidence\AdvanceAssessedResearchCycle;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Throwable;

class AdvanceCompletedEvidenceAssessment implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 30;

    public function __construct(public readonly int $assessmentId)
    {
        $this->onConnection('redis')->onQueue('research-evidence');
    }

    public function handle(AdvanceAssessedResearchCycle $advance): void
    {
        try {
            $advance->handle($this->assessmentId, CarbonImmutable::now());
        } catch (Throwable) {
            // Completed assessment remains observable and redispatchable after database failure.
        }
    }
}
