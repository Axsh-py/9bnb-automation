<?php

namespace App\Domain\ContentGeneration;

final class LocalGuideEvidence
{
    public static function sourceText(array $item): string
    {
        $text = implode(' ', array_filter(array_map(fn ($key) => $item[$key] ?? null,
            ['name', 'category', 'description', 'address', 'opening_hours', 'rating', 'rating_count']), fn ($v) => $v !== null));
        if (($item['distance_meters'] ?? null) !== null) {
            $text .= ' '.$item['distance_meters'].' meters; '.($item['distance_meters'] / 1000).' km straight-line distance; within 10 km.';
        }

        return $text;
    }

    public static function validateDistances(string $text, array $items, string $path): void
    {
        preg_match_all('/\b(\d+(?:\.\d+)?)\s*(kilomet(?:er|re)s?|km|met(?:er|re)s?|m)\b/iu', $text, $matches, PREG_SET_ORDER);
        foreach ($matches as $match) {
            $meters = (float) $match[1] * (str_starts_with(strtolower($match[2]), 'k') ? 1000 : 1);
            $valid = false;
            foreach ($items as $item) {
                $distance = $item['distance_meters'] ?? null;
                if ($distance !== null && abs($meters - $distance) < 0.01) {
                    $valid = true;
                }
                if ($distance !== null && $distance <= 10000 && $meters === 10000.0 && preg_match('/\bwithin\s+10\s*(?:km|kilomet)/i', $text)) {
                    $valid = true;
                }
            }
            if (! $valid) {
                throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'unsupported_distance', validationPath: $path);
            }
        }
    }
}
