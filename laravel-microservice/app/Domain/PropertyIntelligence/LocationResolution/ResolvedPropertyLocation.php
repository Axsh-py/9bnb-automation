<?php

namespace App\Domain\PropertyIntelligence\LocationResolution;

use InvalidArgumentException;

/**
 * Transient provider verification result.
 * Only the external Place ID is intended for durable Google-derived storage.
 */
final class ResolvedPropertyLocation
{
    public readonly string $provider;

    public readonly string $externalPlaceId;

    public readonly string $city;

    public readonly ?string $region;

    public readonly string $countryCode;

    public readonly ?float $latitude;

    public readonly ?float $longitude;

    public function __construct(
        string $provider,
        string $externalPlaceId,
        string $city,
        ?string $region,
        string $countryCode,
        ?float $latitude = null,
        ?float $longitude = null,
    ) {
        $provider = trim($provider);
        $externalPlaceId = trim($externalPlaceId);
        $city = trim($city);
        $region = $region !== null ? trim($region) : null;
        $region = $region === '' ? null : $region;
        $countryCode = strtoupper(trim($countryCode));

        if ($provider === '' || mb_strlen($provider) > 50) {
            throw new InvalidArgumentException('Location provider is invalid.');
        }

        if ($externalPlaceId === '' || preg_match('/[\x00-\x1F\x7F]/', $externalPlaceId)) {
            throw new InvalidArgumentException('External place identifier is invalid.');
        }

        if ($city === '' || mb_strlen($city) > 255) {
            throw new InvalidArgumentException('Resolved city is invalid.');
        }

        if ($countryCode !== 'MX') {
            throw new InvalidArgumentException('Resolved location must be in Mexico.');
        }

        if (($latitude === null) !== ($longitude === null)) {
            throw new InvalidArgumentException('Resolved coordinates must be supplied together.');
        }

        if ($latitude !== null && ($latitude < -90 || $latitude > 90)) {
            throw new InvalidArgumentException('Resolved latitude is invalid.');
        }

        if ($longitude !== null && ($longitude < -180 || $longitude > 180)) {
            throw new InvalidArgumentException('Resolved longitude is invalid.');
        }

        $this->provider = $provider;
        $this->externalPlaceId = $externalPlaceId;
        $this->city = $city;
        $this->region = $region;
        $this->countryCode = $countryCode;
        $this->latitude = $latitude;
        $this->longitude = $longitude;
    }
}
