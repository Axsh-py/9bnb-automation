<?php

namespace App\Domain\ContentGeneration;

use App\Domain\DestinationIntelligence\MexicanRegions;
use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Models\ContentDraft;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class EditorialEvidencePolicy
{
    public const INSTRUCTIONS = 'Use one coherent description per real place; translated names and reviewed aliases are the same place. Omit rankings such as largest, biggest, best, cheapest and number one, even when a source makes that claim. Practical prices, tickets, admission and opening times require fresh government, official tourism or official venue evidence from a reviewed publisher in the same paragraph; a travel directory is insufficient. Keep practical details in cited paragraphs, not titles, headings or excerpts. Omit disputed or unverified details, never settle disagreements by counting copied pages. A short complete dated announcement deserves a concise section, never padding to a generic blog length.';

    private const PRIMARY = ['government', 'official_tourism', 'official_business'];

    private const RANKING = '/\b(?:largest|biggest|greatest|best|cheapest|most popular|number one|world[- ]class|guaranteed)\b|#1\b/iu';

    private const PRACTICAL = '/\b(?:tickets?|admission|entry fees?|opening hours|open daily|opens? (?:at|from)|reservations?|available now|pesos|MXN|USD)\b|\b\d{1,2}:\d{2}\b|[$€£]/iu';

    // Reviewed name variants only. Never merge nearby businesses or fuzzy name matches.
    private const ALIASES = [
        'monterrey' => [
            'fundidora' => ['parque fundidora', 'fundidora park'],
            'chipinque' => ['reserva natural chipinque', 'parque ecologico chipinque'],
            'santa-lucia' => ['paseo de santa lucia', 'paseo del rio santa lucia'],
        ],
        'el marques' => ['biomuseo' => ['biomuseo', 'biomuseo de el marques']],
    ];

    public static function entityKey(array $item, array $location): string
    {
        if (isset($item['timely'])) {
            return 'place:'.($item['identity_key'] ?? 'evidence:'.$item['local_evidence_id']);
        }
        $city = Str::lower(Str::ascii(trim($location['city'] ?? '')));
        $region = trim((string) ($location['region'] ?? ''));
        $name = Str::lower(Str::ascii(trim($item['name'] ?? '')));
        $expected = ['monterrey' => 'nuevo-leon', 'el marques' => 'queretaro'];
        if (($location['country_code'] ?? '') === 'MX' && isset($expected[$city])
            && ($region === '' || $expected[$city] === app(MexicanRegions::class)->key($region))) {
            foreach (self::ALIASES[$city] ?? [] as $key => $aliases) {
                if (in_array($name, $aliases, true)) {
                    return 'place:mx:'.$city.':'.$key;
                }
            }
        }

        return 'place:'.($item['identity_key'] ?? 'evidence:'.$item['local_evidence_id']);
    }

    public static function uniqueItems(array $items, array $location): array
    {
        usort($items, fn ($a, $b) => (int) self::primary($b) <=> (int) self::primary($a)
            ?: mb_strlen($b['description'] ?? '') <=> mb_strlen($a['description'] ?? ''));
        $selected = [];
        foreach ($items as $item) {
            $selected[self::entityKey($item, $location)] ??= $item;
        }

        return array_values($selected);
    }

    public static function primary(array $item): bool
    {
        $authority = $item['source_authority'] ?? null;
        if (! in_array($authority, self::PRIMARY, true)) {
            return false;
        }
        try {
            $url = new PublicWebSourceUrl($item['source_url'] ?? '');
        } catch (\InvalidArgumentException) {
            return false;
        }
        if (! str_starts_with($url->value, 'https://')) {
            return false;
        }
        if ($authority === 'government' && preg_match('/(?:^|\.)gob\.mx$/D', $url->host)) {
            return true;
        }
        // Fundidora's official site is cross-linked by Mexico's government cultural registry.
        $reviewed = ['www.parquefundidora.org' => 'official_business', 'parquefundidora.org' => 'official_business'];
        foreach (config('timely_research.destinations', []) as $scope) {
            $reviewed += $scope['hosts'] ?? [];
        }

        return ($reviewed[$url->host] ?? null) === $authority;
    }

    /** Return conservative publication holds; semantic verification still checks every assertion. */
    public static function issues(array $article, array $payload): array
    {
        if (! isset($payload['local_guide'])) {
            return [];
        }
        $items = array_column($payload['local_guide']['items'] ?? [], null, 'local_evidence_id');
        $issues = $seen = [];
        $metadata = ($article['title'] ?? '').' '.($article['excerpt'] ?? '').' '.implode(' ', array_column($article['sections'] ?? [], 'heading'));
        if (preg_match(self::RANKING, $metadata)) {
            $issues[] = ['rule' => 'unsupported_superlative', 'path' => 'metadata'];
        }
        if (preg_match(self::PRACTICAL, $metadata)) {
            $issues[] = ['rule' => 'primary_source_required', 'path' => 'metadata'];
        }
        foreach ($article['sections'] ?? [] as $s => $section) {
            foreach ($section['paragraphs'] as $p => $paragraph) {
                $path = "sections.{$s}.paragraphs.{$p}";
                if (preg_match(self::RANKING, $paragraph['text'])) {
                    $issues[] = ['rule' => 'unsupported_superlative', 'path' => $path];
                }
                $practical = preg_match(self::PRACTICAL, $paragraph['text']);
                foreach ($paragraph['local_evidence_ids'] ?? [] as $id) {
                    if (! isset($items[$id])) {
                        $issues[] = ['rule' => 'unknown_claim', 'path' => $path];

                        continue;
                    }
                    $item = $items[$id];
                    $key = self::entityKey($item, $payload['destination'] ?? []);
                    if (isset($seen[$key]) && $seen[$key] !== $id) {
                        $issues[] = ['rule' => 'duplicate_place', 'path' => $path];
                    }
                    $seen[$key] = $id;
                    if ($practical) {
                        try {
                            $fresh = isset($item['checked_at']) && CarbonImmutable::parse($item['checked_at'])->betweenIncluded(CarbonImmutable::now()->subHours(36), CarbonImmutable::now());
                        } catch (\Throwable) {
                            $fresh = false;
                        }
                        if (! self::primary($item) || ! $fresh) {
                            $issues[] = ['rule' => 'primary_source_required', 'path' => $path];
                        }
                        if (($item['timely']['kind'] ?? null) === 'news') {
                            $issues[] = ['rule' => 'news_attendance_claim', 'path' => $path];
                        }
                    }
                }
            }
        }

        return array_values(array_unique($issues, SORT_REGULAR));
    }

    public static function assertArticle(array $article, GenerationInput $input): void
    {
        $issue = self::issues($article, $input->payload)[0] ?? null;
        if ($issue !== null) {
            throw new ContentGenerationUnavailable('grounding_failed', validationRule: $issue['rule'], validationPath: $issue['path']);
        }
    }

    /** Reassess historical text without changing its body, citations or review history. */
    public static function forDraft(ContentDraft $draft): array
    {
        $json = DB::table('content_generation_inputs')->where('attempt_id', $draft->attempt_id)->value('payload');
        $payload = $json ? json_decode($json, true, 32, JSON_THROW_ON_ERROR) : [];
        $refs = DB::table('content_draft_local_groundings')->where('draft_id', $draft->id)->get();
        $sections = [];
        foreach ($draft->sections as $section) {
            $paragraphs = [];
            foreach ($section->paragraphs as $position => $text) {
                $paragraphs[] = ['text' => $text, 'local_evidence_ids' => $refs->where('section_position', $section->position)->where('paragraph_position', $position)->pluck('local_evidence_id')->all()];
            }
            $sections[] = ['heading' => $section->heading, 'paragraphs' => $paragraphs];
        }

        $issues = self::issues(['title' => $draft->title, 'excerpt' => $draft->excerpt, 'sections' => $sections], $payload);
        if (collect($payload['local_guide']['items'] ?? [])->contains(fn ($item) => isset($item['timely']))) {
            foreach (app(LocalGuideDraftSources::class)->forDraft($draft->id)['items'] as $item) {
                if (isset($item['timely']) && ! $item['fresh_now']) {
                    $issues[] = ['rule' => 'stale_timely_source', 'path' => 'sources'];
                    break;
                }
            }
        }

        return $issues;
    }
}
