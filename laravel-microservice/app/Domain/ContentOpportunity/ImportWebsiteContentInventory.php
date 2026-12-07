<?php

namespace App\Domain\ContentOpportunity;

use App\Models\ContentInventorySnapshot;
use App\Models\Destination;
use Carbon\CarbonImmutable;
use Illuminate\Support\Str;
use InvalidArgumentException;

/** Trusted operator boundary for the website's complete, all-status export. */
final class ImportWebsiteContentInventory
{
    public function __construct(private RecordAuthoritativeContentInventory $record) {}

    public function handle(int $destinationId, array $export): ContentInventorySnapshot
    {
        $destination = Destination::findOrFail($destinationId);
        $normalize = static fn ($value) => Str::lower(Str::ascii(trim((string) $value)));
        if (($export['schema'] ?? null) !== '9bnb-content-inventory-v1'
            || ($export['complete'] ?? null) !== true || ($export['all_locales'] ?? null) !== true
            || ($export['source_system'] ?? null) !== '9bnb_main_website'
            || ! is_string($export['source_version'] ?? null) || ! Str::isUuid($export['source_version'])
            || ! is_string($export['observed_at'] ?? null) || trim($export['observed_at']) === ''
            || ! is_array($export['items'] ?? null) || ! array_is_list($export['items'])
            || ! is_int($export['item_count'] ?? null) || $export['item_count'] !== count($export['items'])) {
            throw new InvalidArgumentException('Invalid or incomplete website inventory export.');
        }
        foreach (['city', 'region', 'country_code'] as $key) {
            if (! is_string($export['scope'][$key] ?? null) || $normalize($export['scope'][$key]) !== $normalize($destination->{$key})) {
                throw new InvalidArgumentException('Website inventory destination scope does not match.');
            }
        }
        $at = CarbonImmutable::parse($export['observed_at'] ?? '');
        if ($at->isFuture() || $at->lessThan(CarbonImmutable::now()->subMinutes(15))) {
            throw new InvalidArgumentException('Website inventory export is stale or in the future.');
        }
        foreach (['blog_posts', 'custom_pages', 'help_articles'] as $table) {
            if (! is_int($export['scanned_counts'][$table] ?? null) || $export['scanned_counts'][$table] < 0) {
                throw new InvalidArgumentException('Website inventory lacks complete table scan counts.');
            }
        }

        return $this->record->handle($destinationId, $export['source_system'], null, $export['source_version'], $export['items'], $at);
    }
}
