<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ContentOpportunityInput extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected $primaryKey = 'attempt_id';

    public $incrementing = false;

    protected function casts(): array
    {
        return ['payload' => 'array', 'frozen_at' => 'immutable_datetime'];
    }
}
