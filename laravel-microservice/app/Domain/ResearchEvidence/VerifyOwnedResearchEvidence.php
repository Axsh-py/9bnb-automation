<?php

namespace App\Domain\ResearchEvidence;

use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Models\DestinationEvidenceClaim;
use App\Models\DestinationEvidenceVerification;
use App\Models\DestinationEvidenceVerificationAttempt;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchFallback;
use App\Models\DestinationResearchState;
use App\Models\DestinationSourceEvidence;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use RuntimeException;

final class VerifyOwnedResearchEvidence
{
    public function __construct(
        private ResolveResearchSourceContent $content,
        private ExtractSourceSupportedClaims $extractor,
        private ExtractLocalEvidence $localExtractor,
    ) {}

    public function begin(
        int $discoveryId,
        string $token,
        CarbonImmutable $now,
    ): ?DestinationEvidenceVerification {
        return DB::transaction(function () use ($discoveryId, $token, $now) {
            $discovery = DestinationResearchDiscovery::pendingVerification()
                ->whereKey($discoveryId)
                ->lockForUpdate()
                ->first();

            if ($discovery === null) {
                return null;
            }

            $verification = $this->owned($discoveryId, $token, $now);

            if ($verification === null || $verification->executing_at !== null) {
                return null;
            }

            $verification->update([
                'executing_at' => $now,
            ]);

            DestinationEvidenceVerificationAttempt::where('ownership_token', $token)
                ->where('status', 'running')
                ->update([
                    'executing_at' => $now,
                ]);

            return $verification->fresh([
                'discovery.researchRun',
            ]);
        }, 3);
    }

    /**
     * Process exactly one candidate per queue job.
     *
     * This keeps provider work bounded below the verification lease and
     * Horizon worker timeout while allowing deterministic checkpoint recovery.
     */
    public function result(
        DestinationEvidenceVerification $verification,
    ): ?array {
        $localDeadline = microtime(true) + 105;
        if (
            DB::table('evidence_provider_cooldowns')
                ->where('paused_until', '>', CarbonImmutable::now())
                ->exists()
        ) {
            throw new EvidenceVerificationUnavailable(
                'provider_rate_limited',
                3600,
            );
        }

        $index = $verification->sources()->count();

        $candidate = $verification->discovery->candidates[$index] ?? null;

        if ($index === $verification->discovery->candidate_count) {
            /*
             * An empty candidate batch is truthful.
             *
             * It is NOT interpreted here as:
             * - no meaningful change
             * - succeeded_no_change
             * - fallback decision
             *
             * Those decisions belong to the future assessment phase.
             */
            return null;
        }

        $run = $verification->discovery->researchRun;

        $fallback = $verification->discovery->phase === 'fallback';

        $start = $fallback
            ? $run->fallback_window_started_at
            : $run->window_started_at;

        $end = $fallback
            ? $run->fallback_window_ended_at
            : $run->window_ended_at;

        if ($fallback && $verification->discovery->fallback_execution_id !== null) {
            $authorization = DestinationResearchFallback::findOrFail($verification->discovery->fallback_execution_id);
            $start = $authorization->window_started_at;
            $end = $authorization->window_ended_at;
        }

        try {
            if (! is_array($candidate)) {
                throw new InvalidArgumentException(
                    'Malformed persisted candidate.',
                );
            }

            $url = new PublicWebSourceUrl(
                $candidate['source_url'] ?? '',
            );

            $canonical = explode('#', $url->value, 2)[0];

            /*
             * Deterministic same-batch URL deduplication.
             *
             * This is deliberately not semantic deduplication.
             */
            if (
                $verification->sources()
                    ->where('url_hash', hash('sha256', $canonical))
                    ->exists()
            ) {
                $source = new ResearchSourceContent(
                    $url,
                    'anthropic_web_fetch',
                    null,
                    null,
                    null,
                    'unsupported',
                    'duplicate_source',
                );
            } else {
                try {
                    $source = $this->content->handle($candidate);
                } catch (EvidenceVerificationUnavailable $error) {
                    if (! in_array($error->reason, FinishEvidenceVerificationAttempt::SOURCE_REASONS, true)
                        || ! $this->shouldCheckpointUnavailableSource($verification)) {
                        throw $error;
                    }

                    $source = new ResearchSourceContent(
                        $url,
                        'anthropic_web_fetch',
                        null,
                        null,
                        null,
                        'unavailable',
                        'source_unavailable',
                    );
                }
            }

            $result = $this->extractor->handle(
                $source,
                $verification->geography_context,
                $run->research_scope,
                $start,
                $end,
            );

            if (config('local_guide.enabled')) {
                $result['local_evidence'] = $this->localExtractor->handle($source, $verification->geography_context, $localDeadline);
            }

            /*
             * Deterministic content duplicate protection.
             *
             * Equal fingerprints are auditable rejected evidence rather than
             * silently duplicated verified claims.
             */
            if (
                $result['content_fingerprint'] !== null
                && $verification->sources()
                    ->where(
                        'content_fingerprint',
                        $result['content_fingerprint'],
                    )
                    ->exists()
            ) {
                $result = array_replace($result, [
                    'verification_status' => 'rejected',
                    'rejection_reason' => 'duplicate_content',
                    'claims' => [],
                ]);
            }
        } catch (InvalidArgumentException) {
            /*
             * Candidate identity remains recoverable through the immutable
             * discovery row and candidate index.
             *
             * Invalid persisted input becomes an auditable rejection rather
             * than disappearing from the verification batch.
             */
            $result = [
                'canonical_url' => '',
                'url_hash' => hash('sha256', ''),
                'site_name' => '',
                'representation' => 'invalid_candidate',
                'fetch_status' => 'invalid',
                'verified_at' => CarbonImmutable::now(),
                'geography_status' => 'unknown',
                'window_status' => 'unknown',
                'verification_status' => 'rejected',
                'rejection_reason' => 'invalid_candidate',
                'verifier_version' => 'extractive_v1',
                'claims' => [],
            ];
        }

        return [
            'candidate_index' => $index,
        ] + $result;
    }

    private function shouldCheckpointUnavailableSource(
        DestinationEvidenceVerification $verification,
    ): bool {
        $lastCompletedAttemptId = DestinationEvidenceVerificationAttempt::query()
            ->where('verification_id', $verification->id)
            ->where('status', 'completed')
            ->max('id') ?? 0;

        // Two failures about this source since the last checkpoint record it as unavailable (never verified)
        // and let the batch continue, so one unreachable or unprovable page cannot hold the whole destination.
        // Provider timeouts or expired leases in between say nothing about the source and must not reset this:
        // exhaustion counts source failures the same way (FinishEvidenceVerificationAttempt), so the source is
        // always checkpointed before it could exhaust the verification.
        return DestinationEvidenceVerificationAttempt::query()
            ->where('verification_id', $verification->id)
            ->where('id', '>', $lastCompletedAttemptId)
            ->where('status', 'failed')
            ->whereIn('error_code', FinishEvidenceVerificationAttempt::SOURCE_REASONS)
            ->count() >= 2;
    }

    public function persist(
        int $discoveryId,
        string $token,
        ?array $result,
        CarbonImmutable $now,
    ): bool {
        return DB::transaction(function () use (
            $discoveryId,
            $token,
            $result,
            $now,
        ) {
            /*
             * Lock the immutable discovery handoff first.
             *
             * Once acknowledged, a stale verifier can no longer enter this
             * transaction through pendingVerification().
             */
            $discovery = DestinationResearchDiscovery::pendingVerification()
                ->whereKey($discoveryId)
                ->lockForUpdate()
                ->first();

            if ($discovery === null) {
                return false;
            }

            /*
             * Exact ownership fencing:
             * discovery + running verification + token + live lease.
             */
            $verification = $this->owned(
                $discoveryId,
                $token,
                $now,
            );

            if (
                $verification === null
                || $verification->executing_at === null
            ) {
                return false;
            }

            $attempt = DestinationEvidenceVerificationAttempt::where(
                'ownership_token',
                $token,
            )
                ->where('status', 'running')
                ->lockForUpdate()
                ->sole();

            /*
             * Persist one deterministic candidate checkpoint.
             */
            if ($result !== null) {
                if (
                    $result['candidate_index']
                    !== $verification->sources()->count()
                ) {
                    throw new RuntimeException(
                        'Candidate checkpoint order mismatch.',
                    );
                }

                $claims = $result['claims'];

                $local = $result['local_evidence'] ?? null;

                unset($result['claims'], $result['local_evidence']);

                $source = DestinationSourceEvidence::create(
                    $result + [
                        'verification_id' => $verification->id,
                        'discovery_id' => $discoveryId,
                        'destination_id' => $discovery->destination_id,
                        'research_run_id' => $discovery->research_run_id,
                        'attempt_id' => $attempt->id,
                        'ownership_token' => $token,
                    ],
                );

                if ($local !== null) {
                    app(PersistLocalEvidence::class)->handle($source, $local);
                }

                foreach ($claims as $claim) {
                    DestinationEvidenceClaim::create(
                        $claim + [
                            'source_evidence_id' => $source->id,
                            'verification_id' => $verification->id,
                            'destination_id' => $discovery->destination_id,
                            'verified_at' => $now,
                            'verification_status' => 'verified',
                        ],
                    );
                }
            }

            $complete = (
                $verification->sources()->count()
                === $discovery->candidate_count
            );

            /*
             * Close the exact owned attempt.
             *
             * If more candidates remain, the verification returns to pending
             * and another bounded claim can process the next checkpoint.
             */
            $attempt->update([
                'status' => 'completed',
                'completed_at' => $now,
            ]);

            $updates = [
                'status' => $complete ? 'completed' : 'pending',
                'ownership_token' => null,
                'claimed_at' => null,
                'lease_expires_at' => null,
                'executing_at' => null,
                'retry_at' => null,
            ];

            if ($complete) {
                $updates += [
                    'completed_at' => $now,

                    'verified_source_count' => $verification->sources()
                        ->where('verification_status', 'verified')
                        ->count(),

                    'rejected_source_count' => $verification->sources()
                        ->where('verification_status', 'rejected')
                        ->count(),

                    'verified_claim_count' => $verification->claims()->count(),
                ];
            }

            /*
             * The verification itself becomes terminal before assessment
             * handoff is established.
             *
             * The deferred PostgreSQL completion constraint validates the
             * entire handoff at transaction commit.
             */
            $verification->update($updates);

            if ($complete) {
                /*
                 * Lock the exact destination workflow state.
                 *
                 * Requiring awaiting_verification here prevents an application
                 * bug from binding evidence into an unrelated destination
                 * lifecycle state.
                 */
                $state = DestinationResearchState::where(
                    'destination_id',
                    $discovery->destination_id,
                )
                    ->where('status', 'awaiting_verification')
                    ->lockForUpdate()
                    ->sole();

                /*
                 * IMPORTANT ORDER:
                 *
                 * 1. Verification is completed.
                 * 2. Destination state is bound to THIS exact verification
                 *    while THIS exact discovery is still pending.
                 * 3. Only then is THIS discovery acknowledged.
                 *
                 * Migration 000010 enforces this sequence at PostgreSQL level.
                 *
                 * Therefore an older completed verification from another
                 * research cycle cannot unlock the current assessment handoff.
                 */
                $state->update([
                    'status' => 'awaiting_assessment',
                    'assessment_verification_id' => $verification->id,
                    'run_token' => null,
                    'lease_expires_at' => null,
                    'retry_at' => null,
                ]);

                /*
                 * Acknowledge only after the state references this exact
                 * completed verification.
                 *
                 * PostgreSQL cross-checks:
                 *
                 * destination
                 * ↔ assessment verification
                 * ↔ discovery
                 * ↔ originating research run
                 *
                 * Any mismatch rolls back this entire transaction.
                 */
                $acknowledged = DestinationResearchDiscovery::pendingVerification()
                    ->whereKey($discoveryId)
                    ->update([
                        'verification_pending' => false,
                    ]);

                if ($acknowledged !== 1) {
                    throw new RuntimeException(
                        'Discovery acknowledgement was not owned.',
                    );
                }
            }

            return true;
        }, 3);
    }

    /**
     * Return the exact currently owned verification or null.
     *
     * All persistence paths remain fenced by:
     * - discovery identity
     * - ownership token
     * - running status
     * - unexpired lease
     */
    private function owned(
        int $discoveryId,
        string $token,
        CarbonImmutable $now,
    ): ?DestinationEvidenceVerification {
        return DestinationEvidenceVerification::where(
            'discovery_id',
            $discoveryId,
        )
            ->where('status', 'running')
            ->where('ownership_token', $token)
            ->where('lease_expires_at', '>', $now)
            ->lockForUpdate()
            ->first();
    }
}
