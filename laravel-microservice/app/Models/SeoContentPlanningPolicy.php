<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class SeoContentPlanningPolicy extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['payload' => 'array', 'created_at' => 'immutable_datetime'];
    }
}
