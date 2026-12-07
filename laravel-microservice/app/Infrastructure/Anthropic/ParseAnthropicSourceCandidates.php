<?php

namespace App\Infrastructure\Anthropic;

use App\Domain\LocalContentResearch\DestinationResearchCandidate;
use App\Domain\LocalContentResearch\DestinationResearchCandidateSet;
use App\Domain\LocalContentResearch\DestinationResearchDeferred;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\DestinationSourceDiscoveryFailed;
use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use Carbon\CarbonImmutable;
use InvalidArgumentException;
use Throwable;

final class ParseAnthropicSourceCandidates
{
    public function handle(array $data, DestinationResearchRequest $request, int $limit): DestinationResearchCandidateSet
    {
        $blocks = $data['content'] ?? null;
        if (($data['type'] ?? null) !== 'message' || ($data['role'] ?? null) !== 'assistant'
            || ! is_string($data['id'] ?? null) || ! preg_match('/^msg_[a-zA-Z0-9_-]{1,180}$/D', $data['id'])
            || ! is_string($data['model'] ?? null) || ! preg_match('/^[a-zA-Z0-9_.:-]{1,100}$/D', $data['model'])
            || ! is_array($blocks) || ! array_is_list($blocks) || count($blocks) > 100
            || ! is_array($data['usage'] ?? null)) {
            throw new DestinationSourceDiscoveryFailed('provider_malformed_response');
        }
        foreach (['input_tokens', 'output_tokens'] as $field) {
            if (! is_int($data['usage'][$field] ?? null) || $data['usage'][$field] < 0 || $data['usage'][$field] > 1000000000) {
                throw new DestinationSourceDiscoveryFailed('provider_malformed_response');
            }
        }
        if (! in_array($data['stop_reason'] ?? null, ['end_turn', 'pause_turn', 'max_tokens'], true)) {
            throw new DestinationSourceDiscoveryFailed('provider_incomplete_response');
        }
        $partial = $data['stop_reason'] !== 'end_turn';
        $calls = [];
        foreach ($blocks as $block) {
            if (! is_array($block) || ! is_string($block['type'] ?? null)) {
                throw new DestinationSourceDiscoveryFailed('provider_malformed_response');
            }
            if ($block['type'] === 'server_tool_use') {
                $id = $block['id'] ?? null;
                if (! is_string($id) || ! preg_match('/^srvtoolu_[a-zA-Z0-9_-]{1,170}$/D', $id)
                    || ! in_array($block['name'] ?? null, ['web_search', 'web_fetch'], true) || isset($calls[$id])) {
                    throw new DestinationSourceDiscoveryFailed('provider_malformed_response');
                }
                $calls[$id] = $block['name'];
            }
        }
        $now = CarbonImmutable::now();
        $geography = implode(', ', array_filter([$request->destination->name, $request->destination->city,
            $request->destination->region, $request->destination->country_code], fn ($value) => $value !== null && $value !== ''));
        $candidates = [];
        $seenResults = [];
        $successfulTools = 0;
        $sourceCount = 0;
        $discarded = 0;
        $localGuide = (bool) config('local_guide.enabled');
        foreach ($blocks as $block) {
            if (! in_array($block['type'], ['web_search_tool_result', 'web_fetch_tool_result'], true)) {
                continue;
            }
            $tool = $block['type'] === 'web_search_tool_result' ? 'web_search' : 'web_fetch';
            $id = $block['tool_use_id'] ?? null;
            $content = $block['content'] ?? null;
            if (! is_string($id) || ($calls[$id] ?? null) !== $tool || isset($seenResults[$id]) || ! is_array($content)) {
                throw new DestinationSourceDiscoveryFailed('provider_missing_provenance');
            }
            $seenResults[$id] = true;
            if (($content['type'] ?? null) === $tool.'_tool_result_error') {
                $this->toolError($content['error_code'] ?? null);
                $partial = true;

                continue;
            }
            if ($tool === 'web_search' && (! array_is_list($content) || count($content) > 200)) {
                throw new DestinationSourceDiscoveryFailed('provider_malformed_response');
            }
            if ($tool === 'web_fetch' && ($content['type'] ?? null) !== 'web_fetch_result') {
                throw new DestinationSourceDiscoveryFailed('provider_malformed_response');
            }
            $successfulTools++;
            foreach ($tool === 'web_search' ? $content : [$content] as $index => $source) {
                if (++$sourceCount > 200) {
                    throw new DestinationSourceDiscoveryFailed('provider_response_too_large');
                }
                try {
                    $candidate = $this->candidate($source, $tool, $id.':'.$index, $now, $geography);
                    $url = $candidate->sourceUrl->value;
                    if (isset($candidates[$url])) {
                        // Exact URL coalescing only, not semantic evidence deduplication.
                        if ($candidate->sourceType === 'web_fetch') {
                            $previous = $candidates[$url];
                            $candidates[$url] = new DestinationResearchCandidate(
                                $candidate->sourceUrl, $candidate->provider, $candidate->sourceReference, $candidate->sourceType,
                                $candidate->title ?? $previous->title, $candidate->publisher ?? $previous->publisher,
                                $candidate->publishedAt ?? $previous->publishedAt, $candidate->sourceUpdatedAt ?? $previous->sourceUpdatedAt,
                                $candidate->sourceDateHint ?? $previous->sourceDateHint, $now, $candidate->fetchedAt,
                                $candidate->summary, $candidate->summaryOrigin, $geography,
                            );
                        }
                    } elseif ($localGuide || count($candidates) < max(1, min(DestinationResearchCandidateSet::MAX_CANDIDATES, $limit))) {
                        $candidates[$url] = $candidate;
                    } else {
                        $discarded++;
                        $partial = true;
                    }
                } catch (InvalidArgumentException) {
                    $discarded++;
                    $partial = true;
                }
            }
        }
        if ($successfulTools === 0) {
            throw new DestinationResearchDeferred('provider_discovery_incomplete');
        }
        if ($sourceCount > 0 && $candidates === []) {
            throw new DestinationSourceDiscoveryFailed('provider_unsafe_or_malformed_sources');
        }
        if ($localGuide) {
            // A news search must not consume the entire bounded batch before
            // later local-guide searches or fetched official pages are considered.
            $groups = [];
            $selected = [];
            $cap = max(1, min(DestinationResearchCandidateSet::MAX_CANDIDATES, $limit));
            foreach ($candidates as $url => $candidate) {
                if ($candidate->sourceType === 'web_fetch' && count($selected) < $cap) {
                    $selected[$url] = $candidate;
                } else {
                    $groups[explode(':', $candidate->sourceReference, 2)[0]][$url] = $candidate;
                }
            }
            while (count($selected) < $cap && $groups !== []) {
                foreach ($groups as $group => $sources) {
                    $url = array_key_first($sources);
                    $selected[$url] = $sources[$url];
                    unset($groups[$group][$url]);
                    if ($groups[$group] === []) {
                        unset($groups[$group]);
                    }
                    if (count($selected) === $cap) {
                        break;
                    }
                }
            }
            $omitted = count($candidates) - count($selected);
            $discarded += $omitted;
            $partial = $partial || $omitted > 0;
            $candidates = $selected;
        }
        // Only attach model text where citations match a real, normalized server-tool URL.
        foreach ($blocks as $block) {
            if ($block['type'] !== 'text' || ! is_string($block['text'] ?? null) || ! is_array($block['citations'] ?? null)
                || ! array_is_list($block['citations']) || count($block['citations']) > 100) {
                continue;
            }
            foreach ($block['citations'] as $citation) {
                if (! is_array($citation) || ($citation['type'] ?? null) !== 'web_search_result_location' || ! is_string($citation['url'] ?? null)) {
                    continue;
                }
                try {
                    $url = (new PublicWebSourceUrl($citation['url']))->value;
                    $candidate = $candidates[$url] ?? null;
                    if ($candidate !== null && $candidate->summary === null) {
                        $candidates[$url] = new DestinationResearchCandidate(
                            $candidate->sourceUrl, $candidate->provider, $candidate->sourceReference, $candidate->sourceType,
                            $candidate->title, $candidate->publisher, $candidate->publishedAt, $candidate->sourceUpdatedAt,
                            $candidate->sourceDateHint, $now, $candidate->fetchedAt, $this->summary($block['text']),
                            $this->summary($block['text']) === null ? null : 'provider_cited_summary', $geography,
                        );
                    }
                } catch (InvalidArgumentException) {
                    // Malformed citations cannot add a source or invalidate otherwise valid discovery.
                }
            }
        }

        return new DestinationResearchCandidateSet('anthropic', $now, array_values($candidates), $data['id'], $data['model'],
            $partial, $discarded, $data['usage']['input_tokens'], $data['usage']['output_tokens']);
    }

    private function candidate(mixed $source, string $tool, string $reference, CarbonImmutable $now, string $geography): DestinationResearchCandidate
    {
        if (! is_array($source) || ($source['type'] ?? null) !== ($tool === 'web_search' ? 'web_search_result' : 'web_fetch_result')
            || ! is_string($source['url'] ?? null)) {
            throw new InvalidArgumentException('Malformed source.');
        }
        $url = new PublicWebSourceUrl($source['url']);
        $summary = null;
        $fetched = null;
        $hint = null;
        $updated = null;
        if ($tool === 'web_search') {
            $title = $this->text($source['title'] ?? null, 500);
            $hint = $this->text($source['page_age'] ?? null, 100);
            $updated = $this->date($hint, $now);
        } else {
            $document = $source['content'] ?? null;
            if (! is_array($document) || ($document['type'] ?? null) !== 'document' || ! is_array($document['source'] ?? null)
                || ! in_array($document['source']['type'] ?? null, ['text', 'base64'], true)
                || ! is_string($document['source']['data'] ?? null)
                || ($document['source']['media_type'] ?? null) !== ($document['source']['type'] === 'text' ? 'text/plain' : 'application/pdf')) {
                throw new InvalidArgumentException('Malformed fetched document.');
            }
            $title = $this->text($document['title'] ?? null, 500);
            if (($source['retrieved_at'] ?? null) !== null) {
                $retrieved = $this->text($source['retrieved_at'], 100);
                $fetched = $this->date($retrieved, $now);
                if ($fetched === null || ! str_contains($retrieved, 'T')) {
                    throw new InvalidArgumentException('Invalid fetch timestamp.');
                }
            }
            if ($document['source']['type'] === 'text' && ($document['source']['media_type'] ?? null) === 'text/plain') {
                $summary = $this->summary($document['source']['data']);
            }
        }

        // page_age is an update hint, NOT a publication date or verified freshness.
        return new DestinationResearchCandidate($url, 'anthropic', $reference, $tool, $title, null, null, $updated, $hint,
            $now, $fetched, $summary, $summary === null ? null : 'extracted_text', $geography);
    }

    private function text(mixed $value, int $limit): ?string
    {
        if ($value === null) {
            return null;
        }
        if (! is_string($value) || ! mb_check_encoding($value, 'UTF-8') || mb_strlen($value) > $limit
            || preg_match('/[\x00-\x1f\x7f]/', $value)) {
            throw new InvalidArgumentException('Malformed source text.');
        }

        return $value === '' ? null : $value;
    }

    private function summary(string $value): ?string
    {
        if (! mb_check_encoding($value, 'UTF-8')) {
            return null;
        }
        $value = trim(preg_replace('/[\x00-\x20\x7f]+/u', ' ', strip_tags($value)));

        return $value === '' ? null : mb_substr($value, 0, 500);
    }

    private function date(?string $value, CarbonImmutable $now): ?CarbonImmutable
    {
        if ($value === null) {
            return null;
        }
        try {
            if (preg_match('/^(\d{4})-(\d{2})-(\d{2})(?:T([0-2]\d):([0-5]\d):([0-5]\d)(?:\.\d{1,6})?(Z|[+-](?:0\d|1[0-4]):[0-5]\d))?$/D', $value, $parts)
                && checkdate((int) $parts[2], (int) $parts[3], (int) $parts[1]) && (! isset($parts[4]) || (int) $parts[4] <= 23)) {
                $date = CarbonImmutable::parse($value, 'UTC');
            } elseif (preg_match('/^[A-Z][a-z]+ \d{1,2}, \d{4}$/D', $value)) {
                $date = CarbonImmutable::createFromFormat('!F j, Y', $value, 'UTC');
                if ($date === false || $date->format('F j, Y') !== $value) {
                    return null;
                }
            } else {
                return null;
            }

            return $date->year >= 1900 && $date->lessThanOrEqualTo($now) ? $date : null;
        } catch (Throwable) {
            return null;
        }
    }

    private function toolError(mixed $code): void
    {
        if ($code === 'too_many_requests') {
            throw new DestinationResearchDeferred('provider_rate_limited');
        }
        if ($code === 'unavailable') {
            throw new DestinationResearchDeferred('provider_upstream_unavailable');
        }
        if (! in_array($code, ['max_uses_exceeded', 'url_not_accessible', 'url_not_allowed', 'url_not_in_prior_context', 'unsupported_content_type', 'url_too_long'], true)) {
            throw new DestinationSourceDiscoveryFailed('provider_tool_error');
        }
    }
}
