<?php

namespace Tests\Support;

use App\Domain\ResearchEvidence\ClaimEvidenceVerification;
use App\Domain\ResearchEvidence\EvidenceText;
use App\Domain\ResearchEvidence\VerifyOwnedResearchEvidence;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Jobs\VerifyClaimedResearchEvidence;
use App\Models\DestinationEvidenceClaim;
use App\Models\DestinationEvidenceVerification;
use App\Models\DestinationEvidenceVerificationAttempt;
use Illuminate\Http\Client\Factory;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;

trait EvidenceAssessmentFixtures
{
    use EvidenceVerificationFixtures;

    protected function completedVerification(int $candidateCount = 1, bool $recent = false, ?string $text = null): DestinationEvidenceVerification
    {
        Http::swap(new Factory);
        Http::preventStrayRequests();
        $state = $recent ? [
            'status' => 'succeeded_no_change',
            'initial_researched_at' => $this->researchNow->subDays(10),
            'last_researched_at' => $this->researchNow->subDays(3),
            'next_research_at' => $this->researchNow,
        ] : [];
        $discovery = $this->discovery($candidateCount, $state);
        $sequence = Http::sequence();
        for ($index = 0; $index < $candidateCount; $index++) {
            $sequence->push($this->fetchedResponse(
                'https://puebla.gob.mx/news/'.$index,
                ($text ?? $this->sourceText())."\nDocument reference: ".$index,
            ));
        }
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => $sequence]);
        for ($index = 0; $index < max(1, $candidateCount); $index++) {
            $verification = app(ClaimEvidenceVerification::class)->handle($discovery->id, $this->researchNow);
            $this->assertNotNull($verification);
            (new VerifyClaimedResearchEvidence($discovery->id, $verification->ownership_token))
                ->handle(app(VerifyOwnedResearchEvidence::class));
        }
        $verification->refresh();
        $this->assertSame('completed', $verification->status, $verification->error_code ?? '');
        $this->assertSame('awaiting_assessment', $discovery->destination->researchState->fresh()->status);
        Http::assertSentCount($candidateCount);
        Http::swap(new Factory);
        Http::preventStrayRequests();

        return $verification;
    }

    /** Historical fixture only: FK/CHECK constraints stay active; every USER trigger is restored. */
    protected function createHistoricalExactMatch(DestinationEvidenceVerification $currentVerification, ?string $statement = null, ?string $category = null, ?int $currentClaimId = null): DestinationEvidenceClaim
    {
        $currentDiscovery = $currentVerification->discovery;
        $currentClaim = $currentVerification->claims()->when($currentClaimId !== null, fn ($q) => $q->whereKey($currentClaimId))->orderBy('id')->firstOrFail();
        $currentSource = $currentVerification->sources()->whereKey($currentClaim->source_evidence_id)->firstOrFail();
        $currentAttempt = DestinationEvidenceVerificationAttempt::findOrFail($currentSource->attempt_id);
        // The prior-day fact was observable one hour before the current verification.
        $historicalAt = $this->researchNow->subHour();
        $statement ??= $currentClaim->statement;
        $tables = [
            $currentDiscovery->researchRun->getTable(), $currentDiscovery->getTable(),
            $currentVerification->getTable(), $currentAttempt->getTable(),
            $currentSource->getTable(), $currentClaim->getTable(),
        ];
        $disabled = [];
        try {
            foreach ($tables as $table) {
                $this->suspendHistoricalFixtureTriggers($table);
                $disabled[] = $table;
            }
            $oldRun = $currentDiscovery->researchRun->replicate();
            $oldRun->fill([
                'run_token' => (string) Str::uuid(), 'started_at' => $historicalAt,
                'executing_at' => $historicalAt, 'completed_at' => $historicalAt,
                'window_started_at' => $historicalAt->subDays(3), 'window_ended_at' => $historicalAt,
                'created_at' => $historicalAt, 'updated_at' => $historicalAt,
            ])->save();
            $oldDiscovery = $currentDiscovery->replicate();
            $candidates = [$oldDiscovery->candidates[$currentSource->candidate_index]];
            foreach ($candidates as &$candidate) {
                $candidate['discovered_at'] = $historicalAt->toIso8601String();
                if (isset($candidate['fetched_at'])) {
                    $candidate['fetched_at'] = $historicalAt->toIso8601String();
                }
            }
            unset($candidate);
            $oldDiscovery->fill([
                'research_run_id' => $oldRun->id, 'discovered_at' => $historicalAt,
                'verification_pending' => false, 'candidates' => $candidates, 'candidate_count' => 1,
                'created_at' => $historicalAt, 'updated_at' => $historicalAt,
            ])->save();
            $oldVerification = $currentVerification->replicate();
            $oldVerification->fill([
                'discovery_id' => $oldDiscovery->id, 'research_run_id' => $oldRun->id,
                'verified_source_count' => 1, 'rejected_source_count' => 0,
                'verified_claim_count' => 1, 'completed_at' => $historicalAt, 'created_at' => $historicalAt,
                'updated_at' => $historicalAt, 'claim_count' => 1,
            ])->save();
            $oldAttempt = $currentAttempt->replicate();
            $oldAttempt->fill([
                'verification_id' => $oldVerification->id, 'ownership_token' => (string) Str::uuid(),
                'claimed_at' => $historicalAt, 'lease_expires_at' => $historicalAt->addMinutes(5),
                'executing_at' => $historicalAt, 'completed_at' => $historicalAt, 'claim_number' => 1,
            ])->save();
            $oldSource = $currentSource->replicate();
            $oldSource->fill([
                'verification_id' => $oldVerification->id, 'discovery_id' => $oldDiscovery->id,
                'research_run_id' => $oldRun->id, 'attempt_id' => $oldAttempt->id,
                'ownership_token' => $oldAttempt->ownership_token,
                'verified_at' => $historicalAt, 'fetched_at' => $historicalAt,
                'window_status' => 'within_window', 'candidate_index' => 0,
                'content_fingerprint' => hash('sha256', EvidenceText::normalize(
                    "Location: Puebla, Puebla, Mexico\nPublished: ".$this->sourceDate()."\n".$statement)),
            ])->save();
            $oldClaim = $currentClaim->replicate();
            $oldClaim->fill([
                'source_evidence_id' => $oldSource->id, 'verification_id' => $oldVerification->id,
                'verified_at' => $historicalAt,
                'statement' => $statement, 'support_extract' => $statement,
                'claim_hash' => hash('sha256', $statement), 'support_reference' => 'sentence:'.hash('sha256', $statement),
                'category' => $category ?? $currentClaim->category,
            ])->save();

            return $oldClaim->fresh();
        } finally {
            foreach (array_reverse($disabled) as $table) {
                $this->restoreHistoricalFixtureTriggers($table);
            }
        }
    }
}
