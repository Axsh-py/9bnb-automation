<?php

namespace App\Domain\ResearchEvidence;

use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use Carbon\CarbonImmutable;
use InvalidArgumentException;
use Throwable;

final class ResolveResearchSourceContent
{
    public function __construct(private FetchResearchSource $fetcher) {}

    public function handle(array $candidate): ResearchSourceContent
    {
        $url = new PublicWebSourceUrl($candidate['source_url'] ?? '');
        // Only the existing parser's paired server web_fetch result can supply an
        // extract. Geography prompts, search page_age and cited summaries are ignored.
        if (! config('local_guide.enabled') && ($candidate['provider'] ?? null) === 'anthropic'
            && ($candidate['source_type'] ?? null) === 'web_fetch'
            && ($candidate['summary_origin'] ?? null) === 'extracted_text'
            && preg_match('/^srvtoolu_[a-zA-Z0-9_-]{1,170}:0$/D', $candidate['source_reference'] ?? '')
            && is_string($candidate['summary'] ?? null)
            && mb_strlen($candidate['summary']) <= 500
            && is_string($candidate['fetched_at'] ?? null)) {
            try {
                $fetchedAt = CarbonImmutable::parse($candidate['fetched_at']);
                $discoveredAt = CarbonImmutable::parse($candidate['discovered_at']);
                if ($fetchedAt->greaterThan($discoveredAt)) {
                    throw new InvalidArgumentException('Invalid extract timestamp.');
                }

                return new ResearchSourceContent($url, 'persisted_web_fetch_extract',
                    $candidate['summary'], $candidate['title'] ?? null, $fetchedAt);
            } catch (Throwable) {
                // An unverifiable extract must not be promoted; use a fresh tool result.
            }
        }

        return $this->fetcher->handle($url);
    }
}
