<?php

namespace App\Domain\LocalContentResearch;

use Carbon\CarbonImmutable;
use InvalidArgumentException;
use JsonSerializable;

final readonly class DestinationResearchCandidate implements JsonSerializable
{
    public function __construct(
        public PublicWebSourceUrl $sourceUrl,
        public string $provider,
        public string $sourceReference,
        public string $sourceType,
        public ?string $title,
        public ?string $publisher,
        public ?CarbonImmutable $publishedAt,
        public ?CarbonImmutable $sourceUpdatedAt,
        public ?string $sourceDateHint,
        public CarbonImmutable $discoveredAt,
        public ?CarbonImmutable $fetchedAt,
        public ?string $summary,
        public ?string $summaryOrigin,
        public string $geographyContext,
    ) {
        if (! preg_match('/^[a-zA-Z0-9_.-]{1,100}$/D', $provider)
            || ! preg_match('/^[a-zA-Z0-9:_-]{1,191}$/D', $sourceReference)
            || ! in_array($sourceType, ['web_search', 'web_fetch'], true)
            || ! in_array($summaryOrigin, [null, 'provider_cited_summary', 'extracted_text'], true)
            || (($summary === null) !== ($summaryOrigin === null))) {
            throw new InvalidArgumentException('Invalid source candidate provenance.');
        }
        foreach ([[$title, 500], [$publisher, 255], [$sourceDateHint, 100], [$summary, 1000], [$geographyContext, 1000]] as [$value, $limit]) {
            if ($value !== null && (mb_strlen($value) > $limit || ! mb_check_encoding($value, 'UTF-8') || preg_match('/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/', $value))) {
                throw new InvalidArgumentException('Invalid source candidate text.');
            }
        }
        foreach ([$publishedAt, $sourceUpdatedAt, $fetchedAt] as $date) {
            if ($date !== null && ($date->year < 1900 || $date->greaterThan($discoveredAt))) {
                throw new InvalidArgumentException('Invalid source candidate date.');
            }
        }
    }

    public function jsonSerialize(): array
    {
        return [
            'source_url' => $this->sourceUrl->value, 'site_name' => $this->sourceUrl->host,
            'provider' => $this->provider, 'source_reference' => $this->sourceReference, 'source_type' => $this->sourceType,
            'title' => $this->title, 'publisher' => $this->publisher,
            'published_at' => $this->publishedAt?->toIso8601String(),
            'source_updated_at' => $this->sourceUpdatedAt?->toIso8601String(), 'source_date_hint' => $this->sourceDateHint,
            'discovered_at' => $this->discoveredAt->toIso8601String(), 'fetched_at' => $this->fetchedAt?->toIso8601String(),
            'summary' => $this->summary, 'summary_origin' => $this->summaryOrigin,
            'geography_context' => $this->geographyContext, 'verification_status' => 'unverified',
        ];
    }
}
