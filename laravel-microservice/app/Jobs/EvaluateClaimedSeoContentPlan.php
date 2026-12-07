<?php

namespace App\Jobs;

use App\Domain\SeoContentPlanning\EvaluateSeoContentPlan;
use App\Domain\SeoContentPlanning\FinishSeoPlanningAttempt;
use App\Domain\SeoContentPlanning\PlanningUnavailable;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Throwable;

class EvaluateClaimedSeoContentPlan implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 120;

    public bool $failOnTimeout = true;

    public function __construct(public readonly int $evaluationId, public readonly string $ownershipToken)
    {
        $this->onConnection('redis')->onQueue('content-planning');
    }

    public function handle(EvaluateSeoContentPlan $engine): void
    {
        try {
            $owned = $engine->begin($this->evaluationId, $this->ownershipToken, CarbonImmutable::now());
            if ($owned !== null) {
                $engine->execute($owned);
            }
        } catch (Throwable $error) {
            $this->releaseAttempt($error instanceof PlanningUnavailable ? $error : new PlanningUnavailable('worker_failed'));
        }
    }

    public function failed(?Throwable $error): void
    {
        $this->releaseAttempt(new PlanningUnavailable('worker_failed'));
    }

    private function releaseAttempt(PlanningUnavailable $error): void
    {
        try {
            app(FinishSeoPlanningAttempt::class)->fail($this->evaluationId, $this->ownershipToken, CarbonImmutable::now(), $error->reason, $error->retryAfter);
        } catch (Throwable) {
            // Lease recovery is durable; never serialize raw transport/DB errors.
        }
    }
}
