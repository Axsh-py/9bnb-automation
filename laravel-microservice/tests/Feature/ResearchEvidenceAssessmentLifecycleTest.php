<?php

namespace Tests\Feature;

use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\LocalContentResearch\DestinationResearchCandidate;
use App\Domain\LocalContentResearch\DestinationResearchCandidateSet;
use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Domain\ResearchEvidence\AdvanceAssessedResearchCycle;
use App\Domain\ResearchEvidence\AssessOwnedResearchEvidence;
use App\Domain\ResearchEvidence\ClaimAssessedResearchFallback;
use App\Domain\ResearchEvidence\ClaimEvidenceAssessment;
use App\Domain\ResearchEvidence\ClaimEvidenceVerification;
use App\Domain\ResearchEvidence\ExecuteAssessedResearchFallback;
use App\Domain\ResearchEvidence\FinishAssessedResearchFallbackAttempt;
use App\Domain\ResearchEvidence\VerifyOwnedResearchEvidence;
use App\Jobs\DiscoverClaimedResearchFallback;
use App\Jobs\VerifyClaimedResearchEvidence;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchFallback;
use App\Models\DestinationResearchFinalization;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Http\Client\Factory;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Tests\Support\EvidenceAssessmentFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ResearchEvidenceAssessmentLifecycleTest extends TestCase
{
    use EvidenceAssessmentFixtures;
    use UsesResearchTestSchema { setUp as protected schemaSetUp; }

    protected function setUp(): void
    {
        $this->schemaSetUp();
        config(['destination_research.anthropic.api_key' => 'assessment-lifecycle-test', 'destination_research.maintenance' => false]);
    }

    private function assess($verification, ?string $classification = null)
    {
        if ($classification !== null) {
            Http::swap(new Factory);
            Http::preventStrayRequests();
            Http::fake(function ($request) use ($classification) {
                $rows = array_map(fn ($claim) => ['evidence_claim_id' => $claim['evidence_claim_id'],
                    'classification' => $classification, 'matched_prior_claim_id' => null],
                    json_decode($request['messages'][0]['content'], true)['claims']);

                return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
                    'content' => [['type' => 'text', 'text' => json_encode(['decisions' => $rows])]]]);
            });
        }
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, CarbonImmutable::now());
        $executor = app(AssessOwnedResearchEvidence::class);
        $owned = $executor->begin($verification->id, $assessment->ownership_token, CarbonImmutable::now());
        $this->assertNotNull($owned);
        $this->assertTrue($executor->execute($owned));

        return $assessment->fresh();
    }

    private function fallbackSet(bool $claims): DestinationResearchCandidateSet
    {
        $now = CarbonImmutable::now();
        $candidates = $claims ? [new DestinationResearchCandidate(new PublicWebSourceUrl('https://puebla.gob.mx/fallback'),
            'anthropic', 'srvtoolu_fallback:0', 'web_fetch', 'Destination update', null, null, null, null,
            $now, $now, $this->sourceText(), 'extracted_text', 'Puebla, Puebla, MX')] : [];

        return new DestinationResearchCandidateSet('anthropic', $now, $candidates, 'msg_fallback_fixture', 'claude-sonnet-5', false, 0, 10, 10);
    }

    public function test_zero_baseline_finalizes_once_establishes_initial_cadence_and_fences_old_assessment(): void
    {
        $verification = $this->completedVerification(0);
        $assessment = $this->assess($verification);
        $runBefore = $verification->discovery->researchRun->getRawOriginal();
        $advance = app(AdvanceAssessedResearchCycle::class);
        $this->assertSame('finalized', $advance->handle($assessment->id, $this->researchNow));
        $this->assertNull($advance->handle($assessment->id, $this->researchNow));
        $state = $verification->discovery->destination->researchState->fresh();
        $this->assertSame('succeeded_no_change', $state->status);
        $this->assertTrue($state->initial_researched_at->equalTo($this->researchNow));
        $this->assertTrue($state->next_research_at->equalTo($this->researchNow->addDays(3)));
        $this->assertSame(0, DestinationResearchFallback::count());
        $this->assertSame(1, DestinationResearchFinalization::count());
        $this->assertSame($runBefore, $verification->discovery->researchRun->fresh()->getRawOriginal());
        $next = app(ClaimDestinationResearchCycle::class)->handle($state->id, $state->next_research_at);
        $this->assertNotNull($next);
        $this->assertSame('recent_changes', $next->research_scope);
        $this->assertNull($advance->handle($assessment->id, $state->next_research_at));
        $this->assertSame($next->run_token, $state->fresh()->run_token);
        Http::assertNothingSent();
    }

    public function test_new_nonmeaningful_and_meaningful_finalize_without_fallback(): void
    {
        foreach (['new_nonmeaningful', 'new_meaningful'] as $classification) {
            $verification = $this->completedVerification(recent: true);
            $assessment = $this->assess($verification, $classification);
            $this->assertSame('finalized', app(AdvanceAssessedResearchCycle::class)->handle($assessment->id, $this->researchNow));
            $finalization = DestinationResearchFinalization::where('assessment_id', $assessment->id)->sole();
            $this->assertSame(1, $finalization->usable_evidence_count);
            $this->assertSame($classification === 'new_meaningful', $finalization->meaningful_change_detected);
            $this->assertSame($classification === 'new_meaningful' ? 'succeeded_changed' : 'succeeded_no_change', $finalization->status);
            $this->assertSame(0, DestinationResearchFallback::count());
        }
    }

    public function test_fallback_has_new_ownership_exact_verification_assessment_and_each_possible_final_result(): void
    {
        foreach ([null, 'new_nonmeaningful', 'new_meaningful'] as $classification) {
            $verification = $this->completedVerification(0, recent: true);
            $primary = $this->assess($verification);
            $runBefore = $verification->discovery->researchRun->getRawOriginal();
            $advance = app(AdvanceAssessedResearchCycle::class);
            $this->assertSame('fallback_authorized', $advance->handle($primary->id, $this->researchNow));
            $this->assertNull($advance->handle($primary->id, $this->researchNow));
            $fallback = DestinationResearchFallback::where('primary_assessment_id', $primary->id)->sole();
            $owned = app(ClaimAssessedResearchFallback::class)->handle($fallback->id, $this->researchNow);
            $token = $owned->ownership_token;
            $this->assertNotSame($runBefore['run_token'], $token);
            $this->assertTrue(Str::isUuid($token));
            $this->assertTrue($owned->window_started_at->equalTo($this->researchNow->subDays(7)));
            $this->assertNull(app(ClaimAssessedResearchFallback::class)->handle($fallback->id, $this->researchNow));
            $execute = app(ExecuteAssessedResearchFallback::class);
            $this->assertNull($execute->begin($fallback->id, $runBefore['run_token'], $this->researchNow));
            $this->assertNotNull($execute->begin($fallback->id, $token, $this->researchNow));
            $this->assertNull($execute->begin($fallback->id, $token, $this->researchNow));
            $set = $this->fallbackSet($classification !== null);
            try {
                DB::transaction(fn () => DestinationResearchDiscovery::create([
                    'research_run_id' => $fallback->research_run_id, 'destination_id' => $fallback->destination_id,
                    'provider' => 'anthropic', 'phase' => 'fallback', 'discovered_at' => $this->researchNow,
                    'candidate_count' => 0, 'candidates' => [], 'provider_metadata' => $set->metadata(),
                    'verification_pending' => true, 'fallback_execution_id' => $fallback->id,
                    'fallback_ownership_token' => $runBefore['run_token'],
                ]));
                $this->fail('Old source token created fallback discovery.');
            } catch (QueryException $error) {
                $this->assertStringContainsString('exact live independent authorization', $error->getMessage());
            }
            $this->assertTrue($execute->persist($fallback->id, $token, $set, $this->researchNow));
            $this->assertFalse($execute->persist($fallback->id, $token, $set, $this->researchNow));
            $discovery = DestinationResearchDiscovery::where('fallback_execution_id', $fallback->id)->sole();
            $this->assertSame($verification->research_run_id, $discovery->research_run_id);
            $this->assertSame($token, $discovery->fallback_ownership_token);
            $fallbackVerification = app(ClaimEvidenceVerification::class)->handle($discovery->id, $this->researchNow);
            (new VerifyClaimedResearchEvidence($discovery->id, $fallbackVerification->ownership_token))->handle(app(VerifyOwnedResearchEvidence::class));
            $fallbackVerification->refresh();
            $this->assertSame('completed', $fallbackVerification->status, $fallbackVerification->error_code ?? '');
            $state = $discovery->destination->researchState->fresh();
            $this->assertSame($fallbackVerification->id, $state->assessment_verification_id);
            try {
                DB::transaction(fn () => $state->update(['assessment_verification_id' => $primary->verification_id]));
                $this->fail('Primary verification replaced exact fallback handoff.');
            } catch (QueryException) {
                $this->assertSame($fallbackVerification->id, $state->fresh()->assessment_verification_id);
            }
            $this->assertNull($advance->handle($primary->id, $this->researchNow));
            $assessed = $this->assess($fallbackVerification, $classification);
            $this->assertNotSame($primary->id, $assessed->id);
            $this->assertSame('fallback', $assessed->phase);
            $this->assertSame('finalized', $advance->handle($assessed->id, $this->researchNow));
            $final = DestinationResearchFinalization::where('assessment_id', $assessed->id)->sole();
            $this->assertSame($classification === null ? 0 : 1, $final->usable_evidence_count);
            $this->assertSame($classification === 'new_meaningful', $final->meaningful_change_detected);
            $this->assertSame('executed', $state->fresh()->fallback_status);
            $this->assertSame($runBefore, $verification->discovery->researchRun->fresh()->getRawOriginal());
        }
    }

    public function test_fallback_provider_failure_and_expiry_never_finalize_or_reuse_original_ownership(): void
    {
        $verification = $this->completedVerification(0, recent: true);
        $primary = $this->assess($verification);
        app(AdvanceAssessedResearchCycle::class)->handle($primary->id, $this->researchNow);
        $fallback = DestinationResearchFallback::sole();
        $old = app(ClaimAssessedResearchFallback::class)->handle($fallback->id, $this->researchNow);
        $execute = app(ExecuteAssessedResearchFallback::class);
        $execute->begin($fallback->id, $old->ownership_token, $this->researchNow);
        $later = $old->lease_expires_at->addSecond();
        $this->assertFalse($execute->persist($fallback->id, $old->ownership_token, $this->fallbackSet(false), $later));
        app(ClaimAssessedResearchFallback::class)->handle($fallback->id, $later);
        $fallback->refresh();
        $this->assertSame('retry_wait', $fallback->status);
        CarbonImmutable::setTestNow($fallback->retry_at);
        $new = app(ClaimAssessedResearchFallback::class)->handle($fallback->id, CarbonImmutable::now());
        $this->assertNotSame($old->ownership_token, $new->ownership_token);
        $finish = app(FinishAssessedResearchFallbackAttempt::class);
        $this->assertFalse($finish->fail($fallback->id, $old->ownership_token, CarbonImmutable::now()));
        $this->assertTrue($finish->fail($fallback->id, $new->ownership_token, CarbonImmutable::now(), 'provider_unavailable'));
        $this->assertSame(0, DestinationResearchFinalization::count());
        $state = $verification->discovery->destination->researchState->fresh();
        $this->assertSame('awaiting_fallback', $state->status);
        $this->assertSame(0, $state->failure_count);
        $this->assertNull(app(AdvanceAssessedResearchCycle::class)->handle($primary->id, CarbonImmutable::now()));
    }

    public function test_database_rejects_unassessed_finalization_and_unauthorized_fallback(): void
    {
        $verification = $this->completedVerification(0, recent: true);
        $state = $verification->discovery->destination->researchState;
        foreach ([fn () => $state->update(['status' => 'succeeded_changed', 'assessment_verification_id' => null]),
            fn () => $state->update(['status' => 'awaiting_verification', 'assessment_verification_id' => null]),
            fn () => DestinationResearchFallback::create(['destination_id' => $state->destination_id,
                'research_run_id' => $verification->research_run_id, 'primary_assessment_id' => 999,
                'authorized_at' => $this->researchNow, 'window_started_at' => $this->researchNow->subDays(7), 'window_ended_at' => $this->researchNow]),
        ] as $mutate) {
            try {
                DB::transaction($mutate);
                $this->fail('Unauthorized transition accepted.');
            } catch (QueryException) {
                $state->refresh();
                $this->assertSame('awaiting_assessment', $state->status);
            }
        }
    }

    public function test_fallback_job_honors_provider_rate_limit_without_discovery_or_success(): void
    {
        $verification = $this->completedVerification(0, recent: true);
        $primary = $this->assess($verification);
        app(AdvanceAssessedResearchCycle::class)->handle($primary->id, $this->researchNow);
        $fallback = DestinationResearchFallback::sole();
        $owned = app(ClaimAssessedResearchFallback::class)->handle($fallback->id, $this->researchNow);
        Http::fake(['*' => Http::response('', 429, ['Retry-After' => '7200'])]);
        (new DiscoverClaimedResearchFallback($fallback->id, $owned->ownership_token))
            ->handle(app(ExecuteAssessedResearchFallback::class));
        $fallback->refresh();
        $this->assertSame('retry_wait', $fallback->status);
        $this->assertTrue($fallback->retry_at->equalTo($this->researchNow->addSeconds(7200)));
        $this->assertSame('provider_rate_limited', DB::table('destination_research_fallback_attempts')->sole()->failure_code);
        $this->assertSame(0, DestinationResearchDiscovery::where('phase', 'fallback')->count());
        $this->assertSame(0, DestinationResearchFinalization::count());
        $this->assertSame('awaiting_fallback', $verification->discovery->destination->researchState->fresh()->status);
        Http::assertSentCount(1);
    }
}
