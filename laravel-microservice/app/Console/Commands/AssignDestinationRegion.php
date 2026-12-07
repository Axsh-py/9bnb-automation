<?php

namespace App\Console\Commands;

use App\Domain\DestinationIntelligence\MexicanRegions;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

/**
 * Fills the reviewed state of a Mexican destination whose first-party payload never supplied one.
 *
 * It only fills a NULL region, accepts only a reviewed state name, and records who did it in an
 * append-only table. It never changes a region that is already set: a contradiction stays rejected.
 * Geography checks stay strict: a source must still name the locality, this state and the country.
 */
class AssignDestinationRegion extends Command
{
    protected $signature = 'destinations:assign-region {destinationId} {region} {--actor=}';

    protected $description = 'Record a reviewed state for a Mexican destination that has no region';

    public function handle(MexicanRegions $regions): int
    {
        $id = filter_var($this->argument('destinationId'), FILTER_VALIDATE_INT, ['options' => ['min_range' => 1]]);
        $actor = (string) $this->option('actor');
        $region = $regions->canonicalName((string) $this->argument('region'));
        if ($id === false || preg_match('/^operator:[A-Za-z0-9._-]{1,100}$/D', $actor) !== 1) {
            $this->error('A positive destination ID and --actor=operator:<name> are required.');

            return self::FAILURE;
        }
        if ($region === null) {
            $this->error('The region is not a reviewed Mexican state. No state was changed.');

            return self::FAILURE;
        }

        return DB::transaction(function () use ($id, $region, $actor): int {
            $destination = DB::table('destinations')->where('id', $id)->lockForUpdate()->first();
            if ($destination === null || $destination->country_code !== 'MX') {
                $this->error('No Mexican destination has that ID. No state was changed.');

                return self::FAILURE;
            }
            if ($destination->region !== null) {
                $this->error("The destination already has the region {$destination->region}. No state was changed.");

                return self::FAILURE;
            }
            $now = CarbonImmutable::now('UTC');
            DB::table('destinations')->where('id', $id)->whereNull('region')->update(['region' => $region, 'updated_at' => $now]);
            DB::table('destination_region_assignments')->insert(['destination_id' => $id, 'region' => $region, 'actor' => $actor, 'created_at' => $now]);
            $this->line(json_encode(['destination_id' => $id, 'name' => $destination->name, 'region' => $region, 'assigned' => true], JSON_UNESCAPED_UNICODE));

            return self::SUCCESS;
        });
    }
}
