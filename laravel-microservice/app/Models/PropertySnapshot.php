<?php

namespace App\Models;

use App\Casts\GeographyPoint;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;

class PropertySnapshot extends Model
{
    protected $fillable = [
        'destination_id',
        'source_system',
        'source_property_id',
        'source_property_slug',
        'source_property_url',
        'title',
        'description',
        'property_type',
        'listing_type',
        'property_status',
        'address',
        'city',
        'region',
        'country',
        'country_code',
        'bedrooms',
        'bathrooms',
        'guest_capacity',
        'currency',
        'nightly_price',
        'latitude',
        'longitude',
        'amenities',
        'features',
        'images',
        'raw_source_payload',
        'snapshot_hash',
        'is_current',
        'source_updated_at',
        'snapshot_captured_at',
    ];

    protected function casts(): array
    {
        return [
            'location' => GeographyPoint::class,
            'bedrooms' => 'integer',
            'bathrooms' => 'decimal:1',
            'guest_capacity' => 'integer',
            'nightly_price' => 'decimal:2',
            'latitude' => 'decimal:7',
            'longitude' => 'decimal:7',
            'amenities' => 'array',
            'features' => 'array',
            'images' => 'array',
            'raw_source_payload' => 'array',
            'is_current' => 'boolean',
            'source_updated_at' => 'immutable_datetime',
            'snapshot_captured_at' => 'immutable_datetime',
        ];
    }

    protected static function booted(): void
    {
        static::created(function (PropertySnapshot $snapshot): void {
            DB::afterCommit(fn () => Log::info('content.property_detected', [
                'property_snapshot_id' => $snapshot->id, 'destination_id' => $snapshot->destination_id,
            ]));
        });
        static::creating(function (PropertySnapshot $snapshot): void {
            if (blank($snapshot->public_id)) {
                $snapshot->public_id = (string) Str::uuid();
            }
        });
    }

    public function destination(): BelongsTo
    {
        return $this->belongsTo(Destination::class);
    }

    public function scopeCurrent(Builder $query): Builder
    {
        return $query->where('is_current', true);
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
