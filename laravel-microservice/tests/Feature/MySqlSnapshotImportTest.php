<?php

namespace Tests\Feature;

use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\Support\UsesMySqlTestDatabase;
use Tests\TestCase;

class MySqlSnapshotImportTest extends TestCase
{
    use UsesMySqlTestDatabase;

    private string $snapshotPath;

    protected function setUp(): void
    {
        parent::setUp();
        $this->createMySqlTestDatabase();
        $this->snapshotPath = tempnam(sys_get_temp_dir(), 'mysql-import-');
    }

    protected function tearDown(): void
    {
        try {
            if (isset($this->snapshotPath) && is_file($this->snapshotPath)) {
                unlink($this->snapshotPath);
            }
            $this->dropMySqlTestDatabase();
        } finally {
            parent::tearDown();
        }
    }

    public function test_complete_import_preserves_unicode_json_geometry_ids_and_migration_history(): void
    {
        $this->snapshot();
        $this->artisan('database:import-postgresql', $this->arguments())->assertSuccessful();

        $this->assertDatabaseHas('property_snapshots', ['id' => 81, 'destination_id' => 41, 'title' => 'Casa México']);
        $this->assertDatabaseHas('migrations', ['id' => 5, 'migration' => 'historical_postgresql_baseline', 'batch' => 5]);
        $this->assertDatabaseHas('migrations', ['id' => 7, 'migration' => '2026_12_05_090230_create_mysql_application_schema', 'batch' => 6]);
        $this->assertSame($this->point(), DB::selectOne('SELECT app_geography_text(location) AS value FROM property_snapshots WHERE id=81')->value);
        $this->assertGreaterThan(300, (int) DB::selectOne('SELECT COUNT(*) AS total FROM information_schema.triggers WHERE trigger_schema=DATABASE()')->total);
        $this->artisan('database:import-postgresql', $this->arguments() + ['--verify-only' => true])->assertSuccessful();

        $newId = DB::table('destinations')->insertGetId(['public_id' => '00000000-0000-0000-0000-000000000070', 'canonical_key' => 'mx/new', 'name' => 'New destination', 'slug' => 'new', 'location_type' => 'city', 'country' => 'Mexico', 'country_code' => 'MX']);
        $this->assertSame(70, $newId);
    }

    public function test_broken_foreign_key_rolls_back_historical_rows_and_never_marks_the_baseline_complete(): void
    {
        $this->snapshot(invalidDestination: true);
        $this->artisan('database:import-postgresql', $this->arguments())->assertFailed();

        $this->assertSame(0, DB::table('property_snapshots')->count());
        $this->assertSame(0, DB::table('destinations')->count());
        $this->assertSame(0, DB::table('migrations')->count());
    }

    public function test_wrong_hash_and_truncated_export_fail_before_creating_application_tables(): void
    {
        $this->snapshot();
        $this->artisan('database:import-postgresql', array_replace($this->arguments(), ['--sha256' => str_repeat('0', 64)]))->assertFailed();
        $this->assertFalse(Schema::hasTable('destinations'));

        $lines = file($this->snapshotPath);
        array_pop($lines);
        file_put_contents($this->snapshotPath, implode('', $lines));
        $this->artisan('database:import-postgresql', $this->arguments())->assertFailed();
        $this->assertFalse(Schema::hasTable('destinations'));
    }

    public function test_existing_target_is_never_overwritten(): void
    {
        $this->snapshot();
        DB::statement('CREATE TABLE existing_history (id INT PRIMARY KEY, value VARCHAR(30))');
        DB::table('existing_history')->insert(['id' => 1, 'value' => 'preserve this']);
        $this->artisan('database:import-postgresql', $this->arguments())->assertFailed();

        $this->assertSame('preserve this', DB::table('existing_history')->value('value'));
        $this->assertFalse(Schema::hasTable('destinations'));
    }

    private function arguments(): array
    {
        return ['snapshot' => $this->snapshotPath, '--sha256' => hash_file('sha256', $this->snapshotPath), '--target' => $this->mysqlTestDatabase, '--connection' => 'mysql_test'];
    }

    private function point(): string
    {
        return '0101000020E6100000'.strtoupper(bin2hex(pack('e', -103.344).pack('e', 20.6736)));
    }

    private function snapshot(bool $invalidDestination = false): void
    {
        $contract = json_decode(file_get_contents(database_path('schema/mysql-source-contract.json')), true, flags: JSON_THROW_ON_ERROR);
        $timestamp = '2026-12-05 00:00:00.000000';
        $rows = [
            'destinations' => ['id' => '41', 'public_id' => '00000000-0000-0000-0000-000000000041', 'canonical_key' => 'mx/guadalajara', 'name' => 'Guadalajara', 'slug' => 'guadalajara', 'location_type' => 'city', 'city' => 'Guadalajara', 'region' => 'Jalisco', 'country' => 'Mexico', 'country_code' => 'MX', 'timezone' => 'America/Mexico_City', 'latitude' => '20.6736000', 'longitude' => '-103.3440000', 'status' => 'active', 'metadata' => '{"a": 1, "locale": "es-MX"}', 'created_at' => $timestamp, 'updated_at' => $timestamp, 'location' => $this->point()],
            'property_snapshots' => ['id' => '81', 'public_id' => '00000000-0000-0000-0000-000000000081', 'destination_id' => $invalidDestination ? '99' : '41', 'source_system' => 'fixture', 'source_property_id' => 'mx-1', 'title' => 'Casa México', 'raw_source_payload' => '{"title": "Casa México"}', 'snapshot_hash' => hash('sha256', 'fixture'), 'is_current' => 'true', 'snapshot_captured_at' => $timestamp, 'latitude' => '20.6736000', 'longitude' => '-103.3440000', 'location' => $this->point()],
            'migrations' => ['id' => '5', 'migration' => 'historical_postgresql_baseline', 'batch' => '5'],
        ];
        $next = ['destinations' => '70', 'property_snapshots' => '90', 'migrations' => '7'];
        $records = [['kind' => 'header', 'format' => $contract['format'], 'schema_sha256' => $contract['schema_sha256']]];
        foreach ($contract['tables'] as $table) {
            $row = $rows[$table['name']] ?? null;
            $records[] = ['kind' => 'table', 'name' => $table['name'], 'count' => $row === null ? 0 : 1, 'sequence_next' => $next[$table['name']] ?? null];
            if ($row !== null) {
                $records[] = ['kind' => 'row', 'table' => $table['name'], 'values' => array_map(fn (array $column) => $row[$column['name']] ?? null, $table['columns'])];
            }
            $records[] = ['kind' => 'end_table', 'name' => $table['name']];
        }
        $records[] = ['kind' => 'complete', 'tables' => count($contract['tables'])];
        file_put_contents($this->snapshotPath, implode("\n", array_map(fn (array $row) => json_encode($row, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE), $records))."\n");
    }
}
