<?php

namespace App\Jobs;

use App\Domain\LocalContentResearch\DestinationResearchDeferred;
use App\Domain\LocalContentResearch\DestinationSourceDiscoveryFailed;
use App\Domain\ResearchEvidence\ExecuteAssessedResearchFallback;
use App\Domain\ResearchEvidence\FinishAssessedResearchFallbackAttempt;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Throwable;

class DiscoverClaimedResearchFallback implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 120;

    public bool $failOnTimeout = true;

    public function __construct(public readonly int $fallbackId, public readonly string $ownershipToken)
    {
        $this->onConnection('redis')->onQueue('research-evidence');
    }

    public function handle(ExecuteAssessedResearchFallback $execute): void
    {
        try {
            $fallback = $execute->begin($this->fallbackId, $this->ownershipToken, CarbonImmutable::now());
            if ($fallback !== null) {
                $set = $execute->result($fallback);
                $execute->persist($this->fallbackId, $this->ownershipToken, $set, CarbonImmutable::now());
            }
        } catch (Throwable $error) {
            $this->releaseAttempt(
                $error instanceof DestinationSourceDiscoveryFailed || $error instanceof DestinationResearchDeferred
                    ? $error->reasonCode : 'worker_failed',
                $error instanceof DestinationResearchDeferred ? $error->retryAfterSeconds : 900,
            );
        }
    }

    public function failed(?Throwable $error): void
    {
        $this->releaseAttempt('worker_failed');
    }

    private function releaseAttempt(string $reason, int $delay = 900): void
    {
        try {
            app(FinishAssessedResearchFallbackAttempt::class)->fail($this->fallbackId, $this->ownershipToken, CarbonImmutable::now(), $reason, $delay);
        } catch (Throwable) {
            // An expired lease remains recoverable without storing raw transport/provider errors.
        }
    }
}
