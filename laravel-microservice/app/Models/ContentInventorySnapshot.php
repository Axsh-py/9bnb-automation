<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ContentInventorySnapshot extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['synchronized_at' => 'immutable_datetime', 'valid_until' => 'immutable_datetime'];
    }
}
