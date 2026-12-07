<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ContentGenerationInput extends Model
{
    public $timestamps = false;
    protected $primaryKey = 'attempt_id';
    public $incrementing = false;
    protected $guarded = [];
    protected function casts(): array { return ['payload'=>'array','frozen_at'=>'immutable_datetime']; }
}
