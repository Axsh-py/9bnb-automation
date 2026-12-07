<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasOne;

class DestinationResearchDiscovery extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['candidates' => 'array', 'provider_metadata' => 'array', 'candidate_count' => 'integer',
            'discovered_at' => 'immutable_datetime', 'created_at' => 'immutable_datetime', 'verification_pending' => 'boolean'];
    }

    public function researchRun(): BelongsTo
    {
        return $this->belongsTo(DestinationResearchRun::class, 'research_run_id');
    }

    /** Future consumers use the immutable originating run for scope and windows. */
    public function scopePendingVerification(Builder $query): Builder
    {
        return $query->where('verification_pending', true);
    }

    public function destination(): BelongsTo
    {
        return $this->belongsTo(Destination::class);
    }

    public function evidenceVerification(): HasOne
    {
        return $this->hasOne(DestinationEvidenceVerification::class, 'discovery_id');
    }
}
