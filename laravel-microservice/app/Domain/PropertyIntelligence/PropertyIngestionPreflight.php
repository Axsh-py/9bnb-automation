<?php

namespace App\Domain\PropertyIntelligence;

use App\Models\PropertyIngestionEvent;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use InvalidArgumentException;
use Throwable;

final class PropertyIngestionPreflight
{
    public function assertNotStale(
        string $sourcePropertyId,
        string $sourceUpdatedAt,
    ): void {
        $sourceSystem = trim(
            (string) config('property_ingestion.source_system', '')
        );

        $sourcePropertyId = trim($sourcePropertyId);

        if ($sourceSystem === '' || mb_strlen($sourceSystem) > 100) {
            throw new InvalidArgumentException(
                'Configured property source system is invalid.'
            );
        }

        if (
            $sourcePropertyId === ''
            || mb_strlen($sourcePropertyId) > 191
        ) {
            throw new InvalidArgumentException(
                'Property source identifier is invalid.'
            );
        }

        try {
            $sourceUpdatedAt = CarbonImmutable::parse($sourceUpdatedAt);
        } catch (Throwable) {
            throw new InvalidArgumentException(
                'Property source version is invalid.'
            );
        }

        $latestEvent = PropertyIngestionEvent::query()
            ->forSource($sourceSystem, $sourcePropertyId)
            ->orderByDesc('source_updated_at')
            ->orderByDesc('id')
            ->first();

        if ($latestEvent !== null) {
            if (
                $sourceUpdatedAt->lessThan(
                    $latestEvent->source_updated_at
                )
            ) {
                throw new PropertyIngestionConflict(
                    'Stale property source version.'
                );
            }

            return;
        }

        // Legacy properties may exist before the ingestion-event ledger.
        $currentSnapshot = PropertySnapshot::query()
            ->current()
            ->forSource($sourceSystem, $sourcePropertyId)
            ->first();

        if ($currentSnapshot === null) {
            return;
        }

        if ($currentSnapshot->source_updated_at === null) {
            throw new PropertyIngestionConflict(
                'Existing property has no source version watermark; manual reconciliation required.'
            );
        }

        if (
            $sourceUpdatedAt->lessThan(
                $currentSnapshot->source_updated_at
            )
        ) {
            throw new PropertyIngestionConflict(
                'Stale property source version.'
            );
        }
    }
}