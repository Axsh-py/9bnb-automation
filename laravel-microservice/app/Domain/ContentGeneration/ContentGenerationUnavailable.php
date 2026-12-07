<?php

namespace App\Domain\ContentGeneration;

use RuntimeException;

final class ContentGenerationUnavailable extends RuntimeException
{
    public readonly ?string $validationRule;

    public readonly ?string $validationPath;

    public readonly ?int $observedWords;

    public function __construct(public readonly string $reason = 'generator_invalid_response', public readonly ?int $retryAfter = null, ?string $validationRule = null, ?string $validationPath = null, ?int $observedWords = null, #[\SensitiveParameter] private readonly ?array $rejectedDraft = null)
    {
        $this->validationRule = in_array($validationRule, ['paragraph_shape', 'metadata_shape', 'section_shape', 'unknown_claim', 'unknown_property_fact', 'unsafe_markup', 'unsupported_number', 'unsupported_distance', 'unsupported_superlative', 'word_count', 'semantic_unsupported', 'semantic_unavailable', 'semantic_malformed', 'editorial_quality', 'topic_coverage', 'topic_property_context', 'primary_source_required', 'duplicate_place', 'news_attendance_claim'], true) ? $validationRule : null;
        $this->validationPath = is_string($validationPath) && preg_match('/^(body|metadata|sections\.\d{1,2}\.(heading|paragraphs\.\d{1,2}))$/D', $validationPath) ? $validationPath : null;
        $this->observedWords = $reason === 'thin_content' && $this->validationRule === 'word_count'
            && $observedWords !== null && $observedWords >= 0 && $observedWords <= 50000 ? $observedWords : null;
        parent::__construct($reason);
    }

    /** Only length failures may carry already structurally checked prose for a bounded rewrite. */
    public function rejectedDraft(): ?array
    {
        return $this->reason === 'thin_content' && $this->validationRule === 'word_count' ? $this->rejectedDraft : null;
    }
}
