<?php

namespace Tests\Unit;

use App\Domain\PropertyIntelligence\LocationResolution\BuildVerifiedDestinationIdentity;
use App\Domain\PropertyIntelligence\LocationResolution\PropertyLocationHints;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvedPropertyLocation;
use Tests\TestCase;

final class BuildVerifiedDestinationIdentityTest extends TestCase
{
    public function test_builds_identity_from_source_city_and_durable_place_id(): void
    {
        $hints = new PropertyLocationHints('Cancún');

        $resolved = new ResolvedPropertyLocation(
            provider: 'google_places',
            externalPlaceId: 'ChIJ-example-cancun',
            city: 'Cancun',
            region: 'Quintana Roo',
            countryCode: 'MX',
            latitude: 21.1619,
            longitude: -86.8515,
        );

        $identity = app(BuildVerifiedDestinationIdentity::class)
            ->handle($hints, $resolved);

        $expectedHash = hash(
            'sha256',
            "google_places\0ChIJ-example-cancun",
        );

        $this->assertSame(
            'mx/place/'.$expectedHash,
            $identity->destination['canonical_key'],
        );

        $this->assertSame('Cancún', $identity->destination['name']);
        $this->assertSame('Cancún', $identity->destination['city']);
        $this->assertSame('cancun', $identity->destination['slug']);
        $this->assertSame('MX', $identity->destination['country_code']);

        $this->assertNull($identity->destination['region']);
        $this->assertNull($identity->destination['timezone']);
        $this->assertNull($identity->destination['latitude']);
        $this->assertNull($identity->destination['longitude']);

        $this->assertSame([
            'location_identity' => [
                'provider' => 'google_places',
                'external_place_id' => 'ChIJ-example-cancun',
            ],
        ], $identity->durableMetadata());

        $persistable = json_encode([
            $identity->destination,
            $identity->durableMetadata(),
        ], JSON_THROW_ON_ERROR);

        $this->assertStringNotContainsString(
            'Quintana Roo',
            $persistable,
        );
        $this->assertStringNotContainsString(
            '21.1619',
            $persistable,
        );
    }

    public function test_transient_google_content_change_does_not_change_identity(): void
    {
        $hints = new PropertyLocationHints('Tulum');

        $first = new ResolvedPropertyLocation(
            'google_places',
            'ChIJ-stable-tulum',
            'Tulum',
            'Quintana Roo',
            'MX',
            20.2114,
            -87.4654,
        );

        $second = new ResolvedPropertyLocation(
            'google_places',
            'ChIJ-stable-tulum',
            'Tulum',
            'Changed transient provider region',
            'MX',
            20.2200,
            -87.4700,
        );

        $builder = app(BuildVerifiedDestinationIdentity::class);

        $a = $builder->handle($hints, $first);
        $b = $builder->handle($hints, $second);

        $this->assertSame(
            $a->destination['canonical_key'],
            $b->destination['canonical_key'],
        );

        $this->assertSame($a->destination, $b->destination);
        $this->assertSame(
            $a->durableMetadata(),
            $b->durableMetadata(),
        );
    }

    public function test_different_place_id_produces_different_identity(): void
    {
        $hints = new PropertyLocationHints('Tulum');

        $builder = app(BuildVerifiedDestinationIdentity::class);

        $first = $builder->handle(
            $hints,
            new ResolvedPropertyLocation(
                'google_places',
                'place-a',
                'Tulum',
                null,
                'MX',
            ),
        );

        $second = $builder->handle(
            $hints,
            new ResolvedPropertyLocation(
                'google_places',
                'place-b',
                'Tulum',
                null,
                'MX',
            ),
        );

        $this->assertNotSame(
            $first->destination['canonical_key'],
            $second->destination['canonical_key'],
        );
    }
}