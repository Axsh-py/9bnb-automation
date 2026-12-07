<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class DestinationEvidenceClaim extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['event_date' => 'immutable_date', 'verified_at' => 'immutable_datetime'];
    }

    public function sourceEvidence(): BelongsTo
    {
        return $this->belongsTo(DestinationSourceEvidence::class);
    }

    public function scopeFinalized(Builder $query): Builder
    {
        return $query->whereHas('sourceEvidence', fn ($q) => $q->finalized());
    }
}
