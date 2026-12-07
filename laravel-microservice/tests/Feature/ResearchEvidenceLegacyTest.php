<?php

namespace Tests\Feature;

use App\Domain\DestinationIntelligence\BeginDestinationResearchExecution;
use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\DestinationIntelligence\DeferDestinationResearchCycle;
use App\Domain\LocalContentResearch\DestinationResearchDeferred;
use App\Domain\ResearchEvidence\ClaimEvidenceVerification;
use App\Domain\ResearchEvidence\VerifyOwnedResearchEvidence;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Models\Destination;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchRun;
use App\Models\DestinationResearchState;
use App\Models\DestinationSourceEvidence;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\Attributes\Group;
use Tests\Support\EvidenceVerificationFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

#[Group('postgresql-migration-history')]
class ResearchEvidenceLegacyTest extends TestCase
{
    use EvidenceVerificationFixtures, UsesResearchTestSchema;

    public static function legacySources(): array
    {
        return [['running'], ['deferred'], ['superseded_retry'], ['superseded_recovery']];
    }

    #[DataProvider('legacySources')]
    public function test_verification_preserves_truthful_source_history_after_real_forward_migration_chain(string $shape): void
    {
        DB::beginTransaction();
        try {
            $schema = 'evidence_legacy_'.bin2hex(random_bytes(8));
            DB::statement('CREATE SCHEMA '.$schema);
            DB::statement('SET LOCAL search_path TO '.$schema.',public');
            $handoff = database_path('migrations/2026_09_07_000006_make_destination_verification_handoff_a_normal_wait.php');
            foreach (glob(database_path('migrations/2026*.php')) as $path) {
                if (strcmp($path, $handoff) >= 0) {
                    break;
                }
                (require $path)->up();
            }
            $destination = Destination::create(['canonical_key' => 'mx/'.Str::uuid(), 'name' => 'Puebla', 'slug' => 'puebla',
                'city' => 'Puebla', 'region' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
                'location_type' => 'city', 'status' => 'active']);
            $state = DestinationResearchState::create(['destination_id' => $destination->id])->fresh();
            $sourceRun = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
            app(BeginDestinationResearchExecution::class)->handle($sourceRun->run_token, $this->researchNow);
            $discovery = DestinationResearchDiscovery::create(['research_run_id' => $sourceRun->id, 'destination_id' => $destination->id,
                'provider' => 'anthropic', 'phase' => 'primary', 'discovered_at' => $this->researchNow, 'candidate_count' => 1,
                'candidates' => [['source_url' => 'https://puebla.gob.mx/news/0', 'provider' => 'anthropic',
                    'source_type' => 'web_search', 'source_reference' => 'srvtoolu_legacy:0', 'verification_status' => 'unverified']],
                'provider_metadata' => ['schema_version' => 1], 'verification_pending' => true]);
            if ($shape !== 'running') {
                app(DeferDestinationResearchCycle::class)->handle($sourceRun->run_token, $this->researchNow,
                    new DestinationResearchDeferred('verification_pending', 86400));
            }
            $retry = null;
            if (str_starts_with($shape, 'superseded')) {
                $retry = DestinationResearchRun::create(['destination_id' => $destination->id, 'run_token' => (string) Str::uuid(),
                    'research_mode' => $shape === 'superseded_retry' ? 'retry' : 'recovery', 'research_scope' => 'baseline',
                    'status' => 'running', 'window_started_at' => null, 'window_ended_at' => $this->researchNow, 'started_at' => $this->researchNow]);
                $state->refresh()->update(['status' => 'running', 'run_token' => $retry->run_token, 'lease_expires_at' => $this->researchNow->addMinutes(15)]);
            }
            foreach (glob(database_path('migrations/2026*.php')) as $path) {
                if (strcmp($path, $handoff) >= 0) {
                    (require $path)->up();
                }
            }
            // Eloquent caches each model's column list per PHP process. The legacy
            // fixture populated it before the forward chain added columns such as
            // assessment_verification_id (000009), so later mass updates would
            // silently drop them. Production restarts workers after migrating
            // (horizon:terminate / queue:restart); emulate that fresh process.
            (new \ReflectionProperty(Model::class, 'guardableColumns'))->setValue(null, []);
            $sourceBefore = $sourceRun->fresh()->toArray();
            $retryBefore = $retry?->fresh()->toArray();
            $candidatesBefore = $discovery->fresh()->candidates;
            $verification = app(ClaimEvidenceVerification::class)->handle($discovery->id, $this->researchNow);
            $service = app(VerifyOwnedResearchEvidence::class);
            $started = $service->begin($discovery->id, $verification->ownership_token, $this->researchNow);
            config(['destination_research.anthropic.api_key' => 'legacy-evidence-secret', 'destination_research.maintenance' => false]);
            Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => Http::response($this->fetchedResponse())]);
            $this->assertTrue($service->persist($discovery->id, $verification->ownership_token, $service->result($started), $this->researchNow));
            DB::statement('SET CONSTRAINTS ALL IMMEDIATE');
            $this->assertSame('completed', $verification->fresh()->status);
            $this->assertSame($sourceBefore, $sourceRun->fresh()->toArray());
            $this->assertSame($shape === 'running' ? 'awaiting_verification' : 'deferred', $sourceRun->fresh()->status);
            $this->assertSame($sourceRun->id, DestinationSourceEvidence::usable()->sole()->research_run_id);
            $this->assertSame($candidatesBefore, $discovery->fresh()->candidates);
            $this->assertFalse($discovery->fresh()->verification_pending);
            $this->assertSame('awaiting_assessment', $state->fresh()->status);
            $this->assertNull($state->fresh()->last_researched_at);
            if ($retry !== null) {
                $this->assertSame('superseded', $retry->fresh()->status);
                $this->assertSame($retryBefore, $retry->fresh()->toArray());
            }
        } finally {
            DB::rollBack();
        }
    }
}
