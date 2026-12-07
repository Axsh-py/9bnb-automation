<?php

namespace App\Domain\ContentGeneration;

use Illuminate\Support\Facades\Log;

final class ComposeContentDraft
{
    public function __construct(
        private GenerateContentDraft $writer,
        private BuildEditorialPlan $planner,
        private ReviewEditorialQuality $reviewer,
        private ValidateContentDraftResponse $validate,
    ) {}

    public function handle(GenerationInput $input): array
    {
        if (! EditorialCompositionPolicy::appliesTo($input)) {
            return $this->validated($this->writer->handle($input), $input);
        }
        $payload = $input->payload;
        unset($payload['editorial_review']);
        if (isset($payload['article_topic'], $payload['article_retry_feedback'])) {
            $payload['editorial_review'] = $payload['article_retry_feedback'];
            unset($payload['article_retry_feedback']);
        }
        if (in_array(
            $input->payload['policy']['version'] ?? null,
            [
                EditorialCompositionPolicy::COMPACT_VERSION,
                EditorialCompositionPolicy::GROUNDED_VERSION,
                EditorialCompositionPolicy::NATURAL_VERSION,
                EditorialCompositionPolicy::DEVELOPED_VERSION,
            ],
            true
        )) {
            $payload['editorial_plan'] = $this->planner->writerPlan($input);
        } else {
            $payload['editorial_plan'] = $this->planner->handle($input);
        }
        $max = $input->payload['policy']['editorial_composition']['max_rewrites'];
        for ($pass = 0; $pass <= $max; $pass++) {
            try {
                $article = $this->validated($this->writer->handle(new GenerationInput($payload)), $input);
            } catch (ContentGenerationUnavailable $error) {
                $finding = $this->validationFinding($error, $input);
                if ($pass >= $max || $finding === null) {
                    throw $error;
                }
                // Validation and editorial repairs share the same single rewrite budget.
                $payload['editorial_review'] = ['rewrite_number' => $pass + 1, 'findings' => [$finding]];
                if ($error->rejectedDraft() !== null) {
                    $review = $this->reviewer->handle($error->rejectedDraft(), $input);
                    $payload['editorial_review']['findings'] = [$finding, ...$review['findings']];
                    $payload['editorial_review']['fact_usage'] = $review['fact_usage'];
                    $payload['editorial_review']['previous_article'] = $error->rejectedDraft();
                }
                Log::info('content.editorial_validation_review', ['request_id' => $input->payload['request_id'] ?? null,
                    'rewrite_count' => $pass + 1, 'validation_rule' => $error->validationRule,
                    'field_path' => $error->validationPath, 'observed_words' => $error->observedWords]);

                continue;
            }
            $review = $this->reviewer->handle($article, $input);
            if (isset($input->payload['article_topic'])) {
                foreach ($review['findings'] as &$finding) {
                    if ($finding['code'] === 'unsupported_proximity_wording') {
                        $finding['repair'] .= ' Remove near, nearby, close to, walking-distance and travel-time phrases even when the source describes a relationship between two landmarks. Preserve the other supplied facts without inferring a replacement location or substituting proximity euphemisms.';
                    }
                }
                unset($finding);
            }
            Log::info('content.editorial_review', ['request_id' => $input->payload['request_id'] ?? null,
                'rewrite_count' => $pass, 'findings' => array_map(fn ($finding) => ['code' => $finding['code'], 'path' => $finding['path']], $review['findings'])]);
            if ($review['findings'] === []) {
                return $article;
            }
            if ($pass < $max) {
                $payload['editorial_review'] = ['rewrite_number' => $pass + 1, 'findings' => $review['findings'],
                    'fact_usage' => $review['fact_usage'], 'previous_article' => $article];
            }
        }

        throw new ContentGenerationUnavailable('generator_invalid_response', validationRule: 'editorial_quality', validationPath: 'body');
    }

    private function validationFinding(ContentGenerationUnavailable $error, GenerationInput $input): ?array
    {
        if (($input->payload['policy']['version'] ?? null) !== EditorialCompositionPolicy::DEVELOPED_VERSION
            || $error->validationPath === null) {
            return null;
        }
        $repair = null;
        if (isset($input->payload['article_topic']) && in_array($error->validationRule, ['metadata_shape', 'section_shape'], true)) {
            $limits = $input->payload['policy']['limits'];
            $repair = 'Repair the article JSON structure: title 3-'.($limits['title'] ?? 140).' characters; excerpt 20-'.($limits['excerpt'] ?? 320).' characters; 1-'.($limits['sections'] ?? 10).' sections; heading 2-'.($limits['heading'] ?? 160).' characters; 1-'.($limits['paragraphs_per_section'] ?? 4).' paragraphs per section. Split a longer group into distinct factual theme sections. Use exactly the schema keys and retain exact citations.';
        } elseif ($error->reason === 'thin_content' && $error->validationRule === 'word_count' && $error->observedWords !== null) {
            $range = EffectiveContentWordRange::for($input);
            $depth = (new EditorialDepthPlan)->for($input);
            $target = min($range['max'], max($depth['recommended_body_words']['max'], $range['min'] + max(40, (int) ceil($range['min'] * 0.25))));
            $repair = 'The rejected response contained '.$error->observedWords.' body words; the required range is '
                .$range['min'].' to '.$range['max'].'. Only paragraph text counts, never the title, excerpt or headings. '
                .($error->observedWords < $range['min']
                    ? 'Aim for '.$target.' body words: develop approximately '.max(0, $target - $error->observedWords).' additional words of distinct, unused catalogue detail. Preserve the existing supported material unless another finding requires its repair. Use the fact-usage map to identify unused details or local items, and develop those facts in connected paragraphs. '
                    : 'Remove repetition and less useful details to fit these hard bounds. ')
                .'Do not invent, pad or repeat facts to reach a word count.';
        } elseif ($error->validationRule === 'topic_coverage' && isset($input->payload['article_topic'])) {
            $repair = 'Write the selected standalone local topic. At least 65 percent of the body must develop the supplied local or dated evidence, and at least 65 percent of the selected evidence items must be used. Do not turn this article into a property listing summary. Keep any property context brief and preserve all exact citations.';
        } elseif ($error->validationRule === 'topic_property_context' && isset($input->payload['article_topic'])) {
            $repair = 'Repair the optional stay paragraph. Cite title for the property name, city for its city, property_type for its type, and every other mentioned fact by its exact supplied path in that same paragraph. Omit all booking arrangements, listing_type codes, nightly rates and property marketing descriptions from this local-topic article. Do not cite listing_type, nightly_price, currency or description. Use the allowed identity, layout and amenities only, or omit the stay paragraph. Preserve the independently cited local material.';
        } elseif ($error->reason === 'grounding_failed') {
            $repair = match ($error->validationRule) {
                'unsupported_superlative' => 'Remove rankings even when a source repeats them: largest, biggest, greatest, best, cheapest, #1, number one, most popular, guaranteed and perfect. Use concrete cited facts instead.',
                'primary_source_required' => 'Omit practical prices, admission, ticket offers and opening times unless every cited local source in that paragraph is a government, official tourism or official venue source checked within 36 hours. Never borrow an unrelated official citation. Keep supported historical and descriptive facts.',
                'duplicate_place' => 'Combine translated names and aliases of the same place into one coherent treatment. Use one selected source identity for that place and cite it exactly; do not invent a second attraction.',
                'news_attendance_claim' => 'Write a clearly dated news report. Remove ticket offers, prices and attendance advice from news-only material. An old announcement is not proof its events happened or remain upcoming.',
                'unsupported_distance' => 'Remove numeric meter/kilometer statements unless they express the exact non-null server-computed distance_meters. Omit source-described distances, elevations and area measurements from this rewrite; preserve other distinct factual details instead. With distance_meters=null, also omit nearby, near, close, walkable and equivalent relationships even when a source uses them. Keep exact citations; do not invent routes or travel times.',
                default => null,
            };
        }
        if ($repair === null) {
            return null;
        }

        return ['code' => 'validation_'.$error->validationRule, 'path' => $error->validationPath, 'related_path' => null,
            'repair' => $repair.' Recompose the complete JSON from the original catalogue only. Recheck length, unsupported promotional wording, proximity and exact citations in every section. The rejected response is not evidence; all original validation rules still apply.'];
    }

    private function validated(array $response, GenerationInput $input): array
    {
        return $this->validate->handle(json_encode($response, JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE), $input);
    }
}
