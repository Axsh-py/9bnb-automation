<?php

namespace App\Jobs;

use App\Domain\ResearchEvidence\EvidenceVerificationUnavailable;
use App\Domain\ResearchEvidence\FinishEvidenceVerificationAttempt;
use App\Domain\ResearchEvidence\VerifyOwnedResearchEvidence;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Throwable;

class VerifyClaimedResearchEvidence implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 120;

    public bool $failOnTimeout = true;

    public function __construct(public readonly int $discoveryId, public readonly string $ownershipToken)
    {
        $this->onConnection('redis')->onQueue('research-evidence');
    }

    public function handle(VerifyOwnedResearchEvidence $verify): void
    {
        try {
            $verification = $verify->begin($this->discoveryId, $this->ownershipToken, CarbonImmutable::now());
            if ($verification === null) {
                return;
            }
            $result = $verify->result($verification);
            $verify->persist($this->discoveryId, $this->ownershipToken, $result, CarbonImmutable::now());
        } catch (Throwable $error) {
            // Raw transport/SQL errors never enter queue failure payloads or audit fields.
            $this->release($error instanceof EvidenceVerificationUnavailable
                ? $error : new EvidenceVerificationUnavailable('worker_failed'));
        }
    }

    public function failed(?Throwable $error): void
    {
        $this->release(new EvidenceVerificationUnavailable('worker_failed'));
    }

    private function release(EvidenceVerificationUnavailable $error): void
    {
        try {
            app(FinishEvidenceVerificationAttempt::class)->fail($this->discoveryId, $this->ownershipToken,
                CarbonImmutable::now(), $error);
        } catch (Throwable) {
            // A database outage leaves the bounded lease recoverable by the dispatcher.
        }
    }
}
