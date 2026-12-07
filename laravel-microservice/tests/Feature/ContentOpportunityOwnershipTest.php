<?php

namespace Tests\Feature;

use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use App\Domain\ContentOpportunity\FinishContentOpportunityAttempt;
use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Jobs\EvaluateClaimedContentOpportunity;
use App\Models\ContentOpportunity;
use App\Models\ContentOpportunityAttempt;
use App\Models\DestinationEvidenceAssessment;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\Factory;
use Illuminate\Support\Facades\Http;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityOwnershipTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    public function test_expired_owner_is_discarded_and_cannot_execute_or_fail_replacement(): void
    {
        $finalization = $this->finalizedResearch();
        $this->inventory($finalization);
        $claim = app(ClaimContentOpportunity::class);
        $evaluation = $claim->handle($finalization->id, $this->researchNow);
        $engine = app(EvaluateContentOpportunity::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->assertNull($claim->handle($finalization->id, $this->researchNow));
        $this->assertNull($engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow));
        $newRun = null;
        $this->fakeOpportunities(function ($input) use ($finalization, &$newRun) {
            $this->travelTo($finalization->next_research_at);
            $state = DestinationResearchState::where('destination_id', $finalization->destination_id)->sole();
            $newRun = app(ClaimDestinationResearchCycle::class)->handle($state->id, CarbonImmutable::now());

            return [$this->decision($input)];
        });
        $this->assertFalse($engine->execute($owned));
        $research = $newRun->fresh()->getRawOriginal();
        $stateBefore = DestinationResearchState::where('destination_id', $finalization->destination_id)->sole()->getRawOriginal();
        $this->assertSame(0, ContentOpportunity::count());
        $this->assertNull($claim->handle($finalization->id, CarbonImmutable::now()));
        $this->assertSame('expired', ContentOpportunityAttempt::sole()->status);
        $this->assertSame(1, $evaluation->fresh()->failure_count);
        $this->travelTo($evaluation->fresh()->retry_at);
        $this->inventory($finalization);
        $replacement = $claim->handle($finalization->id, CarbonImmutable::now());
        $this->assertNotSame($owned->ownershipToken, $replacement->ownership_token);
        $this->assertFalse(app(FinishContentOpportunityAttempt::class)->fail($evaluation->id, $owned->ownershipToken, CarbonImmutable::now()));
        $this->assertNull($engine->begin($evaluation->id, $owned->ownershipToken, CarbonImmutable::now()));
        $this->fakeOpportunities(fn () => []);
        $new = $engine->begin($replacement->id, $replacement->ownership_token, CarbonImmutable::now());
        $this->assertTrue($engine->execute($new));
        $this->assertSame('completed', $replacement->fresh()->status);
        $this->assertSame(1, $replacement->fresh()->failure_count);
        $this->assertSame($research, $newRun->fresh()->getRawOriginal());
        $this->assertSame($stateBefore, DestinationResearchState::where('destination_id', $finalization->destination_id)->sole()->getRawOriginal());
    }

    public function test_inventory_wait_survives_new_research_start_and_completes_without_touching_it(): void
    {
        $finalization = $this->finalizedResearch(classification: 'new_meaningful');
        $evaluation = $this->evaluate($finalization);
        $this->assertSame('inventory_wait', $evaluation->status);
        $state = DestinationResearchState::where('destination_id', $finalization->destination_id)->sole();
        $this->travelTo($state->next_research_at);
        $next = app(ClaimDestinationResearchCycle::class)->handle($state->id, CarbonImmutable::now());
        $before = $state->fresh()->getRawOriginal();
        $this->assertNotNull($next);
        $runBefore = $next->fresh()->getRawOriginal();
        $retry = $this->evaluate($finalization);
        $this->assertSame($evaluation->id, $retry->id);
        $this->assertSame('inventory_wait', $retry->status);
        $this->assertSame(0, $retry->failure_count);
        $this->assertNull($retry->outcome);
        $this->assertSame($before, $state->fresh()->getRawOriginal());
        Http::assertNothingSent();
        $this->travelTo($retry->retry_at);
        $this->inventory($finalization);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article')]);
        $this->assertSame('completed', $this->evaluate($finalization)->status);
        $this->assertSame($finalization->id, ContentOpportunity::sole()->finalization_id);
        $this->assertSame($before, $state->fresh()->getRawOriginal());
        $this->assertSame($runBefore, $next->fresh()->getRawOriginal());
    }

    public function test_provider_failure_budget_exhausts_only_opportunity_and_preserves_all_research_audit(): void
    {
        $finalization = $this->finalizedResearch(classification: 'new_meaningful');
        $this->inventory($finalization);
        $before = $finalization->getRawOriginal();
        $state = DestinationResearchState::where('destination_id', $finalization->destination_id)->sole()->getRawOriginal();
        $assessment = DestinationEvidenceAssessment::findOrFail($finalization->assessment_id)->getRawOriginal();
        foreach (['429', 'timeout', 'malformed'] as $index => $failure) {
            Http::swap(new Factory);
            Http::preventStrayRequests();
            Http::fake(function () use ($failure) {
                if ($failure === 'timeout') {
                    throw new ConnectionException('Provider diagnostic must not persist.');
                }

                return Http::response('{', $failure === '429' ? 429 : 200, ['Retry-After' => '7200']);
            });
            $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now());
            $claimedAt = CarbonImmutable::now();
            (new EvaluateClaimedContentOpportunity($evaluation->id, $evaluation->ownership_token))->handle(app(EvaluateContentOpportunity::class));
            $evaluation->refresh();
            $this->assertSame($index + 1, $evaluation->failure_count);
            $this->assertNull($evaluation->outcome);
            $this->assertSame(0, ContentOpportunity::count());
            if ($index === 0) {
                $this->assertTrue($evaluation->retry_at->equalTo($claimedAt->addSeconds(7200)));
            }
            if ($index < 2) {
                $this->assertSame('retry_wait', $evaluation->status);
                $this->travelTo($evaluation->retry_at);
            }
        }
        $this->assertSame('exhausted', $evaluation->status);
        $this->assertNull(app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now()));
        $this->assertSame(3, ContentOpportunityAttempt::count());
        $this->assertSame($before, $finalization->fresh()->getRawOriginal());
        $this->assertSame($state, DestinationResearchState::where('destination_id', $finalization->destination_id)->sole()->getRawOriginal());
        $this->assertSame($assessment, DestinationEvidenceAssessment::findOrFail($finalization->assessment_id)->getRawOriginal());
        $next = $this->continueFinalization($finalization, 'Puebla museum hours changed on '.$finalization->next_research_at->subDay()->toDateString().'.', 'new_meaningful');
        $this->inventory($next);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article')]);
        $this->assertSame('completed', $this->evaluate($next)->status);
        $this->assertSame('exhausted', $evaluation->fresh()->status);
    }

    public function test_new_cycle_start_during_model_call_preserves_live_historical_worker_result(): void
    {
        $finalization = $this->finalizedResearch();
        $state = DestinationResearchState::where('destination_id', $finalization->destination_id)->sole();
        $this->travelTo($state->next_research_at->subSecond());
        $this->inventory($finalization);
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now());
        $engine = app(EvaluateContentOpportunity::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now());
        $newRun = null;
        $before = null;
        $this->fakeOpportunities(function ($input) use ($state, &$newRun, &$before) {
            $this->travelTo($state->next_research_at);
            $newRun = app(ClaimDestinationResearchCycle::class)->handle($state->id, CarbonImmutable::now());
            $this->assertNotNull($newRun);
            $newRun->refresh();
            $before = $state->fresh()->getRawOriginal();

            return [$this->decision($input)];
        });
        $this->assertTrue($engine->execute($owned));
        $this->assertSame('completed', $evaluation->fresh()->status);
        $this->assertSame('completed', ContentOpportunityAttempt::sole()->status);
        $this->assertSame(1, ContentOpportunity::count());
        $this->assertSame($before, $state->fresh()->getRawOriginal());
        $this->assertSame($newRun->getRawOriginal(), $newRun->fresh()->getRawOriginal());
        $this->assertSame('running', $state->fresh()->status);
        $this->assertNotNull($state->fresh()->run_token);
    }
}
