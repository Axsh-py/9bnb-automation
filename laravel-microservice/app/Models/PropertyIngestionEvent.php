<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

final class PropertyIngestionEvent extends Model
{
    public $timestamps = false;

    protected $fillable = [
        'source_system',
        'source_property_id',
        'source_updated_at',
        'payload_hash',
        'destination_id',
        'property_snapshot_id',
        'ingestion_outcome',
        'received_at',
    ];

    protected function casts(): array
    {
        return [
            'source_updated_at' => 'immutable_datetime',
            'received_at' => 'immutable_datetime',
        ];
    }

    public function destination(): BelongsTo
    {
        return $this->belongsTo(Destination::class);
    }

    public function propertySnapshot(): BelongsTo
    {
        return $this->belongsTo(PropertySnapshot::class);
    }

    public function scopeForSource(
        Builder $query,
        string $sourceSystem,
        string $sourcePropertyId,
    ): Builder {
        return $query
            ->where('source_system', $sourceSystem)
            ->where('source_property_id', $sourcePropertyId);
    }
}
