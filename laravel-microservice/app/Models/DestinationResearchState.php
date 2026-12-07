<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class DestinationResearchState extends Model
{
    protected $guarded = ['id'];

    protected function casts(): array
    {
        return array_fill_keys([
            'initial_researched_at',
            'last_researched_at',
            'next_research_at',
            'last_meaningful_change_at',
            'started_at',
            'lease_expires_at',
            'window_started_at',
            'window_ended_at',
            'failed_at',
            'retry_at',
        ], 'immutable_datetime') + [
            'failure_count' => 'integer',
            'consecutive_unsuccessful_cycles' => 'integer',
        ];
    }

    public function destination(): BelongsTo
    {
        return $this->belongsTo(Destination::class);
    }

    public function assessmentVerification(): BelongsTo
    {
        return $this->belongsTo(
            DestinationEvidenceVerification::class,
            'assessment_verification_id',
        );
    }
}