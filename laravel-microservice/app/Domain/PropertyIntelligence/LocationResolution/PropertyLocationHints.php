<?php

namespace App\Domain\PropertyIntelligence\LocationResolution;

use InvalidArgumentException;

final class PropertyLocationHints
{
    public readonly string $city;
    public readonly ?string $postalCode;
    public readonly ?float $latitude;
    public readonly ?float $longitude;
    public readonly ?string $sourceFingerprint;
    public readonly ?string $sourceScope;
    public readonly ?string $sourceLocality;
    public readonly ?string $sourceRegion;

    public function __construct(
        string $city,
        ?string $postalCode = null,
        ?float $latitude = null,
        ?float $longitude = null,
        ?string $sourceFingerprint = null,
        ?string $sourceScope = null,
        ?string $sourceLocality = null,
        ?string $sourceRegion = null,
    ) {
        $city = trim($city);

        if ($city === '' || mb_strlen($city) > 255) {
            throw new InvalidArgumentException('Property location city is invalid.');
        }

        $postalCode = $postalCode !== null ? trim($postalCode) : null;
        $postalCode = $postalCode === '' ? null : $postalCode;

        if ($postalCode !== null && ! preg_match('/^\d{5}$/D', $postalCode)) {
            throw new InvalidArgumentException('Property location postal code is invalid.');
        }

        if (($latitude === null) !== ($longitude === null)) {
            throw new InvalidArgumentException('Property coordinates must be supplied together.');
        }

        if ($latitude !== null && ($latitude < -90 || $latitude > 90)) {
            throw new InvalidArgumentException('Property latitude is invalid.');
        }

        if ($longitude !== null && ($longitude < -180 || $longitude > 180)) {
            throw new InvalidArgumentException('Property longitude is invalid.');
        }

        $sourceFingerprint = $sourceFingerprint !== null
            ? mb_strtolower(trim($sourceFingerprint))
            : null;
        $sourceFingerprint = $sourceFingerprint === '' ? null : $sourceFingerprint;

        $sourceScope = $sourceScope !== null
            ? mb_strtolower(trim($sourceScope))
            : null;
        $sourceScope = $sourceScope === '' ? null : $sourceScope;

        $sourceLocality = $sourceLocality !== null ? trim($sourceLocality) : null;
        $sourceLocality = $sourceLocality === '' ? null : $sourceLocality;

        $sourceRegion = $sourceRegion !== null ? trim($sourceRegion) : null;
        $sourceRegion = $sourceRegion === '' ? null : $sourceRegion;

        if (($sourceFingerprint === null) !== ($sourceScope === null)) {
            throw new InvalidArgumentException(
                'Source location fingerprint and scope must be supplied together.'
            );
        }

        if (
            $sourceFingerprint !== null
            && ! preg_match('/^[0-9a-f]{64}$/D', $sourceFingerprint)
        ) {
            throw new InvalidArgumentException('Source location fingerprint is invalid.');
        }

        if (
            $sourceScope !== null
            && ! in_array($sourceScope, ['city', 'locality'], true)
        ) {
            throw new InvalidArgumentException('Source location scope is invalid.');
        }

        if ($sourceLocality !== null && mb_strlen($sourceLocality) > 120) {
            throw new InvalidArgumentException('Source locality is invalid.');
        }

        if ($sourceRegion !== null && mb_strlen($sourceRegion) > 255) {
            throw new InvalidArgumentException('Source region is invalid.');
        }

        if ($sourceScope === 'locality' && $sourceLocality === null) {
            throw new InvalidArgumentException(
                'Source locality is required for locality scope.'
            );
        }

        $this->city = $city;
        $this->postalCode = $postalCode;
        $this->latitude = $latitude;
        $this->longitude = $longitude;
        $this->sourceFingerprint = $sourceFingerprint;
        $this->sourceScope = $sourceScope;
        $this->sourceLocality = $sourceLocality;
        $this->sourceRegion = $sourceRegion;
    }

    public function countryCode(): string
    {
        return 'MX';
    }
}