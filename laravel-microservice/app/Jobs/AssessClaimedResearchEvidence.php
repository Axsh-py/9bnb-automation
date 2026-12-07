<?php

namespace App\Jobs;

use App\Domain\ResearchEvidence\AssessOwnedResearchEvidence;
use App\Domain\ResearchEvidence\EvidenceAssessmentUnavailable;
use App\Domain\ResearchEvidence\FinishEvidenceAssessmentAttempt;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Throwable;

class AssessClaimedResearchEvidence implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 120;

    public bool $failOnTimeout = true;

    public function __construct(public readonly int $verificationId, public readonly string $ownershipToken)
    {
        $this->onConnection('redis')->onQueue('research-evidence');
    }

    public function handle(AssessOwnedResearchEvidence $assess): void
    {
        try {
            $owned = $assess->begin($this->verificationId, $this->ownershipToken, CarbonImmutable::now());
            if ($owned !== null) {
                $assess->execute($owned);
            }
        } catch (Throwable $error) {
            $this->releaseAttempt($error instanceof EvidenceAssessmentUnavailable ? $error : new EvidenceAssessmentUnavailable('worker_failed'));
        }
    }

    public function failed(?Throwable $error): void
    {
        $this->releaseAttempt(new EvidenceAssessmentUnavailable('worker_failed'));
    }

    private function releaseAttempt(EvidenceAssessmentUnavailable $error): void
    {
        try {
            app(FinishEvidenceAssessmentAttempt::class)->fail($this->verificationId, $this->ownershipToken,
                CarbonImmutable::now(), $error->reason, $error->retryAfter);
        } catch (Throwable) {
            // Dispatcher recovers the lease after a database outage; no raw failure payload is queued.
        }
    }
}
