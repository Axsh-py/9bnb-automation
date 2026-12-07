<?php

namespace App\Domain\DestinationIntelligence;

use App\Infrastructure\Anthropic\AnthropicConfiguration;
use App\Jobs\ExecuteClaimedDestinationResearch;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Throwable;

final class DispatchDueDestinationResearch
{
    public function __construct(private FindDestinationsDueForResearch $due, private ClaimDestinationResearchCycle $claim, private FailDestinationResearchCycle $fail) {}

    public function handle(CarbonImmutable $now, int $limit = 100): int
    {
        // Claiming during maintenance or with a broken provider configuration would only create deferred runs.
        // Nothing is claimed; content:automation-status reports why research is paused.
        if (config('destination_research.maintenance') || (config('destination_research.provider') === 'anthropic'
            && app(AnthropicConfiguration::class)->routeProblems(['research', 'assessment']) !== [])) {
            return 0;
        }
        $dispatched = 0;
        foreach ($this->due->handle($now, $limit) as $id) {
            $run = $this->claim->handle($id, $now);
            if ($run === null) {
                continue;
            }
            try {
                Bus::dispatch(new ExecuteClaimedDestinationResearch($run->run_token));
                $dispatched++;
            } catch (Throwable) {
                // If dispatch is ambiguous, token fencing makes any delivered job inert.
                $this->fail->handle($run->run_token, CarbonImmutable::now(), 'queue_dispatch_failed');
                break; // Do not consume a whole batch's retry budgets during a queue outage.
            }
        }

        return $dispatched;
    }
}
