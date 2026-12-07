<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class DestinationEvidenceAssessment extends Model
{
    protected $guarded = ['id'];

    protected function casts(): array
    {
        return [
            'claimed_at' => 'immutable_datetime',
            'lease_expires_at' => 'immutable_datetime',
            'executing_at' => 'immutable_datetime',
            'retry_at' => 'immutable_datetime',
            'completed_at' => 'immutable_datetime',
            'created_at' => 'immutable_datetime',
            'updated_at' => 'immutable_datetime',

            'failure_count' => 'integer',
            'attempt_count' => 'integer',

            'verified_claim_count' => 'integer',
            'distinct_claim_count' => 'integer',
            'exact_repeat_claim_count' => 'integer',
            'semantic_repeat_claim_count' => 'integer',
            'baseline_claim_count' => 'integer',
            'new_nonmeaningful_claim_count' => 'integer',
            'new_meaningful_claim_count' => 'integer',
            'usable_evidence_count' => 'integer',

            'meaningful_change_detected' => 'boolean',
            'evidence_references' => 'array',
        ];
    }

    public function verification(): BelongsTo
    {
        return $this->belongsTo(
            DestinationEvidenceVerification::class,
            'verification_id',
        );
    }

    public function destination(): BelongsTo
    {
        return $this->belongsTo(Destination::class);
    }

    public function discovery(): BelongsTo
    {
        return $this->belongsTo(
            DestinationResearchDiscovery::class,
            'discovery_id',
        );
    }

    public function researchRun(): BelongsTo
    {
        return $this->belongsTo(
            DestinationResearchRun::class,
            'research_run_id',
        );
    }

    public function attempts(): HasMany
    {
        return $this->hasMany(
            DestinationEvidenceAssessmentAttempt::class,
            'assessment_id',
        );
    }

    public function claimDecisions(): HasMany
    {
        return $this->hasMany(
            DestinationEvidenceAssessmentClaim::class,
            'assessment_id',
        );
    }
}