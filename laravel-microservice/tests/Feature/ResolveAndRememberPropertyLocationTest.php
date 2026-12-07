<?php

namespace Tests\Feature;

use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionFailed;
use App\Domain\PropertyIntelligence\LocationResolution\PropertyLocationHints;
use App\Domain\PropertyIntelligence\LocationResolution\ResolveAndRememberPropertyLocation;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvedPropertyLocation;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvePropertyLocation;
use App\Domain\PropertyIntelligence\PropertyIngestionConflict;
use App\Models\PropertyLocationResolution;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

final class ResolveAndRememberPropertyLocationTest extends TestCase
{
    use UsesResearchTestSchema {
        setUp as private setUpResearchSchema;
    }

    protected function setUp(): void
    {
        $this->setUpResearchSchema();

        config([
            'property_ingestion.source_system' => '9bnb_main_website',
            'google_places.lock_store' => 'array',
            'google_places.lock_seconds' => 60,
        ]);
    }

    public function test_first_resolution_calls_provider_and_is_remembered(): void
    {
        $resolver = new class implements ResolvePropertyLocation
        {
            public int $calls = 0;

            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                $this->calls++;

                return new ResolvedPropertyLocation(
                    'google_places',
                    'place-tulum',
                    'Tulum',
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

        $result = app(ResolveAndRememberPropertyLocation::class)
            ->handle(
                'listing-1',
                '2026-09-11T10:00:00+00:00',
                new PropertyLocationHints('Tulum'),
            );

        $this->assertSame(1, $resolver->calls);
        $this->assertSame(
            'place-tulum',
            $result->externalPlaceId,
        );
        $this->assertSame(
            1,
            PropertyLocationResolution::count(),
        );
    }

    public function test_exact_source_version_reuses_resolution_without_provider_call(): void
    {
        $resolver = new class implements ResolvePropertyLocation
        {
            public int $calls = 0;

            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                $this->calls++;

                return new ResolvedPropertyLocation(
                    'google_places',
                    'unexpected-provider-call',
                    'Tulum',
                    null,
                    'MX',
                );
            }
        };

        $this->app->instance(
            ResolvePropertyLocation::class,
            $resolver,
        );

        $service = app(ResolveAndRememberPropertyLocation::class);

        $service->handle(
            'listing-1',
            '2026-09-11T10:00:00+00:00',
            new PropertyLocationHints('Tulum'),
        );

        $this->assertSame(1, $resolver->calls);

        $service->handle(
            'listing-1',
            '2026-09-11T10:00:00+00:00',
            new PropertyLocationHints('Tulum'),
        );

        $this->assertSame(1, $resolver->calls);
        $this->assertSame(
            1,
            PropertyLocationResolution::count(),
        );
    }

    public function test_newer_version_with_same_location_reuses_place_id_without_provider_call(): void
    {
        $resolver = new class implements ResolvePropertyLocation
        {
            public int $calls = 0;

            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                $this->calls++;

                return new ResolvedPropertyLocation(
                    'google_places',
                    'stable-place-id',
                    'Cancun',
                    null,
                    'MX',
                );
            }
        };

        $this->app->instance(
            ResolvePropertyLocation::class,
            $resolver,
        );

        $service = app(ResolveAndRememberPropertyLocation::class);

        $service->handle(
            'listing-2',
            '2026-09-11T10:00:00+00:00',
            new PropertyLocationHints('CancÃƒÂºn'),
        );

        $result = $service->handle(
            'listing-2',
            '2026-09-11T11:00:00+00:00',
            new PropertyLocationHints('CancÃƒÂºn'),
        );

        $this->assertSame(1, $resolver->calls);
        $this->assertSame(
            'stable-place-id',
            $result->externalPlaceId,
        );
        $this->assertSame(
            2,
            PropertyLocationResolution::count(),
        );
    }

    public function test_changed_location_hints_require_new_provider_resolution(): void
    {
        $resolver = new class implements ResolvePropertyLocation
        {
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

        $service = app(ResolveAndRememberPropertyLocation::class);

        $service->handle(
            'listing-3',
            '2026-09-11T10:00:00+00:00',
            new PropertyLocationHints('Tulum'),
        );

        $service->handle(
            'listing-3',
            '2026-09-11T11:00:00+00:00',
            new PropertyLocationHints(
                'Tulum',
                '77760',
            ),
        );

        $this->assertSame(2, $resolver->calls);
        $this->assertSame(
            2,
            PropertyLocationResolution::count(),
        );
    }

    public function test_same_source_version_with_changed_location_is_rejected_without_second_provider_call(): void
    {
        $resolver = new class implements ResolvePropertyLocation
        {
            public int $calls = 0;

            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                $this->calls++;

                return new ResolvedPropertyLocation(
                    'google_places',
                    'original-place',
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

        $service = app(ResolveAndRememberPropertyLocation::class);

        $service->handle(
            'listing-4',
            '2026-09-11T10:00:00+00:00',
            new PropertyLocationHints('Tulum'),
        );

        try {
            $service->handle(
                'listing-4',
                '2026-09-11T10:00:00+00:00',
                new PropertyLocationHints(
                    'Tulum',
                    '77760',
                ),
            );

            $this->fail(
                'Expected conflicting source location to be rejected.'
            );
        } catch (LocationResolutionFailed $exception) {
            $this->assertSame(
                'conflicting_source_location',
                $exception->reason,
            );
        }

        $this->assertSame(1, $resolver->calls);
        $this->assertSame(
            1,
            PropertyLocationResolution::count(),
        );
    }

    public function test_older_source_version_is_rejected_before_provider_call(): void
    {
        $resolver = new class implements ResolvePropertyLocation
        {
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

        $service = app(ResolveAndRememberPropertyLocation::class);

        // Newer observation resolves first.
        $service->handle(
            'listing-watermark',
            '2026-09-11T11:00:00+00:00',
            new PropertyLocationHints('Tulum'),
        );

        try {
            // Older observation must not reach the provider.
            $service->handle(
                'listing-watermark',
                '2026-09-11T10:00:00+00:00',
                new PropertyLocationHints('Cancún'),
            );

            $this->fail(
                'Expected older source version to be rejected.'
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
                    'listing-watermark',
                )
                ->count(),
        );
    }
}
