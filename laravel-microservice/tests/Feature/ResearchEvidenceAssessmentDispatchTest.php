<?php

namespace Tests\Feature;

use App\Domain\ResearchEvidence\AdvanceAssessedResearchCycle;
use App\Domain\ResearchEvidence\AssessOwnedResearchEvidence;
use App\Domain\ResearchEvidence\DispatchAssessedResearchLifecycle;
use App\Domain\ResearchEvidence\DispatchEvidenceAssessment;
use App\Jobs\AdvanceCompletedEvidenceAssessment;
use App\Jobs\AssessClaimedResearchEvidence;
use App\Jobs\DiscoverClaimedResearchFallback;
use App\Models\DestinationEvidenceAssessment;
use App\Models\DestinationResearchFallback;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\Support\EvidenceAssessmentFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ResearchEvidenceAssessmentDispatchTest extends TestCase
{
    use EvidenceAssessmentFixtures;
    use UsesResearchTestSchema { setUp as protected schemaSetUp; }

    protected function setUp(): void
    {
        $this->schemaSetUp();
        config(['destination_research.anthropic.api_key' => 'dispatch-test-secret', 'destination_research.maintenance' => false]);
    }

    public function test_dispatch_claims_once_despite_provider_cooldown_and_uses_existing_research_queue(): void
    {
        $verification = $this->completedVerification();
        DB::table('evidence_provider_cooldowns')->insert(['provider' => 'anthropic', 'paused_until' => $this->researchNow->addHour()]);
        Bus::fake();
        $dispatch = app(DispatchEvidenceAssessment::class);
        $this->assertSame(1, $dispatch->handle($this->researchNow));
        $this->assertSame(0, $dispatch->handle($this->researchNow));
        Bus::assertDispatchedTimes(AssessClaimedResearchEvidence::class, 1);
        Bus::assertDispatched(AssessClaimedResearchEvidence::class, function ($job) use ($verification) {
            $this->assertSame($verification->id, $job->verificationId);
            $this->assertSame('redis', $job->connection);
            $this->assertSame('research-evidence', $job->queue);
            $job->handle(app(AssessOwnedResearchEvidence::class));
            $job->handle(app(AssessOwnedResearchEvidence::class));

            return true;
        });
        $this->assertSame('completed', DestinationEvidenceAssessment::sole()->status);
        $this->assertSame(1, app(DispatchAssessedResearchLifecycle::class)->handle($this->researchNow));
        Bus::assertDispatched(AdvanceCompletedEvidenceAssessment::class);
        Http::assertNothingSent();
    }

    public function test_completed_primary_dispatches_one_independently_owned_fallback_job(): void
    {
        $verification = $this->completedVerification(0, recent: true);
        Bus::fake();
        app(DispatchEvidenceAssessment::class)->handle($this->researchNow);
        $assessment = DestinationEvidenceAssessment::sole();
        (new AssessClaimedResearchEvidence($verification->id, $assessment->ownership_token))->handle(app(AssessOwnedResearchEvidence::class));
        $this->assertSame('fallback_authorized', app(AdvanceAssessedResearchCycle::class)->handle($assessment->id, $this->researchNow));
        $dispatch = app(DispatchAssessedResearchLifecycle::class);
        $this->assertSame(1, $dispatch->handle($this->researchNow));
        $this->assertSame(0, $dispatch->handle($this->researchNow));
        Bus::assertDispatchedTimes(DiscoverClaimedResearchFallback::class, 1);
        Bus::assertDispatched(DiscoverClaimedResearchFallback::class, fn ($job) => $job->ownershipToken === DestinationResearchFallback::sole()->ownership_token && $job->queue === 'research-evidence');
        Http::assertNothingSent();
    }
}
