<?php

namespace App\Infrastructure\Anthropic;

use App\Domain\LocalContentResearch\DestinationSourceDiscoveryFailed;
use GuzzleHttp\Psr7\StreamDecoratorTrait;
use GuzzleHttp\Psr7\Utils;
use Psr\Http\Message\StreamInterface;

final class BoundedAnthropicResponseStream implements StreamInterface
{
    use StreamDecoratorTrait;

    private StreamInterface $stream;

    public function __construct(private readonly int $maximumBytes)
    {
        $this->stream = Utils::streamFor(fopen('php://temp/maxmemory:2097152', 'w+'));
    }

    public function write($string): int
    {
        if ($this->stream->tell() + strlen($string) > $this->maximumBytes) {
            throw new DestinationSourceDiscoveryFailed('provider_response_too_large');
        }

        return $this->stream->write($string);
    }
}
