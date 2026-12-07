<?php

namespace App\Http\Middleware;

use App\Domain\ContentGeneration\PropertyPreviewMedia;
use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

final class RequireContentStudioGrant
{
    public function handle(Request $request, Closure $next)
    {
        $grant = DB::table('content_studio_access_grants')->where('id', $request->route('grant'))
            ->whereNull('revoked_at')->where('expires_at', '>', now())->where('created_at', '<=', now())->first();
        abort_if($grant === null, 403, 'This review link has expired or was revoked. Ask your operator for a new link.');
        abort_if(! $request->isMethod('GET') && ! $grant->can_review, 403, 'This link provides read-only access.');
        $request->attributes->set('studio_grant', $grant);

        return $next($request)->withHeaders([
            'Cache-Control' => 'private, no-store, max-age=0', 'X-Robots-Tag' => 'noindex, nofollow, noarchive',
            'Referrer-Policy' => 'no-referrer', 'X-Content-Type-Options' => 'nosniff',
            'Content-Security-Policy' => "default-src 'none'; style-src 'self'; script-src 'self'; connect-src 'self'; img-src 'self' ".implode(' ', array_map(fn ($host) => 'https://'.$host, app(PropertyPreviewMedia::class)->hosts()))."; base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
        ]);
    }
}
