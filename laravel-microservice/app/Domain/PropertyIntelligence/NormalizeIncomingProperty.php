<?php

namespace App\Domain\PropertyIntelligence;

use InvalidArgumentException;

final class NormalizeIncomingProperty
{
    public function handle(array $payload): array
    {
        foreach (['source_system', 'source_property_id'] as $identity) {
            if (isset($payload[$identity]) && ! is_string($payload[$identity]) && ! is_int($payload[$identity])) {
                throw new InvalidArgumentException("{$identity} must be a string or integer identity.");
            }
        }
        if (array_key_exists('source_system', $payload)) {
            $this->requiredString($payload, 'source_system');
        }

        $sourcePropertyId = $this->requiredString(
            $payload,
            'source_property_id'
        );

        $title = $this->requiredString(
            $payload,
            'title'
        );

        $latitude = $this->nullableFloat(
            $payload['latitude'] ?? null,
            'latitude'
        );

        $longitude = $this->nullableFloat(
            $payload['longitude'] ?? null,
            'longitude'
        );

        $nightlyPrice = $this->nullableFloat(
            $payload['nightly_price'] ?? null,
            'nightly_price'
        );

        $bathrooms = $this->nullableFloat(
            $payload['bathrooms'] ?? null,
            'bathrooms'
        );

        if ($latitude !== null && ($latitude < -90 || $latitude > 90)) {
            throw new InvalidArgumentException(
                'latitude must be between -90 and 90.'
            );
        }

        if ($longitude !== null && ($longitude < -180 || $longitude > 180)) {
            throw new InvalidArgumentException(
                'longitude must be between -180 and 180.'
            );
        }

        if ($nightlyPrice !== null && $nightlyPrice < 0) {
            throw new InvalidArgumentException(
                'nightly_price cannot be negative.'
            );
        }

        if ($bathrooms !== null && $bathrooms < 0) {
            throw new InvalidArgumentException(
                'bathrooms cannot be negative.'
            );
        }

        return [
            'source_system' => $this->nullableString(
                $payload['source_system'] ?? null
            ) ?? '9bnb_main_website',

            'source_property_id' => $sourcePropertyId,

            'source_property_slug' => $this->nullableString(
                $payload['source_property_slug'] ?? null
            ),

            'source_property_url' => $this->nullableString(
                $payload['source_property_url'] ?? null
            ),

            'title' => $title,

            'description' => $this->nullableString(
                $payload['description'] ?? null
            ),

            'property_type' => $this->nullableString(
                $payload['property_type'] ?? null
            ),

            'listing_type' => $this->nullableLowercaseString(
                $payload['listing_type'] ?? null
            ),

            'property_status' => $this->nullableLowercaseString(
                $payload['property_status'] ?? null
            ),

            'address' => $this->nullableString(
                $payload['address'] ?? null
            ),

            'city' => $this->nullableString(
                $payload['city'] ?? null
            ),

            'region' => $this->nullableString(
                $payload['region'] ?? null
            ),

            'country' => $this->nullableString(
                $payload['country'] ?? null
            ),

            'country_code' => $this->nullableUppercaseCode(
                $payload['country_code'] ?? null,
                2,
                'country_code'
            ),

            'bedrooms' => $this->nullableInteger(
                $payload['bedrooms'] ?? null,
                'bedrooms'
            ),

            'bathrooms' => $bathrooms,

            'guest_capacity' => $this->nullableInteger(
                $payload['guest_capacity'] ?? null,
                'guest_capacity'
            ),

            'currency' => $this->nullableUppercaseCode(
                $payload['currency'] ?? null,
                3,
                'currency'
            ),

            'nightly_price' => $nightlyPrice,

            'latitude' => $latitude,
            'longitude' => $longitude,

            'amenities' => $this->normalizeStringList(
                $payload['amenities'] ?? null
            ),

            'features' => $this->normalizeStringList(
                $payload['features'] ?? null
            ),

            'images' => $this->normalizeImages(
                $payload['images'] ?? null
            ),

            'source_updated_at' => $payload['source_updated_at'] ?? null,

            'raw_source_payload' => $payload,
        ];
    }

    private function requiredString(array $payload, string $key): string
    {
        $value = $this->nullableString($payload[$key] ?? null);

        if ($value === null) {
            throw new InvalidArgumentException(
                "{$key} is required."
            );
        }

        return $value;
    }

    private function nullableString(mixed $value): ?string
    {
        if ($value === null) {
            return null;
        }

        if (! is_scalar($value)) {
            throw new InvalidArgumentException(
                'Expected a scalar string-compatible value.'
            );
        }

        $value = trim((string) $value);

        return $value === '' ? null : $value;
    }

    private function nullableLowercaseString(mixed $value): ?string
    {
        $value = $this->nullableString($value);

        return $value === null
            ? null
            : strtolower($value);
    }

    private function nullableUppercaseCode(
        mixed $value,
        int $length,
        string $field
    ): ?string {
        $value = $this->nullableString($value);

        if ($value === null) {
            return null;
        }

        $value = strtoupper($value);

        if (! preg_match('/^[A-Z]{'.$length.'}$/', $value)) {
            throw new InvalidArgumentException(
                "{$field} must contain exactly {$length} characters."
            );
        }

        return $value;
    }

    private function nullableInteger(
        mixed $value,
        string $field
    ): ?int {
        if ($value === null || $value === '') {
            return null;
        }

        if (filter_var($value, FILTER_VALIDATE_INT) === false) {
            throw new InvalidArgumentException(
                "{$field} must be an integer."
            );
        }

        $value = (int) $value;

        if ($value < 0) {
            throw new InvalidArgumentException(
                "{$field} cannot be negative."
            );
        }

        return $value;
    }

    private function nullableFloat(
        mixed $value,
        string $field
    ): ?float {
        if ($value === null || $value === '') {
            return null;
        }

        if (! is_numeric($value)) {
            throw new InvalidArgumentException(
                "{$field} must be numeric."
            );
        }

        $value = (float) $value;

        if (! is_finite($value)) {
            throw new InvalidArgumentException(
                "{$field} must be finite."
            );
        }

        return $value;
    }

    private function normalizeStringList(mixed $value): ?array
    {
        if ($value === null) {
            return null;
        }

        if (! is_array($value)) {
            throw new InvalidArgumentException(
                'Expected an array.'
            );
        }

        $normalized = [];

        foreach ($value as $item) {
            $item = $this->nullableString($item);

            if ($item !== null) {
                $key = mb_strtolower($item);
                // Pick the same display spelling regardless of input order.
                $normalized[$key] = isset($normalized[$key])
                    ? min($normalized[$key], $item)
                    : $item;
            }
        }

        $normalized = array_values($normalized);

        sort($normalized, SORT_NATURAL | SORT_FLAG_CASE);

        return $normalized;
    }

    private function normalizeImages(mixed $value): ?array
    {
        if ($value === null) {
            return null;
        }

        if (! is_array($value)) {
            throw new InvalidArgumentException(
                'images must be an array.'
            );
        }

        return array_values($value);
    }
}
