<?php

namespace Tests\Unit;

use App\Domain\PropertyIntelligence\CalculatePropertySnapshotHash;
use App\Domain\PropertyIntelligence\NormalizeIncomingProperty;
use InvalidArgumentException;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\TestCase;

class PropertyNormalizationTest extends TestCase
{
    private function payload(): array
    {
        return ['source_property_id' => ' mx-1 ', 'title' => ' Casa Tulum ',
            'country_code' => ' mx ', 'currency' => ' mxn ', 'city' => ' Tulum ',
            'latitude' => '20.2114', 'longitude' => '-87.4654', 'bedrooms' => '2',
            'bathrooms' => '2.0', 'nightly_price' => '1500.00',
            'amenities' => ['Pool', ' wifi ', 'pool'], 'features' => ['Terrace', 'Garden']];
    }

    public function test_mexico_normalization_and_raw_payload(): void
    {
        $payload = $this->payload();
        $value = (new NormalizeIncomingProperty)->handle($payload);
        $this->assertSame('Casa Tulum', $value['title']);
        $this->assertSame('mx-1', $value['source_property_id']);
        $this->assertSame('Tulum', $value['city']);
        $this->assertSame('MX', $value['country_code']);
        $this->assertSame('MXN', $value['currency']);
        $this->assertSame(20.2114, $value['latitude']);
        $this->assertSame(-87.4654, $value['longitude']);
        $this->assertSame(2, $value['bedrooms']);
        $this->assertSame(['Pool', 'wifi'], $value['amenities']);
        $this->assertSame($payload, $value['raw_source_payload']);
        $payload['amenities'] = array_reverse($payload['amenities']);
        $this->assertSame($value['amenities'], (new NormalizeIncomingProperty)->handle($payload)['amenities']);
    }

    public static function invalidValues(): array
    {
        return array_map(fn ($pair) => $pair, [
            ['latitude', 91], ['longitude', -181], ['nightly_price', -1],
            ['bathrooms', -1], ['bedrooms', -1], ['guest_capacity', -1],
            ['latitude', INF], ['longitude', NAN], ['country_code', '12'],
            ['currency', 'M1N'], ['source_system', ' '], ['source_property_id', ''],
        ]);
    }

    #[DataProvider('invalidValues')]
    public function test_invalid_values_are_rejected(string $key, mixed $value): void
    {
        $this->expectException(InvalidArgumentException::class);
        (new NormalizeIncomingProperty)->handle(array_replace($this->payload(), [$key => $value]));
    }

    public function test_semantic_hash_and_meaningful_change(): void
    {
        $normalizer = new NormalizeIncomingProperty;
        $hasher = new CalculatePropertySnapshotHash;
        $a = $this->payload();
        $b = array_replace($a, ['bedrooms' => 2, 'bathrooms' => 2, 'nightly_price' => 1500,
            'source_updated_at' => '2026-09-01T12:00:00Z',
            'amenities' => ['pool', 'WIFI'], 'features' => ['Garden', 'Terrace']]);
        $hash = $hasher->handle($normalizer->handle($a));
        $this->assertSame($hash, $hasher->handle($normalizer->handle($b)));
        $b['bedrooms'] = 3;
        $this->assertNotSame($hash, $hasher->handle($normalizer->handle($b)));
    }
}
