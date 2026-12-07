<?php

namespace Tests\MySql;

use App\Infrastructure\Anthropic\AnthropicBudgetExhausted;
use App\Infrastructure\Anthropic\AnthropicSpendBudget;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Symfony\Component\Process\Process;
use Tests\TestCase;

/**
 * Runs only against the isolated MySQL validation stack (deployment/mysql-validation). Each test gets its own
 * throwaway database, created and dropped by the validation-only admin account; no shared database is reset.
 */
class MySqlFoundationTest extends TestCase
{
    private string $database;

    protected function setUp(): void
    {
        parent::setUp();
        if (config('database.default') !== 'mysql' || ! getenv('MYSQL_TEST_ADMIN_USERNAME')) {
            $this->markTestSkipped('Runs only in the isolated MySQL validation stack.');
        }
        $this->database = 'mysql_test_'.bin2hex(random_bytes(6));
        $admin = config('database.connections.mysql');
        $admin['enforce_content_contracts'] = false;
        $admin['username'] = getenv('MYSQL_TEST_ADMIN_USERNAME');
        $admin['password'] = getenv('MYSQL_TEST_ADMIN_PASSWORD');
        config(['database.connections.mysql_admin' => $admin]);
        DB::connection('mysql_admin')->statement("CREATE DATABASE `{$this->database}` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci");
        $test = $admin;
        $test['database'] = $this->database;
        config(['database.connections.mysql_test' => $test, 'database.default' => 'mysql_test']);
        (require base_path('tests/Support/LegacyMySqlFoundationMigration.php'))->up();
    }

    protected function tearDown(): void
    {
        if (isset($this->database)) {
            DB::purge('mysql_test');
            DB::connection('mysql_admin')->statement("DROP DATABASE `{$this->database}`");
        }
        parent::tearDown();
    }

    private function place(string $name, float $latitude, float $longitude, int $destination): int
    {
        return DB::table('destination_local_evidence')->insertGetId(['destination_id' => $destination, 'name' => $name,
            'latitude' => $latitude, 'longitude' => $longitude, 'created_at' => now()]);
    }

    public function test_ten_kilometre_boundary_matches_postgis_metres_and_coordinate_order(): void
    {
        $destination = DB::table('destinations')->insertGetId(['canonical_key' => 'mx/cdmx', 'name' => 'Mexico City', 'country' => 'Mexico',
            'country_code' => 'MX', 'created_at' => now()]);
        DB::table('property_snapshots')->insert(['destination_id' => $destination, 'source_system' => '9bnb', 'source_property_id' => 'p1',
            'is_current' => 1, 'latitude' => 19.4326, 'longitude' => -99.1332, 'created_at' => now()]);
        // Expected values were measured with PostGIS geography ST_Distance on the same points.
        $inside = $this->place('north', 19.5222, -99.1332, $destination);
        $outside = $this->place('east', 19.4326, -99.0379, $destination);
        $diagonal = $this->place('north-east', 19.4934, -99.0640, $destination);

        $distances = DB::table('property_local_evidence_distances')->pluck('distance_meters', 'local_evidence_id');

        $this->assertEqualsWithDelta(9919, $distances[$inside], 1);
        $this->assertSame(10008, (int) $distances[$outside]);
        $this->assertSame(9904, (int) $distances[$diagonal]);
        $within = DB::table('property_local_evidence_distances')->where('distance_meters', '<=', 10000)->pluck('local_evidence_id')->sort()->values()->all();
        $this->assertSame(collect([$inside, $diagonal])->sort()->values()->all(), $within);
    }

    public function test_only_one_current_snapshot_per_property_through_a_generated_unique_column(): void
    {
        $destination = DB::table('destinations')->insertGetId(['canonical_key' => 'mx/a', 'name' => 'A', 'country' => 'Mexico', 'country_code' => 'MX', 'created_at' => now()]);
        $row = ['destination_id' => $destination, 'source_system' => '9bnb', 'source_property_id' => 'p1', 'created_at' => now()];
        DB::table('property_snapshots')->insert($row + ['is_current' => 0]);
        DB::table('property_snapshots')->insert($row + ['is_current' => 0]);
        DB::table('property_snapshots')->insert($row + ['is_current' => 1]);

        $this->expectException(QueryException::class);
        DB::table('property_snapshots')->insert($row + ['is_current' => 1]);
    }

    public function test_audit_rows_are_append_only_and_checks_are_enforced(): void
    {
        DB::table('provider_usage_days')->insert(['day' => '2026-11-27', 'updated_at' => now()]);
        DB::table('provider_calls')->insert(['day' => '2026-11-27', 'route' => 'writer', 'configured_model' => 'claude-sonnet-5', 'reserved_tokens' => 10, 'created_at' => now()]);

        foreach ([fn () => DB::table('provider_calls')->update(['output_tokens' => 1]), fn () => DB::table('provider_calls')->delete(),
            fn () => DB::table('provider_calls')->insert(['day' => '2026-11-27', 'route' => 'Bad Route', 'configured_model' => 'x', 'reserved_tokens' => 1, 'created_at' => now()]),
            fn () => DB::table('provider_usage_days')->where('day', '2026-11-27')->update(['calls' => -1])] as $violation) {
            try {
                $violation();
                $this->fail('A database guard was bypassed.');
            } catch (QueryException) {
                $this->addToAssertionCount(1);
            }
        }
        $this->assertSame(1, DB::table('provider_calls')->count());
    }

    public function test_baseline_rolls_back_cleanly_and_reapplies(): void
    {
        $prototype = require base_path('tests/Support/LegacyMySqlFoundationMigration.php');
        $prototype->down();
        $this->assertSame([], DB::select('SHOW FULL TABLES'));
        $prototype->up();
        $this->assertNotSame([], DB::select('SHOW TRIGGERS'));
    }

    public function test_the_shared_budget_holds_on_mysql_including_concurrent_workers(): void
    {
        $this->app->instance(AnthropicSpendBudget::class, new AnthropicSpendBudget);
        config(['anthropic.daily_budget.calls' => 2, 'anthropic.daily_budget.tokens' => 100000]);
        $budget = app(AnthropicSpendBudget::class);
        $first = $budget->reserve('writer', 'claude-sonnet-5', 100);
        $budget->reserve('writer', 'claude-sonnet-5', 100);
        try {
            $budget->reserve('writer', 'claude-sonnet-5', 100);
            $this->fail('The call limit was exceeded on MySQL.');
        } catch (AnthropicBudgetExhausted) {
            $this->addToAssertionCount(1);
        }
        Http::fake(['*' => Http::response(['model' => 'claude-sonnet-5-20260115', 'usage' => ['input_tokens' => 30, 'output_tokens' => 20]])]);
        $budget->settle($first, Http::post('https://example.test'));
        $this->assertSame('claude-sonnet-5-20260115', DB::table('provider_calls')->value('response_model'));
        $this->assertSame(50, (int) DB::table('provider_usage_days')->value('used_tokens'));

        // The audit row keeps its day; start the concurrent run from a clean counter.
        DB::table('provider_usage_days')->update(['calls' => 0, 'reserved_tokens' => 0]);
        $command = [PHP_BINARY, base_path('tests/Support/mysql_spend_budget_worker.php'), $this->database, '15', '10'];
        $workers = [];
        for ($i = 0; $i < 4; $i++) {
            $workers[$i] = new Process($command, base_path(), timeout: 120);
            $workers[$i]->start();
        }
        $reserved = 0;
        foreach ($workers as $worker) {
            $worker->wait();
            $this->assertTrue($worker->isSuccessful(), $worker->getErrorOutput());
            $reserved += (int) trim($worker->getOutput());
        }
        $this->assertSame(15, $reserved);
    }
}
