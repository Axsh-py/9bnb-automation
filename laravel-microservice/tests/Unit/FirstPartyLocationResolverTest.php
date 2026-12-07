<?php

namespace Tests\Unit;

use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionFailed;
use App\Domain\PropertyIntelligence\LocationResolution\PropertyLocationHints;
use App\Infrastructure\FirstParty\FirstPartyLocationResolver;
use Illuminate\Support\Str;
use Tests\TestCase;

final class FirstPartyLocationResolverTest extends TestCase
{
    public function test_valid_city_fingerprint_resolves_without_coordinates(): void
    {
        $hints = $this->hints(
            city: 'Monterrey',
            scope: 'city',
        );

        $resolved = app(FirstPartyLocationResolver::class)->handle($hints);

        $this->assertSame('9bnb_source', $resolved->provider);
        $this->assertSame('Monterrey', $resolved->city);
        $this->assertSame('MX', $resolved->countryCode);
        $this->assertNull($resolved->latitude);
        $this->assertNull($resolved->longitude);
        $this->assertStringStartsWith('city:', $resolved->externalPlaceId);
    }

    public function test_locality_and_city_context_share_city_destination_identity(): void
    {
        $city = $this->hints(
            city: 'El Marqués',
            scope: 'city',
            region: 'Querétaro',
        );

        $locality = $this->hints(
            city: 'El Marqués',
            scope: 'locality',
            locality: 'Saldarriaga',
            region: 'Querétaro',
        );

        $resolver = app(FirstPartyLocationResolver::class);

        $this->assertSame(
            $resolver->handle($city)->externalPlaceId,
            $resolver->handle($locality)->externalPlaceId,
        );
    }

    public function test_tampered_source_metadata_is_rejected(): void
    {
        $valid = $this->hints(
            city: 'El Marqués',
            scope: 'locality',
            locality: 'Saldarriaga',
            region: 'Querétaro',
        );

        $tampered = new PropertyLocationHints(
            city: $valid->city,
            sourceFingerprint: $valid->sourceFingerprint,
            sourceScope: $valid->sourceScope,
            sourceLocality: $valid->sourceLocality,
            sourceRegion: 'Jalisco',
        );

        $this->expectException(LocationResolutionFailed::class);
        $this->expectExceptionMessage(
            'source_location_fingerprint_mismatch'
        );

        app(FirstPartyLocationResolver::class)->handle($tampered);
    }

    private function hints(
        string $city,
        string $scope,
        ?string $locality = null,
        ?string $region = null,
    ): PropertyLocationHints {
        $identity = [
            'scope' => $scope,
            'country_code' => 'mx',
            'country_name' => 'mexico',
            'region' => $this->key($region),
            'city' => $this->key($city),
            'locality' => $this->key($locality),
        ];

        $fingerprint = hash(
            'sha256',
            json_encode(
                $identity,
                JSON_THROW_ON_ERROR
                    | JSON_UNESCAPED_UNICODE
                    | JSON_UNESCAPED_SLASHES,
            )
        );

        return new PropertyLocationHints(
            city: $city,
            sourceFingerprint: $fingerprint,
            sourceScope: $scope,
            sourceLocality: $locality,
            sourceRegion: $region,
        );
    }

    private function key(?string $value): ?string
    {
        return $value === null
            ? null
            : mb_strtolower(Str::ascii(trim($value)));
    }
}
