<?php

namespace App\Infrastructure\FirstParty;

use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionFailed;
use App\Domain\PropertyIntelligence\LocationResolution\PropertyLocationHints;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvedPropertyLocation;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvePropertyLocation;
use Illuminate\Support\Str;

final class FirstPartyLocationResolver implements ResolvePropertyLocation
{
    public function handle(PropertyLocationHints $hints): ResolvedPropertyLocation
    {
        if (
            $hints->sourceFingerprint === null
            || $hints->sourceScope === null
        ) {
            throw new LocationResolutionFailed(
                'source_location_identity_missing'
            );
        }

        $identity = [
            'scope' => $hints->sourceScope,
            'country_code' => 'mx',
            'country_name' => 'mexico',
            'region' => $this->key($hints->sourceRegion),
            'city' => $this->key($hints->city),
            'locality' => $this->key($hints->sourceLocality),
        ];

        $expectedFingerprint = hash(
            'sha256',
            json_encode(
                $identity,
                JSON_THROW_ON_ERROR
                    | JSON_UNESCAPED_UNICODE
                    | JSON_UNESCAPED_SLASHES,
            )
        );

        if (! hash_equals(
            $expectedFingerprint,
            $hints->sourceFingerprint
        )) {
            throw new LocationResolutionFailed(
                'source_location_fingerprint_mismatch'
            );
        }

        /*
         * Content research is city-based. A source listing may carry a more
         * specific locality fingerprint, but listings in the same city should
         * share one destination identity.
         */
        $cityIdentity = hash(
            'sha256',
            json_encode(
                [
                    'country_code' => 'mx',
                    'city' => $this->key($hints->city),
                ],
                JSON_THROW_ON_ERROR
                    | JSON_UNESCAPED_UNICODE
                    | JSON_UNESCAPED_SLASHES,
            )
        );

        return new ResolvedPropertyLocation(
            provider: '9bnb_source',
            externalPlaceId: 'city:'.$cityIdentity,
            city: $hints->city,
            region: $hints->sourceRegion,
            countryCode: 'MX',
            latitude: null,
            longitude: null,
        );
    }

    private function key(?string $value): ?string
    {
        return $value === null
            ? null
            : mb_strtolower(Str::ascii(trim($value)));
    }
}
