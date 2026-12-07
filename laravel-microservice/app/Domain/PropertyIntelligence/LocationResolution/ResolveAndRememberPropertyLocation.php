<?php

namespace App\Domain\PropertyIntelligence\LocationResolution;

use App\Domain\PropertyIntelligence\PropertyIngestionConflict;
use App\Models\PropertyLocationResolution;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Str;
use InvalidArgumentException;
use Throwable;

final class ResolveAndRememberPropertyLocation
{
    public function __construct(
        private ResolvePropertyLocation $resolver,
    ) {}

    public function handle(
        string $sourcePropertyId,
        string $sourceUpdatedAt,
        PropertyLocationHints $hints,
    ): ResolvedPropertyLocation {
        $sourceSystem = trim(
            (string) config('property_ingestion.source_system', '')
        );

        $sourcePropertyId = trim($sourcePropertyId);

        if ($sourceSystem === '' || mb_strlen($sourceSystem) > 100) {
            throw new InvalidArgumentException(
                'Configured property source system is invalid.'
            );
        }

        if (
            $sourcePropertyId === ''
            || mb_strlen($sourcePropertyId) > 191
        ) {
            throw new InvalidArgumentException(
                'Property source identifier is invalid.'
            );
        }

        try {
            $sourceUpdatedAt = CarbonImmutable::parse($sourceUpdatedAt);
        } catch (Throwable) {
            throw new InvalidArgumentException(
                'Property source version is invalid.'
            );
        }

        $locationHash = $this->sourceLocationHash($hints);

        $exact = $this->exactResolution(
            $sourceSystem,
            $sourcePropertyId,
            $sourceUpdatedAt,
        );

        if ($exact !== null) {
            return $this->reuseExact(
                $exact,
                $locationHash,
                $hints,
            );
        }

        $this->assertNotOlderThanResolutionWatermark(
            $sourceSystem,
            $sourcePropertyId,
            $sourceUpdatedAt,
        );

        $reusable = $this->reusableResolution(
            $sourceSystem,
            $sourcePropertyId,
            $locationHash,
        );

        if ($reusable !== null) {
            return $this->rememberReuse(
                $sourceSystem,
                $sourcePropertyId,
                $sourceUpdatedAt,
                $locationHash,
                $reusable,
                $hints,
            );
        }

        $lockStore = trim(
            (string) config('google_places.lock_store', 'redis')
        );

        if ($lockStore === '') {
            throw new LocationResolutionFailed(
                'resolution_lock_configuration'
            );
        }

        $lockSeconds = max(
            35,
            min(
                300,
                (int) config('google_places.lock_seconds', 60)
            )
        );

        $lockKey = 'property-location-resolution:'.
            hash(
                'sha256',
                $sourceSystem."\0".$sourcePropertyId,
            );

        try {
            $lock = Cache::store($lockStore)->lock(
                $lockKey,
                $lockSeconds,
            );

            if (! $lock->get()) {
                throw new LocationResolutionDeferred(
                    'resolution_lock_busy',
                    30,
                );
            }
        } catch (LocationResolutionDeferred $exception) {
            throw $exception;
        } catch (Throwable) {
            throw new LocationResolutionDeferred(
                'resolution_lock_unavailable',
                60,
            );
        }

        try {
            /*
             * Double-check after acquiring the distributed lock. Another
             * worker may have completed resolution while this request waited.
             */
            $exact = $this->exactResolution(
                $sourceSystem,
                $sourcePropertyId,
                $sourceUpdatedAt,
            );

            if ($exact !== null) {
                return $this->reuseExact(
                    $exact,
                    $locationHash,
                    $hints,
                );
            }

            $this->assertNotOlderThanResolutionWatermark(
                $sourceSystem,
                $sourcePropertyId,
                $sourceUpdatedAt,
            );

            $reusable = $this->reusableResolution(
                $sourceSystem,
                $sourcePropertyId,
                $locationHash,
            );

            if ($reusable !== null) {
                return $this->rememberReuse(
                    $sourceSystem,
                    $sourcePropertyId,
                    $sourceUpdatedAt,
                    $locationHash,
                    $reusable,
                    $hints,
                );
            }

            /*
             * External provider call occurs while holding only a Redis lock.
             * There is deliberately no database transaction around this call.
             */
            $resolved = $this->resolver->handle($hints);

            $provider = mb_strtolower(trim($resolved->provider));

            if (
                $provider === ''
                || ! preg_match(
                    '/^[a-z0-9_.-]{1,50}$/D',
                    $provider,
                )
            ) {
                throw new LocationResolutionFailed(
                    'invalid_resolved_provider'
                );
            }

            try {
                PropertyLocationResolution::query()->create([
                    'source_system' => $sourceSystem,
                    'source_property_id' => $sourcePropertyId,
                    'source_updated_at' => $sourceUpdatedAt,
                    'source_location_hash' => $locationHash,
                    'provider' => $provider,
                    'external_place_id' => $resolved->externalPlaceId,
                    'resolver_version' => $this->resolverVersion(),
                ]);
            } catch (QueryException) {
                /*
                 * Database uniqueness is the final concurrency fence.
                 * If another worker won the insert race, reuse that exact
                 * immutable record rather than issuing another provider call.
                 */
                $winner = $this->exactResolution(
                    $sourceSystem,
                    $sourcePropertyId,
                    $sourceUpdatedAt,
                );

                if ($winner === null) {
                    throw new LocationResolutionDeferred(
                        'resolution_persistence_failed',
                        60,
                    );
                }

                return $this->reuseExact(
                    $winner,
                    $locationHash,
                    $hints,
                );
            }

            return $resolved;
        } finally {
            try {
                $lock->release();
            } catch (Throwable) {
                // Lock TTL remains the final safety boundary.
            }
        }
    }

    private function exactResolution(
        string $sourceSystem,
        string $sourcePropertyId,
        CarbonImmutable $sourceUpdatedAt,
    ): ?PropertyLocationResolution {
        return PropertyLocationResolution::query()
            ->forSource($sourceSystem, $sourcePropertyId)
            ->where('source_updated_at', $sourceUpdatedAt)
            ->first();
    }

    private function assertNotOlderThanResolutionWatermark(
        string $sourceSystem,
        string $sourcePropertyId,
        CarbonImmutable $sourceUpdatedAt,
    ): void {
        $latest = PropertyLocationResolution::query()
            ->forSource($sourceSystem, $sourcePropertyId)
            ->orderByDesc('source_updated_at')
            ->orderByDesc('id')
            ->first();

        if (
            $latest !== null
            && $sourceUpdatedAt->lessThan($latest->source_updated_at)
        ) {
            throw new PropertyIngestionConflict(
                'Stale property source version.'
            );
        }
    }

    private function reusableResolution(
        string $sourceSystem,
        string $sourcePropertyId,
        string $locationHash,
    ): ?PropertyLocationResolution {
        return PropertyLocationResolution::query()
            ->forSource($sourceSystem, $sourcePropertyId)
            ->where('source_location_hash', $locationHash)
            ->where('resolver_version', $this->resolverVersion())
            ->orderByDesc('source_updated_at')
            ->orderByDesc('id')
            ->first();
    }

    private function reuseExact(
        PropertyLocationResolution $resolution,
        string $locationHash,
        PropertyLocationHints $hints,
    ): ResolvedPropertyLocation {
        if (
            ! hash_equals(
                strtolower($resolution->source_location_hash),
                strtolower($locationHash),
            )
        ) {
            throw new LocationResolutionFailed(
                'conflicting_source_location'
            );
        }

        return $this->fromStoredResolution(
            $resolution,
            $hints,
        );
    }

    private function rememberReuse(
        string $sourceSystem,
        string $sourcePropertyId,
        CarbonImmutable $sourceUpdatedAt,
        string $locationHash,
        PropertyLocationResolution $reusable,
        PropertyLocationHints $hints,
    ): ResolvedPropertyLocation {
        try {
            PropertyLocationResolution::query()->create([
                'source_system' => $sourceSystem,
                'source_property_id' => $sourcePropertyId,
                'source_updated_at' => $sourceUpdatedAt,
                'source_location_hash' => $locationHash,
                'provider' => $reusable->provider,
                'external_place_id' => $reusable->external_place_id,
                'resolver_version' => $this->resolverVersion(),
            ]);
        } catch (QueryException) {
            $exact = $this->exactResolution(
                $sourceSystem,
                $sourcePropertyId,
                $sourceUpdatedAt,
            );

            if ($exact === null) {
                throw new LocationResolutionDeferred(
                    'resolution_persistence_failed',
                    60,
                );
            }

            return $this->reuseExact(
                $exact,
                $locationHash,
                $hints,
            );
        }

        return $this->fromStoredResolution(
            $reusable,
            $hints,
        );
    }

    private function fromStoredResolution(
        PropertyLocationResolution $resolution,
        PropertyLocationHints $hints,
    ): ResolvedPropertyLocation {
        return new ResolvedPropertyLocation(
            provider: $resolution->provider,
            externalPlaceId: $resolution->external_place_id,
            city: $hints->city,
            region: null,
            countryCode: 'MX',
            latitude: null,
            longitude: null,
        );
    }

    private function sourceLocationHash(
        PropertyLocationHints $hints,
    ): string {
        $normalizeCity = preg_replace(
            '/\s+/u',
            ' ',
            mb_strtolower(Str::ascii(trim($hints->city))),
        ) ?? '';

        $canonical = [
            'city' => $normalizeCity,
            'postal_code' => $hints->postalCode,
            'country_code' => 'MX',
            'latitude' => $hints->latitude === null
                ? null
                : number_format(
                    $hints->latitude,
                    7,
                    '.',
                    '',
                ),
            'longitude' => $hints->longitude === null
                ? null
                : number_format(
                    $hints->longitude,
                    7,
                    '.',
                    '',
                ),
        ];

        if ($hints->sourceFingerprint !== null) {
            $canonical['source_fingerprint'] = $hints->sourceFingerprint;
            $canonical['source_scope'] = $hints->sourceScope;
            $canonical['source_locality'] = $hints->sourceLocality;
            $canonical['source_region'] = $hints->sourceRegion;
        }

        return hash(
            'sha256',
            json_encode(
                $canonical,
                JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE,
            ),
        );
    }

    private function resolverVersion(): string
    {
        $resolver = trim((string) config(
            'property_ingestion.location_resolver',
            'google_places'
        ));

        $version = trim((string) config(
            "property_ingestion.location_resolver_versions.{$resolver}",
            ''
        ));

        if (
            $version === ''
            || ! preg_match('/^[a-zA-Z0-9_.-]{1,64}$/D', $version)
        ) {
            throw new LocationResolutionFailed(
                'resolution_version_configuration'
            );
        }

        return $version;
    }
}
