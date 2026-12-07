<?php

namespace App\Http\Middleware;

use Illuminate\Http\Middleware\TrustProxies;
use Illuminate\Http\Request;

/**
 * Trusts forwarded headers only from the explicitly configured proxy addresses (TRUSTED_PROXIES).
 *
 * With nothing configured no proxy is trusted, so a client cannot spoof X-Forwarded-For to pick its own
 * rate-limit identity. The proxy in front must overwrite X-Forwarded-For rather than pass a client value on.
 */
final class TrustConfiguredProxies extends TrustProxies
{
    protected $headers = Request::HEADER_X_FORWARDED_FOR | Request::HEADER_X_FORWARDED_HOST
        | Request::HEADER_X_FORWARDED_PORT | Request::HEADER_X_FORWARDED_PROTO;

    /**
     * @return list<string>|null
     */
    protected function proxies(): ?array
    {
        $proxies = array_values(array_filter(array_map('trim', explode(',', (string) config('app.trusted_proxies'))),
            // A wildcard would trust every client; only explicit addresses or CIDR ranges are accepted.
            fn (string $proxy): bool => $proxy !== '' && $proxy !== '*' && $proxy !== '**'));

        return $proxies === [] ? null : $proxies;
    }
}
