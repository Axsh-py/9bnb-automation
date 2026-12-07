<?php

namespace Tests\Feature;

use App\Models\ContentStudioAccount;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\Str;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentStudioSessionTest extends TestCase
{
    use UsesResearchTestSchema;

    private function account(bool $review = true, string $email = 'reviewer@example.test'): ContentStudioAccount
    {
        return ContentStudioAccount::create(['name' => 'Studio reviewer', 'email' => $email, 'password' => 'Fixture-only-Password-29', 'can_review' => $review]);
    }

    private function login(ContentStudioAccount $account): string
    {
        RateLimiter::clear('studio-login:'.hash('sha256', $account->email.'|127.0.0.1'));
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-only-Password-29'])->assertRedirect('/content-studio/dashboard');

        return session('studio_grant_id');
    }

    private function invite(array $options = []): string
    {
        $this->assertSame(0, Artisan::call('content:studio-invite', $options));
        $data = json_decode(Artisan::output(), true, flags: JSON_THROW_ON_ERROR);

        return parse_url($data['url'], PHP_URL_PATH);
    }

    public function test_main_url_leads_to_private_sign_in_and_anonymous_data_is_closed(): void
    {
        $this->assertFalse(file_exists(public_path(ltrim(route('studio.dashboard', absolute: false), '/'))), 'The dashboard must not collide with a public asset path served outside Laravel.');
        $this->get('/')->assertRedirect('/login');
        $this->get('/login')->assertOk()->assertSee('Sign in to Content Studio')->assertDontSee('Laracasts')
            ->assertHeader('X-Robots-Tag', 'noindex, nofollow, noarchive');
        $this->get('/content-studio')->assertRedirect('/login');
        $this->get('/content-studio/dashboard')->assertRedirect('/login');
        $this->getJson('/content-studio/data')->assertUnauthorized();
        $this->postJson('/content-studio/properties/'.Str::uuid().'/review', [])->assertUnauthorized();
        $this->get('/register')->assertNotFound();
        $this->postJson('/login', ['email' => ['invalid'], 'password' => ['invalid']])->assertUnprocessable();
    }

    public function test_single_use_invitation_creates_hashed_account_and_opens_unsigned_dashboard(): void
    {
        $url = $this->invite(['--email' => 'OWNER@example.test']);
        $token = basename($url);
        $this->assertSame(hash('sha256', $token), DB::table('content_studio_invitations')->sole()->token_hash);
        $this->assertStringNotContainsString($token, json_encode(DB::table('content_studio_invitations')->sole()));
        $this->get($url)->assertOk()->assertSee('owner@example.test')->assertHeader('Referrer-Policy', 'no-referrer');
        $payload = ['name' => 'Owner', 'email' => 'owner@example.test', 'password' => 'New-studio-password-2026', 'password_confirmation' => 'New-studio-password-2026'];
        $this->post($url, $payload)->assertRedirect('/content-studio/dashboard');
        $account = ContentStudioAccount::sole();
        $this->assertTrue(Hash::check($payload['password'], $account->password));
        $this->assertTrue($account->can_review);
        $this->assertAuthenticatedAs($account, 'studio');
        $this->get('/')->assertRedirect('/content-studio/dashboard');
        $this->get('/content-studio')->assertRedirect('/content-studio/dashboard');
        $this->get('/content-studio/dashboard')->assertOk()->assertSee('data-api="/content-studio/data"', false)->assertSee('Sign out')
            ->assertDontSee('signature=')->assertDontSee('This private link expires');
        $this->getJson('/content-studio/data')->assertOk()->assertJsonPath('publishing_enabled', false);
        $this->get($url)->assertStatus(410);
        $this->postJson($url, $payload)->assertUnprocessable();
        $this->assertSame(1, ContentStudioAccount::count());
        $this->assertSame(1, DB::table('content_studio_account_grants')->count());
    }

    public function test_wrong_email_expiry_revocation_and_password_rules_cannot_activate_an_invite(): void
    {
        $url = $this->invite(['--email' => 'owner@example.test']);
        $payload = ['name' => 'Owner', 'email' => 'different@example.test', 'password' => 'New-studio-password-2026', 'password_confirmation' => 'New-studio-password-2026'];
        $this->postJson($url, $payload)->assertUnprocessable();
        $payload['email'] = 'owner@example.test';
        $payload['password'] = $payload['password_confirmation'] = 'short';
        $this->postJson($url, $payload)->assertUnprocessable();
        $payload['password'] = $payload['password_confirmation'] = str_repeat('é', 40).'29';
        $this->postJson($url, $payload)->assertUnprocessable()->assertJsonValidationErrors('password');
        $this->assertSame(0, ContentStudioAccount::count());
        DB::table('content_studio_invitations')->update(['revoked_at' => $this->researchNow]);
        $this->get($url)->assertStatus(410);
        $expired = $this->invite(['--hours' => 1]);
        $this->travelTo($this->researchNow->addHours(2));
        $this->get($expired)->assertStatus(410);
        $this->get('/setup/'.str_repeat('a', 64))->assertStatus(410);
    }

    public function test_password_login_rotates_session_logout_revokes_grant_and_old_cookie_access(): void
    {
        $account = $this->account();
        $this->get('/login');
        $old = session()->getId();
        $grant = $this->login($account);
        $this->assertNotSame($old, session()->getId());
        $this->getJson('/content-studio/data')->assertOk();
        $this->get('/logout')->assertStatus(405);
        $this->post('/logout')->assertRedirect('/login');
        $this->assertGuest('studio');
        $this->assertNotNull(DB::table('content_studio_access_grants')->where('id', $grant)->value('revoked_at'));
        $this->getJson('/content-studio/data')->assertUnauthorized();
        $this->get('/')->assertRedirect('/login');
        $this->login($account);
        $this->get('/content-studio/dashboard')->assertOk();
    }

    public function test_wrong_password_is_generic_throttled_and_never_flashed(): void
    {
        $account = $this->account();
        $key = 'studio-login:'.hash('sha256', $account->email.'|127.0.0.1');
        RateLimiter::clear($key);
        for ($i = 0; $i < 5; $i++) {
            $this->post('/login', ['email' => $account->email, 'password' => 'wrong-secret-password'])->assertSessionHasErrors('email');
        }
        $this->assertNull(session()->getOldInput('password'));
        $this->postJson('/login', ['email' => $account->email, 'password' => 'Fixture-only-Password-29'])->assertUnprocessable()
            ->assertJsonPath('errors.email.0', 'Too many sign-in attempts. Please try again in a minute.');
        $this->assertGuest('studio');
        $this->assertSame(0, DB::table('content_studio_access_grants')->count());
        RateLimiter::clear($key);
    }

    public function test_viewer_account_cannot_review_or_upgrade_its_own_permissions(): void
    {
        $url = $this->invite(['--read-only' => true]);
        $this->post($url, ['name' => 'Viewer', 'email' => 'viewer@example.test', 'password' => 'New-studio-password-2026', 'password_confirmation' => 'New-studio-password-2026', 'can_review' => true])->assertRedirect('/content-studio/dashboard');
        $this->assertFalse(ContentStudioAccount::sole()->can_review);
        $this->getJson('/content-studio/data')->assertOk();
        $this->postJson('/content-studio/properties/'.Str::uuid().'/review', [])->assertForbidden();
    }

    public function test_revoked_or_expired_grant_and_revoked_account_end_session(): void
    {
        $account = $this->account();
        $grant = $this->login($account);
        DB::table('content_studio_access_grants')->where('id', $grant)->update(['revoked_at' => $this->researchNow]);
        $this->getJson('/content-studio/data')->assertUnauthorized();
        $this->login($account);
        $this->travelTo($this->researchNow->addHours(13));
        $this->get('/content-studio/dashboard')->assertRedirect('/login');
        $this->travelBack();
        $this->login($account);
        $this->assertSame(0, Artisan::call('content:studio-account', ['email' => $account->email, '--revoke' => true]));
        Auth::guard('studio')->forgetUser();
        $this->getJson('/content-studio/data')->assertUnauthorized();
        $this->postJson('/login', ['email' => $account->email, 'password' => 'Fixture-only-Password-29'])->assertUnprocessable();
        $this->assertSame(0, Artisan::call('content:studio-account', ['email' => $account->email, '--restore' => true]));
        $this->login($account);
        $this->getJson('/content-studio/data')->assertOk();
    }

    public function test_cross_account_grant_and_signed_link_do_not_grant_permanent_access(): void
    {
        $account = $this->account();
        $grant = $this->login($account);
        $other = $this->account(false, 'other@example.test');
        $this->actingAs($other, 'studio')->withSession(['studio_grant_id' => $grant])->getJson('/content-studio/data')->assertUnauthorized();
        $id = (string) Str::uuid();
        DB::table('content_studio_access_grants')->insert(['id' => $id, 'reviewer' => 'Shared link', 'can_review' => true, 'created_at' => $this->researchNow, 'expires_at' => $this->researchNow->addDay()]);
        $this->withSession(['studio_grant_id' => $id])->getJson('/content-studio/data')->assertUnauthorized();
        $this->assertSame(0, DB::table('content_draft_review_events')->count());
    }

    public function test_invitation_cannot_overwrite_an_existing_account(): void
    {
        $account = $this->account();
        $before = $account->fresh()->getRawOriginal();
        $url = $this->invite();
        $this->postJson($url, ['name' => 'Replacement', 'email' => $account->email, 'password' => 'New-studio-password-2026', 'password_confirmation' => 'New-studio-password-2026'])->assertUnprocessable();
        $this->assertSame($before, $account->fresh()->getRawOriginal());
        $this->assertNull(DB::table('content_studio_invitations')->sole()->used_at);
        $this->assertSame(2, Artisan::call('content:studio-invite', ['--email' => $account->email]));
    }
}
