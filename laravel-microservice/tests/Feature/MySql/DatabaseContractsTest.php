<?php

namespace Tests\Feature\MySql;

use App\Infrastructure\Database\MySqlApplicationSchema;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Tests\Support\UsesMySqlTestDatabase;
use Tests\TestCase;

class DatabaseContractsTest extends TestCase
{
    use UsesMySqlTestDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->createMySqlTestDatabase();
        app(MySqlApplicationSchema::class)->install();
        config(['database.connections.mysql_test.enforce_content_contracts' => true]);
        DB::purge('mysql_test');
    }

    protected function tearDown(): void
    {
        try {
            $this->dropMySqlTestDatabase();
        } finally {
            parent::tearDown();
        }
    }

    public function test_native_contracts_install_and_reject_an_invalid_destination_without_saving_it(): void
    {
        $this->assertGreaterThan(300, (int) DB::selectOne('SELECT COUNT(*) AS total FROM information_schema.triggers WHERE trigger_schema=DATABASE()')->total);
        $destination = ['public_id' => (string) Str::uuid(), 'canonical_key' => 'mx/test-invalid', 'name' => 'Test', 'slug' => 'test', 'location_type' => 'city', 'country' => 'Mexico', 'country_code' => 'MX', 'latitude' => 120, 'longitude' => -99.1332];
        try {
            DB::table('destinations')->insert($destination);
            $this->fail('An out-of-range location was saved.');
        } catch (QueryException $error) {
            $this->assertStringContainsString('Constraint destinations_latitude_bounds', $error->getMessage());
        }
        $this->assertSame(0, DB::table('destinations')->count());
    }

    public function test_unsealed_inventory_rolls_back_but_a_complete_atomic_batch_commits_and_stays_immutable(): void
    {
        $scope = $this->inventoryScope();
        try {
            DB::table('content_inventory_snapshots')->insert($this->snapshot($scope, 'incomplete'));
            $this->fail('An unsealed batch committed.');
        } catch (QueryException $error) {
            $this->assertStringContainsString('seal and advance pointer atomically', $error->getMessage());
        }
        $this->assertSame(0, DB::table('content_inventory_snapshots')->count());
        $this->assertSame(0, DB::table('app_deferred_contract_checks')->count());
        $this->assertSame(0, DB::transactionLevel());

        $id = DB::transaction(function () use ($scope) {
            $id = DB::table('content_inventory_snapshots')->insertGetId($this->snapshot($scope, 'complete'));
            DB::table('content_inventory_snapshots')->where('id', $id)->update(['status' => 'complete']);
            DB::table('content_inventory_scopes')->where('id', $scope)->update(['current_snapshot_id' => $id]);

            return $id;
        });
        $this->assertGreaterThan(0, $id);
        $saved = DB::table('content_inventory_snapshots')->find($id);
        $this->assertSame('complete', $saved->status);
        $this->assertSame(hash('sha256', '[]'), $saved->fingerprint);
        $this->assertSame($id, (int) DB::table('content_inventory_scopes')->where('id', $scope)->value('current_snapshot_id'));
        $this->assertSame(0, DB::table('app_deferred_contract_checks')->count());
        try {
            DB::table('content_inventory_snapshots')->where('id', $id)->update(['source_version' => 'tampered']);
            $this->fail('Immutable history was rewritten.');
        } catch (QueryException $error) {
            $this->assertStringContainsString('immutable inventory snapshot', $error->getMessage());
        }
        $this->assertSame('complete', DB::table('content_inventory_snapshots')->where('id', $id)->value('source_version'));
    }

    public function test_savepoint_rollback_discards_pending_checks_and_explicit_commit_rejects_incomplete_work(): void
    {
        $scope = $this->inventoryScope();
        DB::beginTransaction();
        DB::beginTransaction();
        DB::table('content_inventory_snapshots')->insert($this->snapshot($scope, 'savepoint'));
        $this->assertSame(1, DB::table('app_deferred_contract_checks')->count());
        DB::rollBack();
        $this->assertSame(0, DB::table('app_deferred_contract_checks')->count());
        DB::commit();
        $this->assertSame(0, DB::table('content_inventory_snapshots')->count());

        DB::beginTransaction();
        DB::table('content_inventory_snapshots')->insert($this->snapshot($scope, 'explicit'));
        try {
            DB::commit();
            $this->fail('Explicit commit skipped deferred validation.');
        } catch (QueryException $error) {
            $this->assertStringContainsString('seal and advance pointer atomically', $error->getMessage());
        }
        $this->assertSame(0, DB::transactionLevel());
        $this->assertSame(0, DB::table('content_inventory_snapshots')->count());
        $this->assertNull(DB::selectOne('SELECT @app_transaction_id AS identity_value')->identity_value);
    }

    public function test_insert_or_ignore_only_ignores_duplicates_and_rejects_invalid_rows(): void
    {
        $scope = $this->inventoryScope();
        $this->assertSame(0, DB::table('content_inventory_scopes')->insertOrIgnore([
            'destination_id' => DB::table('content_inventory_scopes')->where('id', $scope)->value('destination_id'),
            'source_system' => 'test-cms',
        ]));
        try {
            DB::table('destinations')->insertOrIgnore(['public_id' => (string) Str::uuid(), 'canonical_key' => 'mx/invalid',
                'name' => 'Invalid', 'slug' => 'invalid', 'location_type' => 'city', 'country' => 'Mexico', 'country_code' => 'MX', 'latitude' => 100]);
            $this->fail('An invalid row was silently ignored.');
        } catch (QueryException $error) {
            $this->assertStringContainsString('destinations_latitude_bounds', $error->getMessage());
        }
        $this->assertSame(1, DB::table('destinations')->count());
        $this->assertSame(1, DB::table('content_inventory_scopes')->count());
        $this->assertSame(0, DB::table('app_deferred_contract_checks')->count());
    }

    public function test_read_snapshot_rejects_writes_and_restores_normal_transaction_behavior(): void
    {
        $this->inventoryScope();
        $this->assertSame(1, DB::connection()->readSnapshot(fn () => DB::table('destinations')->count()));
        try {
            DB::connection()->readSnapshot(fn () => DB::table('destinations')->update(['name' => 'Forbidden']));
            $this->fail('A read-only snapshot accepted a write.');
        } catch (QueryException $error) {
            $this->assertSame(1792, $error->errorInfo[1]);
        }
        $this->assertSame('Test', DB::table('destinations')->value('name'));
        $this->assertSame(0, DB::transactionLevel());
        DB::table('destinations')->update(['name' => 'Normal write']);
        $this->assertSame('Normal write', DB::table('destinations')->value('name'));
        $this->assertNull(DB::selectOne('SELECT @app_transaction_id AS identity_value')->identity_value);
    }

    private function inventoryScope(): int
    {
        $destination = DB::table('destinations')->insertGetId(['public_id' => (string) Str::uuid(), 'canonical_key' => 'mx/test', 'name' => 'Test', 'slug' => 'test', 'location_type' => 'city', 'country' => 'Mexico', 'country_code' => 'MX', 'latitude' => 19.4326, 'longitude' => -99.1332]);

        return DB::table('content_inventory_scopes')->insertGetId(['destination_id' => $destination, 'source_system' => 'test-cms']);
    }

    private function snapshot(int $scope, string $version): array
    {
        $now = CarbonImmutable::now('UTC');

        return ['scope_id' => $scope, 'source_version' => $version, 'synchronized_at' => $now, 'valid_until' => $now->addDay()];
    }
}
