<?php

namespace App\Domain\ContentOpportunity;

use App\Models\ContentInventoryScope;
use App\Models\ContentInventorySnapshot;
use App\Models\Destination;
use Carbon\CarbonImmutable;
use DateTimeInterface;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

final class RecordAuthoritativeContentInventory
{
    /**
     * Connector boundary, deliberately not exposed to HTTP/CLI callers. The caller
     * must have completed an authoritative full destination inventory read, including
     * drafts, scheduled items, all locales and all pagination pages. Scope locale
     * MUST be null (all locales); item locales remain authoritative metadata.
     * A failed/partial/locale-filtered read MUST NOT call this.
     * Empty $items is affirmative absence only under that complete-read contract.
     * sourceVersion identifies one exact complete observation. A new full sync
     * requires a new version, even if the CMS content did not change. Only an
     * identical normalized replay may reuse a version, without refreshing it.
     */
    public function handle(int $destinationId, string $source, ?string $locale, string $sourceVersion, array $items, CarbonImmutable $synchronizedAt): ContentInventorySnapshot
    {
        $synchronizedAt = $synchronizedAt->utc();
        if ($locale !== null) {
            throw new InvalidArgumentException('Authoritative destination inventory must cover all locales; scope locale must be null.');
        }
        if (! array_is_list($items) || count($items) > 10000 || $synchronizedAt->isFuture()) {
            throw new InvalidArgumentException('Invalid authoritative inventory batch.');
        }
        $allowed = ['external_content_id', 'content_type', 'canonical_url', 'title', 'locale', 'publication_status', 'source_updated_at'];
        foreach ($items as $index => $item) {
            if (! is_array($item) || array_diff(array_keys($item), $allowed)
                || ! isset($item['external_content_id'], $item['content_type'], $item['publication_status'])) {
                throw new InvalidArgumentException('Inventory metadata must use the connector contract.');
            }
            foreach (['external_content_id', 'content_type', 'publication_status', 'canonical_url', 'title', 'locale'] as $field) {
                if (isset($item[$field]) && ! is_string($item[$field])) {
                    throw new InvalidArgumentException('Inventory metadata must use typed strings.');
                }
            }
            if (isset($item['source_updated_at']) && ! is_string($item['source_updated_at']) && ! $item['source_updated_at'] instanceof DateTimeInterface) {
                throw new InvalidArgumentException('Inventory source timestamp must be a timestamp string or DateTime.');
            }
            // Laravel formats DateTime bindings without an offset. Preserve the actual
            // source instant before passing typed timestamps to the SQL connection.
            if (isset($item['source_updated_at'])) {
                $timestamp = $item['source_updated_at'] instanceof DateTimeInterface
                    ? CarbonImmutable::instance($item['source_updated_at'])
                    : CarbonImmutable::parse($item['source_updated_at'], 'UTC');
                $items[$index]['source_updated_at'] = $timestamp->utc()->format('Y-m-d H:i:s.u');
            }
        }

        return DB::transaction(function () use ($destinationId, $source, $locale, $sourceVersion, $items, $synchronizedAt) {
            Destination::whereKey($destinationId)->lockForUpdate()->firstOrFail();
            $scope = ContentInventoryScope::where('destination_id', $destinationId)->lockForUpdate()->first();
            if ($scope === null) {
                $scope = ContentInventoryScope::create(['destination_id' => $destinationId, 'source_system' => $source, 'locale' => $locale]);
            } elseif ($scope->source_system !== $source || $scope->locale !== $locale) {
                throw new InvalidArgumentException('An authoritative scope cannot silently change source or locale.');
            }
            $fingerprint = DB::selectOne('SELECT `content_inventory_batch_fingerprint`(CAST(? AS JSON)) AS `fingerprint`',
                [json_encode($items, JSON_THROW_ON_ERROR)])->fingerprint;
            // A version denotes one exact observation, not just a CMS revision.
            // Compare the full normalized set before any snapshot/item writes.
            $existing = ContentInventorySnapshot::where('scope_id', $scope->id)->where('source_version', $sourceVersion)->first();
            if ($existing !== null) {
                if ($existing->status !== 'complete' || $existing->fingerprint !== $fingerprint || $existing->item_count !== count($items)) {
                    throw new InvalidArgumentException('Authoritative inventory source-version conflict.');
                }

                return $existing;
            }
            $snapshot = ContentInventorySnapshot::create([
                'scope_id' => $scope->id, 'source_version' => $sourceVersion, 'synchronized_at' => $synchronizedAt,
                'valid_until' => $synchronizedAt->addSeconds(max(60, min(86400, (int) config('content_opportunity.inventory_freshness_seconds')))),
            ]);
            foreach ($items as $item) {
                DB::table('content_inventory_items')->insert($item + ['snapshot_id' => $snapshot->id, 'metadata_fingerprint' => '']);
            }
            // DB derives count and fingerprint over the complete immutable item set.
            $snapshot->update(['status' => 'complete']);
            $snapshot->refresh();
            if ($snapshot->fingerprint !== $fingerprint) {
                throw new InvalidArgumentException('Authoritative inventory normalization mismatch.');
            }
            $scope->update(['current_snapshot_id' => $snapshot->id]);

            return $snapshot;
        }, 3);
    }
}
