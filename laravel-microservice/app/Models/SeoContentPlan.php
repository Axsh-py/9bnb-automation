<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class SeoContentPlan extends Model
{
    public $timestamps = false;

    protected $guarded = ['id'];

    public function opportunity(): BelongsTo
    {
        return $this->belongsTo(ContentOpportunity::class, 'opportunity_id');
    }

    public function topics(): HasMany
    {
        return $this->hasMany(SeoContentPlanTopic::class, 'plan_id')->orderBy('position');
    }

    public function sections(): HasMany
    {
        return $this->hasMany(SeoContentPlanSection::class, 'plan_id')->orderBy('position');
    }

    public function faqQuestions(): HasMany
    {
        return $this->hasMany(SeoContentPlanFaqQuestion::class, 'plan_id')->orderBy('position');
    }

    public function evidence(): HasMany
    {
        return $this->hasMany(SeoContentPlanEvidence::class, 'plan_id')->orderBy('field_path')->orderBy('evidence_claim_id');
    }

    protected function casts(): array
    {
        return ['response' => 'array', 'created_at' => 'immutable_datetime', 'preserve_existing_slug' => 'boolean'];
    }
}
