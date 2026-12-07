<?php

namespace App\Domain\PropertyIntelligence\LocationResolution;

use App\Domain\DestinationIntelligence\MexicanRegions;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;
use InvalidArgumentException;

final class BuildVerifiedDestinationIdentity
{
    public function __construct(
        private MexicanRegions $regions,
    ) {}

    public function handle(
        PropertyLocationHints $hints,
        ResolvedPropertyLocation $resolved,
    ): VerifiedDestinationIdentity {
        if ($resolved->countryCode !== $hints->countryCode()) {
            throw new InvalidArgumentException(
                'Resolved location country conflicts with source location.'
            );
        }

        if (! $this->samePlaceName($hints->city, $resolved->city)) {
            throw new InvalidArgumentException(
                'Resolved location city conflicts with source location.'
            );
        }

        $provider = mb_strtolower(trim($resolved->provider));

        if (
            $provider === ''
            || ! preg_match('/^[a-z0-9_.-]{1,50}$/D', $provider)
        ) {
            throw new InvalidArgumentException(
                'Resolved location provider is invalid.'
            );
        }

        $slug = Str::slug($hints->city);

        if ($slug === '') {
            throw new InvalidArgumentException(
                'Source city cannot be converted to a destination slug.'
            );
        }

        /*
         * The canonical identity is based only on the durable provider
         * identifier, not on cache-restricted provider place content.
         *
         * Full SHA-256 is kept to avoid truncation/collision concerns and to
         * keep arbitrary Place ID characters out of canonical_key.
         */
        $identityHash = hash(
            'sha256',
            $provider."\0".$resolved->externalPlaceId,
        );

        return new VerifiedDestinationIdentity(
            destination: [
                'canonical_key' => 'mx/place/'.$identityHash,

                // These values come from the 9BNB source itself.
                'name' => $hints->city,
                'slug' => $slug,
                'location_type' => 'city',
                'city' => $hints->city,

                // Only the authenticated 9BNB source region is trusted, and
                // only as a reviewed canonical state. Never copy the
                // provider-returned region, timezone or coordinates.
                'region' => $this->trustedRegion($hints),
                'country' => 'Mexico',
                'country_code' => 'MX',
                'timezone' => null,
                'latitude' => null,
                'longitude' => null,
            ],
            provider: $provider,
            externalPlaceId: $resolved->externalPlaceId,
        );
    }

    /**
     * Unknown or ambiguous source regions (e.g. a bare "México") are treated
     * as absent rather than guessed into a state or stored as free text.
     */
    private function trustedRegion(PropertyLocationHints $hints): ?string
    {
        if ($hints->sourceRegion === null) {
            return null;
        }

        $region = $this->regions->canonicalName($hints->sourceRegion);

        if ($region === null) {
            Log::warning('Ignoring unrecognised first-party property region.', [
                'source_region' => mb_substr($hints->sourceRegion, 0, 120),
            ]);
        }

        return $region;
    }

    private function samePlaceName(string $left, string $right): bool
    {
        $normalize = static fn (string $value): string => preg_replace(
            '/\s+/u',
            ' ',
            mb_strtolower(Str::ascii(trim($value))),
        ) ?? '';

        return $normalize($left) === $normalize($right);
    }
}
