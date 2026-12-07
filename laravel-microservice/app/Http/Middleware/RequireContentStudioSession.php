<?php

namespace App\Http\Middleware;

use App\Domain\ContentAutomation\StudioSessionAccess;
use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class RequireContentStudioSession
{
    public function handle(Request $request, Closure $next)
    {
        $account = Auth::guard('studio')->user();
        $id = $request->session()->get('studio_grant_id');
        $grant = $account !== null && is_string($id) && Str::isUuid($id)
            ? DB::table('content_studio_access_grants as g')->join('content_studio_account_grants as a', 'a.grant_id', '=', 'g.id')
                ->where('g.id', $id)->where('a.account_id', $account->id)->whereNull('g.revoked_at')
                ->where('g.expires_at', '>', now())->where('g.created_at', '<=', now())->first(['g.*']) : null;
        if ($account === null || $account->revoked_at !== null || $grant === null || (bool) $grant->can_review !== $account->can_review) {
            if ($account !== null) {
                app(StudioSessionAccess::class)->logout($request);
            }

            return $request->expectsJson()
                ? response()->json(['message' => 'Please sign in to Content Studio.'], 401)
                : redirect()->route('login');
        }
        abort_if(! $request->isMethod('GET') && ! $grant->can_review, 403, 'Your account has read-only access.');
        $request->attributes->set('studio_grant', $grant);
        $request->attributes->set('studio_session', true);

        return $next($request);
    }
}
