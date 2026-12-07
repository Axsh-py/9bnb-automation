<?php

namespace Tests\Feature;

use App\Domain\DestinationIntelligence\BeginDestinationResearchExecution;
use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\DestinationIntelligence\FindDestinationsDueForResearch;
use App\Domain\LocalContentResearch\DestinationResearchHandoff;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\ExecuteDestinationResearch;
use App\Domain\LocalContentResearch\RecordDestinationResearchDiscovery;
use App\Domain\LocalContentResearch\SearchDestinationWebSources;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Jobs\ExecuteClaimedDestinationResearch;
use App\Models\Destination;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\AnthropicResearchFixtures as Fixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class DestinationSourceDiscoveryIntegrationTest extends TestCase
{
    use UsesResearchTestSchema;

    private function state(): DestinationResearchState
    {
        $destination = Destination::create(['canonical_key' => 'mx/'.Str::uuid(), 'name' => 'La Paz', 'slug' => 'la-paz',
            'city' => 'La Paz', 'region' => 'Baja California Sur', 'location_type' => 'city', 'country' => 'Mexico', 'country_code' => 'MX', 'status' => 'active']);
        config(['destination_research.provider' => 'anthropic', 'destination_research.anthropic.api_key' => 'integration-secret',
            'destination_research.maintenance' => false]);

        return DestinationResearchState::create(['destination_id' => $destination->id])->fresh();
    }

    private function execute(DestinationResearchState $state): DestinationResearchRun
    {
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, CarbonImmutable::now());
        (new ExecuteClaimedDestinationResearch($run->run_token))->handle(app(ExecuteDestinationResearch::class));

        return $run->fresh();
    }

    private function request(DestinationResearchRun $run): DestinationResearchRequest
    {
        return new DestinationResearchRequest($run->destination, $run->run_token, $run->research_mode, $run->research_scope,
            'primary', $run->window_started_at, $run->window_ended_at);
    }

    public function test_discovery_persists_only_candidates_and_waits_without_verified_success_or_repeated_paid_discovery(): void
    {
        $response = Fixtures::response();
        $response['secret_debug'] = 'untrusted-extra-debug';
        $response['content'][] = ['type' => 'thinking', 'thinking' => 'hidden-reasoning-must-not-persist'];
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response)]);
        $state = $this->state();
        $run = $this->execute($state);
        $state->refresh();
        $discovery = DestinationResearchDiscovery::sole();
        $this->assertSame($run->id, $discovery->research_run_id);
        $this->assertSame($state->destination_id, $discovery->destination_id);
        $this->assertSame('anthropic', $discovery->provider);
        $this->assertSame('primary', $discovery->phase);
        $this->assertSame(1, $discovery->candidate_count);
        $this->assertTrue($discovery->verification_pending);
        $this->assertSame('unverified', $discovery->candidates[0]['verification_status']);
        $this->assertSame('https://www.gob.mx/sectur', $discovery->candidates[0]['source_url']);
        $this->assertTrue($discovery->discovered_at->equalTo($this->researchNow));
        $this->assertNull($run->failure_code);
        $this->assertSame('awaiting_verification', $run->status);
        $this->assertSame('awaiting_verification', $state->status);
        foreach (['initial_researched_at', 'last_researched_at', 'last_meaningful_change_at', 'next_research_at'] as $field) {
            $this->assertNull($state->$field);
        }
        foreach (['usable_evidence_count', 'meaningful_change_detected', 'primary_usable_evidence_count', 'fallback_started_at'] as $field) {
            $this->assertNull($run->$field);
        }
        $this->assertSame(0, $state->failure_count);
        $this->assertSame(0, $state->consecutive_unsuccessful_cycles);
        $this->assertNull($state->run_token);
        $this->assertNull($state->lease_expires_at);
        $this->assertNull($state->retry_at);
        $stored = json_encode([$discovery->toArray(), $run->toArray()]);
        foreach (['integration-secret', 'hidden-reasoning', 'encrypted_content', 'auth', 'secret_debug'] as $forbidden) {
            $this->assertStringNotContainsString($forbidden, $stored);
        }
        CarbonImmutable::setTestNow($this->researchNow->addDays(30));
        $this->assertNull(app(ClaimDestinationResearchCycle::class)->handle($state->id, CarbonImmutable::now()));
        $this->assertTrue(app(FindDestinationsDueForResearch::class)->handle(CarbonImmutable::now())->isEmpty());
        $this->assertSame(1, DestinationResearchRun::count());
        $this->assertSame(1, DestinationResearchDiscovery::count());
        Http::assertSentCount(1);
    }

    public function test_successful_empty_search_is_not_verified_no_change_and_does_not_trigger_fallback(): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(Fixtures::response([]))]);
        $state = $this->state();
        $old = $this->researchNow->subDays(10);
        $state->update(['status' => 'succeeded_changed', 'initial_researched_at' => $old,
            'last_researched_at' => $old, 'last_meaningful_change_at' => $old, 'next_research_at' => $this->researchNow]);
        $run = $this->execute($state);
        $this->assertSame(0, DestinationResearchDiscovery::sole()->candidate_count);
        $this->assertSame('awaiting_verification', $run->status);
        $this->assertNull($run->usable_evidence_count);
        $this->assertNull($run->meaningful_change_detected);
        $this->assertNull($run->fallback_started_at);
        $this->assertTrue($state->fresh()->last_researched_at->equalTo($old));
        $this->assertTrue($state->fresh()->last_meaningful_change_at->equalTo($old));
        $this->assertTrue($state->fresh()->next_research_at->equalTo($this->researchNow));
        Http::assertSentCount(1);
    }

    public static function failureMappings(): array
    {
        return [[429, 'deferred', 'provider_rate_limited'], [401, 'deferred', 'provider_authentication'],
            [503, 'deferred', 'provider_upstream_unavailable'], [200, 'failed', 'executor_error']];
    }

    #[DataProvider('failureMappings')]
    public function test_provider_failures_use_existing_fenced_lifecycle_and_sanitized_audit(int $httpStatus, string $status, string $code): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(['error' => 'integration-secret'], $httpStatus)]);
        $state = $this->state();
        $run = $this->execute($state);
        $this->assertSame($status, $run->status);
        $this->assertSame($code, $run->failure_code);
        $this->assertSame($status, $state->fresh()->status);
        $this->assertSame(0, DestinationResearchDiscovery::count());
        $this->assertNull($run->usable_evidence_count);
        $this->assertNull($state->fresh()->last_researched_at);
        $this->assertStringNotContainsString('integration-secret', json_encode([$state->fresh()->toArray(), $run->toArray()]));
        Http::assertSentCount(1);
    }

    public function test_expired_worker_cannot_store_sources_or_overwrite_replacement_state(): void
    {
        $state = $this->state();
        $replacement = null;
        Http::fake(function () use ($state, &$replacement) {
            CarbonImmutable::setTestNow($this->researchNow->addSeconds(900));
            $replacement = app(ClaimDestinationResearchCycle::class)->handle($state->id, CarbonImmutable::now());

            return Http::response(Fixtures::response());
        });
        $old = $this->execute($state);
        $this->assertSame('expired', $old->status);
        $this->assertSame('running', $replacement->fresh()->status);
        $this->assertSame($replacement->run_token, $state->fresh()->run_token);
        $this->assertSame(0, DestinationResearchDiscovery::count());
        Http::assertSentCount(1);
    }

    public function test_persisted_handoff_survives_worker_loss_without_lease_recovery_or_research(): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(Fixtures::response())]);
        $state = $this->state();
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
        app(BeginDestinationResearchExecution::class)->handle($run->run_token, $this->researchNow);
        $request = $this->request($run);
        $set = app(SearchDestinationWebSources::class)->handle($request);
        $handoff = app(RecordDestinationResearchDiscovery::class)->handle($request, $set);
        $this->assertInstanceOf(DestinationResearchHandoff::class, $handoff);
        $this->assertSame(DestinationResearchDiscovery::sole()->id, $handoff->discoveryId);
        // Simulate loss after the atomic commit, before the queue worker returns.
        CarbonImmutable::setTestNow($this->researchNow->addSeconds(900));
        $this->assertNull(app(ClaimDestinationResearchCycle::class)->handle($state->id, CarbonImmutable::now()));
        (new ExecuteClaimedDestinationResearch($run->run_token))->failed(null);
        $this->assertSame('awaiting_verification', $run->fresh()->status);
        $this->assertSame(0, $state->fresh()->consecutive_unsuccessful_cycles);
        $this->assertSame(0, $state->fresh()->failure_count);
        $this->assertSame(1, DestinationResearchDiscovery::count());
        Http::assertSentCount(1);
    }

    public function test_candidate_handoff_rejects_mismatched_destination_context(): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(Fixtures::response())]);
        $state = $this->state();
        $other = $this->state();
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
        app(BeginDestinationResearchExecution::class)->handle($run->run_token, $this->researchNow);
        $request = $this->request($run);
        $set = app(SearchDestinationWebSources::class)->handle($request);
        $wrong = new DestinationResearchRequest($other->destination, $run->run_token, 'initial', 'baseline', 'primary', null, $this->researchNow);
        $this->assertNull(app(RecordDestinationResearchDiscovery::class)->handle($wrong, $set));
        $this->assertSame(0, DestinationResearchDiscovery::count());
    }

    public function test_candidate_provenance_is_immutable(): void
    {
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response(Fixtures::response())]);
        $this->execute($this->state());
        $this->expectException(QueryException::class);
        $this->expectExceptionMessage('Research discovery provenance is immutable');
        DestinationResearchDiscovery::sole()->update(['candidates' => []]);
    }

    public function test_credential_echo_is_rejected_before_candidate_persistence(): void
    {
        $response = Fixtures::response();
        $response['content'][1]['content'][0]['title'] = 'Unexpected integration-secret echo';
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($response)]);
        $run = $this->execute($this->state());
        $this->assertSame('failed', $run->status);
        $this->assertSame('executor_error', $run->failure_code);
        $this->assertSame(0, DestinationResearchDiscovery::count());
        $this->assertStringNotContainsString('integration-secret', json_encode($run->toArray()));
    }

    public function test_database_also_enforces_discovery_run_destination_link(): void
    {
        $state = $this->state();
        $other = $this->state();
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
        $this->expectException(QueryException::class);
        $this->expectExceptionMessage('Research discovery must match its run destination');
        DestinationResearchDiscovery::create(['research_run_id' => $run->id, 'destination_id' => $other->destination_id,
            'provider' => 'anthropic', 'phase' => 'primary', 'discovered_at' => $this->researchNow,
            'candidate_count' => 0, 'candidates' => [], 'provider_metadata' => ['schema_version' => 1]]);
    }
}
