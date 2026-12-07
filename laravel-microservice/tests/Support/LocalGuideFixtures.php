<?php

namespace Tests\Support;

use App\Domain\ResearchEvidence\ExtractLocalEvidence;
use App\Domain\ResearchEvidence\ResearchSourceContent;

trait LocalGuideFixtures
{
    protected function localItem(array $changes = []): array
    {
        return array_replace([
            'name' => 'Patio Restaurant', 'category' => 'restaurant',
            'description' => 'Patio Restaurant in Puebla serves regional dishes in its dining room. Its menu includes mole poblano and seasonal vegetables.',
            'address' => 'Puebla, Mexico', 'operating_status' => 'listed', 'opening_hours' => null,
            'latitude' => null, 'longitude' => null, 'rating' => null, 'rating_count' => null,
            'source_authority' => 'government', 'geography_excerpt' => 'Location: Puebla, Puebla, Mexico',
            'excerpts' => ['Patio Restaurant in Puebla serves regional dishes in its dining room.'],
        ], $changes);
    }

    protected function fakeLocalEvidence(array $items, string $status = 'completed'): void
    {
        config(['local_guide.enabled' => true]);
        $this->app->instance(ExtractLocalEvidence::class, new class($items, $status) implements ExtractLocalEvidence
        {
            public function __construct(private array $items, private string $status) {}

            public function handle(ResearchSourceContent $source, array $geography, ?float $deadline = null): array
            {
                return ['status' => $this->status, 'items' => $this->items, 'version' => 'verified-local-evidence-v1'];
            }
        });
    }
}
