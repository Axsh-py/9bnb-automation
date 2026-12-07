<?php

namespace App\Domain\ResearchEvidence;

use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use Carbon\CarbonImmutable;
use InvalidArgumentException;

final readonly class ResearchSourceContent
{
    public function __construct(
        public PublicWebSourceUrl $url,
        public string $representation,
        public ?string $text,
        public ?string $title,
        public ?CarbonImmutable $fetchedAt,
        public string $fetchStatus = 'fetched',
        public ?string $rejectionReason = null,
    ) {
        if (! in_array($representation, ['persisted_web_fetch_extract', 'anthropic_web_fetch'], true)
            || ! in_array($fetchStatus, ['fetched', 'unsupported', 'unavailable'], true)
            || ($text !== null && (strlen($text) > 65536 || EvidenceText::sensitive($text)))
            || ($title !== null && (mb_strlen($title) > 500 || EvidenceText::sensitive($title)))
            || ($fetchedAt !== null && ($fetchedAt->year < 1900 || $fetchedAt->isFuture()))) {
            throw new InvalidArgumentException('Invalid verified source representation.');
        }
        foreach ([$text, $title] as $value) {
            if ($value !== null) {
                EvidenceText::normalize($value);
            }
        }
    }
}
