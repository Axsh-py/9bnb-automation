<?php

namespace Tests\Feature;

use App\Domain\SeoContentPlanning\ClaimSeoContentPlan;
use App\Domain\SeoContentPlanning\DispatchSeoContentPlans;
use App\Domain\SeoContentPlanning\EvaluateSeoContentPlan;
use App\Domain\SeoContentPlanning\FinishSeoPlanningAttempt;
use App\Jobs\EvaluateClaimedSeoContentPlan;
use App\Models\SeoContentPlan;
use App\Models\SeoContentPlanAttempt;
use App\Models\SeoContentPlanEvaluation;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Symfony\Component\Process\Process;
use Tests\Support\SeoPlanningFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class SeoContentPlanningOwnershipTest extends TestCase
{
    use SeoPlanningFixtures;
    use UsesResearchTestSchema;

    private function race(string $operation, int $id, ?string $token = null): array
    {
        $args = [PHP_BINARY, base_path('tests/Support/seo_planning_worker.php'), $this->researchSchema, $operation, (string) $id, CarbonImmutable::now()->toIso8601String()];
        if ($token !== null) {
            $args[] = $token;
        }
        $workers = [new Process($args, base_path()), new Process($args, base_path())];
        foreach ($workers as $worker) {
            $worker->setTimeout(90)->start();
        }
        $results = [];
        foreach ($workers as $worker) {
            $worker->wait();
            $this->assertSame(0, $worker->getExitCode(), $worker->getErrorOutput().$worker->getOutput());
            $results[] = trim($worker->getOutput());
        }

        return $results;
    }

    public function test_two_real_processes_have_one_claim_and_one_plan_winner(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $results = $this->race('claim', $opportunity->id);
        $this->assertCount(1, array_filter($results, fn ($r) => $r !== 'not_claimed'));
        $evaluation = SeoContentPlanEvaluation::sole();
        $this->assertSame(1, SeoContentPlanAttempt::count());
        $results = $this->race('evaluate', $evaluation->id, $evaluation->ownership_token);
        sort($results);
        $this->assertSame(['completed', 'not_claimed'], $results);
        $this->assertSame(1, SeoContentPlan::count());
        $this->assertSame('completed', $evaluation->fresh()->status);
        Http::assertNothingSent();
    }

    public function test_expired_worker_is_fenced_and_replacement_owns_new_manifest_and_plan(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $old = $this->ownedSeo($opportunity);
        $this->travelTo($this->researchNow->addMinutes(6));
        $this->assertNull(app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now()));
        $evaluation = SeoContentPlanEvaluation::sole();
        $this->assertSame('lease_expired', $evaluation->reason_code);
        $this->assertSame(1, $evaluation->failure_count);
        $this->travelTo($evaluation->retry_at);
        $replacement = $this->ownedSeo($opportunity);
        $this->assertNotSame($old->ownershipToken, $replacement->ownershipToken);
        $this->assertNotSame($old->inputToken, $replacement->inputToken);
        $this->assertFalse(app(EvaluateSeoContentPlan::class)->execute($old));
        $this->assertFalse(app(FinishSeoPlanningAttempt::class)->fail($old->evaluationId, $old->ownershipToken, CarbonImmutable::now()));
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($replacement));
        $this->assertSame($replacement->attemptId, SeoContentPlan::sole()->attempt_id);
        Http::assertNothingSent();
    }

    public function test_provider_failures_exhaust_only_own_budget_without_changing_upstream(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy();
        $audit = $this->upstreamAudit();
        Http::fake(fn () => Http::response('private-provider-error-fixture', 429, ['Retry-After' => '900']));
        for ($number = 1; $number <= 3; $number++) {
            $evaluation = app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now());
            $job = new EvaluateClaimedSeoContentPlan($evaluation->id, $evaluation->ownership_token);
            $job->handle(app(EvaluateSeoContentPlan::class));
            $job->handle(app(EvaluateSeoContentPlan::class));
            $evaluation->refresh();
            $this->assertSame($number, $evaluation->failure_count);
            $this->assertSame('planner_rate_limited', $evaluation->reason_code);
            $this->assertSame($number, $evaluation->attempt_count);
            $this->assertSame(0, SeoContentPlan::count());
            if ($number < 3) {
                $this->assertNull(app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now()));
                $this->travelTo($evaluation->retry_at);
            }
        }
        $this->assertSame('exhausted', $evaluation->status);
        $this->assertNull(app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now()->addDay()));
        $this->assertEquals($audit, $this->upstreamAudit());
        Http::assertSentCount(3);
    }

    public function test_dispatch_is_bounded_ordered_and_duplicate_jobs_are_harmless(): void
    {
        $first = $this->seoOpportunity();
        $second = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic', 'dispatch_limit' => 1]);
        Bus::fake();
        $dispatcher = app(DispatchSeoContentPlans::class);
        $this->assertSame(1, $dispatcher->handle($this->researchNow));
        $this->assertSame($first->id, SeoContentPlanEvaluation::sole()->opportunity_id);
        $this->assertSame(1, $dispatcher->handle($this->researchNow));
        $this->assertSame(0, $dispatcher->handle($this->researchNow));
        Bus::assertDispatchedTimes(EvaluateClaimedSeoContentPlan::class, 2);
        Bus::assertDispatched(EvaluateClaimedSeoContentPlan::class, fn ($job) => $job->queue === 'content-planning' && $job->connection === 'redis');
        foreach (SeoContentPlanEvaluation::all() as $evaluation) {
            $job = new EvaluateClaimedSeoContentPlan($evaluation->id, $evaluation->ownership_token);
            $job->handle(app(EvaluateSeoContentPlan::class));
            $job->handle(app(EvaluateSeoContentPlan::class));
            $this->assertSame('completed', $evaluation->fresh()->status);
            $this->assertSame(1, $evaluation->fresh()->attempt_count);
        }
        $this->assertSame(2, SeoContentPlan::count());
        $this->assertSame(0, $dispatcher->handle($this->researchNow));
        Http::assertNothingSent();
    }

    public function test_skip_locked_destination_does_not_block_independent_work(): void
    {
        $first = $this->seoOpportunity();
        $second = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $connection = config('database.connections.mysql_test');
        config(['database.connections.seo_lock_test' => $connection]);
        $blocker = DB::connection('seo_lock_test');
        $blocker->beginTransaction();
        try {
            $blocker->select('SELECT id FROM destinations WHERE id=? FOR UPDATE', [$first->destination_id]);
            $this->assertNull(app(ClaimSeoContentPlan::class)->handle($first->id, $this->researchNow));
            $this->assertNotNull(app(ClaimSeoContentPlan::class)->handle($second->id, $this->researchNow));
        } finally {
            $blocker->rollBack();
            DB::purge('seo_lock_test');
        }
        $this->assertNotNull(app(ClaimSeoContentPlan::class)->handle($first->id, $this->researchNow));
    }
}
