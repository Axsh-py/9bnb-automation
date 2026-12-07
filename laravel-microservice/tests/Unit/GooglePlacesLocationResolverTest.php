<?php

namespace Tests\Unit;

use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionDeferred;
use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionFailed;
use App\Domain\PropertyIntelligence\LocationResolution\PropertyLocationHints;
use App\Infrastructure\GooglePlaces\GooglePlacesLocationResolver;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

final class GooglePlacesLocationResolverTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();

        Http::preventStrayRequests();

        config([
            'google_places.enabled' => true,
            'google_places.api_key' => 'fake-google-key',
            'google_places.connect_timeout' => 5,
            'google_places.timeout' => 15,
            'google_places.candidate_limit' => 5,
        ]);
    }

    public function test_disabled_provider_makes_no_http_request(): void
    {
        config(['google_places.enabled' => false]);

        try {
            app(GooglePlacesLocationResolver::class)->handle(
                new PropertyLocationHints('Tulum')
            );

            $this->fail('Expected location resolution to be deferred.');
        } catch (LocationResolutionDeferred $exception) {
            $this->assertSame('provider_disabled', $exception->reason);
        }

        Http::assertNothingSent();
    }

    public function test_resolves_exact_mexico_locality_and_region(): void
    {
        Http::fake([
            GooglePlacesLocationResolver::ENDPOINT => Http::response([
                'places' => [[
                    'id' => 'ChIJ-test-tulum',
                    'types' => ['locality', 'political'],
                    'addressComponents' => [
                        [
                            'longText' => 'Tulum',
                            'shortText' => 'Tulum',
                            'types' => ['locality', 'political'],
                        ],
                        [
                            'longText' => 'Quintana Roo',
                            'shortText' => 'Q.R.',
                            'types' => [
                                'administrative_area_level_1',
                                'political',
                            ],
                        ],
                        [
                            'longText' => 'Mexico',
                            'shortText' => 'MX',
                            'types' => ['country', 'political'],
                        ],
                    ],
                    'location' => [
                        'latitude' => 20.2114,
                        'longitude' => -87.4654,
                    ],
                ]],
            ], 200),
        ]);

        $result = app(GooglePlacesLocationResolver::class)->handle(
            new PropertyLocationHints('Tulum')
        );

        $this->assertSame('google_places', $result->provider);
        $this->assertSame('ChIJ-test-tulum', $result->externalPlaceId);
        $this->assertSame('Tulum', $result->city);
        $this->assertSame('Quintana Roo', $result->region);
        $this->assertSame('MX', $result->countryCode);
        $this->assertSame(20.2114, $result->latitude);
        $this->assertSame(-87.4654, $result->longitude);

        Http::assertSent(function (Request $request): bool {
            $data = $request->data();

            return $request->url()
                    === GooglePlacesLocationResolver::ENDPOINT
                && $request->hasHeader(
                    'X-Goog-Api-Key',
                    'fake-google-key',
                )
                && $request->hasHeader(
                    'X-Goog-FieldMask',
                    'places.id,places.addressComponents,places.location,places.types',
                )
                && ($data['textQuery'] ?? null) === 'Tulum Mexico'
                && ($data['regionCode'] ?? null) === 'MX'
                && ($data['pageSize'] ?? null) === 5;
        });
    }

    public function test_coordinates_are_only_used_as_location_bias_when_supplied(): void
    {
        Http::fake([
            GooglePlacesLocationResolver::ENDPOINT => Http::response([
                'places' => [[
                    'id' => 'ChIJ-test-tulum',
                    'types' => ['locality', 'political'],
                    'addressComponents' => [
                        [
                            'longText' => 'Tulum',
                            'types' => ['locality', 'political'],
                        ],
                        [
                            'longText' => 'Mexico',
                            'shortText' => 'MX',
                            'types' => ['country', 'political'],
                        ],
                    ],
                    'location' => [
                        'latitude' => 20.2114,
                        'longitude' => -87.4654,
                    ],
                ]],
            ], 200),
        ]);

        app(GooglePlacesLocationResolver::class)->handle(
            new PropertyLocationHints(
                'Tulum',
                null,
                20.2101,
                -87.4641,
            )
        );

        Http::assertSent(function (Request $request): bool {
            $data = $request->data();

            return data_get(
                $data,
                'locationBias.circle.center.latitude',
            ) === 20.2101
                && data_get(
                    $data,
                    'locationBias.circle.center.longitude',
                ) === -87.4641
                && data_get(
                    $data,
                    'locationBias.circle.radius',
                ) === 50000.0;
        });
    }

    public function test_non_mexico_candidate_is_rejected(): void
    {
        Http::fake([
            GooglePlacesLocationResolver::ENDPOINT => Http::response([
                'places' => [[
                    'id' => 'ChIJ-wrong-country',
                    'types' => ['locality', 'political'],
                    'addressComponents' => [
                        [
                            'longText' => 'Tulum',
                            'types' => ['locality', 'political'],
                        ],
                        [
                            'longText' => 'United States',
                            'shortText' => 'US',
                            'types' => ['country', 'political'],
                        ],
                    ],
                ]],
            ], 200),
        ]);

        $this->expectException(LocationResolutionFailed::class);
        $this->expectExceptionMessage('no_verified_match');

        app(GooglePlacesLocationResolver::class)->handle(
            new PropertyLocationHints('Tulum')
        );
    }

    public function test_business_in_city_is_not_accepted_as_destination(): void
    {
        Http::fake([
            GooglePlacesLocationResolver::ENDPOINT => Http::response([
                'places' => [[
                    'id' => 'restaurant-place-id',
                    'types' => ['restaurant', 'food', 'establishment'],
                    'addressComponents' => [
                        [
                            'longText' => 'Tulum',
                            'types' => ['locality', 'political'],
                        ],
                        [
                            'longText' => 'Mexico',
                            'shortText' => 'MX',
                            'types' => ['country', 'political'],
                        ],
                    ],
                ]],
            ], 200),
        ]);

        $this->expectException(LocationResolutionFailed::class);
        $this->expectExceptionMessage('no_verified_match');

        app(GooglePlacesLocationResolver::class)->handle(
            new PropertyLocationHints('Tulum')
        );
    }

    public function test_multiple_exact_mexico_geographies_are_rejected_as_ambiguous(): void
    {
        Http::fake([
            GooglePlacesLocationResolver::ENDPOINT => Http::response([
                'places' => [
                    [
                        'id' => 'place-victoria-a',
                        'types' => ['locality', 'political'],
                        'addressComponents' => [
                            [
                                'longText' => 'Victoria',
                                'types' => ['locality', 'political'],
                            ],
                            [
                                'longText' => 'Tamaulipas',
                                'types' => [
                                    'administrative_area_level_1',
                                    'political',
                                ],
                            ],
                            [
                                'longText' => 'Mexico',
                                'shortText' => 'MX',
                                'types' => ['country', 'political'],
                            ],
                        ],
                    ],
                    [
                        'id' => 'place-victoria-b',
                        'types' => ['locality', 'political'],
                        'addressComponents' => [
                            [
                                'longText' => 'Victoria',
                                'types' => ['locality', 'political'],
                            ],
                            [
                                'longText' => 'Guanajuato',
                                'types' => [
                                    'administrative_area_level_1',
                                    'political',
                                ],
                            ],
                            [
                                'longText' => 'Mexico',
                                'shortText' => 'MX',
                                'types' => ['country', 'political'],
                            ],
                        ],
                    ],
                ],
            ], 200),
        ]);

        $this->expectException(LocationResolutionFailed::class);
        $this->expectExceptionMessage('ambiguous_match');

        app(GooglePlacesLocationResolver::class)->handle(
            new PropertyLocationHints('Victoria')
        );
    }
    public function test_rate_limit_and_server_failure_are_deferred(): void
    {
        foreach ([429, 500] as $status) {
            Http::fake([
                GooglePlacesLocationResolver::ENDPOINT
                    => Http::response([], $status),
            ]);

            try {
                app(GooglePlacesLocationResolver::class)->handle(
                    new PropertyLocationHints('Tulum')
                );

                $this->fail(
                    "Expected HTTP {$status} to defer location resolution."
                );
            } catch (LocationResolutionDeferred $exception) {
                $this->assertContains(
                    $exception->reason,
                    [
                        'provider_rate_limited',
                        'provider_upstream_unavailable',
                    ],
                );
            }
        }
    }
}