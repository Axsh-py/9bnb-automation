<?php

namespace App\Domain\ContentAutomation;

use App\Models\ContentStudioAccount;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class StudioSessionAccess
{
    public function login(Request $request, ContentStudioAccount $account): void
    {
        // A signed sharing link never grants a permanent account or session.
        $this->revokeGrant($request);
        $grant = DB::transaction(function () use ($account) {
            $current = ContentStudioAccount::whereKey($account->id)->whereNull('revoked_at')->sharedLock()->firstOrFail();
            $id = (string) Str::uuid();
            $now = CarbonImmutable::now('UTC');
            DB::table('content_studio_access_grants')->insert([
                'id' => $id, 'reviewer' => mb_substr('account:'.$current->id.' '.$current->name, 0, 100),
                'can_review' => $current->can_review, 'created_at' => $now, 'expires_at' => $now->addHours(12),
            ]);
            DB::table('content_studio_account_grants')->insert(['grant_id' => $id, 'account_id' => $current->id]);

            return $id;
        });
        Auth::guard('studio')->login($account);
        $request->session()->regenerate();
        $request->session()->put('studio_grant_id', $grant);
    }

    public function logout(Request $request): void
    {
        $this->revokeGrant($request);
        Auth::guard('studio')->logout();
        $request->session()->invalidate();
        $request->session()->regenerateToken();
    }

    private function revokeGrant(Request $request): void
    {
        $grant = $request->session()->get('studio_grant_id');
        if (is_string($grant) && Str::isUuid($grant)) {
            DB::table('content_studio_access_grants')->where('id', $grant)->whereNull('revoked_at')->update(['revoked_at' => CarbonImmutable::now('UTC')]);
        }
    }
}
