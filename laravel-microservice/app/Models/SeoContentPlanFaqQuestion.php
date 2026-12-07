<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class SeoContentPlanFaqQuestion extends Model
{
    public $timestamps = false;

    // Composite-key audit rows are read through plan relations; the atomic writer uses the query builder.
    public $incrementing = false;

    protected $primaryKey = null;

    protected $guarded = ['*'];

    protected function casts(): array
    {
        return ['evidence_claim_ids' => 'array'];
    }
}
