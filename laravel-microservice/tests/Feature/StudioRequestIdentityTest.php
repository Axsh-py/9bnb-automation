<?php

namespace Tests\Feature;

use App\Models\ContentStudioAccount;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\Facades\Route;
use Tests\TestCase;

class StudioRequestIdentityTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Route::get('/identity-probe', fn (Request $request) => $request->ip());
    }

    private function ipSeenFrom(string $peer, string $forwarded): string
    {
        return $this->withServerVariables(['REMOTE_ADDR' => $peer])
            ->withHeader('X-Forwarded-For', $forwarded)->get('/identity-probe')->assertOk()->getContent();
    }

    public function test_forwarded_client_address_is_ignored_unless_the_proxy_is_configured(): void
    {
        config(['app.trusted_proxies' => '']);
        $this->assertSame('10.0.0.5', $this->ipSeenFrom('10.0.0.5', '203.0.113.9'));

        config(['app.trusted_proxies' => '10.0.0.0/24']);
        $this->assertSame('203.0.113.9', $this->ipSeenFrom('10.0.0.5', '203.0.113.9'));
        // A client outside the trusted range cannot choose its own address.
        $this->assertSame('198.51.100.7', $this->ipSeenFrom('198.51.100.7', '203.0.113.9'));

        // A wildcard would trust everyone, so it is ignored.
        config(['app.trusted_proxies' => '*']);
        $this->assertSame('10.0.0.5', $this->ipSeenFrom('10.0.0.5', '203.0.113.9'));
    }

    public function test_signed_in_editors_have_their_own_rate_limit_bucket(): void
    {
        $limiter = RateLimiter::limiter('studio');
        $request = Request::create('/content-studio/dashboard', server: ['REMOTE_ADDR' => '10.0.0.5']);

        $this->assertSame('studio-ip:10.0.0.5', $limiter($request)->key);

        $first = new ContentStudioAccount;
        $first->id = 41;
        Auth::guard('studio')->setUser($first);
        $this->assertSame('studio-account:41', $limiter($request)->key);

        $second = new ContentStudioAccount;
        $second->id = 42;
        Auth::guard('studio')->setUser($second);
        // Same proxy address, different editor: a different bucket.
        $this->assertSame('studio-account:42', $limiter($request)->key);
        $this->assertSame(120, $limiter($request)->maxAttempts);
    }
}
