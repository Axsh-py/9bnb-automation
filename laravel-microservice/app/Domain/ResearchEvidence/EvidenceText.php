<?php

namespace App\Domain\ResearchEvidence;

use Illuminate\Support\Str;
use InvalidArgumentException;

final class EvidenceText
{
    public static function normalize(string $text): string
    {
        if (! mb_check_encoding($text, 'UTF-8') || preg_match('/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/', $text)) {
            throw new InvalidArgumentException('Invalid source text.');
        }

        return trim(preg_replace('/\s+/u', ' ', strip_tags($text)));
    }

    public static function identity(string $text): string
    {
        return Str::lower(Str::ascii(self::normalize($text)));
    }

    public static function sensitive(string $text): bool
    {
        return (bool) preg_match('/sk-ant-|(?:authorization|x-api-key)\s*[:=]|bearer\s+[a-z0-9._-]+|<thinking>|<\/?analysis>/i', $text);
    }
}
