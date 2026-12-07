<?php

namespace App\Models;

use App\Casts\GeographyPoint;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;
use Illuminate\Support\Str;

class Destination extends Model
{
    protected $fillable = [
        'parent_destination_id',
        'canonical_key',
        'name',
        'slug',
        'location_type',
        'city',
        'region',
        'country',
        'country_code',
        'timezone',
        'latitude',
        'longitude',
        'status',
        'metadata',
    ];

    protected function casts(): array
    {
        return [
            'location' => GeographyPoint::class,
            'metadata' => 'array',
            'latitude' => 'decimal:7',
            'longitude' => 'decimal:7',
        ];
    }

    protected static function booted(): void
    {
        static::creating(function (Destination $destination): void {
            if (blank($destination->public_id)) {
                $destination->public_id = (string) Str::uuid();
            }
        });
    }

    public function parentDestination(): BelongsTo
    {
        return $this->belongsTo(self::class, 'parent_destination_id');
    }

    public function researchState(): HasOne
    {
        return $this->hasOne(DestinationResearchState::class);
    }

    public function childDestinations(): HasMany
    {
        return $this->hasMany(self::class, 'parent_destination_id');
    }

    public function propertySnapshots(): HasMany
    {
        return $this->hasMany(PropertySnapshot::class);
    }

    public function currentPropertySnapshots(): HasMany
    {
        return $this->hasMany(PropertySnapshot::class)
            ->where('is_current', true);
    }

    public function scopeActive(Builder $query): Builder
    {
        return $query->where('status', 'active');
    }

    public function scopeOfType(Builder $query, string $locationType): Builder
    {
        return $query->where('location_type', $locationType);
    }
}
