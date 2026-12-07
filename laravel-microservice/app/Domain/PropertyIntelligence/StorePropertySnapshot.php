<?php

namespace App\Domain\PropertyIntelligence;

use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

final class StorePropertySnapshot
{
    public function __construct(
        private NormalizeIncomingProperty $normalize,
        private CalculatePropertySnapshotHash $hash,
        private DetectPropertySnapshotChange $detect,
    ) {}

    /** Destination resolution is an explicit upstream responsibility. */
    public function handle(array $payload, ?int $destinationId = null): PropertySnapshot
    {
        $destinationProvided = func_num_args() >= 2;
        $property = $this->normalize->handle($payload);
        $hash = $this->hash->handle($property);
        $system = $property['source_system'];
        $id = $property['source_property_id'];

        if (mb_strlen($system) > 100 || mb_strlen($id) > 191) {
            throw new InvalidArgumentException('Source identity exceeds storage limits.');
        }

        return DB::transaction(function () use ($property, $hash, $system, $id, $destinationId, $destinationProvided) {
            // Unlike row locks, this also serializes the very first insert.
            // Hash collisions only serialize unrelated identities; they cannot mix data.
            DB::select('SELECT app_transaction_lock(?) AS `value`', [
                json_encode([$system, $id], JSON_THROW_ON_ERROR),
            ]);

            $decision = $this->detect->handle($system, $id, $hash);
            $current = $decision['current_snapshot_id'] === null ? null
                : PropertySnapshot::query()->findOrFail($decision['current_snapshot_id']);
            $destinationId = $destinationProvided ? $destinationId : $current?->destination_id;

            if ($decision['decision'] === 'unchanged' && $current->destination_id === $destinationId) {
                return $current;
            }

            // Reject older, materially different source versions. Equal timestamps
            // with different content are ambiguous and require upstream resolution.
            $incomingAt = $property['source_updated_at'] === null ? null
                : CarbonImmutable::parse($property['source_updated_at']);
            if ($decision['decision'] === 'changed' && $current?->source_updated_at !== null && $incomingAt !== null
                && $incomingAt->lessThanOrEqualTo($current->source_updated_at)) {
                throw new InvalidArgumentException('Stale or conflicting property source version.');
            }

            if ($current !== null) {
                $current->update(['is_current' => false]);
            }

            return PropertySnapshot::query()->create(array_merge($property, [
                'destination_id' => $destinationId,
                'snapshot_hash' => $hash,
                'is_current' => true,
                'snapshot_captured_at' => now(),
            ]));
        }, 3);
    }
}
