<?php

namespace Tests\Feature;

use App\Domain\ResearchEvidence\AssessOwnedResearchEvidence;
use App\Domain\ResearchEvidence\ClaimEvidenceAssessment;
use App\Models\DestinationResearchFallback;
use App\Models\DestinationResearchFinalization;
use Illuminate\Support\Str;
use Symfony\Component\Process\Process;
use Tests\Support\EvidenceAssessmentFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ResearchEvidenceAssessmentConcurrencyTest extends TestCase
{
    use EvidenceAssessmentFixtures;
    use UsesResearchTestSchema { setUp as protected schemaSetUp; }

    protected function setUp(): void
    {
        $this->schemaSetUp();
        config(['destination_research.anthropic.api_key' => 'concurrency-test-secret', 'destination_research.maintenance' => false]);
    }

    private function race(string $operation, int $id, string $token = ''): array
    {
        $command = [PHP_BINARY, base_path('tests/Support/assessment_lifecycle_worker.php'), $this->researchSchema,
            $operation, (string) $id, $this->researchNow->toIso8601String(), $token];
        $processes = [new Process($command, base_path(), timeout: 60), new Process($command, base_path(), timeout: 60)];
        foreach ($processes as $process) {
            $process->start();
        }
        $results = [];
        foreach ($processes as $process) {
            $process->wait();
            $this->assertTrue($process->isSuccessful(), $process->getErrorOutput());
            $results[] = trim($process->getOutput());
        }
        $this->assertCount(1, array_filter($results, fn ($result) => $result === 'not_claimed'));

        return $results;
    }

    public function test_duplicate_assessment_jobs_and_two_finalizers_have_one_winner_each(): void
    {
        $verification = $this->completedVerification();
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, $this->researchNow);
        $results = $this->race('assess', $verification->id, $assessment->ownership_token);
        $this->assertContains('completed', $results);
        $this->assertSame('completed', $assessment->fresh()->status);
        $this->assertSame(1, $assessment->claimDecisions()->count());
        $this->assertContains('finalized', $this->race('advance', $assessment->id));
        $this->assertSame(1, DestinationResearchFinalization::count());
    }

    public function test_two_fallback_initiators_and_two_fallback_claimers_have_one_winner_each(): void
    {
        $verification = $this->completedVerification(0, recent: true);
        $assessment = app(ClaimEvidenceAssessment::class)->handle($verification->id, $this->researchNow);
        $execute = app(AssessOwnedResearchEvidence::class);
        $this->assertTrue($execute->execute($execute->begin($verification->id, $assessment->ownership_token, $this->researchNow)));
        $this->assertContains('fallback_authorized', $this->race('advance', $assessment->id));
        $this->assertSame(1, DestinationResearchFallback::count());
        $results = $this->race('claim-fallback', DestinationResearchFallback::sole()->id);
        $this->assertCount(1, array_filter($results, fn ($result) => Str::isUuid($result)));
        $this->assertSame(1, DestinationResearchFallback::sole()->attempt_count);
        $this->assertSame(0, DestinationResearchFinalization::count());
    }
}
