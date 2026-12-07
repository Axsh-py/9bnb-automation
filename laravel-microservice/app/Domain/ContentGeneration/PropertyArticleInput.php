<?php

namespace App\Domain\ContentGeneration;

use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class PropertyArticleInput
{
    public const PROMPT = <<<'TEXT'
STANDALONE PROPERTY TOPIC ARTICLE v1. This request is an additional article in a property's journal, never a rewrite of its listing guide. article_topic is a server-selected editorial brief; it is NOT evidence.
Use its one supported theme as the focus of a natural, informative travel blog. Lead the title and excerpt with that theme and the destination, not the property name. Open the body with a distinctive sourced detail that develops the theme instead of repeating the excerpt. Group related ideas and vary paragraph openings. Explain the selected places' actual history, exhibits, dishes, services or activities only as supplied. Avoid definition lists, marketing filler, generic advice and repeated summaries.
The selected catalogue is closed: every paragraph and every factual heading still requires exact supporting citations. Dates in event claims must remain explicit; evergreen landmarks are never breaking news or current events. Never infer a current event, closure, opening hours, routes, driving time or proximity. Do not turn a verification timestamp into a news date.
Property context is optional and belongs in one short final section, using exact property fact paths. Do not begin with room counts, a feature inventory or the property description. For evergreen topics aim for roughly 400-650 useful body words when the hard bounds and distinct evidence support them. A short verified event or news announcement needs only a concise section within the supplied hard range; never stretch it into a long blog. Develop unused factual detail rather than padding. All existing validation, maximum rewrite count, independent semantic checking and unpublished-only requirements still apply.
For recent news distinguish its publication date from the dates of activities mentioned in it. Past announced concerts cannot become upcoming invitations or proof they took place. Omit ticket offers and attendance advice from news-only paragraphs. Never repeat a real place under its translated name or another catalogue alias. Omit rankings and superlatives, including largest and biggest. Practical admission, ticket prices and opening hours require freshly checked primary-source evidence, not a travel directory.
TEXT;

    public function apply(array $payload, int $requestId, CarbonImmutable $asOf): array
    {
        if (! DB::selectOne('SELECT `property_article_sources_current`(?, app_timestamp(?)) AS `valid`', [$requestId, $asOf->toIso8601String()])->valid) {
            throw new ContentGenerationUnavailable('source_changed');
        }
        $topic = DB::table('content_article_topics')->where('request_id', $requestId)->sole();
        $brief = json_decode($topic->brief, true, 32, JSON_THROW_ON_ERROR);
        if (($brief['prompt_sha256'] ?? null) !== hash('sha256', self::PROMPT)) {
            throw new ContentGenerationUnavailable('policy_changed');
        }
        $payload['article_topic'] = $brief;
        $payload['property'] = json_decode(DB::selectOne('SELECT generation_property_payload(?) AS payload', [$topic->property_snapshot_id])->payload, true, 32, JSON_THROW_ON_ERROR);
        $payload['claims'] = json_decode($topic->claims, true, 32, JSON_THROW_ON_ERROR);
        $payload['local_guide'] = ['version' => 'verified-local-evidence-v1', 'status' => 'completed',
            'items' => json_decode($topic->local_items, true, 32, JSON_THROW_ON_ERROR)];
        $feedback = app(PropertyArticleRetryFeedback::class)->forInput($payload);
        if ($feedback !== null) {
            $payload['article_retry_feedback'] = $feedback;
        }

        return $payload;
    }

    public static function assertCoverage(array $article, GenerationInput $input): void
    {
        if (($input->payload['request_kind'] ?? '') !== 'property_topic') {
            return;
        }
        $words = $topicWords = 0;
        $used = [];
        foreach ($article['sections'] as $section) {
            foreach ($section['paragraphs'] as $paragraph) {
                preg_match_all('/[\pL\pN]+/u', $paragraph['text'], $matches);
                $count = count($matches[0]);
                $words += $count;
                $refs = [...array_map(fn ($id) => 'local:'.$id, $paragraph['local_evidence_ids'] ?? []),
                    ...array_map(fn ($id) => 'claim:'.$id, $paragraph['evidence_claim_ids'])];
                if ($refs !== []) {
                    $topicWords += $count;
                    foreach ($refs as $reference) {
                        $used[$reference] = true;
                    }
                }
            }
        }
        $available = count($input->payload['local_guide']['items'] ?? []) + count($input->payload['claims'] ?? []);
        if ($topicWords < $words * 0.65 || count($used) < max(1, (int) ceil($available * 0.65))) {
            throw new ContentGenerationUnavailable('generator_invalid_response', validationRule: 'topic_coverage', validationPath: 'body');
        }
    }

    /** Catch missing stay citations before the independent, paid semantic check. */
    public static function assertPropertyContext(array $paragraph, GenerationInput $input, string $path): void
    {
        if (($input->payload['request_kind'] ?? '') !== 'property_topic' || $paragraph['property_fact_paths'] === []) {
            return;
        }
        $references = $paragraph['property_fact_paths'];
        if (array_intersect($references, ['listing_type', 'nightly_price', 'currency', 'description']) !== []) {
            throw new ContentGenerationUnavailable('generator_invalid_response', validationRule: 'topic_property_context', validationPath: $path);
        }
        $facts = array_column($input->payload['property']['facts'] ?? [], 'value', 'path');
        foreach (['title', 'city', 'region', 'country', 'property_type'] as $identity) {
            $value = $facts[$identity] ?? null;
            if (is_string($value) && $value !== '' && preg_match('/(?<![\pL\pN])'.preg_quote($value, '/').'(?![\pL\pN])/iu', $paragraph['text'])
                && ! in_array($identity, $references, true)) {
                throw new ContentGenerationUnavailable('generator_invalid_response', validationRule: 'topic_property_context', validationPath: $path);
            }
        }
    }
}
