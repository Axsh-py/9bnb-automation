<?php

namespace App\Domain\PropertyIntelligence\LocationResolution;

final class VerifiedDestinationIdentity
{
    public function __construct(
        public readonly array $destination,
        public readonly string $provider,
        public readonly string $externalPlaceId,
    ) {}

    public function durableMetadata(): array
    {
        return [
            'location_identity' => [
                'provider' => $this->provider,
                'external_place_id' => $this->externalPlaceId,
            ],
        ];
    }
}