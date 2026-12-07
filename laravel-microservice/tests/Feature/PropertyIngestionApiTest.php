<?php

namespace Tests\Feature;

use App\Domain\PropertyIntelligence\IngestProperty;
use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionDeferred;
use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionFailed;
use App\Domain\PropertyIntelligence\LocationResolution\PropertyLocationHints;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvedPropertyLocation;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvePropertyLocation;
use App\Domain\PropertyIntelligence\PropertyIngestionConflict;
use App\Models\Destination;
use App\Models\DestinationResearchState;
use App\Models\PropertyIngestionEvent;
use App\Models\PropertyLocationResolution;
use App\Models\PropertySnapshot;
use Illuminate\Database\QueryException;
use Illuminate\Support\Str;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

final class PropertyIngestionApiTest extends TestCase
{
    use UsesResearchTestSchema;

    private function enableIngestion(): void
    {
        config([
            'property_ingestion.enabled' => true,
            'property_ingestion.token' => 'ingestion-test-secret',
            'property_ingestion.source_system' => '9bnb_main_website',
            'property_ingestion.max_body_bytes' => 1048576,
            'google_places.lock_store' => 'array',
        ]);
    }

    private function headers(
        string $token = 'ingestion-test-secret',
    ): array {
        return [
            'Authorization' => 'Bearer '.$token,
        ];
    }

    private function payload(
        string $updatedAt = '2026-09-09T13:00:00+00:00',
        string $title = 'Casa Tulum',
    ): array {
        return [
            'location' => [
                'city' => 'Tulum',
                'postal_code' => '77760',
            ],
            'property' => [
                'source_property_id' => 'mx-website-1',
                'source_property_slug' => 'casa-tulum',
                'source_property_url' => 'https://9bnb.example/properties/casa-tulum',
                'title' => $title,
                'description' => 'Source-backed property description.',
                'property_type' => 'villa',
                'listing_type' => 'short_term_rental',
                'property_status' => 'published',
                'bedrooms' => 3,
                'bathrooms' => 2.5,
                'guest_capacity' => 6,
                'currency' => 'USD',
                'nightly_price' => 250,
                'amenities' => ['Pool', 'Wi-Fi'],
                'features' => ['Private terrace'],
                'images' => [],
                'source_updated_at' => $updatedAt,
            ],
        ];
    }

    private function placeIdForCity(string $city): string
    {
        return 'place-'.sha1(
            mb_strtolower(trim($city))
        );
    }

    private function canonicalKeyForCity(string $city): string
    {
        return 'mx/place/'.hash(
            'sha256',
            "google_places\0".$this->placeIdForCity($city),
        );
    }

    private function sourceLocationFingerprint(
        string $city,
        string $scope = 'city',
        ?string $locality = null,
        ?string $region = null,
    ): string {
        $key = static fn (?string $value): ?string => $value === null
            ? null
            : mb_strtolower(Str::ascii(trim($value)));

        return hash(
            'sha256',
            json_encode(
                [
                    'scope' => $scope,
                    'country_code' => 'mx',
                    'country_name' => 'mexico',
                    'region' => $key($region),
                    'city' => $key($city),
                    'locality' => $key($locality),
                ],
                JSON_THROW_ON_ERROR
                    | JSON_UNESCAPED_UNICODE
                    | JSON_UNESCAPED_SLASHES,
            )
        );
    }

    private function fakeResolver(
        ?string $providerRegion = null,
    ): object {
        $resolver = new class($providerRegion) implements ResolvePropertyLocation
        {
            public int $calls = 0;

            public function __construct(
                private readonly ?string $providerRegion,
            ) {}

            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                $this->calls++;

                return new ResolvedPropertyLocation(
                    'google_places',
                    'place-'.sha1(
                        mb_strtolower(trim($hints->city))
                    ),
                    $hints->city,
                    $this->providerRegion,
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

        return $resolver;
    }

    public function test_first_party_source_location_ingests_with_google_disabled(): void
    {
        $this->enableIngestion();

        config([
            'property_ingestion.location_resolver' => '9bnb_source',
            'google_places.enabled' => false,
        ]);

        $payload = $this->payload();
        $payload['location']['source_fingerprint'] =
            $this->sourceLocationFingerprint('Tulum');
        $payload['location']['source_scope'] = 'city';

        $this->postJson(
            '/api/v1/property-snapshots',
            $payload,
            $this->headers(),
        )
            ->assertStatus(201)
            ->assertJsonPath(
                'data.ingestion_status',
                'created',
            );

        $resolution = PropertyLocationResolution::query()->sole();

        $this->assertSame(
            '9bnb_source',
            $resolution->provider,
        );
        $this->assertSame(
            '9bnb-source-city-v1',
            $resolution->resolver_version,
        );
        $this->assertStringStartsWith(
            'city:',
            $resolution->external_place_id,
        );

        $destination = Destination::query()->sole();

        $this->assertSame(
            'mx/place/'.hash(
                'sha256',
                "9bnb_source\0".$resolution->external_place_id,
            ),
            $destination->canonical_key,
        );

        $this->assertSame(1, PropertySnapshot::count());
    }

    public function test_endpoint_is_fail_closed_when_disabled(): void
    {
        config([
            'property_ingestion.enabled' => false,
            'property_ingestion.token' => 'ingestion-test-secret',
        ]);

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers(),
        )->assertStatus(503);

        $this->assertSame(0, Destination::count());
        $this->assertSame(0, PropertySnapshot::count());
        $this->assertSame(0, PropertyIngestionEvent::count());
    }

    public function test_endpoint_requires_the_server_configured_bearer_token(): void
    {
        $this->enableIngestion();

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers('wrong-secret'),
        )->assertStatus(401);

        $this->assertSame(0, Destination::count());
        $this->assertSame(0, PropertySnapshot::count());
        $this->assertSame(0, PropertyIngestionEvent::count());
    }

    public function test_first_ingestion_uses_server_verified_destination_identity(): void
    {
        $this->enableIngestion();
        $this->fakeResolver('Quintana Roo');

        $response = $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers(),
        )
            ->assertStatus(201)
            ->assertJsonPath(
                'data.ingestion_status',
                'created',
            )
            ->assertJsonPath(
                'data.destination.canonical_key',
                $this->canonicalKeyForCity('Tulum'),
            )
            ->assertJsonPath(
                'data.destination.status',
                'active',
            )
            ->assertJsonPath(
                'data.property_snapshot.source_system',
                '9bnb_main_website',
            )
            ->assertJsonPath(
                'data.property_snapshot.source_property_id',
                'mx-website-1',
            )
            ->assertJsonPath(
                'data.property_snapshot.is_current',
                true,
            )
            ->assertJsonPath(
                'data.destination_research.status',
                'pending',
            );

        $this->assertNotNull(
            $response->json('data.destination.public_id')
        );

        $this->assertNotNull(
            $response->json('data.property_snapshot.public_id')
        );

        $this->assertSame(1, Destination::count());
        $this->assertSame(1, DestinationResearchState::count());
        $this->assertSame(1, PropertySnapshot::count());
        $this->assertSame(
            1,
            PropertySnapshot::current()->count(),
        );
        $this->assertSame(1, PropertyIngestionEvent::count());
        $this->assertSame(
            1,
            PropertyLocationResolution::count(),
        );

        $snapshot = PropertySnapshot::current()->sole();
        $event = PropertyIngestionEvent::sole();

        $this->assertSame('Mexico', $snapshot->country);
        $this->assertSame('MX', $snapshot->country_code);
        $this->assertSame('Tulum', $snapshot->city);

        // Provider region is deliberately transient.
        $this->assertNull($snapshot->region);

        $this->assertSame(
            '9bnb_main_website',
            $snapshot->raw_source_payload['source_system'],
        );

        $this->assertSame(
            $snapshot->id,
            $event->property_snapshot_id,
        );

        $this->assertSame(
            'created',
            $event->ingestion_outcome,
        );
    }

    public function test_provider_region_and_coordinates_are_not_invented_into_destination(): void
    {
        $this->enableIngestion();
        $this->fakeResolver('Querétaro');

        $payload = $this->payload();
        $payload['location'] = [
            'city' => 'Amealco',
        ];
        $payload['property']['source_property_id'] =
            'mx-website-amealco';

        $this->postJson(
            '/api/v1/property-snapshots',
            $payload,
            $this->headers(),
        )
            ->assertStatus(201)
            ->assertJsonPath(
                'data.destination.canonical_key',
                $this->canonicalKeyForCity('Amealco'),
            );

        $destination = Destination::sole();
        $snapshot = PropertySnapshot::current()->sole();

        $this->assertSame('Amealco', $destination->city);
        $this->assertNull($destination->region);
        $this->assertNull($destination->latitude);
        $this->assertNull($destination->longitude);

        $this->assertSame('Amealco', $snapshot->city);
        $this->assertNull($snapshot->region);
        $this->assertSame('Mexico', $snapshot->country);
        $this->assertSame('MX', $snapshot->country_code);
    }

    public function test_exact_same_source_version_replay_is_idempotent(): void
    {
        $this->enableIngestion();
        $resolver = $this->fakeResolver();

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers(),
        )->assertStatus(201);

        $stateId = DestinationResearchState::sole()->id;
        $snapshotId = PropertySnapshot::current()->sole()->id;
        $eventId = PropertyIngestionEvent::sole()->id;
        $resolutionId = PropertyLocationResolution::sole()->id;

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers(),
        )
            ->assertStatus(200)
            ->assertJsonPath(
                'data.ingestion_status',
                'unchanged',
            );

        $this->assertSame(1, $resolver->calls);
        $this->assertSame(1, Destination::count());
        $this->assertSame(1, DestinationResearchState::count());

        $this->assertSame(
            $stateId,
            DestinationResearchState::sole()->id,
        );

        $this->assertSame(1, PropertySnapshot::count());

        $this->assertSame(
            $snapshotId,
            PropertySnapshot::current()->sole()->id,
        );

        $this->assertSame(1, PropertyIngestionEvent::count());
        $this->assertSame(
            $eventId,
            PropertyIngestionEvent::sole()->id,
        );

        $this->assertSame(
            $resolutionId,
            PropertyLocationResolution::sole()->id,
        );
    }

    public function test_newer_same_business_content_advances_event_watermark_without_second_provider_call(): void
    {
        $this->enableIngestion();
        $resolver = $this->fakeResolver();

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers(),
        )->assertStatus(201);

        $response = $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(
                '2026-09-09T14:00:00+00:00'
            ),
            $this->headers(),
        )->assertStatus(200);

        $this->assertContains(
            $response->json('data.ingestion_status'),
            ['unchanged', 'updated'],
        );

        $this->assertSame(1, $resolver->calls);

        $this->assertSame(
            1,
            PropertySnapshot::current()->count(),
        );

        $this->assertSame(2, PropertyIngestionEvent::count());
        $this->assertSame(
            2,
            PropertyLocationResolution::count(),
        );

        $this->assertSame(
            '2026-09-09T14:00:00+00:00',
            PropertyIngestionEvent::query()
                ->orderByDesc('source_updated_at')
                ->firstOrFail()
                ->source_updated_at
                ->toIso8601String(),
        );

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(
                '2026-09-09T13:30:00+00:00',
                'Stale changed title',
            ),
            $this->headers(),
        )
            ->assertStatus(409)
            ->assertJsonPath(
                'message',
                'Stale property source version.',
            );

        $this->assertSame(1, $resolver->calls);
        $this->assertSame(1, PropertySnapshot::count());
        $this->assertSame(2, PropertyIngestionEvent::count());
        $this->assertSame(
            2,
            PropertyLocationResolution::count(),
        );
    }

    public function test_newer_changed_source_version_rotates_snapshot_without_multiplying_destination_state(): void
    {
        $this->enableIngestion();
        $resolver = $this->fakeResolver();

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers(),
        )->assertStatus(201);

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(
                '2026-09-09T14:00:00+00:00',
                'Casa Tulum Renovada',
            ),
            $this->headers(),
        )
            ->assertStatus(200)
            ->assertJsonPath(
                'data.ingestion_status',
                'updated',
            );

        $this->assertSame(1, $resolver->calls);
        $this->assertSame(1, Destination::count());
        $this->assertSame(1, DestinationResearchState::count());
        $this->assertSame(2, PropertySnapshot::count());

        $this->assertSame(
            1,
            PropertySnapshot::current()->count(),
        );

        $this->assertSame(2, PropertyIngestionEvent::count());

        $this->assertSame(
            'Casa Tulum Renovada',
            PropertySnapshot::current()->sole()->title,
        );

        $this->assertSame(
            'updated',
            PropertyIngestionEvent::query()
                ->orderByDesc('id')
                ->firstOrFail()
                ->ingestion_outcome,
        );
    }

    public function test_newer_unlisted_source_version_becomes_current_and_preserves_history(): void
    {
        $this->enableIngestion();
        $resolver = $this->fakeResolver();

        $listed = $this->payload(
            '2026-09-09T13:00:00+00:00',
            'Casa Tulum',
        );
        $listed['property']['property_status'] = 'listed';

        $this->postJson(
            '/api/v1/property-snapshots',
            $listed,
            $this->headers(),
        )->assertStatus(201);

        $unlisted = $this->payload(
            '2026-09-09T14:00:00+00:00',
            'Casa Tulum',
        );
        $unlisted['property']['property_status'] = 'unlisted';

        $this->postJson(
            '/api/v1/property-snapshots',
            $unlisted,
            $this->headers(),
        )
            ->assertStatus(200)
            ->assertJsonPath(
                'data.ingestion_status',
                'updated',
            );

        $this->assertSame(1, $resolver->calls);
        $this->assertSame(2, PropertySnapshot::count());

        $this->assertSame(
            1,
            PropertySnapshot::current()->count(),
        );

        $this->assertSame(
            'unlisted',
            PropertySnapshot::current()->sole()->property_status,
        );

        $this->assertSame(
            1,
            PropertySnapshot::query()
                ->where('property_status', 'listed')
                ->where('is_current', false)
                ->count(),
        );
    }

    public function test_same_source_version_with_different_payload_is_rejected(): void
    {
        $this->enableIngestion();
        $resolver = $this->fakeResolver();

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers(),
        )->assertStatus(201);

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(
                '2026-09-09T13:00:00+00:00',
                'Conflicting same-version title',
            ),
            $this->headers(),
        )
            ->assertStatus(409)
            ->assertJsonPath(
                'message',
                'Conflicting payload for an existing property source version.',
            );

        $this->assertSame(1, $resolver->calls);
        $this->assertSame(1, PropertySnapshot::count());
        $this->assertSame(1, PropertyIngestionEvent::count());
    }

    public function test_public_contract_rejects_caller_owned_destination_identity(): void
    {
        $this->enableIngestion();

        $payload = $this->payload();
        $payload['destination'] = [
            'canonical_key' => 'mx/fake/tulum',
        ];

        $this->postJson(
            '/api/v1/property-snapshots',
            $payload,
            $this->headers(),
        )->assertStatus(422);

        $this->assertSame(0, Destination::count());
        $this->assertSame(0, PropertySnapshot::count());
        $this->assertSame(0, PropertyIngestionEvent::count());
        $this->assertSame(
            0,
            PropertyLocationResolution::count(),
        );
    }

    public function test_low_level_destination_identity_conflict_remains_rejected_atomically(): void
    {
        $this->enableIngestion();

        $ingest = app(IngestProperty::class);

        $destination = [
            'canonical_key' => 'mx/test/tulum',
            'name' => 'Tulum',
            'slug' => 'tulum',
            'location_type' => 'city',
            'city' => 'Tulum',
            'region' => null,
            'country' => 'Mexico',
            'country_code' => 'MX',
            'timezone' => null,
            'latitude' => null,
            'longitude' => null,
        ];

        $ingest->handle(
            $destination,
            [
                'source_property_id' => 'low-level-identity-1',
                'title' => 'Original',
                'source_updated_at' => '2026-09-09T13:00:00+00:00',
            ],
        );

        $conflict = $destination;
        $conflict['name'] = 'Different Place';

        try {
            $ingest->handle(
                $conflict,
                [
                    'source_property_id' => 'low-level-identity-1',
                    'title' => 'Updated',
                    'source_updated_at' => '2026-09-09T14:00:00+00:00',
                ],
            );

            $this->fail(
                'Expected canonical destination identity conflict.'
            );
        } catch (PropertyIngestionConflict $exception) {
            $this->assertStringContainsString(
                'Destination name conflicts with canonical identity.',
                $exception->getMessage(),
            );
        }

        $this->assertSame(1, Destination::count());
        $this->assertSame('Tulum', Destination::sole()->name);
        $this->assertSame(1, PropertySnapshot::count());
        $this->assertSame(1, PropertyIngestionEvent::count());
    }

    public function test_contract_rejects_caller_supplied_geography_and_source_system(): void
    {
        $this->enableIngestion();

        $outsideContract = $this->payload();
        $outsideContract['location']['country_code'] = 'US';

        $this->postJson(
            '/api/v1/property-snapshots',
            $outsideContract,
            $this->headers(),
        )->assertStatus(422);

        $spoofedSource = $this->payload();
        $spoofedSource['property']['source_system'] = 'spoofed';

        $this->postJson(
            '/api/v1/property-snapshots',
            $spoofedSource,
            $this->headers(),
        )->assertStatus(422);

        $spoofedPropertyGeography = $this->payload();
        $spoofedPropertyGeography['property']['region'] =
            'Caller Controlled Region';

        $this->postJson(
            '/api/v1/property-snapshots',
            $spoofedPropertyGeography,
            $this->headers(),
        )->assertStatus(422);

        $this->assertSame(0, Destination::count());
        $this->assertSame(0, PropertySnapshot::count());
        $this->assertSame(0, PropertyIngestionEvent::count());
    }

    public function test_exact_coordinates_are_accepted_only_through_location_contract(): void
    {
        $this->enableIngestion();
        $this->fakeResolver();

        $payload = $this->payload();
        $payload['location']['latitude'] = 20.2101;
        $payload['location']['longitude'] = -87.4641;

        $this->postJson(
            '/api/v1/property-snapshots',
            $payload,
            $this->headers(),
        )->assertStatus(201);

        $snapshot = PropertySnapshot::current()->sole();
        $destination = Destination::sole();

        $this->assertEqualsWithDelta(
            20.2101,
            (float) $snapshot->latitude,
            0.0000001,
        );

        $this->assertEqualsWithDelta(
            -87.4641,
            (float) $snapshot->longitude,
            0.0000001,
        );

        // Destination does not persist provider-returned coordinates.
        $this->assertNull($destination->latitude);
        $this->assertNull($destination->longitude);
    }

    public function test_transient_location_resolution_failure_returns_retryable_503(): void
    {
        $this->enableIngestion();

        $resolver = new class implements ResolvePropertyLocation
        {
            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                throw new LocationResolutionDeferred(
                    'provider_unavailable',
                    45,
                );
            }
        };

        $this->app->instance(
            ResolvePropertyLocation::class,
            $resolver,
        );

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers(),
        )
            ->assertStatus(503)
            ->assertHeader('Retry-After', '45')
            ->assertJsonPath(
                'code',
                'location_resolution_deferred',
            )
            ->assertJsonPath(
                'reason',
                'provider_unavailable',
            )
            ->assertJsonPath(
                'retry_after_seconds',
                45,
            );

        $this->assertSame(0, Destination::count());
        $this->assertSame(0, PropertySnapshot::count());
        $this->assertSame(0, PropertyIngestionEvent::count());
        $this->assertSame(
            0,
            PropertyLocationResolution::count(),
        );
    }

    public function test_unverifiable_or_ambiguous_location_returns_422(): void
    {
        $this->enableIngestion();

        $resolver = new class implements ResolvePropertyLocation
        {
            public function handle(
                PropertyLocationHints $hints,
            ): ResolvedPropertyLocation {
                throw new LocationResolutionFailed(
                    'ambiguous_match'
                );
            }
        };

        $this->app->instance(
            ResolvePropertyLocation::class,
            $resolver,
        );

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers(),
        )
            ->assertStatus(422)
            ->assertJsonPath(
                'code',
                'location_resolution_failed',
            )
            ->assertJsonPath(
                'reason',
                'ambiguous_match',
            );

        $this->assertSame(0, Destination::count());
        $this->assertSame(0, PropertySnapshot::count());
        $this->assertSame(0, PropertyIngestionEvent::count());
        $this->assertSame(
            0,
            PropertyLocationResolution::count(),
        );
    }

    public function test_ingestion_event_history_is_database_immutable(): void
    {
        $this->enableIngestion();
        $this->fakeResolver();

        $this->postJson(
            '/api/v1/property-snapshots',
            $this->payload(),
            $this->headers(),
        )->assertStatus(201);

        $event = PropertyIngestionEvent::sole();

        try {
            $event->update([
                'ingestion_outcome' => 'unchanged',
            ]);

            $this->fail(
                'Expected immutable ingestion event update to fail.'
            );
        } catch (QueryException $exception) {
            $this->assertStringContainsString(
                'Property ingestion event history is immutable',
                $exception->getMessage(),
            );
        }

        $this->assertSame(
            1,
            PropertyIngestionEvent::count(),
        );
    }

    private function cdmxPayload(
        string $sourcePropertyId,
        ?string $region,
        string $updatedAt = '2026-09-09T13:00:00+00:00',
    ): array {
        $payload = $this->payload($updatedAt);
        $payload['location'] = array_filter([
            'city' => 'Ciudad de México',
            'source_region' => $region,
        ]);
        $payload['property']['source_property_id'] = $sourcePropertyId;

        return $payload;
    }

    public function test_trusted_source_region_fills_a_null_destination_region_once_without_new_snapshots(): void
    {
        $this->enableIngestion();
        $this->fakeResolver('Provider Region Is Never Trusted');

        $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload('cdmx-1', null), $this->headers())
            ->assertStatus(201);

        $this->assertNull(Destination::sole()->region);
        $snapshot = PropertySnapshot::current()->sole();
        $this->assertNull($snapshot->region);

        // The same source version replayed with the newly sent state is not a conflict.
        $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload('cdmx-1', 'CDMX'), $this->headers())
            ->assertStatus(200)
            ->assertJsonPath('data.ingestion_status', 'unchanged');

        $destination = Destination::sole();
        $this->assertSame('Ciudad de México', $destination->region);
        $this->assertSame($this->canonicalKeyForCity('Ciudad de México'), $destination->canonical_key);
        $this->assertSame(1, PropertySnapshot::count());
        $this->assertSame($snapshot->snapshot_hash, PropertySnapshot::current()->sole()->snapshot_hash);
        $this->assertNull(PropertySnapshot::current()->sole()->region);

        // Other aliases, accents and case agree with the stored canonical state.
        foreach (['cdmx-2' => 'Mexico City', 'cdmx-3' => '  ciudad de mexico ', 'cdmx-4' => 'Distrito Federal'] as $id => $alias) {
            $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload($id, $alias), $this->headers())
                ->assertStatus(201);
            $this->assertSame('Ciudad de México', PropertySnapshot::current()->forSource('9bnb_main_website', $id)->sole()->region);
        }

        // Payloads without a region keep ingesting and replaying unchanged.
        $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload('cdmx-5', null), $this->headers())
            ->assertStatus(201);
        $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload('cdmx-1', null), $this->headers())
            ->assertStatus(200)
            ->assertJsonPath('data.ingestion_status', 'unchanged');
        $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload('cdmx-2', null), $this->headers())
            ->assertStatus(200)
            ->assertJsonPath('data.ingestion_status', 'unchanged');

        $this->assertSame(1, Destination::count());
        $this->assertSame('Ciudad de México', Destination::sole()->region);
    }

    public function test_contradictory_region_is_rejected_and_the_stored_region_is_kept(): void
    {
        $this->enableIngestion();
        $this->fakeResolver();

        $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload('cdmx-1', 'Ciudad de México'), $this->headers())
            ->assertStatus(201);

        $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload('cdmx-2', 'Jalisco'), $this->headers())
            ->assertStatus(409)
            ->assertJsonPath('message', 'Destination region conflicts with canonical identity.');

        $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload('cdmx-1', 'Estado de México'), $this->headers())
            ->assertStatus(409);

        $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload('cdmx-1', 'Jalisco', '2026-09-09T14:00:00+00:00'), $this->headers())
            ->assertStatus(409);

        $this->assertSame('Ciudad de México', Destination::sole()->region);
        $this->assertSame(1, PropertySnapshot::count());
        $this->assertSame(1, PropertyIngestionEvent::count());
    }

    public function test_official_long_form_region_is_stored_as_the_canonical_state_on_a_new_version(): void
    {
        $this->enableIngestion();
        $this->fakeResolver();

        $payload = $this->payload();
        $payload['location'] = ['city' => 'El Marqués'];
        $this->postJson('/api/v1/property-snapshots', $payload, $this->headers())->assertStatus(201);

        $payload = $this->payload('2026-09-09T14:00:00+00:00');
        $payload['location'] = ['city' => 'El Marqués', 'source_region' => 'QUERÉTARO DE ARTEAGA'];
        $this->postJson('/api/v1/property-snapshots', $payload, $this->headers())
            ->assertStatus(200)
            ->assertJsonPath('data.ingestion_status', 'updated');

        $this->assertSame('Querétaro', Destination::sole()->region);
        $this->assertSame('Querétaro', PropertySnapshot::current()->sole()->region);

        $payload['location']['source_region'] = 'Querétaro Arteaga';
        $this->postJson('/api/v1/property-snapshots', $payload, $this->headers())
            ->assertStatus(200)
            ->assertJsonPath('data.ingestion_status', 'unchanged');
    }

    public function test_ambiguous_or_unknown_source_region_is_not_guessed_into_a_state(): void
    {
        $this->enableIngestion();
        $this->fakeResolver();

        $this->postJson('/api/v1/property-snapshots', $this->cdmxPayload('cdmx-1', 'México'), $this->headers())
            ->assertStatus(201);

        $this->assertNull(Destination::sole()->region);
        $this->assertNull(PropertySnapshot::current()->sole()->region);
    }
}
