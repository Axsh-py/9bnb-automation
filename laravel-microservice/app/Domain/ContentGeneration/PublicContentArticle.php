<?php

namespace App\Domain\ContentGeneration;

use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Models\ContentDraft;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

final class PublicContentArticle
{
    /** Read-only allowlist: audit fields never cross into the editorial representation. */
    public function forDraft(ContentDraft $draft, ?array $guide = null): array
    {
        $draft->loadMissing('sections');
        $guide ??= app(LocalGuideDraftSources::class)->forDraft($draft->id);
        $dated = DB::table('content_draft_groundings as g')
            ->join('destination_evidence_claims as c', 'c.id', '=', 'g.evidence_claim_id')
            ->join('destination_source_evidence as s', 's.id', '=', 'c.source_evidence_id')
            ->where('g.draft_id', $draft->id)->where('s.verification_status', 'verified')->where('s.fetch_status', 'fetched')
            ->orderBy('g.id')->get(['g.section_position', 'g.paragraph_position', 's.canonical_url', 's.source_title']);
        $datedLinks = [];
        foreach ($dated as $source) {
            try {
                $url = new PublicWebSourceUrl($source->canonical_url);
            } catch (InvalidArgumentException) {
                continue;
            }
            $datedLinks[$source->section_position][$source->paragraph_position][] = [
                'url' => $url->value, 'source_title' => $source->source_title ?: $url->host, 'supports' => [],
            ];
        }
        $sources = $linked = $sections = [];
        foreach ($draft->sections as $section) {
            $paragraphs = [];
            $placeHeadings = [];
            foreach ($section->paragraphs as $position => $text) {
                $links = [];
                $names = [];
                $citations = array_merge($guide['paragraph_links'][$section->position][$position] ?? [], $datedLinks[$section->position][$position] ?? []);
                foreach ($citations as $citation) {
                    $url = $citation['url'];
                    $sources[$url] = ['label' => $citation['source_title'], 'url' => $url];
                    $supportedNames = array_column($citation['supports'], 'name');
                    $names = array_merge($names, $supportedNames);
                    if (! isset($linked[$url])) {
                        $label = count($supportedNames) === 1 ? $supportedNames[0] : $citation['source_title'];
                        $links[] = ['label' => $label, 'url' => $url];
                        $linked[$url] = true;
                    }
                }
                $names = array_values(array_unique($names));
                $heading = count($names) === 1 && mb_stripos($text, $names[0]) !== false
                    && ! isset($placeHeadings[$names[0]]) && $section->heading !== $names[0]
                    && ! preg_match('/plan|itinerar|[?؟]\s*$/iu', $section->heading) ? $names[0] : null;
                if ($heading !== null) {
                    $placeHeadings[$heading] = true;
                }
                $paragraphs[] = ['heading' => $heading, 'text' => $text, 'links' => $links];
            }
            // Optional question sections use the existing grounded wire contract, without another schema.
            if ($draft->locale === 'en' && preg_match('/\?\s*$/u', $section->heading)) {
                $last = array_key_last($sections);
                if ($last === null || $sections[$last]['heading'] !== 'Frequently asked questions') {
                    $sections[] = ['heading' => 'Frequently asked questions', 'paragraphs' => []];
                    $last = array_key_last($sections);
                }
                $paragraphs[0]['heading'] = $section->heading;
                $sections[$last]['paragraphs'] = array_merge($sections[$last]['paragraphs'], $paragraphs);
            } else {
                $sections[] = ['heading' => $section->heading, 'paragraphs' => $paragraphs];
            }
        }

        $timely = array_values(array_filter($guide['items'], fn ($item) => isset($item['timely'])));
        $timelyNotice = $timely === [] ? null : (count(array_filter($timely, fn ($item) => ! $item['fresh_now'])) > 0
            ? 'Archived schedule: one or more event/news details have expired, changed or need fresh verification. This article is retained for review; do not use it as a current event recommendation.'
            : 'Event/news details reflect the cited sources, last checked '.CarbonImmutable::parse(min(array_map(fn ($item) => $item['rechecked_at'] ?? $item['checked_at'], $timely)))->setTimezone($timely[0]['timely']['timezone'])->format('j M Y, H:i').' '.$timely[0]['timely']['timezone'].'. Check the linked organizer before making event plans.');

        return ['title' => $draft->title, 'excerpt' => $draft->excerpt, 'locale' => $draft->locale,
            'sections' => $sections, 'sources' => array_values($sources), ...($timelyNotice === null ? [] : ['timely_notice' => $timelyNotice]),
            ...(EditorialEvidencePolicy::forDraft($draft) === [] ? [] : ['quality_notice' => 'Editorial hold: this saved version needs a source or duplicate-place review before approval. Its original text and history are preserved.'])];
    }
}
