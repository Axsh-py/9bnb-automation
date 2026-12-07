<?php

namespace App\Domain\ContentAutomation;

use Closure;
use Illuminate\Validation\Rules\Password;

final class StudioPasswordRules
{
    public static function for(bool $creating): array
    {
        // Bcrypt's input boundary is bytes, not Unicode characters. Never silently truncate.
        $rules = ['required', 'string', 'max:72', static function (string $attribute, mixed $value, Closure $fail): void {
            if (is_string($value) && strlen($value) > 72) {
                $fail('Use a password of at most 72 bytes.');
            }
        }];
        if ($creating) {
            $rules[] = 'confirmed';
            $rules[] = Password::min(12)->letters()->numbers();
        }

        return $rules;
    }
}
