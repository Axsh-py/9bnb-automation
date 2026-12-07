<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ContentOpportunityEvidence extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    protected $table = 'content_opportunity_evidence';

    public $incrementing = false;

    protected function casts(): array
    {
        return [];
    }
}
