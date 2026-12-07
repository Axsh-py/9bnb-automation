<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class DestinationResearchRun extends Model
{
    protected $guarded = ['id'];

    protected function casts(): array
    {
        return array_fill_keys([
            'window_started_at', 'window_ended_at', 'started_at', 'executing_at',
            'completed_at', 'fallback_started_at', 'fallback_window_started_at', 'fallback_window_ended_at', 'superseded_at',
        ], 'immutable_datetime') + [
            'primary_usable_evidence_count' => 'integer', 'usable_evidence_count' => 'integer',
            'meaningful_change_detected' => 'boolean', 'evidence_references' => 'array',
            'superseded_by_discovery_id' => 'integer',
        ];
    }

    public function destination(): BelongsTo
    {
        return $this->belongsTo(Destination::class);
    }

    public function supersedingDiscovery(): BelongsTo
    {
        return $this->belongsTo(DestinationResearchDiscovery::class, 'superseded_by_discovery_id');
    }
}
