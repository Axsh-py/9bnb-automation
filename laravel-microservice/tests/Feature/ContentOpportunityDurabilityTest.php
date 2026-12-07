<?php

namespace Tests\Feature;

use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\DispatchContentOpportunity;
use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use App\Jobs\EvaluateClaimedContentOpportunity;
use App\Models\ContentOpportunity;
use App\Models\ContentOpportunityAttempt;
use App\Models\ContentOpportunityEvaluation;
use App\Models\ContentOpportunityInput;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\Factory;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityDurabilityTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    private function researchAudit(int $destination): array
    {
        $audit = [];
        foreach (['destination_research_states', 'destination_research_runs', 'destination_research_finalizations',
            'destination_evidence_assessments', 'destination_evidence_assessment_claims'] as $table) {
            $audit[$table] = DB::table($table)->where('destination_id', $destination)->orderBy('id')->get()->toJson();
        }

        return $audit;
    }

    public static function repeats(): array
    {
        return ['exact' => [null, 'Puebla museum opened on %s.'],
            'semantic' => ['semantic_repeat', 'Puebla museum opened to visitors on %s.']];
    }

    #[DataProvider('repeats')]
    public function test_meaningful_inventory_wait_survives_completed_repeat_cycle_and_uses_its_own_evidence(?string $classification, string $statement): void
    {
        $first = $this->finalizedResearch(classification: 'new_meaningful');
        $waiting = $this->evaluate($first);
        $this->assertSame('inventory_wait', $waiting->status);
        $next = $this->continueFinalization($first, sprintf($statement, $this->sourceDate()), $classification, fallback: true,
            afterStart: function () use ($first, $waiting) {
                $before = $this->researchAudit($first->destination_id);
                $this->assertSame('inventory_wait', $this->evaluate($first)->status);
                $this->assertSame($waiting->id, ContentOpportunityEvaluation::sole()->id);
                $this->assertSame($before, $this->researchAudit($first->destination_id));
            });
        $this->assertSame($classification ?? 'exact_repeat', DB::table('destination_evidence_assessment_claims')->where('assessment_id', $next->assessment_id)->value('classification'));
        $this->assertSame('inventory_wait', $waiting->fresh()->status);
        $this->assertNull(app(ClaimContentOpportunity::class)->handle($next->id, CarbonImmutable::now()));
        $this->assertSame('pending', ContentOpportunityEvaluation::where('finalization_id', $next->id)->sole()->status);
        $this->travelTo($waiting->fresh()->retry_at);
        $snapshot = $this->inventory($first);
        $before = $this->researchAudit($first->destination_id);
        $this->fakeOpportunities(function ($input) use ($first, $snapshot) {
            $this->assertSame($first->id, $input['finalization']['id']);
            $this->assertSame($first->assessment_id, $input['finalization']['assessment_id']);
            $this->assertSame($snapshot->id, $input['inventory']['snapshot_id']);
            $this->assertSame(['new_meaningful'], array_unique(array_column($input['claims'], 'classification')));

            return [$this->decision($input, 'article')];
        });
        $this->assertSame('completed', $this->evaluate($first)->status);
        $opportunity = ContentOpportunity::sole();
        $this->assertSame($first->id, $opportunity->finalization_id);
        $this->assertSame($snapshot->id, $opportunity->inventory_snapshot_id);
        $this->assertSame(DB::table('destination_evidence_assessment_claims')->where('assessment_id', $first->assessment_id)->pluck('evidence_claim_id')->all(), $opportunity->evidence_claim_ids);
        Http::swap(new Factory);
        Http::preventStrayRequests();
        $repeat = $this->evaluate($next);
        $this->assertSame('repeat_only', $repeat->reason_code);
        $this->assertSame(0, $repeat->opportunity_count);
        $this->assertSame(1, ContentOpportunity::count());
        $this->assertSame(0, $waiting->fresh()->failure_count);
        $this->assertSame($before, $this->researchAudit($first->destination_id));
        Http::assertNothingSent();
    }

    public function test_provider_retry_crosses_two_completed_cycles_and_preserves_historical_manifests(): void
    {
        $first = $this->finalizedResearch(classification: 'new_meaningful');
        $previous = $first;
        foreach (['429', 'timeout'] as $index => $failure) {
            $this->inventory($first);
            Http::swap(new Factory);
            Http::preventStrayRequests();
            Http::fake(function () use ($failure) {
                if ($failure === 'timeout') {
                    throw new ConnectionException('Fixture timeout.');
                }

                return Http::response('', 429, ['Retry-After' => '7200']);
            });
            $evaluation = app(ClaimContentOpportunity::class)->handle($first->id, CarbonImmutable::now());
            (new EvaluateClaimedContentOpportunity($evaluation->id, $evaluation->ownership_token))->handle(app(EvaluateContentOpportunity::class));
            $this->assertSame('retry_wait', $evaluation->fresh()->status);
            $this->assertSame($index + 1, $evaluation->fresh()->failure_count);
            $date = $previous->next_research_at->subDay()->toDateString();
            $previous = $this->continueFinalization($previous, $index === 0
                ? "Puebla museum hours changed on {$date}." : "Puebla festival begins on {$date}.", 'new_meaningful');
            $this->assertSame('retry_wait', $evaluation->fresh()->status);
            $this->assertNull(app(ClaimContentOpportunity::class)->handle($previous->id, CarbonImmutable::now()));
        }
        $oldInputs = ContentOpportunityInput::orderBy('attempt_id')->get()->map->getRawOriginal()->all();
        $before = $this->researchAudit($first->destination_id);
        $this->inventory($first);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article')]);
        $done = $this->evaluate($first);
        $this->assertSame('completed', $done->status);
        $this->assertSame(2, $done->failure_count);
        $this->assertSame(3, $done->attempt_count);
        $this->assertSame(['failed', 'failed', 'completed'], ContentOpportunityAttempt::where('evaluation_id', $done->id)->orderBy('id')->pluck('status')->all());
        $this->assertSame($oldInputs, ContentOpportunityInput::orderBy('attempt_id')->limit(2)->get()->map->getRawOriginal()->all());
        $this->assertSame($before, $this->researchAudit($first->destination_id));
        $this->assertSame($first->id, ContentOpportunity::sole()->finalization_id);
    }

    public function test_disabled_feature_preserves_backlog_and_dispatches_chronologically_without_duplicate_decisions(): void
    {
        $first = $this->finalizedResearch(classification: 'new_meaningful');
        config(['content_opportunity.enabled' => false]);
        Bus::fake();
        $dispatch = app(DispatchContentOpportunity::class);
        $this->assertSame(0, $dispatch->handle(CarbonImmutable::now()));
        $second = $this->continueFinalization($first, 'Puebla museum hours changed on '.$first->next_research_at->subDay()->toDateString().'.', 'new_meaningful');
        $third = $this->continueFinalization($second, 'Puebla festival begins on '.$second->next_research_at->subDay()->toDateString().'.', 'new_meaningful');
        $this->assertSame(0, $dispatch->handle(CarbonImmutable::now()));
        $this->assertSame(0, ContentOpportunityEvaluation::count());
        Bus::assertNothingDispatched();
        // Canonical root insertion order must not override finalization chronology.
        foreach ([$third, $second] as $later) {
            $this->assertNull(app(ClaimContentOpportunity::class)->handle($later->id, CarbonImmutable::now()));
        }
        $this->assertSame(['pending', 'pending'], ContentOpportunityEvaluation::orderBy('id')->pluck('status')->all());
        $this->inventory($first);
        $before = $this->researchAudit($first->destination_id);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article')]);
        config(['content_opportunity.enabled' => true, 'content_opportunity.dispatch_limit' => 25]);
        foreach ([$first, $second, $third] as $expected) {
            $this->assertSame(1, $dispatch->handle(CarbonImmutable::now()));
            $this->assertSame(0, $dispatch->handle(CarbonImmutable::now()));
            $running = ContentOpportunityEvaluation::where('status', 'running')->sole();
            $this->assertSame($expected->id, $running->finalization_id);
            $job = new EvaluateClaimedContentOpportunity($running->id, $running->ownership_token);
            $job->handle(app(EvaluateContentOpportunity::class));
            $job->handle(app(EvaluateContentOpportunity::class));
            $this->assertSame('completed', $running->fresh()->status);
            $this->assertSame(1, $running->fresh()->attempt_count);
        }
        $this->assertSame(0, $dispatch->handle(CarbonImmutable::now()));
        $this->assertSame([$first->id, $second->id, $third->id], ContentOpportunity::orderBy('id')->pluck('finalization_id')->all());
        $this->assertCount(3, ContentOpportunity::pluck('subject_fingerprint')->unique());
        $this->assertSame(3, ContentOpportunityEvaluation::count());
        $this->assertSame($before, $this->researchAudit($first->destination_id));
        Bus::assertDispatchedTimes(EvaluateClaimedContentOpportunity::class, 3);
    }

    public function test_waiting_head_blocks_raw_later_claim_but_does_not_starve_another_destination(): void
    {
        $first = $this->finalizedResearch(classification: 'new_meaningful');
        $waiting = $this->evaluate($first);
        $next = $this->continueFinalization($first, 'Puebla museum hours changed on '.$first->next_research_at->subDay()->toDateString().'.', 'new_meaningful');
        $this->evaluate($first); // Renew inventory wait into the future.
        $this->assertNull(app(ClaimContentOpportunity::class)->handle($next->id, CarbonImmutable::now()));
        $later = ContentOpportunityEvaluation::where('finalization_id', $next->id)->sole();
        try {
            DB::transaction(fn () => $later->update(['status' => 'running', 'ownership_token' => (string) Str::uuid(),
                'claimed_at' => CarbonImmutable::now(), 'lease_expires_at' => CarbonImmutable::now()->addMinutes(5), 'attempt_count' => 1]));
            $this->fail('Raw claim bypassed historical backlog.');
        } catch (QueryException $error) {
            $this->assertStringContainsString('invalid independent opportunity claim', $error->getMessage());
        }
        $this->assertSame('pending', $later->fresh()->status);
        $this->assertSame('inventory_wait', $waiting->fresh()->status);
        // The other destination is newer than the blocked later finalization:
        // filtering after LIMIT would starve it when dispatch_limit is one.
        $this->researchNow = $next->completed_at->addSecond();
        $this->travelTo($this->researchNow);
        $other = $this->finalizedResearch(0);
        config(['content_opportunity.dispatch_limit' => 1]);
        Bus::fake();
        $this->assertSame(1, app(DispatchContentOpportunity::class)->handle(CarbonImmutable::now()));
        $this->assertSame($other->id, ContentOpportunityEvaluation::where('status', 'running')->sole()->finalization_id);
        Http::assertNothingSent();
    }

    public function test_inactive_destination_defers_live_attempt_without_losing_the_head_and_can_resume(): void
    {
        $first = $this->finalizedResearch(classification: 'new_meaningful');
        $this->inventory($first);
        $evaluation = app(ClaimContentOpportunity::class)->handle($first->id, CarbonImmutable::now());
        $engine = app(EvaluateContentOpportunity::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now());
        $this->fakeOpportunities(function ($input) use ($first) {
            DB::table('destinations')->where('id', $first->destination_id)->update(['status' => 'inactive']);

            return [$this->decision($input, 'article')];
        });
        $this->assertFalse($engine->execute($owned));
        $this->assertSame('retry_wait', $evaluation->fresh()->status);
        $this->assertSame('destination_unavailable', $evaluation->fresh()->reason_code);
        $this->assertSame(0, $evaluation->fresh()->failure_count);
        $this->assertSame(0, ContentOpportunity::count());
        $this->travelTo($evaluation->fresh()->retry_at);
        Bus::fake();
        $this->assertSame(0, app(DispatchContentOpportunity::class)->handle(CarbonImmutable::now()));
        $this->assertNull(app(ClaimContentOpportunity::class)->handle($first->id, CarbonImmutable::now()));
        DB::table('destinations')->where('id', $first->destination_id)->update(['status' => 'active']);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article')]);
        $this->assertSame('completed', $this->evaluate($first)->status);
        $this->assertSame(2, ContentOpportunityInput::count());
        $this->assertSame($first->id, ContentOpportunity::sole()->finalization_id);
    }
}
