<?php

namespace App\Domain\ContentOpportunity;

final readonly class OpportunityInput
{
    public function __construct(public array $payload) {}

    public function json(): string
    {
        return json_encode($this->payload, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    }
}
