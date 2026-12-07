# Content Studio permanent entry

Opening `/` now leads to `/login`, or `/content-studio/dashboard` when signed in. The dashboard path deliberately avoids the physical `public/content-studio` assets directory, which Laravel's development server serves outside its router. The default Laravel welcome view is no longer the root route. The dashboard uses the existing property projection and review workflow, including unpublished drafts, version history and semantic approval fences.

## Initial account setup

From the repository root with Docker Desktop running:

```powershell
docker compose up -d
docker compose exec ai-content-api php artisan content:studio-invite --hours=24
```

Open the returned setup URL once and choose a name, email and password. Subsequent visits use `http://localhost:18000` and email/password sign-in. An invitation is single-use, stored only as a SHA-256 token hash, expires after the requested duration and cannot overwrite an existing account. Only the operator CLI issues invitations. There is no public registration endpoint.

Use `--email=editor@example.com` to bind an invitation to one email, or `--read-only` for viewer access. No email is sent by these commands. Deliver invitations privately.

## Access management

```powershell
docker compose exec ai-content-api php artisan content:studio-account editor@example.com --revoke
docker compose exec ai-content-api php artisan content:studio-account editor@example.com --restore
docker compose exec ai-content-api php artisan content:studio-account editor@example.com --reset-password
```

Password reset prompts for a password privately; never pass passwords as CLI arguments. All existing sessions for the account are revoked on access changes or password reset. Resetting a password does not restore a disabled account; restoration is explicit.

## Security and compatibility

- A dedicated Laravel session guard and account table isolate Content Studio access from unrelated application users.
- Login regenerates the session ID. Passwords are hashed with Laravel's configured hasher; bcrypt's 72-byte boundary is validated explicitly. Sessions use existing HttpOnly/SameSite cookie configuration. HTTPS deployments must set `SESSION_SECURE_COOKIE=true`.
- Login has per-account/IP attempt limits plus an IP route limit. Setup, login, logout and review POST requests keep Laravel's CSRF protection.
- A server-side grant binds each login to its exact account. It has a 12-hour absolute limit in addition to the configured session idle timeout. Expiry requires normal sign-in, never a new operator-generated dashboard link.
- Every protected request checks account status, grant owner, expiry, revocation and current review permissions. The database also checks current account review rights when a review event is inserted.
- Logout revokes the grant and invalidates the session. The dashboard contains a Sign out button and returns expired sessions to sign-in.
- Login, setup and session dashboard responses use no-store, noindex, no-referrer and a restrictive Content Security Policy.
- Existing signed links remain an independent sharing option. They cannot create or authenticate a permanent account. The server integration API still requires its bearer token.
- Account tables and session-grant mappings are additive. Existing properties, drafts, review events, research records and API credentials are untouched. Google Places and website publishing settings are unchanged.

## Validation

`ContentStudioSessionTest` covers root routing, guest denial, setup/replay/expiry/revocation, hashed passwords, no privilege self-upgrade, rate limiting, password boundaries, session rotation/logout, account revocation/restoration and cross-account grant rejection. `ContentAutomationClientTest` covers session-backed review attribution alongside the existing signed-link behavior. Live browser checks verify the login and setup pages without consuming the owner's invitation or submitting a property review.

Verified on 28 September 2026: 21 affected tests passed with 296 assertions; 15 PHP files passed formatting, JavaScript syntax and `git diff --check` passed. Live login/setup returned HTTP 200, unauthenticated data returned 401, and a login POST without CSRF returned 419. Browser widths 320, 390, 768 and 1440 had no overflow or page errors. All 550 pre-existing draft/section/grounding/review rows matched their original hashes, all nine protected location/provenance files remained unchanged, eight properties remained available, published drafts stayed at zero, and failed jobs stayed at zero. The new account migration is applied. No owner password or property review was fabricated during verification.
