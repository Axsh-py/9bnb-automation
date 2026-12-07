<?php

namespace Tests\Feature;

use App\Domain\PropertyIntelligence\IngestVerifiedProperty;
use App\Domain\PropertyIntelligence\LocationResolution\PropertyLocationHints;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvedPropertyLocation;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvePropertyLocation;
use App\Domain\PropertyIntelligence\PropertyIngestionConflict;
use App\Models\PropertyIngestionEvent;
use App\Models\PropertyLocationResolution;
use App\Models\PropertySnapshot;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

final class IngestVerifiedPropertyTest extends TestCase
{
    use UsesResearchTestSchema;

    public function test_verified_location_drives_destination_and_property_ingestion(): void
    {
        config([
            'property_ingestion.source_system' => '9bnb_main_website',
            'google_places.lock_store' => 'array',
        ]);

        $resolver = new class implements ResolvePropertyLocation {
            public int $calls = 0;

            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                $this->calls++;

                return new ResolvedPropertyLocation(
                    'google_places',
                    'place-tulum-verified',
                    $hints->city,
                    'Quintana Roo',
                    'MX',
                    20.2114,
                    -87.4654,
                );
            }
        };

        $this->app->instance(
            ResolvePropertyLocation::class,
            $resolver,
        );

        $result = app(IngestVerifiedProperty::class)->handle(
            [
                'city' => 'Tulum',
                'postal_code' => '77760',
            ],
            [
                'source_property_id' => 'listing-verified-1',
                'title' => 'Verified Tulum Villa',
                'source_updated_at' => '2026-09-11T11:00:00+00:00',
            ],
        );

        $expectedKey = 'mx/place/'.hash(
            'sha256',
            "google_places\0place-tulum-verified",
        );

        $this->assertSame('created', $result['status']);
        $this->assertSame(
            $expectedKey,
            $result['destination']->canonical_key,
        );
        $this->assertSame('Tulum', $result['snapshot']->city);
        $this->assertNull($result['snapshot']->region);
        $this->assertSame('Mexico', $result['snapshot']->country);
        $this->assertSame('MX', $result['snapshot']->country_code);
        $this->assertNull($result['snapshot']->latitude);
        $this->assertNull($result['snapshot']->longitude);
        $this->assertSame(1, $resolver->calls);

        $this->assertDatabaseHas(
            'property_location_resolutions',
            [
                'source_system' => '9bnb_main_website',
                'source_property_id' => 'listing-verified-1',
                'provider' => 'google_places',
                'external_place_id' => 'place-tulum-verified',
            ],
        );
    }

    public function test_exact_replay_reuses_location_and_ingestion_without_second_provider_call(): void
    {
        config([
            'property_ingestion.source_system' => '9bnb_main_website',
            'google_places.lock_store' => 'array',
        ]);

        $resolver = new class implements ResolvePropertyLocation {
            public int $calls = 0;

            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                $this->calls++;

                return new ResolvedPropertyLocation(
                    'google_places',
                    'place-replay',
                    $hints->city,
                    null,
                    'MX',
                );
            }
        };

        $this->app->instance(
            ResolvePropertyLocation::class,
            $resolver,
        );

        $service = app(IngestVerifiedProperty::class);

        $location = [
            'city' => 'Tulum',
        ];

        $property = [
            'source_property_id' => 'listing-replay-1',
            'title' => 'Replay Villa',
            'source_updated_at' => '2026-09-11T11:00:00+00:00',
        ];

        $first = $service->handle($location, $property);
        $second = $service->handle($location, $property);

        $this->assertSame('created', $first['status']);
        $this->assertSame('unchanged', $second['status']);
        $this->assertSame(1, $resolver->calls);

        $this->assertSame(
            1,
            PropertyLocationResolution::query()
                ->forSource(
                    '9bnb_main_website',
                    'listing-replay-1',
                )
                ->count(),
        );

        $this->assertSame(
            1,
            PropertyIngestionEvent::query()
                ->forSource(
                    '9bnb_main_website',
                    'listing-replay-1',
                )
                ->count(),
        );
    }

    public function test_stale_request_is_rejected_before_location_provider(): void
    {
        config([
            'property_ingestion.source_system' => '9bnb_main_website',
            'google_places.lock_store' => 'array',
        ]);

        $resolver = new class implements ResolvePropertyLocation {
            public int $calls = 0;

            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                $this->calls++;

                return new ResolvedPropertyLocation(
                    'google_places',
                    'place-'.$this->calls,
                    $hints->city,
                    null,
                    'MX',
                );
            }
        };

        $this->app->instance(
            ResolvePropertyLocation::class,
            $resolver,
        );

        $service = app(IngestVerifiedProperty::class);

        $service->handle(
            ['city' => 'Tulum'],
            [
                'source_property_id' => 'listing-stale-1',
                'title' => 'Current Villa',
                'source_updated_at' => '2026-09-11T11:00:00+00:00',
            ],
        );

        try {
            $service->handle(
                ['city' => 'Cancún'],
                [
                    'source_property_id' => 'listing-stale-1',
                    'title' => 'Old Villa',
                    'source_updated_at' => '2026-09-11T10:00:00+00:00',
                ],
            );

            $this->fail(
                'Expected stale property request to be rejected.'
            );
        } catch (PropertyIngestionConflict $exception) {
            $this->assertSame(
                'Stale property source version.',
                $exception->getMessage(),
            );
        }

        $this->assertSame(1, $resolver->calls);

        $this->assertSame(
            1,
            PropertyLocationResolution::query()
                ->forSource(
                    '9bnb_main_website',
                    'listing-stale-1',
                )
                ->count(),
        );

        $this->assertSame(
            1,
            PropertySnapshot::query()
                ->forSource(
                    '9bnb_main_website',
                    'listing-stale-1',
                )
                ->count(),
        );
    }

    public function test_coordinates_only_persist_through_location_hints_path(): void
    {
        config([
            'property_ingestion.source_system' => '9bnb_main_website',
            'google_places.lock_store' => 'array',
        ]);

        $resolver = new class implements ResolvePropertyLocation {
            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                return new ResolvedPropertyLocation(
                    'google_places',
                    'place-coordinate-test',
                    $hints->city,
                    null,
                    'MX',
                );
            }
        };

        $this->app->instance(
            ResolvePropertyLocation::class,
            $resolver,
        );

        $result = app(IngestVerifiedProperty::class)->handle(
            [
                'city' => 'Tulum',
            ],
            [
                'source_property_id' => 'listing-coordinate-1',
                'title' => 'Private Location Villa',
                'latitude' => 20.1234567,
                'longitude' => -87.1234567,
                'source_updated_at' => '2026-09-11T11:00:00+00:00',
            ],
        );

        $this->assertNull($result['snapshot']->latitude);
        $this->assertNull($result['snapshot']->longitude);
    }
}