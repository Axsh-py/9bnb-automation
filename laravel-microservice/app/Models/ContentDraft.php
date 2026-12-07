<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class ContentDraft extends Model
{
    public $timestamps = false;
    protected $guarded = ['id'];
    protected function casts(): array { return ['created_at'=>'immutable_datetime','max_prior_similarity'=>'float']; }
    public function sections(): HasMany { return $this->hasMany(ContentDraftSection::class, 'draft_id')->orderBy('position'); }
    public function groundings(): HasMany { return $this->hasMany(ContentDraftGrounding::class, 'draft_id'); }
    public function linkIntents(): HasMany { return $this->hasMany(ContentDraftLinkIntent::class, 'draft_id')->orderBy('position'); }
}
