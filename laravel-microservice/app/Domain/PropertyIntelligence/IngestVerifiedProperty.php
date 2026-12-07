<?php

namespace App\Domain\PropertyIntelligence;

use App\Domain\PropertyIntelligence\LocationResolution\BuildVerifiedDestinationIdentity;
use App\Domain\PropertyIntelligence\LocationResolution\PropertyLocationHints;
use App\Domain\PropertyIntelligence\LocationResolution\ResolveAndRememberPropertyLocation;
use InvalidArgumentException;

final class IngestVerifiedProperty
{
    public function __construct(
        private PropertyIngestionPreflight $preflight,
        private ResolveAndRememberPropertyLocation $resolveLocation,
        private BuildVerifiedDestinationIdentity $buildDestination,
        private IngestProperty $ingestProperty,
    ) {}

    public function handle(
        array $locationInput,
        array $propertyInput,
    ): array {
        $sourcePropertyId = $this->requiredString(
            $propertyInput['source_property_id'] ?? null,
            'source_property_id',
        );

        $sourceUpdatedAt = $this->requiredString(
            $propertyInput['source_updated_at'] ?? null,
            'source_updated_at',
        );

        $city = $this->requiredString(
            $locationInput['city'] ?? null,
            'location.city',
        );

        $postalCode = $this->nullableString(
            $locationInput['postal_code'] ?? null,
            'location.postal_code',
        );

        $latitude = $this->nullableFloat(
            $locationInput['latitude'] ?? null,
            'location.latitude',
        );

        $longitude = $this->nullableFloat(
            $locationInput['longitude'] ?? null,
            'location.longitude',
        );

        $hints = new PropertyLocationHints(
            $city,
            $postalCode,
            $latitude,
            $longitude,
            $this->nullableString($locationInput['source_fingerprint'] ?? null, 'location.source_fingerprint'),
            $this->nullableString($locationInput['source_scope'] ?? null, 'location.source_scope'),
            $this->nullableString($locationInput['source_locality'] ?? null, 'location.source_locality'),
            $this->nullableString($locationInput['source_region'] ?? null, 'location.source_region'),
        );

        /*
         * Cheap database watermark check first.
         * This prevents stale requests from reaching an external provider.
         * IngestProperty still performs the final atomic locked check later.
         */
        $this->preflight->assertNotStale(
            $sourcePropertyId,
            $sourceUpdatedAt,
        );

        $resolved = $this->resolveLocation->handle(
            $sourcePropertyId,
            $sourceUpdatedAt,
            $hints,
        );

        $verified = $this->buildDestination->handle(
            $hints,
            $resolved,
        );

        /*
         * Geography used by the property snapshot is server-controlled.
         * Region comes only from the authenticated location.source_region,
         * reduced to a reviewed canonical state (or null when unrecognised).
         * Exact coordinates only survive when supplied through the approved
         * location-hints path.
         */
        $propertyInput['city'] = $hints->city;
        $propertyInput['region'] = $verified->destination['region'];
        $propertyInput['country'] = 'Mexico';
        $propertyInput['country_code'] = 'MX';
        $propertyInput['latitude'] = $hints->latitude;
        $propertyInput['longitude'] = $hints->longitude;

        return $this->ingestProperty->handle(
            $verified->destination,
            $propertyInput,
        );
    }

    private function requiredString(
        mixed $value,
        string $field,
    ): string {
        $value = $this->nullableString($value, $field);

        if ($value === null) {
            throw new InvalidArgumentException(
                "{$field} is required."
            );
        }

        return $value;
    }

    private function nullableString(
        mixed $value,
        string $field,
    ): ?string {
        if ($value === null) {
            return null;
        }

        if (! is_scalar($value)) {
            throw new InvalidArgumentException(
                "{$field} must be string-compatible."
            );
        }

        $value = trim((string) $value);

        return $value === '' ? null : $value;
    }

    private function nullableFloat(
        mixed $value,
        string $field,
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
}
