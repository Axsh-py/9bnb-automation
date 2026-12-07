<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class DestinationResearchFallback extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['authorized_at' => 'immutable_datetime', 'window_started_at' => 'immutable_datetime',
            'window_ended_at' => 'immutable_datetime', 'claimed_at' => 'immutable_datetime',
            'lease_expires_at' => 'immutable_datetime', 'executing_at' => 'immutable_datetime',
            'retry_at' => 'immutable_datetime', 'completed_at' => 'immutable_datetime'];
    }
}
