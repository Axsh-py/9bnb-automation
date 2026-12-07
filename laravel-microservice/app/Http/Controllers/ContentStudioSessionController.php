<?php

namespace App\Http\Controllers;

use App\Domain\ContentAutomation\StudioPasswordRules;
use App\Domain\ContentAutomation\StudioSessionAccess;
use App\Models\ContentStudioAccount;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

final class ContentStudioSessionController extends Controller
{
    private static ?string $unknownAccountHash = null;

    public function home()
    {
        return redirect()->route(Auth::guard('studio')->check() ? 'studio.dashboard' : 'login');
    }

    public function create()
    {
        return Auth::guard('studio')->check() ? redirect()->route('studio.dashboard') : view('content-studio.login');
    }

    public function store(Request $request, StudioSessionAccess $access)
    {
        if (is_string($request->input('email'))) {
            $request->merge(['email' => mb_strtolower(trim($request->input('email')))]);
        }
        $data = $request->validate(['email' => 'required|string|email|max:254', 'password' => StudioPasswordRules::for(false)]);
        $key = 'studio-login:'.hash('sha256', $data['email'].'|'.$request->ip());
        if (RateLimiter::tooManyAttempts($key, 5)) {
            throw ValidationException::withMessages(['email' => 'Too many sign-in attempts. Please try again in a minute.']);
        }
        RateLimiter::hit($key, 60);
        // Laravel's Timebox pads a failed attempt to 200 ms, but a bcrypt check can take longer on a slower host.
        // Hashing for an unknown address too keeps both paths equally slow, so timing does not reveal accounts.
        if (! ContentStudioAccount::where('email', $data['email'])->exists()) {
            Hash::check($data['password'], self::$unknownAccountHash ??= Hash::make(Str::random(40)));
        }
        if (! Auth::guard('studio')->attempt($data + ['revoked_at' => null], remember: false)) {
            throw ValidationException::withMessages(['email' => 'These sign-in details could not be verified.']);
        }
        RateLimiter::clear($key);
        $access->login($request, Auth::guard('studio')->user());

        return redirect()->route('studio.dashboard');
    }

    public function destroy(Request $request, StudioSessionAccess $access)
    {
        $access->logout($request);

        return redirect()->route('login')->with('status', 'You have been signed out.');
    }

    public function setup(Request $request)
    {
        $invite = $this->invitation($request->route('token'));

        return $invite === null
            ? response()->view('content-studio.setup-expired', [], 410)
            : response()->view('content-studio.setup', ['invitation' => $invite]);
    }

    public function activate(Request $request, StudioSessionAccess $access)
    {
        if (is_string($request->input('email'))) {
            $request->merge(['email' => mb_strtolower(trim($request->input('email')))]);
        }
        $data = $request->validate([
            'name' => 'required|string|max:80', 'email' => 'required|string|email|max:254',
            'password' => StudioPasswordRules::for(true),
        ]);
        $account = DB::transaction(function () use ($request, $data) {
            $invite = $this->invitation($request->route('token'), true);
            if ($invite === null || ($invite->email !== null && $invite->email !== $data['email'])
                || ContentStudioAccount::where('email', $data['email'])->exists()) {
                throw ValidationException::withMessages(['email' => 'This setup link cannot create that account. Sign in if you already have an account.']);
            }
            $account = ContentStudioAccount::create([
                'name' => trim($data['name']), 'email' => $data['email'], 'password' => $data['password'],
                'can_review' => $invite->can_review,
            ]);
            DB::table('content_studio_invitations')->where('id', $invite->id)->update(['used_at' => CarbonImmutable::now('UTC'), 'used_by' => $account->id]);

            return $account;
        }, 3);
        $access->login($request, $account);

        return redirect()->route('studio.dashboard');
    }

    private function invitation(string $token, bool $lock = false): ?object
    {
        $query = DB::table('content_studio_invitations')->where('token_hash', hash('sha256', $token))
            ->whereNull('used_at')->whereNull('revoked_at')->where('expires_at', '>', now())->where('created_at', '<=', now());

        return ($lock ? $query->lockForUpdate() : $query)->first();
    }
}
