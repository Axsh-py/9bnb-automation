<?php

namespace Tests\Support;

use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use App\Domain\ContentOpportunity\RecordAuthoritativeContentInventory;
use App\Domain\DestinationIntelligence\BeginDestinationResearchExecution;
use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\LocalContentResearch\DestinationResearchCandidate;
use App\Domain\LocalContentResearch\DestinationResearchCandidateSet;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Domain\LocalContentResearch\RecordDestinationResearchDiscovery;
use App\Domain\ResearchEvidence\AdvanceAssessedResearchCycle;
use App\Domain\ResearchEvidence\AssessOwnedResearchEvidence;
use App\Domain\ResearchEvidence\ClaimAssessedResearchFallback;
use App\Domain\ResearchEvidence\ClaimEvidenceAssessment;
use App\Domain\ResearchEvidence\ClaimEvidenceVerification;
use App\Domain\ResearchEvidence\ExecuteAssessedResearchFallback;
use App\Domain\ResearchEvidence\VerifyOwnedResearchEvidence;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Jobs\VerifyClaimedResearchEvidence;
use App\Models\ContentInventorySnapshot;
use App\Models\ContentOpportunityEvaluation;
use App\Models\Destination;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchFallback;
use App\Models\DestinationResearchFinalization;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Http\Client\Factory;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;

trait ContentOpportunityFixtures
{
    use EvidenceAssessmentFixtures;

    protected function finalizedResearch(int $sources = 1, ?string $classification = null, ?string $text = null): DestinationResearchFinalization
    {
        config(['destination_research.anthropic.api_key' => 'opportunity-test-secret', 'destination_research.maintenance' => false,
            'content_opportunity.enabled' => true]);
        $verification = $this->completedVerification($sources, $classification !== null, $text);
        if ($classification !== null) {
            Http::fake(function ($request) use ($classification) {
                $input = json_decode($request['messages'][0]['content'], true);
                $decisions = array_map(fn ($c) => ['evidence_claim_id' => $c['evidence_claim_id'], 'classification' => $classification,
                    'matched_prior_claim_id' => null], $input['claims']);

                return Http::response($this->opportunityResponse($decisions));
            });
        }
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, CarbonImmutable::now());
        $engine = app(AssessOwnedResearchEvidence::class);
        $this->assertTrue($engine->execute($engine->begin($verification->id, $assessment->ownership_token, CarbonImmutable::now())));
        $this->assertSame('finalized', app(AdvanceAssessedResearchCycle::class)->handle($assessment->id, CarbonImmutable::now()));
        Http::swap(new Factory);
        Http::preventStrayRequests();

        return DestinationResearchFinalization::where('assessment_id', $assessment->id)->sole();
    }

    protected function inventory(DestinationResearchFinalization $finalization, array $items = [], ?CarbonImmutable $at = null): ContentInventorySnapshot
    {
        return app(RecordAuthoritativeContentInventory::class)->handle($finalization->destination_id, 'fixture-cms', null,
            (string) Str::uuid(), $items, $at ?? CarbonImmutable::now());
    }

    protected function distinctMeaningfulFinalization(): DestinationResearchFinalization
    {
        $date = $this->sourceDate();

        return $this->finalizedResearch(classification: 'new_meaningful', text: "Location: Puebla, Puebla, Mexico\nPublished: {$date}\nPuebla museum opened on {$date}.\nPuebla festival begins on {$date}.\nPuebla ferry route resumed on {$date}.");
    }

    /** Real subsequent cycle; all provenance, timing and DB triggers remain enabled. */
    protected function continueFinalization(DestinationResearchFinalization $previous, string $statement, ?string $classification = null, bool $fallback = false, ?callable $afterStart = null): DestinationResearchFinalization
    {
        $now = $previous->next_research_at;
        $this->travelTo($now);
        $state = DestinationResearchState::where('destination_id', $previous->destination_id)->sole();
        $destination = Destination::findOrFail($previous->destination_id);
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $now);
        app(BeginDestinationResearchExecution::class)->handle($run->run_token, $now);
        if ($afterStart !== null) {
            $afterStart($run, $state->fresh());
        }
        $candidate = new DestinationResearchCandidate(
            new PublicWebSourceUrl('https://puebla.gob.mx/research/'.Str::uuid()),
            'anthropic', 'srvtoolu_continuation:0', 'web_fetch', 'Destination update', null, null, null, null, $now, $now,
            "Location: Puebla, Puebla, Mexico\nPublished: ".$now->subDay()->toDateString()."\n".$statement, 'extracted_text', 'Puebla, Puebla, MX');
        app(RecordDestinationResearchDiscovery::class)->handle(
            new DestinationResearchRequest($destination, $run->run_token, $run->research_mode, $run->research_scope, 'primary', $run->window_started_at, $run->window_ended_at),
            new DestinationResearchCandidateSet('anthropic', $now, $fallback ? [] : [$candidate], 'msg_fixture_continue', 'claude-sonnet-5', false, 0, 10, 10));
        $discovery = DestinationResearchDiscovery::where('research_run_id', $run->id)->sole();
        $verification = app(ClaimEvidenceVerification::class)->handle($discovery->id, $now);
        (new VerifyClaimedResearchEvidence($discovery->id, $verification->ownership_token))->handle(app(VerifyOwnedResearchEvidence::class));
        $this->assertSame('completed', $verification->fresh()->status);
        $this->assertSame($fallback ? 0 : 1, $verification->fresh()->verified_claim_count);
        if ($fallback) {
            // Evidence outside the primary three-day window must pass the real
            // authorized seven-day fallback; never fabricate history or bypass guards.
            $primary = app(ClaimEvidenceAssessment::class)->handle($verification->id, $now);
            $assessor = app(AssessOwnedResearchEvidence::class);
            $this->assertTrue($assessor->execute($assessor->begin($verification->id, $primary->ownership_token, $now)));
            $this->assertSame('fallback_authorized', app(AdvanceAssessedResearchCycle::class)->handle($primary->id, $now));
            $authorization = DestinationResearchFallback::where('primary_assessment_id', $primary->id)->sole();
            $claim = app(ClaimAssessedResearchFallback::class)->handle($authorization->id, $now);
            $executor = app(ExecuteAssessedResearchFallback::class);
            $this->assertNotNull($executor->begin($authorization->id, $claim->ownership_token, $now));
            $this->assertTrue($executor->persist($authorization->id, $claim->ownership_token,
                new DestinationResearchCandidateSet('anthropic', $now, [$candidate], 'msg_fixture_fallback', 'claude-sonnet-5', false, 0, 10, 10), $now));
            $discovery = DestinationResearchDiscovery::where('fallback_execution_id', $authorization->id)->sole();
            $verification = app(ClaimEvidenceVerification::class)->handle($discovery->id, $now);
            (new VerifyClaimedResearchEvidence($discovery->id, $verification->ownership_token))->handle(app(VerifyOwnedResearchEvidence::class));
            $this->assertSame('completed', $verification->fresh()->status);
            $this->assertSame(1, $verification->fresh()->verified_claim_count);
        }
        Http::swap(new Factory);
        Http::preventStrayRequests();
        if ($classification !== null) {
            $prior = DB::table('destination_evidence_assessment_claims')->where('assessment_id', $previous->assessment_id)->value('evidence_claim_id');
            Http::fake(function ($request) use ($classification, $prior) {
                $input = json_decode($request['messages'][0]['content'], true);
                $decisions = array_map(fn ($c) => ['evidence_claim_id' => $c['evidence_claim_id'], 'classification' => $classification,
                    'matched_prior_claim_id' => $classification === 'semantic_repeat' ? $prior : null], $input['claims']);

                return Http::response($this->opportunityResponse($decisions));
            });
        }
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, $now);
        $engine = app(AssessOwnedResearchEvidence::class);
        $this->assertTrue($engine->execute($engine->begin($verification->id, $assessment->ownership_token, $now)));
        $this->assertSame('finalized', app(AdvanceAssessedResearchCycle::class)->handle($assessment->id, $now));
        Http::swap(new Factory);
        Http::preventStrayRequests();

        return DestinationResearchFinalization::where('assessment_id', $assessment->id)->sole();
    }

    protected function inventoryItem(string $type = 'destination_guide', string $external = 'cms-guide-100', string $status = 'published'): array
    {
        return ['external_content_id' => $external, 'content_type' => $type, 'title' => 'Destination visitor guide',
            'canonical_url' => 'https://example.test/content/'.$external, 'locale' => null, 'publication_status' => $status];
    }

    protected function opportunityResponse(array $decisions): array
    {
        return ['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
            'content' => [['type' => 'text', 'text' => json_encode(['decisions' => $decisions], JSON_THROW_ON_ERROR)]]];
    }

    protected function decision(array $input, string $type = 'destination_guide', string $action = 'create', ?int $target = null, string $priority = 'medium'): array
    {
        return ['action' => $action, 'content_type' => $type, 'target_existing_content_id' => $target, 'priority' => $priority,
            'evidence_claim_ids' => array_column($input['claims'], 'evidence_claim_id')];
    }

    protected function fakeOpportunities(callable $decisions): void
    {
        Http::swap(new Factory);
        Http::preventStrayRequests();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function ($request) use ($decisions) {
            $this->assertSame(0, DB::transactionLevel());
            $this->assertArrayNotHasKey('tools', $request->data());
            $this->assertArrayNotHasKey('tool_choice', $request->data());
            $input = json_decode($request['messages'][0]['content'], true);

            return Http::response($this->opportunityResponse($decisions($input)));
        }]);
    }

    protected function evaluate(DestinationResearchFinalization $finalization): ContentOpportunityEvaluation
    {
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now());
        $engine = app(EvaluateContentOpportunity::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now());
        if ($owned !== null) {
            $this->assertTrue($engine->execute($owned));
        }

        return $evaluation->fresh();
    }
}
