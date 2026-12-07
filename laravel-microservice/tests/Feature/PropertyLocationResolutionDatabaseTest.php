<?php

namespace Tests\Feature;

use App\Models\PropertyLocationResolution;
use Illuminate\Database\QueryException;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

final class PropertyLocationResolutionDatabaseTest extends TestCase
{
    use UsesResearchTestSchema;

    public function test_location_resolution_is_persisted_with_durable_identity(): void
    {
        $resolution = PropertyLocationResolution::create([
            'source_system' => '9bnb_main_website',
            'source_property_id' => 'listing-1',
            'source_updated_at' => '2026-09-11T10:00:00+00:00',
            'source_location_hash' => hash('sha256', 'location-input'),
            'provider' => 'google_places',
            'external_place_id' => 'ChIJ-stable-place-id',
            'resolver_version' => 'google-places-location-v1',
        ]);

        $resolution->refresh();

        $this->assertNotNull($resolution->id);
        $this->assertSame(
            'google_places',
            $resolution->provider,
        );
        $this->assertSame(
            'ChIJ-stable-place-id',
            $resolution->external_place_id,
        );
        $this->assertNotNull($resolution->resolved_at);
    }

    public function test_only_one_resolution_can_exist_for_exact_source_version(): void
    {
        $base = [
            'source_system' => '9bnb_main_website',
            'source_property_id' => 'listing-1',
            'source_updated_at' => '2026-09-11T10:00:00+00:00',
            'source_location_hash' => hash('sha256', 'location-input'),
            'provider' => 'google_places',
            'external_place_id' => 'place-a',
            'resolver_version' => 'google-places-location-v1',
        ];

        PropertyLocationResolution::create($base);

        $this->expectException(QueryException::class);

        PropertyLocationResolution::create([
            ...$base,
            'external_place_id' => 'place-b',
        ]);
    }

    public function test_location_resolution_history_is_database_immutable(): void
    {
        $resolution = PropertyLocationResolution::create([
            'source_system' => '9bnb_main_website',
            'source_property_id' => 'listing-immutable',
            'source_updated_at' => '2026-09-11T10:00:00+00:00',
            'source_location_hash' => hash('sha256', 'immutable-location'),
            'provider' => 'google_places',
            'external_place_id' => 'immutable-place-id',
            'resolver_version' => 'google-places-location-v1',
        ]);

        try {
            $resolution->update([
                'external_place_id' => 'changed-place-id',
            ]);

            $this->fail(
                'Expected immutable location resolution update to fail.'
            );
        } catch (QueryException $exception) {
            $this->assertStringContainsString(
                'Property location resolution history is immutable',
                $exception->getMessage(),
            );
        }

        $this->assertSame(
            'immutable-place-id',
            PropertyLocationResolution::sole()->external_place_id,
        );
    }
}