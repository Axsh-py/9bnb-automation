<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class DestinationEvidenceVerification extends Model
{
    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['geography_context' => 'array', 'claimed_at' => 'immutable_datetime',
            'lease_expires_at' => 'immutable_datetime', 'executing_at' => 'immutable_datetime',
            'retry_at' => 'immutable_datetime', 'completed_at' => 'immutable_datetime',
            'failure_count' => 'integer', 'claim_count' => 'integer',
            'verified_source_count' => 'integer', 'rejected_source_count' => 'integer', 'verified_claim_count' => 'integer'];
    }

    public function discovery(): BelongsTo
    {
        return $this->belongsTo(DestinationResearchDiscovery::class, 'discovery_id');
    }

    public function attempts(): HasMany
    {
        return $this->hasMany(DestinationEvidenceVerificationAttempt::class, 'verification_id');
    }

    public function sources(): HasMany
    {
        return $this->hasMany(DestinationSourceEvidence::class, 'verification_id');
    }

    public function claims(): HasMany
    {
        return $this->hasMany(DestinationEvidenceClaim::class, 'verification_id');
    }
}
