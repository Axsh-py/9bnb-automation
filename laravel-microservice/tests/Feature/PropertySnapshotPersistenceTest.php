<?php

namespace Tests\Feature;

use App\Domain\PropertyIntelligence\CalculatePropertySnapshotHash;
use App\Domain\PropertyIntelligence\DetectPropertySnapshotChange;
use App\Domain\PropertyIntelligence\NormalizeIncomingProperty;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Infrastructure\Database\MySqlApplicationSchema;
use App\Models\Destination;
use App\Models\DestinationResearchState;
use App\Models\PropertySnapshot;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use Symfony\Component\Process\Process;
use Tests\Support\UsesMySqlTestDatabase;
use Tests\TestCase;

class PropertySnapshotPersistenceTest extends TestCase
{
    use UsesMySqlTestDatabase;

    private string $schema;

    protected function setUp(): void
    {
        parent::setUp();
        if (config('database.default') === 'mysql') {
            $this->createMySqlTestDatabase();
            $this->schema = $this->mysqlTestDatabase;
            app(MySqlApplicationSchema::class)->install();
            config(['database.connections.mysql_test.enforce_content_contracts' => true]);
            DB::purge('mysql_test');

            return;
        }
        // Dedicated connection and random schema: never migrate/reset public data.
        $connection = config('database.connections.pgsql');
        $connection['database'] = getenv('FOUNDATION_TEST_DATABASE') ?: '9bnb_ai_content';
        $connection['url'] = null;
        $this->schema = 'foundation_test_'.bin2hex(random_bytes(8));
        $connection['search_path'] = $this->schema.',public';
        config(['database.connections.foundation_test' => $connection, 'database.default' => 'foundation_test']);
        DB::statement('CREATE SCHEMA '.$this->schema);
        foreach (glob(database_path('migrations_postgresql/2026*.php')) as $path) {
            DB::transaction(fn () => (require $path)->up());
        }
    }

    protected function tearDown(): void
    {
        try {
            if (isset($this->mysqlTestDatabase)) {
                $this->dropMySqlTestDatabase();

                return;
            }
            if (isset($this->schema)) {
                DB::statement('DROP SCHEMA '.$this->schema.' CASCADE');
                DB::purge('foundation_test');
            }
        } finally {
            parent::tearDown();
        }
    }

    private function payload(): array
    {
        return ['source_system' => '9bnb', 'source_property_id' => 'mx-1',
            'title' => 'Casa Tulum', 'country_code' => 'MX', 'currency' => 'MXN',
            'latitude' => 20.2114, 'longitude' => -87.4654];
    }

    public function test_detection_rotation_recurrence_and_source_separation(): void
    {
        $store = app(StorePropertySnapshot::class);
        $detect = app(DetectPropertySnapshotChange::class);
        $payload = $this->payload();
        $hash = app(CalculatePropertySnapshotHash::class)->handle(app(NormalizeIncomingProperty::class)->handle($payload));
        $this->assertSame('new', $detect->handle('9bnb', 'mx-1', $hash)['decision']);
        $a = $store->handle($payload);
        $this->assertTrue($a->is_current);
        $this->assertSame('unchanged', $detect->handle(' 9bnb ', ' mx-1 ', strtoupper($hash))['decision']);
        $this->assertSame($a->id, $store->handle($payload)->id);
        $this->assertSame('changed', $detect->handle('9bnb', 'mx-1', str_repeat('a', 64))['decision']);
        $b = $store->handle(array_replace($payload, ['title' => 'Casa Tulum Renovada']));
        $c = $store->handle($payload);
        $this->assertNotSame($a->id, $c->id);
        $this->assertFalse($a->fresh()->is_current);
        $this->assertFalse($b->fresh()->is_current);
        $this->assertSame(3, PropertySnapshot::count());
        $this->assertSame(1, PropertySnapshot::current()->count());
        $store->handle(array_replace($payload, ['source_system' => 'other']));
        $this->assertSame(2, PropertySnapshot::current()->count());
        $location = DB::selectOne('SELECT ST_Longitude(location) AS lng, ST_Latitude(location) AS lat FROM property_snapshots WHERE id = ?', [$c->id]);
        $this->assertEquals(-87.4654, $location->lng);
        $this->assertEquals(20.2114, $location->lat);
        $this->assertSame('0101000020E6100000'.strtoupper(bin2hex(pack('e', -87.4654).pack('e', 20.2114))), $c->fresh()->toArray()['location']);
    }

    public function test_invalid_detection_inputs(): void
    {
        foreach ([['', '1', str_repeat('a', 64)], ['x', ' ', str_repeat('a', 64)], ['x', '1', 'invalid']] as $input) {
            try {
                app(DetectPropertySnapshotChange::class)->handle(...$input);
                $this->fail('Expected validation failure');
            } catch (InvalidArgumentException) {
                $this->addToAssertionCount(1);
            }
        }
    }

    public function test_failed_insert_rolls_back_rotation(): void
    {
        $store = app(StorePropertySnapshot::class);
        $a = $store->handle($this->payload());
        try {
            $store->handle(array_replace($this->payload(), ['title' => str_repeat('x', 256)]));
            $this->fail('Expected database failure');
        } catch (QueryException) {
            $this->assertTrue($a->fresh()->is_current);
            $this->assertSame(1, PropertySnapshot::count());
        }
    }

    public function test_database_rejects_second_current_snapshot(): void
    {
        $a = app(StorePropertySnapshot::class)->handle($this->payload());
        $this->expectException(QueryException::class);
        $a->replicate(['public_id'])->save();
    }

    public function test_destination_state_is_shared_and_unique(): void
    {
        $destination = Destination::create(['canonical_key' => 'mx/quintana-roo/tulum',
            'name' => 'Tulum', 'slug' => 'tulum', 'location_type' => 'city',
            'country' => 'Mexico', 'country_code' => 'MX']);
        app(StorePropertySnapshot::class)->handle($this->payload(), $destination->id);
        app(StorePropertySnapshot::class)->handle(array_replace($this->payload(), ['source_property_id' => 'mx-2']), $destination->id);
        $state = DestinationResearchState::create(['destination_id' => $destination->id]);
        $this->assertSame(2, $destination->currentPropertySnapshots()->count());
        $this->assertSame($destination->id, app(StorePropertySnapshot::class)->handle($this->payload())->destination_id);
        $this->assertSame($state->id, $destination->researchState->id);
        $this->assertNull($state->fresh()->last_researched_at);
        $this->expectException(QueryException::class);
        DestinationResearchState::create(['destination_id' => $destination->id]);
    }

    public function test_stale_source_version_is_rejected(): void
    {
        $store = app(StorePropertySnapshot::class);
        $a = $store->handle($this->payload() + ['source_updated_at' => '2026-09-05T12:00:00Z']);
        try {
            $store->handle(array_replace($this->payload(), ['title' => 'Old title', 'source_updated_at' => '2026-09-04T12:00:00Z']));
            $this->fail('Expected stale version rejection');
        } catch (InvalidArgumentException) {
            $this->assertTrue($a->fresh()->is_current);
            $this->assertSame(1, PropertySnapshot::count());
        }
    }

    public function test_concurrent_first_delivery_creates_one_snapshot(): void
    {
        $workers = [];
        $writerConnectionId = DB::selectOne('SELECT CONNECTION_ID() AS id')->id;
        DB::beginTransaction();
        DB::select('SELECT app_transaction_lock(?) AS `value`', [json_encode(['9bnb', 'mx-concurrent'])]);
        try {
            for ($i = 0; $i < 2; $i++) {
                $worker = new Process([PHP_BINARY, base_path('tests/Support/store_snapshot_worker.php'), $this->schema], base_path());
                $worker->setTimeout(120);
                $worker->start();
                $workers[] = $worker;
            }
            // Hold the exact identity lock until BOTH writers are waiting for it.
            // This proves contention instead of relying on process timing.
            $deadline = microtime(true) + 60;
            do {
                foreach ($workers as $worker) {
                    if (! $worker->isRunning()) {
                        $this->fail($worker->getErrorOutput().$worker->getOutput());
                    }
                }
                $waiting = DB::connection('mysql_admin')->selectOne('SELECT COUNT(DISTINCT waits.REQUESTING_ENGINE_TRANSACTION_ID) AS total
                    FROM performance_schema.data_lock_waits waits
                    JOIN information_schema.innodb_trx held ON held.trx_id=waits.BLOCKING_ENGINE_TRANSACTION_ID
                    WHERE held.trx_mysql_thread_id=?', [$writerConnectionId])->total;
                if ((int) $waiting === 2) {
                    break;
                }
                usleep(100000);
            } while (microtime(true) < $deadline);
            $this->assertSame(2, (int) $waiting, 'Both workers must contend on the source identity lock.');
            DB::commit();
            foreach ($workers as $worker) {
                $worker->wait();
                $this->assertTrue($worker->isSuccessful(), $worker->getErrorOutput().$worker->getOutput());
            }
            $this->assertSame(1, PropertySnapshot::count());
            $this->assertSame(1, PropertySnapshot::current()->count());
        } finally {
            if (DB::transactionLevel() > 0) {
                DB::rollBack();
            }
            foreach ($workers as $worker) {
                $worker->stop();
            }
        }
    }

    public function test_database_rejects_invalid_coordinates(): void
    {
        $a = app(StorePropertySnapshot::class)->handle($this->payload());
        $this->expectException(QueryException::class);
        DB::table('property_snapshots')->where('id', $a->id)->update(['latitude' => 91]);
    }

    public function test_missing_coordinates_do_not_create_a_location(): void
    {
        $a = app(StorePropertySnapshot::class)->handle(array_replace($this->payload(), ['latitude' => null]));
        $this->assertNull(DB::table('property_snapshots')->where('id', $a->id)->value('location'));
    }
}
