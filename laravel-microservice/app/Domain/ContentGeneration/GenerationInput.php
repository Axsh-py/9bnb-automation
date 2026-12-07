<?php

namespace App\Domain\ContentGeneration;

final readonly class GenerationInput
{
    public function __construct(public array $payload) {}
    public function json(): string { return json_encode($this->payload, JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE); }
}
