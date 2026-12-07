<?php

namespace App\Jobs;

use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use App\Domain\ContentOpportunity\FinishContentOpportunityAttempt;
use App\Domain\ContentOpportunity\OpportunityUnavailable;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Throwable;

class EvaluateClaimedContentOpportunity implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 120;

    public bool $failOnTimeout = true;

    public function __construct(public readonly int $evaluationId, public readonly string $ownershipToken)
    {
        $this->onConnection('redis')->onQueue('content-planning');
    }

    public function handle(EvaluateContentOpportunity $evaluate): void
    {
        try {
            $owned = $evaluate->begin($this->evaluationId, $this->ownershipToken, CarbonImmutable::now());
            if ($owned !== null) {
                $evaluate->execute($owned);
            }
        } catch (Throwable $error) {
            $this->releaseAttempt($error instanceof OpportunityUnavailable ? $error : new OpportunityUnavailable('worker_failed'));
        }
    }

    public function failed(?Throwable $error): void
    {
        $this->releaseAttempt(new OpportunityUnavailable('worker_failed'));
    }

    private function releaseAttempt(OpportunityUnavailable $error): void
    {
        try {
            app(FinishContentOpportunityAttempt::class)->fail($this->evaluationId, $this->ownershipToken, CarbonImmutable::now(), $error->reason, $error->retryAfter);
        } catch (Throwable) {
            // Finite lease makes DB outages recoverable; never serialize raw failures.
        }
    }
}
