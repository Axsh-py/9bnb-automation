<?php

namespace App\Domain\PropertyIntelligence;

use App\Domain\DestinationIntelligence\MexicanRegions;
use App\Models\Destination;
use App\Models\DestinationResearchState;
use App\Models\PropertyIngestionEvent;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

final class IngestProperty
{
    public function __construct(
        private NormalizeIncomingProperty $normalizeProperty,
        private CalculatePropertySnapshotHash $snapshotHash,
        private StorePropertySnapshot $storePropertySnapshot,
        private MexicanRegions $regions,
    ) {}

    /**
     * @return array{
     *     status: 'created'|'updated'|'unchanged',
     *     destination: Destination,
     *     research_state: DestinationResearchState,
     *     snapshot: PropertySnapshot,
     *     event: PropertyIngestionEvent|null
     * }
     */
    public function handle(array $destinationInput, array $propertyInput): array
    {
        $sourceSystem = trim((string) config('property_ingestion.source_system', ''));

        if ($sourceSystem === '' || mb_strlen($sourceSystem) > 100) {
            throw new InvalidArgumentException('Configured property source system is invalid.');
        }

        $destinationInput = $this->normalizeDestination($destinationInput);
        $propertyInput = $this->bindPropertyGeography($propertyInput, $destinationInput);
        $propertyInput['source_system'] = $sourceSystem;

        // Normalize with the existing domain contract before computing the
        // ingestion-event fingerprint or touching persistence.
        $normalizedProperty = $this->normalizeProperty->handle($propertyInput);
        $sourcePropertyId = $normalizedProperty['source_property_id'];
        $sourceUpdatedAt = CarbonImmutable::parse($normalizedProperty['source_updated_at']);
        $semanticSnapshotHash = $this->snapshotHash->handle($normalizedProperty);
        $payloadHash = $this->payloadHash($destinationInput, $normalizedProperty);

        return DB::transaction(function () use (
            $destinationInput,
            $propertyInput,
            $normalizedProperty,
            $sourceSystem,
            $sourcePropertyId,
            $sourceUpdatedAt,
            $semanticSnapshotHash,
            $payloadHash,
        ): array {
            /*
             * Reuse the exact source-identity advisory-lock key used by
             * StorePropertySnapshot. Re-entrant acquisition inside the nested
             * writer transaction is safe and keeps event ordering + snapshot
             * rotation under one source fence.
             */
            DB::select('SELECT app_transaction_lock(?) AS `value`', [
                json_encode([$sourceSystem, $sourcePropertyId], JSON_THROW_ON_ERROR),
            ]);

            $latestEvent = PropertyIngestionEvent::query()
                ->forSource($sourceSystem, $sourcePropertyId)
                ->orderByDesc('source_updated_at')
                ->orderByDesc('id')
                ->lockForUpdate()
                ->first();

            if ($latestEvent !== null) {
                if ($sourceUpdatedAt->lessThan($latestEvent->source_updated_at)) {
                    throw new PropertyIngestionConflict('Stale property source version.');
                }

                if ($sourceUpdatedAt->equalTo($latestEvent->source_updated_at)) {
                    $destination = $latestEvent->destination()->firstOrFail();

                    if (! $this->matchesRecordedPayload($latestEvent->payload_hash, $payloadHash, $destinationInput, $normalizedProperty, $destination->region)) {
                        throw new PropertyIngestionConflict('Conflicting payload for an existing property source version.');
                    }

                    $snapshot = $latestEvent->propertySnapshot()->firstOrFail();

                    if ($destinationInput['region'] !== null && $destination->region === null) {
                        // Lock the recorded destination; the identity check below still rejects a different one.
                        $destination = $this->lockDestination($destination->canonical_key) ?? $destination;
                    }

                    $this->assertDestinationIdentity($destination, $destinationInput);
                    $this->fillMissingRegion($destination, $destinationInput);
                    $researchState = DestinationResearchState::query()->firstOrCreate([
                        'destination_id' => $destination->id,
                    ]);

                    return [
                        'status' => 'unchanged',
                        'destination' => $destination,
                        'research_state' => $researchState->fresh(),
                        'snapshot' => $snapshot,
                        'event' => null,
                    ];
                }
            }

            $before = PropertySnapshot::query()
                ->current()
                ->forSource($sourceSystem, $sourcePropertyId)
                ->first();

            // Legacy snapshots may predate the ingestion-event ledger. They
            // remain a valid lower-bound source watermark.
            if ($latestEvent === null && $before !== null) {
                if ($before->source_updated_at === null) {
                    throw new PropertyIngestionConflict(
                        'Existing property has no source version watermark; manual reconciliation required.',
                    );
                }

                if ($sourceUpdatedAt->lessThan($before->source_updated_at)) {
                    throw new PropertyIngestionConflict('Stale property source version.');
                }
            }

            $destination = $this->lockDestination($destinationInput['canonical_key']);

            if ($destination === null) {
                $destination = Destination::query()->create($destinationInput + [
                    'status' => 'active',
                ]);
            } else {
                $this->assertDestinationIdentity($destination, $destinationInput);
                $this->fillMissingRegion($destination, $destinationInput);
            }

            if ($destination->status !== 'active') {
                throw new PropertyIngestionConflict('Destination is not active.');
            }

            if (
                $latestEvent === null
                && $before !== null
                && $sourceUpdatedAt->equalTo($before->source_updated_at)
                && (
                    ! hash_equals(strtolower($before->snapshot_hash), strtolower($semanticSnapshotHash))
                    || $before->destination_id !== $destination->id
                )
            ) {
                throw new PropertyIngestionConflict(
                    'Conflicting payload for an existing property source version.',
                );
            }

            $researchState = DestinationResearchState::query()->firstOrCreate([
                'destination_id' => $destination->id,
            ]);

            try {
                $snapshot = $this->storePropertySnapshot->handle(
                    $propertyInput,
                    $destination->id,
                );
            } catch (InvalidArgumentException $exception) {
                if ($exception->getMessage() === 'Stale or conflicting property source version.') {
                    throw new PropertyIngestionConflict($exception->getMessage(), 0, $exception);
                }

                throw $exception;
            }

            $status = $before === null
                ? 'created'
                : ($before->id === $snapshot->id ? 'unchanged' : 'updated');

            $event = PropertyIngestionEvent::query()->create([
                'source_system' => $sourceSystem,
                'source_property_id' => $sourcePropertyId,
                'source_updated_at' => $sourceUpdatedAt,
                'payload_hash' => $payloadHash,
                'destination_id' => $destination->id,
                'property_snapshot_id' => $snapshot->id,
                'ingestion_outcome' => $status,
            ]);

            return [
                'status' => $status,
                'destination' => $destination->fresh(),
                'research_state' => $researchState->fresh(),
                'snapshot' => $snapshot->fresh(),
                'event' => $event->fresh(),
            ];
        }, 3);
    }

    private function normalizeDestination(array $input): array
    {
        return [
            'canonical_key' => trim((string) $input['canonical_key']),
            'name' => trim((string) $input['name']),
            'slug' => trim((string) $input['slug']),
            'location_type' => strtolower(trim((string) $input['location_type'])),
            'city' => trim((string) $input['city']),
            'region' => $this->nullableString($input['region'] ?? null),
            'country' => 'Mexico',
            'country_code' => 'MX',
            'timezone' => $this->nullableString($input['timezone'] ?? null),
            'latitude' => array_key_exists('latitude', $input) && $input['latitude'] !== null
                ? (float) $input['latitude']
                : null,
            'longitude' => array_key_exists('longitude', $input) && $input['longitude'] !== null
                ? (float) $input['longitude']
                : null,
        ];
    }

    private function bindPropertyGeography(array $property, array $destination): array
    {
        foreach (['city', 'region', 'country', 'country_code'] as $field) {
            if (
                array_key_exists($field, $property)
                && $property[$field] !== null
                && ! ($field === 'region'
                    ? $destination[$field] !== null && $this->regions->same((string) $property[$field], (string) $destination[$field])
                    : $this->sameText((string) $property[$field], (string) $destination[$field]))
            ) {
                throw new PropertyIngestionConflict("Property {$field} conflicts with its destination.");
            }

            if (! array_key_exists($field, $property) || $property[$field] === null) {
                $property[$field] = $destination[$field];
            }
        }

        return $property;
    }

    private function assertDestinationIdentity(Destination $destination, array $incoming): void
    {
        foreach (['canonical_key', 'slug', 'location_type', 'country_code'] as $field) {
            if ((string) $destination->{$field} !== (string) $incoming[$field]) {
                throw new PropertyIngestionConflict("Destination {$field} conflicts with canonical identity.");
            }
        }

        foreach (['name', 'city', 'country'] as $field) {
            if (! $this->sameText((string) $destination->{$field}, (string) $incoming[$field])) {
                throw new PropertyIngestionConflict("Destination {$field} conflicts with canonical identity.");
            }
        }

        // A missing region on either side is absence, not a contradiction:
        // a stored NULL is filled once by fillMissingRegion(), and payloads
        // without a region keep ingesting into a destination that has one.
        if (
            $destination->region !== null
            && $incoming['region'] !== null
            && ! $this->regions->same((string) $destination->region, (string) $incoming['region'])
        ) {
            throw new PropertyIngestionConflict('Destination region conflicts with canonical identity.');
        }
    }

    /**
     * Lock the destination row for this canonical identity, serialized with
     * concurrent creation by the destination advisory lock.
     */
    private function lockDestination(string $canonicalKey): ?Destination
    {
        DB::select('SELECT app_transaction_lock(?) AS `value`', [
            'property-ingestion-destination:'.$canonicalKey,
        ]);

        return Destination::query()
            ->where('canonical_key', $canonicalKey)
            ->lockForUpdate()
            ->first();
    }

    /**
     * Fill a NULL destination region exactly once from trusted input.
     * Callers must hold the destination row lock and have already rejected
     * contradictory regions through assertDestinationIdentity().
     */
    private function fillMissingRegion(Destination $destination, array $incoming): void
    {
        if ($destination->region !== null || $incoming['region'] === null) {
            return;
        }

        $destination->forceFill(['region' => $incoming['region']])->save();
    }

    /**
     * The recorded payload hash is unchanged by this release. A replay of the
     * same source version may only differ from it by the trusted region being
     * newly supplied (recorded without one) or omitted (recorded with the
     * destination's stored region); region contradictions are rejected by the
     * destination identity check instead.
     */
    private function matchesRecordedPayload(
        string $recordedHash,
        string $payloadHash,
        array $destinationInput,
        array $normalizedProperty,
        ?string $storedRegion,
    ): bool {
        if (hash_equals($recordedHash, $payloadHash)) {
            return true;
        }

        foreach (array_unique([null, $storedRegion], SORT_REGULAR) as $region) {
            $destinationInput['region'] = $region;
            $normalizedProperty['region'] = $region;

            if (hash_equals($recordedHash, $this->payloadHash($destinationInput, $normalizedProperty))) {
                return true;
            }
        }

        return false;
    }

    private function payloadHash(array $destination, array $normalizedProperty): string
    {
        unset($normalizedProperty['raw_source_payload']);

        if ($normalizedProperty['source_updated_at'] !== null) {
            $normalizedProperty['source_updated_at'] = CarbonImmutable::parse(
                $normalizedProperty['source_updated_at'],
            )->toIso8601String();
        }

        $canonical = $this->canonicalize([
            'destination' => $destination,
            'property' => $normalizedProperty,
        ]);

        return hash('sha256', json_encode(
            $canonical,
            JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE,
        ));
    }

    private function canonicalize(mixed $value): mixed
    {
        if (! is_array($value)) {
            return $value;
        }

        if (array_is_list($value)) {
            return array_map(fn (mixed $item): mixed => $this->canonicalize($item), $value);
        }

        ksort($value, SORT_STRING);

        foreach ($value as $key => $item) {
            $value[$key] = $this->canonicalize($item);
        }

        return $value;
    }

    private function sameText(string $left, string $right): bool
    {
        return mb_strtolower(trim($left)) === mb_strtolower(trim($right));
    }

    private function nullableString(mixed $value): ?string
    {
        if ($value === null) {
            return null;
        }

        $value = trim((string) $value);

        return $value === '' ? null : $value;
    }
}
