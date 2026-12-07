<?php

namespace App\Domain\LocalContentResearch;

use App\Domain\DestinationIntelligence\MexicanRegions;
use GuzzleHttp\Psr7\Uri;
use GuzzleHttp\Psr7\UriResolver;
use Illuminate\Support\Str;
use InvalidArgumentException;

final class TimelySourceRegistry
{
    public const VERIFICATION_POLICY = 'weekly-primary-pages-v2';

    public const LOCALITIES = [
        'guadalajara' => ['guadalajara', 'zapopan', 'tlaquepaque', 'tlajomulco', 'tonala'],
        'el marques' => ['el marques', 'queretaro'],
        'mexico city' => ['mexico city', 'ciudad de mexico', 'cdmx'],
        'tepatitlan de morelos' => ['tepatitlan', 'capilla de guadalupe'],
    ];

    public function forDestination(object $destination): ?array
    {
        if ($destination->country_code !== 'MX') {
            return null;
        }
        $key = Str::lower(Str::ascii(trim($destination->city)));
        $scope = config('timely_research.destinations.'.$key);
        if (! is_array($scope)) {
            return null;
        }
        // An unrecognised region never matches a reviewed state; a missing region keeps the city scope.
        $region = trim((string) ($destination->region ?? ''));
        if ($region !== '' && isset($scope['regions'])
            && ! in_array(app(MexicanRegions::class)->key($region), $scope['regions'], true)) {
            return null;
        }

        return $scope + ['city' => $destination->city, 'country_code' => 'MX', 'registry_key' => $key,
            'verification_policy' => self::VERIFICATION_POLICY];
    }

    public function authority(string $value, array $scope): ?string
    {
        try {
            $url = new PublicWebSourceUrl($value);
        } catch (InvalidArgumentException) {
            return null;
        }
        if (! str_starts_with($url->value, 'https://') || parse_url($value, PHP_URL_FRAGMENT) !== null) {
            return null;
        }

        return $scope['hosts'][$url->host] ?? null;
    }

    public function primaryPage(string $url, array $scope): bool
    {
        if ($this->authority($url, $scope) === null) {
            return false;
        }
        $path = parse_url($url, PHP_URL_PATH) ?: '/';
        $query = parse_url($url, PHP_URL_QUERY);
        $path .= $query !== null ? '?'.$query : '';
        foreach ($scope['primary_paths'][strtolower(parse_url($url, PHP_URL_HOST))] ?? [] as $pattern) {
            if (preg_match('~'.$pattern.'~D', $path) === 1) {
                return true;
            }
        }

        return false;
    }

    public function matchesLocality(string $excerpt, array $scope): bool
    {
        $key = Str::lower(Str::ascii($scope['registry_key'] ?? $scope['city'] ?? ''));
        $text = ' '.trim(preg_replace('/[^a-z0-9]+/', ' ', Str::lower(Str::ascii($excerpt)))).' ';
        foreach (self::LOCALITIES[$key] ?? [$key] as $locality) {
            if ($locality !== '' && str_contains($text, ' '.$locality.' ')) {
                return true;
            }
        }

        return false;
    }

    /** Follow only observed anchor targets on already fetched official pages. */
    public function linkedPages(string $text, string $base, array $scope): array
    {
        preg_match_all('~\]\(([^\s)]+)(?:\s+[^)]*)?\)|\bhref\s*=\s*["\x27]([^"\x27]+)["\x27]~iu', $text, $matches, PREG_SET_ORDER);
        $urls = [];
        foreach (array_slice($matches, 0, 500) as $match) {
            $target = html_entity_decode($match[1] ?: ($match[2] ?? ''), ENT_QUOTES | ENT_HTML5, 'UTF-8');
            try {
                $target = (string) UriResolver::resolve(new Uri($base), new Uri($target));
            } catch (InvalidArgumentException) {
                continue;
            }
            if ($this->primaryPage($target, $scope)) {
                $url = (new PublicWebSourceUrl($target))->value;
                $urls[$url] = $url;
            }
        }

        $urls = array_values($urls);
        usort($urls, fn ($a, $b) => (int) preg_match('~/\b(agenda|event|evento|eventos)/~', $b) <=> (int) preg_match('~/\b(agenda|event|evento|eventos)/~', $a));

        return $urls;
    }
}
