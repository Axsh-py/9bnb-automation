<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class SeoContentPlanEvidence extends Model
{
    public $timestamps = false;

    // Composite-key audit rows are read through plan relations; the atomic writer uses the query builder.
    public $incrementing = false;

    protected $primaryKey = null;

    protected $guarded = ['*'];

    protected $table = 'seo_content_plan_evidence';

    protected function casts(): array
    {
        return [];
    }
}
