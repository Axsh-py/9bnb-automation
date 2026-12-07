<?php

namespace Tests\Feature;

use App\Domain\PropertyIntelligence\IngestProperty;
use App\Domain\PropertyIntelligence\PropertyIngestionConflict;
use App\Domain\PropertyIntelligence\PropertyIngestionPreflight;
use App\Models\PropertySnapshot;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

final class PropertyIngestionPreflightTest extends TestCase
{
    use UsesResearchTestSchema;

    public function test_stale_version_is_rejected_from_ingestion_event_watermark(): void
    {
        config([
            'property_ingestion.source_system' => '9bnb_main_website',
        ]);

        $this->createIngestedProperty(
            'listing-preflight-1',
            '2026-09-11T11:00:00+00:00',
        );

        $this->expectException(PropertyIngestionConflict::class);
        $this->expectExceptionMessage(
            'Stale property source version.'
        );

        app(PropertyIngestionPreflight::class)
            ->assertNotStale(
                'listing-preflight-1',
                '2026-09-11T10:00:00+00:00',
            );
    }

    public function test_equal_and_newer_versions_pass_preflight(): void
    {
        config([
            'property_ingestion.source_system' => '9bnb_main_website',
        ]);

        $this->createIngestedProperty(
            'listing-preflight-2',
            '2026-09-11T11:00:00+00:00',
        );

        $preflight = app(PropertyIngestionPreflight::class);

        $preflight->assertNotStale(
            'listing-preflight-2',
            '2026-09-11T11:00:00+00:00',
        );

        $preflight->assertNotStale(
            'listing-preflight-2',
            '2026-09-11T12:00:00+00:00',
        );

        $this->assertTrue(true);
    }

    public function test_legacy_snapshot_watermark_rejects_stale_version(): void
    {
        config([
            'property_ingestion.source_system' => '9bnb_main_website',
        ]);

        PropertySnapshot::query()->create([
            'source_system' => '9bnb_main_website',
            'source_property_id' => 'legacy-listing-1',
            'title' => 'Legacy property',
            'raw_source_payload' => [],
            'snapshot_hash' => hash('sha256', 'legacy-1'),
            'is_current' => true,
            'source_updated_at' => '2026-09-11T11:00:00+00:00',
            'snapshot_captured_at' => '2026-09-11T11:00:00+00:00',
        ]);

        $this->expectException(PropertyIngestionConflict::class);
        $this->expectExceptionMessage(
            'Stale property source version.'
        );

        app(PropertyIngestionPreflight::class)
            ->assertNotStale(
                'legacy-listing-1',
                '2026-09-11T10:00:00+00:00',
            );
    }

    public function test_legacy_snapshot_without_watermark_requires_manual_reconciliation(): void
    {
        config([
            'property_ingestion.source_system' => '9bnb_main_website',
        ]);

        PropertySnapshot::query()->create([
            'source_system' => '9bnb_main_website',
            'source_property_id' => 'legacy-listing-2',
            'title' => 'Legacy property',
            'raw_source_payload' => [],
            'snapshot_hash' => hash('sha256', 'legacy-2'),
            'is_current' => true,
            'source_updated_at' => null,
            'snapshot_captured_at' => '2026-09-11T11:00:00+00:00',
        ]);

        $this->expectException(PropertyIngestionConflict::class);
        $this->expectExceptionMessage(
            'Existing property has no source version watermark; manual reconciliation required.'
        );

        app(PropertyIngestionPreflight::class)
            ->assertNotStale(
                'legacy-listing-2',
                '2026-09-11T12:00:00+00:00',
            );
    }

    private function createIngestedProperty(
        string $sourcePropertyId,
        string $sourceUpdatedAt,
    ): void {
        app(IngestProperty::class)->handle(
            [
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
            ],
            [
                'source_property_id' => $sourcePropertyId,
                'title' => 'Test property',
                'source_updated_at' => $sourceUpdatedAt,
            ],
        );
    }
}