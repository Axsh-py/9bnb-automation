<?php

namespace App\Domain\LocalContentResearch;

use Carbon\CarbonImmutable;
use InvalidArgumentException;

final readonly class DestinationResearchCandidateSet
{
    public const MAX_CANDIDATES = 20;

    /** Discovery only, including empty sets. Never a DestinationResearchResult. */
    public function __construct(
        public string $provider,
        public CarbonImmutable $discoveredAt,
        public array $candidates,
        public string $providerRequestId,
        public string $model,
        public bool $partial,
        public int $discardedCount,
        public int $inputTokens,
        public int $outputTokens,
    ) {
        if (! preg_match('/^[a-zA-Z0-9_.-]{1,100}$/D', $provider)
            || ! preg_match('/^[a-zA-Z0-9_-]{1,191}$/D', $providerRequestId)
            || ! preg_match('/^[a-zA-Z0-9_.:-]{1,100}$/D', $model)
            || ! array_is_list($candidates) || count($candidates) > self::MAX_CANDIDATES) {
            throw new InvalidArgumentException('Invalid candidate set.');
        }
        foreach ($candidates as $candidate) {
            if (! $candidate instanceof DestinationResearchCandidate || $candidate->provider !== $provider
                || ! $candidate->discoveredAt->equalTo($discoveredAt)) {
                throw new InvalidArgumentException('Invalid candidate set member.');
            }
        }
        foreach ([$discardedCount, $inputTokens, $outputTokens] as $count) {
            if ($count < 0 || $count > 1000000000) {
                throw new InvalidArgumentException('Invalid candidate set count.');
            }
        }
    }

    public function metadata(): array
    {
        // Explicit allowlist: never a raw response or arbitrary provider metadata bag.
        return ['schema_version' => 1, 'provider_request_id' => $this->providerRequestId, 'model' => $this->model,
            'partial' => $this->partial, 'discarded_count' => $this->discardedCount,
            'input_tokens' => $this->inputTokens, 'output_tokens' => $this->outputTokens];
    }
}
