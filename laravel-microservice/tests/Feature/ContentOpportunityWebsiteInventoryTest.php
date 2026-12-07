<?php

namespace Tests\Feature;

use App\Domain\ContentOpportunity\ImportWebsiteContentInventory;
use App\Models\Destination;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityWebsiteInventoryTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    public function test_complete_export_imports_real_metadata_and_replay_cannot_refresh_observation(): void
    {
        $finalization = $this->finalizedResearch();
        $destination = Destination::findOrFail($finalization->destination_id);
        $export = [
            'schema' => '9bnb-content-inventory-v1', 'source_system' => '9bnb_main_website', 'source_version' => (string) Str::uuid(),
            'observed_at' => $this->researchNow->toIso8601String(), 'scope' => $destination->only('city', 'region', 'country_code'),
            'complete' => true, 'all_locales' => true, 'scanned_counts' => ['blog_posts' => 1, 'custom_pages' => 7, 'help_articles' => 0],
            'item_count' => 1, 'items' => [$this->inventoryItem('article')],
        ];
        $service = app(ImportWebsiteContentInventory::class);
        $snapshot = $service->handle($destination->id, $export);
        $this->assertSame(1, $snapshot->item_count);
        $this->assertSame($snapshot->id, $service->handle($destination->id, $export)->id);
        foreach ([
            ['complete' => false], ['all_locales' => false], ['item_count' => 0],
            ['scope' => ['city' => 'Foreign', 'region' => $destination->region, 'country_code' => $destination->country_code]],
            ['observed_at' => $this->researchNow->subHour()->toIso8601String()], ['observed_at' => ''],
        ] as $change) {
            try {
                $service->handle($destination->id, array_replace($export, $change));
                $this->fail('Incomplete or foreign export accepted.');
            } catch (\InvalidArgumentException) {
                $this->assertSame(1, DB::table('content_inventory_snapshots')->count());
            }
        }
    }
}
