<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

final class PropertyLocationResolution extends Model
{
    public $timestamps = false;

    protected $fillable = [
        'source_system',
        'source_property_id',
        'source_updated_at',
        'source_location_hash',
        'provider',
        'external_place_id',
        'resolver_version',
        'resolved_at',
    ];

    protected function casts(): array
    {
        return [
            'source_updated_at' => 'immutable_datetime',
            'resolved_at' => 'immutable_datetime',
        ];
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