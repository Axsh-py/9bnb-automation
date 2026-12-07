<?php

namespace Tests\Feature;

use App\Models\Destination;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentInventoryApiTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    public function test_authenticated_complete_inventory_import_is_idempotent_and_rejects_stale_or_foreign_data(): void
    {
        $finalization = $this->finalizedResearch(0);
        $destination = Destination::findOrFail($finalization->destination_id);
        config(['property_ingestion.enabled' => true, 'property_ingestion.token' => 'test-connector-secret']);
        $route = '/api/v1/destinations/'.$destination->public_id.'/content-inventory';
        $export = ['schema' => '9bnb-content-inventory-v1', 'source_system' => '9bnb_main_website',
            'source_version' => (string) Str::uuid(), 'observed_at' => $this->researchNow->toIso8601String(),
            'scope' => $destination->only('city', 'region', 'country_code'), 'complete' => true, 'all_locales' => true,
            'scanned_counts' => ['blog_posts' => 1, 'custom_pages' => 0, 'help_articles' => 0],
            'item_count' => 1, 'items' => [$this->inventoryItem('article')]];
        $this->postJson($route, $export)->assertUnauthorized();
        $headers = ['Authorization' => 'Bearer test-connector-secret'];
        $this->postJson($route, $export, $headers)->assertOk()->assertJsonPath('data.status', 'complete');
        $this->postJson($route, $export, $headers)->assertOk();
        $this->assertSame(1, DB::table('content_inventory_snapshots')->count());
        foreach ([['complete' => false], ['observed_at' => $this->researchNow->subHour()->toIso8601String()],
            ['scope' => ['city' => 'Different city', 'region' => 'Puebla', 'country_code' => 'MX']]] as $change) {
            $this->postJson($route, array_replace($export, $change), $headers)->assertUnprocessable();
        }
        $this->assertSame(1, DB::table('content_inventory_snapshots')->count());
        config(['property_ingestion.enabled' => false]);
        $this->postJson($route, $export, $headers)->assertServiceUnavailable();
    }
}
