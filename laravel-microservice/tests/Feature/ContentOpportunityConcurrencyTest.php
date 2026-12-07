<?php

namespace Tests\Feature;

use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\DispatchContentOpportunity;
use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use App\Domain\ContentOpportunity\FinishContentOpportunityAttempt;
use App\Jobs\EvaluateClaimedContentOpportunity;
use App\Models\ContentOpportunity;
use App\Models\ContentOpportunityAttempt;
use App\Models\ContentOpportunityEvaluation;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\Http;
use Symfony\Component\Process\Process;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityConcurrencyTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    private function race(string $operation, int $id, ?string $token = null, ?int $otherId = null): array
    {
        $args = [PHP_BINARY, base_path('tests/Support/content_opportunity_worker.php'), $this->researchSchema, $operation,
            (string) $id, CarbonImmutable::now()->toIso8601String()];
        if ($token !== null) {
            $args[] = $token;
        }
        $otherArgs = $args;
        $otherArgs[4] = (string) ($otherId ?? $id);
        $workers = [new Process($args, base_path()), new Process($otherArgs, base_path())];
        foreach ($workers as $worker) {
            $worker->setTimeout(45)->start();
        }
        $result = [];
        foreach ($workers as $worker) {
            $worker->wait();
            $this->assertSame(0, $worker->getExitCode(), $worker->getErrorOutput().$worker->getOutput());
            $result[] = trim($worker->getOutput());
        }

        return $result;
    }

    public function test_two_real_processes_have_one_claim_and_one_atomic_evaluation_winner(): void
    {
        $finalization = $this->finalizedResearch();
        $this->inventory($finalization);
        $claims = $this->race('claim', $finalization->id);
        $this->assertCount(1, array_filter($claims, fn ($r) => $r !== 'not_claimed'));
        $this->assertSame(1, ContentOpportunityEvaluation::count());
        $this->assertSame(1, ContentOpportunityAttempt::count());
        $evaluation = ContentOpportunityEvaluation::sole();
        $results = $this->race('evaluate', $evaluation->id, $evaluation->ownership_token);
        sort($results);
        $this->assertSame(['completed', 'not_claimed'], $results);
        $this->assertSame(1, ContentOpportunity::count());
        $this->assertSame('completed', $evaluation->fresh()->status);
        $this->assertSame(1, $evaluation->fresh()->opportunity_count);
        Http::assertNothingSent();
    }

    public function test_two_processes_racing_different_finalizations_can_only_claim_the_destination_head(): void
    {
        $first = $this->finalizedResearch();
        $next = $this->continueFinalization($first, 'Puebla museum hours changed on '.$first->next_research_at->subDay()->toDateString().'.', 'new_meaningful');
        $this->inventory($first);
        $results = $this->race('claim', $next->id, otherId: $first->id);
        $this->assertSame('not_claimed', $results[0]);
        // SKIP LOCKED can defer both when the later claimant briefly holds the
        // destination lock. The next poll must still choose only the older head.
        if ($results[1] === 'not_claimed') {
            $this->assertCount(1, array_filter($this->race('claim', $first->id), fn ($r) => $r !== 'not_claimed'));
        }
        $running = ContentOpportunityEvaluation::where('status', 'running')->sole();
        $this->assertSame($first->id, $running->finalization_id);
        $this->assertSame(1, ContentOpportunityAttempt::count());
        $outcomes = $this->race('evaluate', $running->id, $running->ownership_token);
        sort($outcomes);
        $this->assertSame(['completed', 'not_claimed'], $outcomes);
        $this->assertNotNull(app(ClaimContentOpportunity::class)->handle($next->id, CarbonImmutable::now()));
        $this->assertSame(1, ContentOpportunity::count());
        $this->assertSame($first->id, ContentOpportunity::sole()->finalization_id);
        Http::assertNothingSent();
    }

    public function test_dispatch_uses_existing_queue_is_bounded_and_duplicate_delivery_is_harmless(): void
    {
        $first = $this->finalizedResearch(0);
        $second = $this->finalizedResearch(0);
        config(['content_opportunity.dispatch_limit' => 1]);
        Bus::fake();
        $dispatch = app(DispatchContentOpportunity::class);
        $this->assertSame(1, $dispatch->handle($this->researchNow));
        $this->assertSame(1, $dispatch->handle($this->researchNow));
        $this->assertSame(0, $dispatch->handle($this->researchNow));
        Bus::assertDispatchedTimes(EvaluateClaimedContentOpportunity::class, 2);
        Bus::assertDispatched(EvaluateClaimedContentOpportunity::class, fn ($job) => $job->connection === 'redis' && $job->queue === 'content-planning');
        foreach ([$first, $second] as $finalization) {
            $evaluation = ContentOpportunityEvaluation::where('finalization_id', $finalization->id)->sole();
            $job = new EvaluateClaimedContentOpportunity($evaluation->id, $evaluation->ownership_token);
            $job->handle(app(EvaluateContentOpportunity::class));
            $job->handle(app(EvaluateContentOpportunity::class));
            $this->assertSame('completed', $evaluation->fresh()->status);
            $this->assertSame(1, $evaluation->fresh()->attempt_count);
        }
        $this->assertSame(0, $dispatch->handle($this->researchNow));
        Http::assertNothingSent();
    }

    public function test_feature_disabled_dispatches_nothing_and_failed_dispatch_respects_backoff(): void
    {
        $finalization = $this->finalizedResearch();
        config(['content_opportunity.enabled' => false]);
        Bus::fake();
        $this->assertSame(0, app(DispatchContentOpportunity::class)->handle($this->researchNow));
        $this->assertSame(0, ContentOpportunityEvaluation::count());
        Bus::assertNothingDispatched();
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow);
        app(FinishContentOpportunityAttempt::class)->fail($evaluation->id, $evaluation->ownership_token, $this->researchNow, 'dispatch_failed');
        config(['content_opportunity.enabled' => true]);
        $this->assertSame(0, app(DispatchContentOpportunity::class)->handle($this->researchNow));
        $this->assertSame('dispatch_failed', $evaluation->fresh()->reason_code);
        Bus::assertNothingDispatched();
    }
}
