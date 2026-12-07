<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class RequireExpiringContentPreview
{
    public function handle(Request $request, Closure $next)
    {
        $expires = $request->query('expires');
        abort_unless(is_string($expires) && preg_match('/^[1-9][0-9]{0,10}$/D', $expires)
            && (int) $expires > now()->timestamp
            && (int) $expires <= now()->addDays(7)->timestamp, 403);

        // A link handed out through a review grant carries that grant inside its signature, so revoking the
        // grant also ends every preview link it issued. Operator links issued from the CLI carry no grant.
        $grant = $request->query('grant');
        if ($grant !== null) {
            abort_unless(is_string($grant) && Str::isUuid($grant) && DB::table('content_studio_access_grants')->where('id', $grant)
                ->whereNull('revoked_at')->where('expires_at', '>', now())->where('created_at', '<=', now())->exists(),
                403, 'This review link has expired or was revoked. Ask your operator for a new link.');
        }

        return $next($request);
    }
}
