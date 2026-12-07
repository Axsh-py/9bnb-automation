<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class DestinationSourceEvidence extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['fetched_at' => 'immutable_datetime', 'verified_at' => 'immutable_datetime',
            'published_at' => 'immutable_datetime', 'source_updated_at' => 'immutable_datetime'];
    }

    public function verification(): BelongsTo
    {
        return $this->belongsTo(DestinationEvidenceVerification::class, 'verification_id');
    }

    public function discovery(): BelongsTo
    {
        return $this->belongsTo(DestinationResearchDiscovery::class, 'discovery_id');
    }

    public function researchRun(): BelongsTo
    {
        return $this->belongsTo(DestinationResearchRun::class, 'research_run_id');
    }

    public function claims(): HasMany
    {
        return $this->hasMany(DestinationEvidenceClaim::class, 'source_evidence_id');
    }

    /** Checkpoints are not finalized evidence until the entire batch commits. */
    public function scopeFinalized(Builder $query): Builder
    {
        return $query->whereHas('verification', fn ($q) => $q->where('status', 'completed'));
    }

    public function scopeUsable(Builder $query): Builder
    {
        return $query->finalized()->where('verification_status', 'verified');
    }
}
