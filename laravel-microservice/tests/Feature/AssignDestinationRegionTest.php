<?php

namespace Tests\Feature;

use App\Models\Destination;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class AssignDestinationRegionTest extends TestCase
{
    use UsesResearchTestSchema;

    private function destination(?string $region = null, string $country = 'MX'): Destination
    {
        return Destination::create([
            'canonical_key' => 'mx/'.Str::uuid(), 'name' => 'Monterrey', 'slug' => 'monterrey-'.Str::random(6), 'city' => 'Monterrey',
            'location_type' => 'city', 'country' => 'Mexico', 'country_code' => $country, 'status' => 'active', 'region' => $region,
        ]);
    }

    public function test_missing_region_is_filled_once_with_the_canonical_state_and_audited(): void
    {
        $destination = $this->destination();

        $this->artisan('destinations:assign-region', ['destinationId' => $destination->id, 'region' => 'nuevo leon', '--actor' => 'operator:test'])
            ->assertSuccessful();

        $this->assertSame('Nuevo León', $destination->fresh()->region);
        $this->assertDatabaseHas('destination_region_assignments', ['destination_id' => $destination->id, 'region' => 'Nuevo León', 'actor' => 'operator:test']);

        // A second assignment never overwrites the stored state.
        $this->artisan('destinations:assign-region', ['destinationId' => $destination->id, 'region' => 'Jalisco', '--actor' => 'operator:test'])
            ->assertFailed();
        $this->assertSame('Nuevo León', $destination->fresh()->region);
        $this->assertDatabaseCount('destination_region_assignments', 1);
    }

    public function test_unreviewed_regions_existing_regions_and_bad_input_change_nothing(): void
    {
        $empty = $this->destination();
        $set = $this->destination('Jalisco');
        $foreign = $this->destination(null, 'US');

        foreach ([
            [$empty->id, 'Mexico', 'operator:test'],          // the country is never a state
            [$empty->id, 'Atlantis', 'operator:test'],
            [$empty->id, 'Nuevo León', 'automation:bot'],     // only a named operator
            [$set->id, 'Nuevo León', 'operator:test'],
            [$foreign->id, 'Nuevo León', 'operator:test'],
            [999999, 'Nuevo León', 'operator:test'],
        ] as [$id, $region, $actor]) {
            $this->artisan('destinations:assign-region', ['destinationId' => $id, 'region' => $region, '--actor' => $actor])->assertFailed();
        }

        $this->assertNull($empty->fresh()->region);
        $this->assertSame('Jalisco', $set->fresh()->region);
        $this->assertNull($foreign->fresh()->region);
        $this->assertDatabaseCount('destination_region_assignments', 0);
    }

    public function test_assignment_record_is_append_only(): void
    {
        $destination = $this->destination();
        $this->artisan('destinations:assign-region', ['destinationId' => $destination->id, 'region' => 'Nuevo León', '--actor' => 'operator:test'])
            ->assertSuccessful();

        $this->expectException(QueryException::class);
        DB::table('destination_region_assignments')->update(['region' => 'Jalisco']);
    }
}
