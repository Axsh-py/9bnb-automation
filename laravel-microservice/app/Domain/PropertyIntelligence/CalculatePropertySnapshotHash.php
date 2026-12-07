<?php

namespace App\Domain\PropertyIntelligence;

use JsonException;

final class CalculatePropertySnapshotHash
{
    /**
     * Calculate a deterministic SHA-256 fingerprint for meaningful
     * property content.
     *
     * Source timestamps and raw payload representation are intentionally
     * excluded because they do not represent a meaningful property change.
     */
    public function handle(array $property): string
    {
        $material = [
            'source_property_slug' => $property['source_property_slug'] ?? null,
            'source_property_url' => $property['source_property_url'] ?? null,
            'title' => $property['title'] ?? null,
            'description' => $property['description'] ?? null,
            'property_type' => $property['property_type'] ?? null,
            'listing_type' => $property['listing_type'] ?? null,
            'property_status' => $property['property_status'] ?? null,
            'address' => $property['address'] ?? null,
            'city' => $property['city'] ?? null,
            'region' => $property['region'] ?? null,
            'country' => $property['country'] ?? null,
            'country_code' => $property['country_code'] ?? null,
            'bedrooms' => $property['bedrooms'] ?? null,
            'bathrooms' => $this->decimal(
                $property['bathrooms'] ?? null,
                1
            ),
            'guest_capacity' => $property['guest_capacity'] ?? null,
            'currency' => $property['currency'] ?? null,
            'nightly_price' => $this->decimal(
                $property['nightly_price'] ?? null,
                2
            ),
            'latitude' => $this->decimal(
                $property['latitude'] ?? null,
                7
            ),
            'longitude' => $this->decimal(
                $property['longitude'] ?? null,
                7
            ),
            'amenities' => $this->canonicalizeTextList(
                $property['amenities'] ?? null
            ),
            'features' => $this->canonicalizeTextList(
                $property['features'] ?? null
            ),
            'images' => $this->canonicalizeUnorderedList(
                $property['images'] ?? null
            ),
        ];

        $material = $this->canonicalizeValue($material);

        return hash(
            'sha256',
            $this->encode($material)
        );
    }

    private function decimal(mixed $value, int $precision): ?string
    {
        if ($value === null) {
            return null;
        }

        return number_format(
            (float) $value,
            $precision,
            '.',
            ''
        );
    }

    private function canonicalizeTextList(mixed $value): ?array
    {
        if ($value === null) {
            return null;
        }

        $items = array_map(
            static fn (mixed $item): string => mb_strtolower(
                trim((string) $item)
            ),
            $value
        );

        $items = array_values(array_unique($items));

        sort($items, SORT_STRING);

        return $items;
    }

    private function canonicalizeUnorderedList(mixed $value): ?array
    {
        if ($value === null) {
            return null;
        }

        $items = array_map(
            fn (mixed $item): mixed => $this->canonicalizeValue($item),
            array_values($value)
        );

        usort(
            $items,
            fn (mixed $left, mixed $right): int => strcmp(
                $this->encode($left),
                $this->encode($right)
            )
        );

        return $items;
    }

    private function canonicalizeValue(mixed $value): mixed
    {
        if (! is_array($value)) {
            return $value;
        }

        if (array_is_list($value)) {
            return array_map(
                fn (mixed $item): mixed => $this->canonicalizeValue($item),
                $value
            );
        }

        ksort($value, SORT_STRING);

        foreach ($value as $key => $item) {
            $value[$key] = $this->canonicalizeValue($item);
        }

        return $value;
    }

    /**
     * @throws JsonException
     */
    private function encode(mixed $value): string
    {
        return json_encode(
            $value,
            JSON_THROW_ON_ERROR
            | JSON_UNESCAPED_SLASHES
            | JSON_UNESCAPED_UNICODE
        );
    }
}
