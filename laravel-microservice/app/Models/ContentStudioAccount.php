<?php

namespace App\Models;

use Illuminate\Foundation\Auth\User as Authenticatable;

final class ContentStudioAccount extends Authenticatable
{
    protected $table = 'content_studio_accounts';

    protected $guarded = ['id'];

    protected $hidden = ['password'];

    protected function casts(): array
    {
        return ['password' => 'hashed', 'can_review' => 'boolean', 'revoked_at' => 'immutable_datetime'];
    }
}
