<?php

namespace App\Domain\PropertyIntelligence;

use App\Models\PropertySnapshot;
use InvalidArgumentException;

final class DetectPropertySnapshotChange
{
    public function handle(
        string $sourceSystem,
        string $sourcePropertyId,
        string $snapshotHash
    ): array {
        $sourceSystem = trim($sourceSystem);
        $sourcePropertyId = trim($sourcePropertyId);
        $snapshotHash = strtolower(trim($snapshotHash));

        if ($sourceSystem === '' || mb_strlen($sourceSystem) > 100) {
            throw new InvalidArgumentException(
                'sourceSystem is required.'
            );
        }

        if ($sourcePropertyId === '' || mb_strlen($sourcePropertyId) > 191) {
            throw new InvalidArgumentException(
                'sourcePropertyId is required.'
            );
        }

        if (! preg_match('/^[a-f0-9]{64}$/', $snapshotHash)) {
            throw new InvalidArgumentException(
                'snapshotHash must be a valid SHA-256 hash.'
            );
        }

        $currentSnapshot = PropertySnapshot::query()
            ->forSource($sourceSystem, $sourcePropertyId)
            ->current()
            ->first();

        if ($currentSnapshot === null) {
            return [
                'decision' => 'new',
                'has_current_snapshot' => false,
                'current_snapshot_id' => null,
                'current_snapshot_hash' => null,
                'incoming_snapshot_hash' => $snapshotHash,
            ];
        }

        if (hash_equals(
            strtolower($currentSnapshot->snapshot_hash),
            $snapshotHash
        )) {
            return [
                'decision' => 'unchanged',
                'has_current_snapshot' => true,
                'current_snapshot_id' => $currentSnapshot->id,
                'current_snapshot_hash' => $currentSnapshot->snapshot_hash,
                'incoming_snapshot_hash' => $snapshotHash,
            ];
        }

        return [
            'decision' => 'changed',
            'has_current_snapshot' => true,
            'current_snapshot_id' => $currentSnapshot->id,
            'current_snapshot_hash' => $currentSnapshot->snapshot_hash,
            'incoming_snapshot_hash' => $snapshotHash,
        ];
    }
}
