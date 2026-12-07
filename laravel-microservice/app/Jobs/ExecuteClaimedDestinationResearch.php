<?php

namespace App\Jobs;

use App\Domain\DestinationIntelligence\BeginDestinationResearchExecution;
use App\Domain\DestinationIntelligence\BeginDestinationResearchFallback;
use App\Domain\DestinationIntelligence\CompleteDestinationResearchCycle;
use App\Domain\DestinationIntelligence\DeferDestinationResearchCycle;
use App\Domain\DestinationIntelligence\FailDestinationResearchCycle;
use App\Domain\LocalContentResearch\DestinationResearchDeferred;
use App\Domain\LocalContentResearch\DestinationResearchHandoff;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\ExecuteDestinationResearch;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Throwable;

final class ExecuteClaimedDestinationResearch implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 300;

    public bool $failOnTimeout = true;

    public function __construct(public readonly string $runToken)
    {
        $this->onConnection('redis')->onQueue('local-content-research');
    }

    public function handle(ExecuteDestinationResearch $executor): void
    {
        $run = app(BeginDestinationResearchExecution::class)->handle($this->runToken, CarbonImmutable::now());
        if ($run === null) {
            return;
        }
        try {
            if ($run->destination->status !== 'active' || $run->destination->country_code !== 'MX') {
                throw new DestinationResearchDeferred('destination_out_of_scope');
            }
            $result = $executor->handle(new DestinationResearchRequest(
                destination: $run->destination, runToken: $this->runToken,
                cycleMode: $run->research_mode, researchScope: $run->research_scope, windowType: 'primary',
                windowStartedAt: $run->window_started_at, windowEndedAt: $run->window_ended_at,
            ));
            if ($result instanceof DestinationResearchHandoff) {
                return; // Already persisted and released atomically; no retry or verified completion.
            }
            $fallback = app(BeginDestinationResearchFallback::class)->handle($this->runToken, $result, CarbonImmutable::now());
            if ($fallback !== null) {
                $result = $executor->handle(new DestinationResearchRequest(
                    destination: $run->destination, runToken: $this->runToken,
                    cycleMode: $fallback->research_mode, researchScope: $fallback->research_scope, windowType: 'fallback',
                    windowStartedAt: $fallback->fallback_window_started_at, windowEndedAt: $fallback->fallback_window_ended_at,
                ));
                if ($result instanceof DestinationResearchHandoff) {
                    return;
                }
            }
            app(CompleteDestinationResearchCycle::class)->handle($this->runToken, $result, CarbonImmutable::now());
        } catch (DestinationResearchDeferred $reason) {
            app(DeferDestinationResearchCycle::class)->handle($this->runToken, CarbonImmutable::now(), $reason);
        } catch (Throwable) {
            // Never persist raw provider exception messages, headers or credentials.
            app(FailDestinationResearchCycle::class)->handle($this->runToken, CarbonImmutable::now());
        }
    }

    public function failed(?Throwable $exception): void
    {
        app(FailDestinationResearchCycle::class)->handle($this->runToken, CarbonImmutable::now(), 'job_failed');
    }
}
