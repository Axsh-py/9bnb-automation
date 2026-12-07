<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ContentOpportunityEvaluation extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['claimed_at' => 'immutable_datetime', 'lease_expires_at' => 'immutable_datetime', 'executing_at' => 'immutable_datetime', 'retry_at' => 'immutable_datetime', 'completed_at' => 'immutable_datetime', 'created_at' => 'immutable_datetime'];
    }
}
