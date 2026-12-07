<?php

namespace Tests\Unit;

use App\Domain\DestinationIntelligence\MexicanRegions;
use App\Domain\LocalContentResearch\TimelySourceRegistry;
use LogicException;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

final class MexicanRegionsTest extends TestCase
{
    public static function reviewedSpellings(): array
    {
        return [
            ['CDMX', 'Ciudad de México'],
            ['Ciudad de México', 'Ciudad de México'],
            ['ciudad de mexico', 'Ciudad de México'],
            ['Mexico City', 'Ciudad de México'],
            ['Distrito Federal', 'Ciudad de México'],
            ['D.F.', 'Ciudad de México'],
            ['Querétaro', 'Querétaro'],
            ['  QUERETARO ', 'Querétaro'],
            ['Querétaro Arteaga', 'Querétaro'],
            ['Querétaro   de  Arteaga', 'Querétaro'],
            ['Nuevo Leon', 'Nuevo León'],
            ['NL', 'Nuevo León'],
            ['quintana roo', 'Quintana Roo'],
            ['Jalisco', 'Jalisco'],
            ['Baja California', 'Baja California'],
            ['Baja California Sur', 'Baja California Sur'],
            ['Michoacán de Ocampo', 'Michoacán'],
            ['Veracruz de Ignacio de la Llave', 'Veracruz'],
            ['Coahuila de Zaragoza', 'Coahuila'],
            ['Estado de México', 'Estado de México'],
            ['Edomex', 'Estado de México'],
        ];
    }

    #[DataProvider('reviewedSpellings')]
    public function test_reviewed_spellings_resolve_to_one_canonical_state(string $spelling, string $canonical): void
    {
        $this->assertSame($canonical, app(MexicanRegions::class)->canonicalName($spelling));
    }

    public function test_ambiguous_or_unknown_values_are_never_guessed_into_a_state(): void
    {
        $regions = app(MexicanRegions::class);

        foreach (['México', 'Mexico', 'Unknown Region', '', '   '] as $value) {
            $this->assertNull($regions->canonicalName($value));
        }

        $this->assertCount(32, config('mexico_regions.states'));
        $this->expectException(LogicException::class);
        new MexicanRegions(['a' => ['name' => 'Alpha', 'aliases' => ['Shared']], 'b' => ['name' => 'Beta', 'aliases' => ['shared']]]);
    }

    public function test_text_mentions_respect_whole_reviewed_terms(): void
    {
        $regions = app(MexicanRegions::class);

        $this->assertTrue($regions->mentionedIn('Coyoacán, CDMX', 'Ciudad de México'));
        $this->assertTrue($regions->mentionedIn('Tijuana, Baja California and Baja California Sur', 'Baja California'));
        $this->assertFalse($regions->mentionedIn('La Paz, Baja California Sur', 'Baja California'));
        // Short input-only abbreviations never confirm geography in free text.
        $this->assertFalse($regions->mentionedIn('Monterrey NL', 'Nuevo León'));
        $this->assertFalse($regions->mentionedIn('Coyoacán, CDMX', null));
    }

    public function test_timely_registry_resolves_region_aliases_from_reviewed_configuration(): void
    {
        $registry = app(TimelySourceRegistry::class);
        $destination = fn (string $city, ?string $region) => (object) ['country_code' => 'MX', 'city' => $city, 'region' => $region];

        $this->assertSame('mexico city', $registry->forDestination($destination('Mexico City', 'CDMX'))['registry_key']);
        $this->assertSame('mexico city', $registry->forDestination($destination('Mexico City', 'Ciudad de México'))['registry_key']);
        $this->assertSame('el marques', $registry->forDestination($destination('El Marqués', 'Querétaro Arteaga'))['registry_key']);
        $this->assertSame('monterrey', $registry->forDestination($destination('Monterrey', 'Nuevo León'))['registry_key']);
        $this->assertSame('guadalajara', $registry->forDestination($destination('Guadalajara', null))['registry_key']);
        $this->assertNull($registry->forDestination($destination('Guadalajara', 'Zacatecas')));
        $this->assertNull($registry->forDestination($destination('Tijuana', 'Baja California Sur')));
        $this->assertNull($registry->forDestination($destination('Mexico City', 'Unknown Region')));
    }
}
