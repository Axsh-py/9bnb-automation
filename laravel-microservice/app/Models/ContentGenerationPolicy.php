<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ContentGenerationPolicy extends Model
{
    public $timestamps = false;
    protected $guarded = ['id'];
    protected function casts(): array { return ['policy' => 'array', 'created_at' => 'immutable_datetime']; }
}
