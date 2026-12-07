<?php

namespace App\Http\Middleware;

use App\Domain\ContentGeneration\PropertyPreviewMedia;
use Closure;
use Illuminate\Http\Request;

final class ContentStudioSecurityHeaders
{
    public function handle(Request $request, Closure $next)
    {
        return $next($request)->withHeaders([
            'Cache-Control' => 'private, no-store, max-age=0', 'X-Robots-Tag' => 'noindex, nofollow, noarchive',
            'Referrer-Policy' => 'no-referrer', 'X-Content-Type-Options' => 'nosniff',
            'Content-Security-Policy' => "default-src 'none'; style-src 'self'; script-src 'self'; connect-src 'self'; img-src 'self' ".implode(' ', array_map(fn ($host) => 'https://'.$host, app(PropertyPreviewMedia::class)->hosts()))."; base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
        ]);
    }
}
