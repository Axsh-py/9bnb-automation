<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ContentOpportunity extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['evidence_claim_ids' => 'array', 'created_at' => 'immutable_datetime'];
    }
}
