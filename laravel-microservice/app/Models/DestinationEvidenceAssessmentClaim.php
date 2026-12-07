<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class DestinationEvidenceAssessmentClaim extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return [
            'supporting_claim_count' => 'integer',
            'assessed_at' => 'immutable_datetime',
            'created_at' => 'immutable_datetime',
        ];
    }

    public function assessment(): BelongsTo
    {
        return $this->belongsTo(
            DestinationEvidenceAssessment::class,
            'assessment_id',
        );
    }

    public function verification(): BelongsTo
    {
        return $this->belongsTo(
            DestinationEvidenceVerification::class,
            'verification_id',
        );
    }

    public function evidenceClaim(): BelongsTo
    {
        return $this->belongsTo(
            DestinationEvidenceClaim::class,
            'evidence_claim_id',
        );
    }

    public function matchedPriorClaim(): BelongsTo
    {
        return $this->belongsTo(
            DestinationEvidenceClaim::class,
            'matched_prior_claim_id',
        );
    }

    public function attempt(): BelongsTo
    {
        return $this->belongsTo(
            DestinationEvidenceAssessmentAttempt::class,
            'attempt_id',
        );
    }
}