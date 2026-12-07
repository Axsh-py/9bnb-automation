<?php

namespace App\Domain\LocalContentResearch;

use InvalidArgumentException;

final readonly class PublicWebSourceUrl
{
    public string $value;

    public string $host;

    public function __construct(string $url)
    {
        // This is a provenance reference, NEVER permission to make a local network request.
        // Source retrieval belongs to Anthropic's server tool. Only its fixed API endpoint
        // is contacted locally. Future fetchers must resolve/pin public IPs on every hop.
        if (strlen($url) > 2048 || ! mb_check_encoding($url, 'UTF-8')
            || preg_match('/[\x00-\x20\x7f\\\\]/', $url)
            || preg_match('/%(?:0[0-9a-f]|1[0-9a-f]|20|5c|7f)/i', $url)
            || filter_var($url, FILTER_VALIDATE_URL) === false) {
            throw new InvalidArgumentException('Invalid public web source URL.');
        }
        $parts = parse_url($url);
        $scheme = strtolower($parts['scheme'] ?? '');
        $host = strtolower($parts['host'] ?? '');
        if (! in_array($scheme, ['https', 'http'], true) || isset($parts['user']) || isset($parts['pass'])
            || (isset($parts['port']) && $parts['port'] !== ($scheme === 'https' ? 443 : 80))
            || strlen($host) > 253 || ! preg_match('/^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/D', $host)
            || preg_match('/(?:^|\.)(?:localhost|local|internal|intranet|lan|home|test|invalid|onion|arpa)$/D', $host)
            || $host === 'metadata.google.internal') {
            // DNS names only: IP literals (including alternate IPv4 and IPv6 forms),
            // single-label/local names, nonstandard ports, userinfo, and trailing dots fail closed.
            throw new InvalidArgumentException('Unsupported public web source URL.');
        }
        $this->host = $host;
        parse_str($parts['query'] ?? '', $query);
        foreach (array_keys($query) as $parameter) {
            if (preg_match('/^(?:api[_-]?key|access[_-]?token|token|auth(?:orization)?|password|secret|signature|x-amz-(?:credential|signature|security-token)|x-goog-(?:credential|signature))$/iD', (string) $parameter)) {
                throw new InvalidArgumentException('Credential-bearing source URLs are unsupported.');
            }
        }
        $this->value = $scheme.'://'.$host.($parts['path'] ?? '/')
            .(isset($parts['query']) ? '?'.$parts['query'] : '')
            .(isset($parts['fragment']) ? '#'.$parts['fragment'] : '');
    }
}
