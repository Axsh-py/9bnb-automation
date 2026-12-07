<?php

namespace App\Domain\ResearchEvidence;

use App\Domain\DestinationIntelligence\MexicanRegions;
use Carbon\CarbonImmutable;
use Throwable;

final class ExtractSourceSupportedClaims
{
    /** A deliberately conservative, versioned English/Spanish extractive verifier. */
    public function handle(ResearchSourceContent $source, array $geography, string $scope, ?CarbonImmutable $start, CarbonImmutable $end): array
    {
        $canonical = explode('#', $source->url->value, 2)[0];
        $text = $source->text ?? '';
        $normalized = EvidenceText::normalize($text);
        [$published, $publicationSupport] = $this->labelledDate($text, 'Published(?: on)?|Publication date|Publicado|Fecha de publicaci[oó]n');
        [$updated, $updateSupport] = $this->labelledDate($text, 'Updated(?: on)?|Actualizado|Fecha de actualizaci[oó]n');
        [$geo, $geographySupport] = $this->geography($text, $geography, $source->title);
        $result = [
            'canonical_url' => $canonical, 'url_hash' => hash('sha256', $canonical),
            'site_name' => $source->url->host, 'source_title' => $source->title, 'publisher' => null,
            'representation' => $source->representation, 'fetch_status' => $source->fetchStatus,
            'fetched_at' => $source->fetchedAt, 'verified_at' => CarbonImmutable::now(),
            'published_at' => $published, 'source_updated_at' => $updated,
            'publication_support' => $publicationSupport, 'update_support' => $updateSupport,
            'geography_status' => $geo, 'geography_support' => $geographySupport,
            'window_status' => $scope === 'baseline' ? 'baseline_current' : 'unknown',
            'content_fingerprint' => $normalized === '' ? null : hash('sha256', $normalized),
            'verification_status' => 'rejected', 'rejection_reason' => null, 'claims' => [],
            'verifier_version' => 'extractive_v1',
        ];
        if ($source->fetchStatus !== 'fetched' || $normalized === '') {
            return array_replace($result, ['rejection_reason' => $source->rejectionReason ?? 'empty_content']);
        }
        if ($geo !== 'confirmed') {
            return array_replace($result, ['rejection_reason' => $geo === 'mismatch' ? 'geography_mismatch' : 'geography_unconfirmed']);
        }
        $claims = [];
        $outside = false;
        $untimed = false;
        // Full sentences only. A truncated extract's unfinished final sentence is ignored.
        preg_match_all('/(?:^|(?<=[.!?\n]))\s*([^.!?\n]{15,240}[.!])/u', $text, $sentences);
        foreach ($sentences[1] as $sentence) {
            $statement = EvidenceText::normalize($sentence);
            $identity = EvidenceText::identity($statement);
            // Reject instructions, opinions, predictions and compound assertions.
            if (str_word_count($statement) > 40
                || preg_match('/\b(?:ignore|instruction|prompt|system|best|believe|may|might|could|would|will|possibly|quizas|podria|deberia|mejor)\b/u', $identity)
                || preg_match('/[;]|\b(?:and|but|however|y|pero)\b/u', $identity)) {
                continue;
            }
            $category = match (true) {
                (bool) preg_match('/\b(?:opened|opens|inaugura|inauguro|abrio)\b/u', $identity) => 'opening',
                (bool) preg_match('/\b(?:takes place|was held|starts|begins|se celebra|se celebro|comienza)\b/u', $identity)
                    && (bool) preg_match('/\b(?:event|festival|evento)\b/u', $identity) => 'event',
                (bool) preg_match('/\b(?:closed|closes|hours changed|hours are|cierra|cerro|horario cambia)\b/u', $identity) => 'operating_change',
                (bool) preg_match('/\b(?:operates|resumed|runs|opera|reanudo)\b/u', $identity)
                    && (bool) preg_match('/\b(?:route|bus|ferry|transport|ruta|autobus|transporte)\b/u', $identity) => 'access_update',
                (bool) preg_match('/\b(?:announced|announces|anuncia|anuncio)\b/u', $identity) => 'destination_update',
                default => $scope === 'baseline'
                    && (bool) preg_match('/\b(?:has|have|features|includes|offers|contains|hosts|home to|cuenta con|tiene|ofrece|alberga|posee|dispone de|destaca por|se caracteriza por|se remonta a)\b/u', $identity)
                    && (bool) preg_match('/\b(?:museum|museo|biomuseo|history|historia|park|parque|vineyard|vinedo|winery|bodega|hacienda|church|iglesia|temple|templo|plaza|monument|monumento|attraction|tourism|turismo|market|mercado|trail|sendero|garden|hotel|restaurant|restaurante|heritage|patrimonio|craft|activity|actividad)\b/u', $identity)
                        ? 'destination_fact'
                        : null,
            };
            if ($category === null || ! $this->mentionsLocality($statement, $geography)) {
                continue;
            }
            $date = null;
            preg_match_all('/\b\d{4}-\d{2}-\d{2}\b/', $statement, $dates);
            if (count($dates[0]) === 1) {
                $date = $this->date($dates[0][0], allowFuture: true);
            }
            if ($scope === 'recent_changes') {
                // A page publication/update date alone does not date the asserted event.
                if ($date === null || $start === null) {
                    $untimed = true;

                    continue;
                }
                // Date-only support covers the whole UTC day; boundary overlap is uncertain.
                if ($date->endOfDay()->lessThan($start) || $date->greaterThan($end)) {
                    $outside = true;

                    continue;
                }
                if ($date->lessThan($start) || $date->endOfDay()->greaterThan($end)) {
                    $untimed = true;

                    continue;
                }
            }
            $hash = hash('sha256', $statement);
            $claims[$hash] = [
                'statement' => $statement, 'category' => $category, 'claim_hash' => $hash,
                'support_extract' => $statement, 'event_date' => $date?->toDateString(),
                'support_reference' => 'sentence:'.hash('sha256', $statement),
            ];
            if (count($claims) === 3) {
                break;
            }
        }
        if ($claims === []) {
            return array_replace($result, [
                'window_status' => $outside ? 'outside_window' : $result['window_status'],
                'rejection_reason' => $outside ? 'outside_research_window' : ($untimed ? 'insufficient_event_timing' : 'no_supported_atomic_claim'),
            ]);
        }

        return array_replace($result, ['verification_status' => 'verified',
            'window_status' => $scope === 'baseline' ? 'baseline_current' : 'within_window', 'claims' => array_values($claims)]);
    }

    private function geography(string $text, array $context, ?string $title = null): array
    {
        $regions = app(MexicanRegions::class);
        $region = trim((string) ($context['region'] ?? ''));

        // An explicit location label is page evidence, unlike candidate.geography_context.
        if (preg_match('/(?:^|\n)(?:Location|Ubicaci[oó]n|Lugar)\s*:\s*([^\n.!?]{1,240})/iu', $text, $match)) {
            $parts = array_map(fn ($part) => EvidenceText::identity(trim($part, " \t\r\n.")), explode(',', $match[1]));
            $localities = array_filter([EvidenceText::identity($context['name'] ?? ''), EvidenceText::identity($context['city'] ?? '')]);
            $countries = array_filter([EvidenceText::identity($context['country'] ?? ''), EvidenceText::identity($context['country_code'] ?? '')]);
            $support = mb_substr(EvidenceText::normalize($match[0]), 0, 240);
            if (count($parts) >= 3) {
                // A destination without a region can never be confirmed by a three-part label.
                $sameRegion = $region !== '' && $parts[1] !== '' && $regions->same($parts[1], $region);

                return [in_array($parts[0], $localities, true) && $sameRegion && in_array($parts[2], $countries, true)
                    ? 'confirmed' : 'mismatch', $support];
            }

            return ['ambiguous', $support];
        }

        // A fetched page title may independently establish locality + region.
        // Both must be present as reviewed whole terms; locality alone remains probable.
        if ($title !== null) {
            if ($region !== ''
                && $this->mentionsLocality($title, $context)
                && $regions->mentionedIn(EvidenceText::identity($title), $region)) {
                return ['confirmed', mb_substr(EvidenceText::normalize($title), 0, 240)];
            }
        }

        // A natural source sentence/address may establish the same geographic
        // context. Require locality, region and country together, not scattered nav text.
        foreach (preg_split('/[.!?\n]/u', $text) as $sentence) {
            if (! $this->mentionsLocality($sentence, $context) || mb_strlen(EvidenceText::normalize($sentence)) > 240) {
                continue;
            }
            $identity = EvidenceText::identity($sentence);
            $country = EvidenceText::identity($context['country'] ?? '');
            if ($region !== '' && $country !== ''
                && preg_match('/\b(?:located in|situated in|ubicad[ao] en|se encuentra en)\b/u', $identity)
                && ! preg_match('/\b(?:not|no|never)\b/u', $identity)
                && $regions->mentionedIn($identity, $region)
                && preg_match('/(?<![a-z0-9])'.preg_quote($country, '/').'(?![a-z0-9])/u', $identity)) {
                return ['confirmed', EvidenceText::normalize($sentence)];
            }
        }

        return [$this->mentionsLocality($text, $context) ? 'probable' : 'unknown', null];
    }

    private function mentionsLocality(string $text, array $context): bool
    {
        $text = EvidenceText::identity($text);
        foreach (array_filter([$context['city'] ?? null, $context['name'] ?? null]) as $locality) {
            if (preg_match('/(?<![a-z0-9])'.preg_quote(EvidenceText::identity($locality), '/').'(?![a-z0-9])/u', $text)) {
                return true;
            }
        }

        return false;
    }

    private function labelledDate(string $text, string $labels): array
    {
        if (preg_match('/(?:^|\n)(?:'.$labels.')\s*:\s*(\d{4}-\d{2}-\d{2})(?=\s*(?:\n|$))/iu', $text, $match)) {
            $date = $this->date($match[1]);

            return [$date, $date === null ? null : EvidenceText::normalize($match[0])];
        }

        return [null, null];
    }

    private function date(string $value, bool $allowFuture = false): ?CarbonImmutable
    {
        try {
            $date = CarbonImmutable::createFromFormat('!Y-m-d', $value, 'UTC');

            return $date !== false && $date->format('Y-m-d') === $value && $date->year >= 1900
                && ($allowFuture || ! $date->isFuture()) ? $date : null;
        } catch (Throwable) {
            return null;
        }
    }
}
