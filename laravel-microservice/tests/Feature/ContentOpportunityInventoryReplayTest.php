<?php

namespace Tests\Feature;

use App\Domain\ContentOpportunity\RecordAuthoritativeContentInventory;
use App\Models\ContentInventoryItem;
use App\Models\ContentInventoryScope;
use App\Models\ContentInventorySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use InvalidArgumentException;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityInventoryReplayTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    private function inventoryAudit(): array
    {
        return [ContentInventoryScope::orderBy('id')->get()->map->getRawOriginal()->all(),
            ContentInventorySnapshot::orderBy('id')->get()->map->getRawOriginal()->all(),
            ContentInventoryItem::orderBy('id')->get()->map->getRawOriginal()->all()];
    }

    public function test_identical_and_reordered_replays_return_the_same_snapshot_without_refreshing_metadata_or_freshness(): void
    {
        $finalization = $this->finalizedResearch();
        $items = [$this->inventoryItem(), $this->inventoryItem('faq', 'cms-faq')];
        $snapshot = $this->inventory($finalization, $items);
        $before = $this->inventoryAudit();
        $this->travelTo($snapshot->valid_until->addSecond());
        foreach ([$items, array_reverse($items)] as $delivery) {
            $replay = app(RecordAuthoritativeContentInventory::class)->handle($finalization->destination_id, 'fixture-cms', null,
                $snapshot->source_version, $delivery, CarbonImmutable::now());
            $this->assertSame($snapshot->id, $replay->id);
            $this->assertSame($snapshot->getRawOriginal(), $replay->getRawOriginal());
            $this->assertTrue($replay->valid_until->isPast());
            $this->assertSame($before, $this->inventoryAudit());
        }
        Http::assertNothingSent();
    }

    public function test_normalized_nulls_field_order_and_timestamp_offsets_match_persisted_fingerprints(): void
    {
        $finalization = $this->finalizedResearch();
        $instant = CarbonImmutable::parse('2026-09-19T08:10:11.123456Z');
        $item = ['external_content_id' => 'unicode-item', 'content_type' => 'article', 'publication_status' => 'draft',
            'title' => 'Puebla – guía del museo', 'source_updated_at' => $instant->setTimezone('Asia/Dubai')];
        $snapshot = $this->inventory($finalization, [$item]);
        $before = $this->inventoryAudit();
        $this->assertTrue(ContentInventoryItem::sole()->source_updated_at->equalTo($instant));
        $reordered = array_reverse(array_replace($item, ['source_updated_at' => '2026-09-19T10:10:11.123456+02:00',
            'canonical_url' => null, 'locale' => null]), true);
        $this->travelTo($this->researchNow->addHour());
        $replay = app(RecordAuthoritativeContentInventory::class)->handle($finalization->destination_id, 'fixture-cms', null,
            $snapshot->source_version, [$reordered], CarbonImmutable::now());
        $this->assertSame($snapshot->id, $replay->id);
        $this->assertSame($before, $this->inventoryAudit());
        $calculated = DB::selectOne('SELECT `content_inventory_batch_fingerprint`(CAST(? AS JSON)) AS `value`', [json_encode([$reordered])])->value;
        $this->assertSame($snapshot->fingerprint, $calculated);
    }

    #[DataProvider('conflictingPayloads')]
    public function test_conflicting_source_version_fails_without_changing_any_inventory(string $mutation): void
    {
        $finalization = $this->finalizedResearch();
        $items = [$this->inventoryItem(), $this->inventoryItem('faq', 'cms-faq')];
        $snapshot = $this->inventory($finalization, $items);
        $before = $this->inventoryAudit();
        if ($mutation === 'added') {
            $items[] = $this->inventoryItem('article', 'added-item');
        } elseif ($mutation === 'removed') {
            array_pop($items);
        } elseif ($mutation === 'empty') {
            $items = [];
        } else {
            $items[0][$mutation] = match ($mutation) {
                'title' => 'Changed museum guide', 'locale' => 'es-MX', 'publication_status' => 'scheduled',
                'canonical_url' => 'https://example.test/changed', 'source_updated_at' => '2026-09-19T10:00:00Z',
                'content_type' => 'destination_page', 'external_content_id' => 'changed-cms-id',
            };
        }
        $this->travelTo($this->researchNow->addHour());
        try {
            app(RecordAuthoritativeContentInventory::class)->handle($finalization->destination_id, 'fixture-cms', null,
                $snapshot->source_version, $items, CarbonImmutable::now());
            $this->fail('Contradictory observation was accepted.');
        } catch (InvalidArgumentException $error) {
            $this->assertSame('Authoritative inventory source-version conflict.', $error->getMessage());
        }
        $this->assertSame($before, $this->inventoryAudit());
        $this->assertSame($snapshot->id, ContentInventoryScope::sole()->current_snapshot_id);
        $this->assertSame($snapshot->fingerprint, ContentInventorySnapshot::sole()->fingerprint);
        $this->assertSame(1, ContentInventorySnapshot::count());
        $this->assertSame(2, ContentInventoryItem::count());
        Http::assertNothingSent();
    }

    public static function conflictingPayloads(): array
    {
        return array_combine($keys = ['added', 'removed', 'empty', 'title', 'locale', 'publication_status', 'canonical_url',
            'source_updated_at', 'content_type', 'external_content_id'], array_map(fn ($key) => [$key], $keys));
    }

    public function test_new_observation_can_refresh_unchanged_content_and_replaying_old_observation_never_rewinds_current_snapshot(): void
    {
        $finalization = $this->finalizedResearch();
        $items = [$this->inventoryItem()];
        $old = $this->inventory($finalization, $items);
        $this->travelTo($this->researchNow->addHour());
        $new = $this->inventory($finalization, $items);
        $this->assertNotSame($old->source_version, $new->source_version);
        $this->assertNotSame($old->id, $new->id);
        $this->assertSame($old->fingerprint, $new->fingerprint);
        $this->assertTrue($new->valid_until->greaterThan($old->valid_until));
        $before = $this->inventoryAudit();
        $replay = app(RecordAuthoritativeContentInventory::class)->handle($finalization->destination_id, 'fixture-cms', null,
            $old->source_version, $items, CarbonImmutable::now());
        $this->assertSame($old->id, $replay->id);
        $this->assertSame($new->id, ContentInventoryScope::sole()->current_snapshot_id);
        $this->assertSame($before, $this->inventoryAudit());
    }
}
