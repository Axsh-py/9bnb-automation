<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ContentInventoryItem extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['source_updated_at' => 'immutable_datetime'];
    }
}
