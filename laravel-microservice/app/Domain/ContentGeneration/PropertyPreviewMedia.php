<?php

namespace App\Domain\ContentGeneration;

final class PropertyPreviewMedia
{
    public function hosts(): array
    {
        return array_values(array_unique(array_filter(array_map('strtolower', (array) config('property_media.allowed_hosts', [])),
            static fn ($host) => preg_match('/^(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,63}$/D', $host) === 1)));
    }

    public function hero(?array $images): ?string
    {
        foreach (array_slice($images ?? [], 0, 40) as $image) {
            $url = is_string($image) ? $image : (is_array($image) ? ($image['url'] ?? null) : null);
            if (! is_string($url) || strlen($url) > 2048 || preg_match('/[\x00-\x20\x7f\\\\]/', $url)
                || ! filter_var($url, FILTER_VALIDATE_URL)) {
                continue;
            }
            $parts = parse_url($url);
            if (($parts['scheme'] ?? '') === 'https' && in_array(strtolower($parts['host'] ?? ''), $this->hosts(), true)
                && ! isset($parts['user']) && ! isset($parts['pass']) && ! isset($parts['fragment'])
                && (! isset($parts['port']) || $parts['port'] === 443)) {
                return $url;
            }
        }

        return null;
    }
}
