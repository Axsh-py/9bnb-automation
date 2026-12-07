<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class DestinationResearchFinalization extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['evidence_references' => 'array', 'meaningful_change_detected' => 'boolean',
            'completed_at' => 'immutable_datetime', 'initial_researched_at' => 'immutable_datetime',
            'next_research_at' => 'immutable_datetime', 'last_meaningful_change_at' => 'immutable_datetime'];
    }
}
