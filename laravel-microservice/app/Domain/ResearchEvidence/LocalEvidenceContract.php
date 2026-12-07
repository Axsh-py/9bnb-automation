<?php

namespace App\Domain\ResearchEvidence;

use Carbon\CarbonImmutable;
use InvalidArgumentException;

final class LocalEvidenceContract
{
    public const CATEGORIES = ['restaurant', 'cafe', 'medical', 'grocery', 'pharmacy', 'attraction', 'museum', 'park', 'landmark', 'shopping', 'activity', 'experience', 'food', 'destination'];

    public const AUTHORITIES = ['official_business', 'official_tourism', 'government', 'authoritative_profile', 'reputable_editorial'];

    public static function schema(): array
    {
        $nullableText = ['type' => ['string', 'null']];
        $fields = [
            'name' => ['type' => 'string'], 'category' => ['type' => 'string', 'enum' => self::CATEGORIES],
            'description' => ['type' => 'string'], 'address' => $nullableText,
            'operating_status' => ['type' => 'string', 'enum' => ['listed', 'operating', 'closed', 'permanently_closed', 'unknown', 'not_applicable']],
            'opening_hours' => $nullableText, 'latitude' => ['type' => ['number', 'null']], 'longitude' => ['type' => ['number', 'null']],
            'rating' => ['type' => ['number', 'null']], 'rating_count' => ['type' => ['integer', 'null']],
            'source_authority' => ['type' => 'string', 'enum' => self::AUTHORITIES],
            'geography_excerpt' => ['type' => 'string'],
            'excerpts' => ['type' => 'array', 'items' => ['type' => 'string']],
        ];

        return ['type' => 'object', 'additionalProperties' => false, 'required' => ['items'], 'properties' => [
            'items' => ['type' => 'array', 'items' => ['type' => 'object', 'additionalProperties' => false, 'required' => array_keys($fields), 'properties' => $fields]],
        ]];
    }

    public function validate(array $data, ResearchSourceContent $source): array
    {
        if (array_keys($data) !== ['items'] || ! is_array($data['items']) || ! array_is_list($data['items']) || count($data['items']) > 6) {
            throw new InvalidArgumentException('Invalid local evidence shape.');
        }
        $keys = array_keys(self::schema()['properties']['items']['items']['properties']);
        sort($keys);
        foreach ($data['items'] as $item) {
            if (! is_array($item)) {
                throw new InvalidArgumentException('Invalid local evidence item.');
            }
            $actual = array_keys($item);
            sort($actual);
            if ($actual !== $keys || ! in_array($item['category'], self::CATEGORIES, true)
                || ! in_array($item['source_authority'], self::AUTHORITIES, true)
                || ! in_array($item['operating_status'], ['listed', 'operating', 'closed', 'permanently_closed', 'unknown', 'not_applicable'], true)) {
                throw new InvalidArgumentException('Invalid local evidence contract.');
            }
            foreach (['name' => 180, 'description' => 1800] as $field => $max) {
                $this->text($item[$field], $max);
            }
            foreach (['address' => 500, 'opening_hours' => 500] as $field => $max) {
                if ($item[$field] !== null) {
                    $this->text($item[$field], $max);
                }
            }
            if (! is_array($item['excerpts']) || ! array_is_list($item['excerpts']) || count($item['excerpts']) < 1 || count($item['excerpts']) > 8) {
                throw new InvalidArgumentException('Missing source excerpts.');
            }
            foreach ([$item['geography_excerpt'], ...$item['excerpts']] as $excerpt) {
                $this->text($excerpt, $excerpt === $item['geography_excerpt'] ? 700 : 1800, true);
                if (! str_contains($source->text ?? '', $excerpt)) {
                    throw new InvalidArgumentException('Evidence must be verbatim fetched page text.');
                }
            }
            foreach (['latitude' => 90, 'longitude' => 180, 'rating' => 5, 'rating_count' => 100000000] as $field => $max) {
                $value = $item[$field];
                if ($value !== null && ((! is_int($value) && ! is_float($value)) || ! is_finite((float) $value) || abs($value) > $max
                    || (str_starts_with($field, 'rating') && $value < 0))) {
                    throw new InvalidArgumentException('Invalid numeric evidence.');
                }
            }
            if (($item['latitude'] === null) !== ($item['longitude'] === null)
                || ($item['rating_count'] !== null && ! is_int($item['rating_count']))
                || ($item['operating_status'] === 'not_applicable' && ! in_array($item['category'], ['food', 'destination'], true))) {
                throw new InvalidArgumentException('Inconsistent local evidence.');
            }
        }

        return $data['items'];
    }

    public static function fresh(ResearchSourceContent $source): bool
    {
        return $source->fetchStatus === 'fetched' && filled($source->text) && $source->fetchedAt !== null
            && $source->fetchedAt->betweenIncluded(CarbonImmutable::now()->subDays(7), CarbonImmutable::now());
    }

    private function text(mixed $value, int $max, bool $verbatim = false): void
    {
        if (! is_string($value) || trim($value) === '' || mb_strlen($value) > $max || ! mb_check_encoding($value, 'UTF-8')
            || EvidenceText::sensitive($value) || preg_match('/<\/?[a-z]|[\x00-\x08\x0b\x0c\x0e-\x1f]/i', $value)
            || (! $verbatim && preg_match('/https?:\/\/|www\./i', $value))) {
            throw new InvalidArgumentException('Unsafe local evidence text.');
        }
    }
}
