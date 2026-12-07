<?php

namespace Tests\Feature;

use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Models\Destination;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\LocalGuideFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class LocalEvidenceCatalogueTest extends TestCase
{
    use ContentOpportunityFixtures;
    use LocalGuideFixtures;
    use UsesResearchTestSchema;

    public function test_owned_source_enrichment_is_reusable_fresh_radius_scoped_and_private(): void
    {
        $this->fakeLocalEvidence([
            $this->localItem(['latitude' => 19.044, 'longitude' => -98.198]),
            $this->localItem(['name' => 'Closed Restaurant', 'operating_status' => 'permanently_closed']),
            $this->localItem(['name' => 'Distant Restaurant', 'latitude' => 20.0, 'longitude' => -99.0]),
        ]);
        $f = $this->finalizedResearch(1);
        $store = app(StorePropertySnapshot::class);
        $payload = ['source_system' => '9bnb_main_website', 'source_property_id' => 'local-guide-test', 'title' => 'Puebla House',
            'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX', 'property_status' => 'listed',
            'latitude' => 19.043, 'longitude' => -98.197];
        $p = $store->handle($payload, $f->destination_id);
        $catalogue = $this->catalogue($p->id);
        $this->assertCount(1, $catalogue);
        $this->assertSame('Patio Restaurant', $catalogue[0]['name']);
        $this->assertGreaterThan(100, $catalogue[0]['distance_meters']);
        $this->assertLessThan(200, $catalogue[0]['distance_meters']);
        $this->assertSame('straight_line_geodesic', $catalogue[0]['distance_basis']);
        $this->assertArrayNotHasKey('latitude', $catalogue[0]);
        $this->assertStringNotContainsString('19.043', json_encode($catalogue));
        $other = $store->handle(array_replace($payload, ['source_property_id' => 'city-only', 'latitude' => null, 'longitude' => null]), $f->destination_id);
        $reused = $this->catalogue($other->id);
        $this->assertCount(2, $reused);
        $this->assertNull($reused[0]['distance_meters']);
        $this->assertSame('wider_city_area', $reused[0]['distance_basis']);
        $this->assertSame($catalogue[0]['local_evidence_id'], collect($reused)->firstWhere('name', 'Patio Restaurant')['local_evidence_id']);
        $this->assertSame([], $this->catalogue($p->id, CarbonImmutable::now()->addDays(8)));
        $this->assertSame(1, DB::table('destination_local_evidence_checks')->count());
        $foreign = Destination::create(['canonical_key' => 'mx/other-local-guide', 'name' => 'Merida', 'slug' => 'merida', 'city' => 'Merida',
            'country' => 'Mexico', 'country_code' => 'MX', 'location_type' => 'city', 'status' => 'active']);
        $outside = $store->handle(array_replace($payload, ['source_property_id' => 'foreign', 'city' => 'Merida']), $foreign->id);
        $this->assertSame([], $this->catalogue($outside->id));
    }

    public function test_local_research_failure_preserves_the_existing_finalization(): void
    {
        $this->fakeLocalEvidence([], 'unavailable');
        $f = $this->finalizedResearch(1);
        $this->assertNotNull($f->completed_at);
        $this->assertSame(0, DB::table('destination_local_evidence')->count());
        $this->assertSame('unavailable', DB::table('destination_local_evidence_checks')->sole()->status);
    }

    private function catalogue(int $snapshot, ?CarbonImmutable $at = null): array
    {
        return json_decode(DB::selectOne('SELECT `local_guide_catalogue`(?, app_timestamp(?)) AS `items`', [$snapshot, ($at ?? CarbonImmutable::now())->toIso8601String()])->items, true, 32, JSON_THROW_ON_ERROR);
    }
}
