<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;

final class AuthenticateContentAutomation
{
    public function handle(Request $request, Closure $next)
    {
        $token = (string) config('content_automation.api_token', '');
        abort_if($token === '', 503, 'Content status access is not configured.');
        abort_unless(hash_equals($token, (string) $request->bearerToken()), 401, 'Unauthenticated.');

        return $next($request)->withHeaders(['Cache-Control' => 'private, no-store', 'X-Robots-Tag' => 'noindex, nofollow']);
    }
}
