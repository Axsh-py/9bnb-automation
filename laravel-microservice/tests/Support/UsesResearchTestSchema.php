<?php

namespace Tests\Support;

use App\Infrastructure\Database\MySqlApplicationSchema;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

trait UsesResearchTestSchema
{
    use UsesMySqlTestDatabase;

    protected string $researchSchema;

    protected CarbonImmutable $researchNow;

    private array $savedMySqlTriggers = [];

    /** Historical test fixtures only. Row checks, type normalization and FKs remain enforced. */
    protected function suspendHistoricalFixtureTriggers(string $table, ?string $onlyGuard = null): void
    {
        if (DB::getDriverName() !== 'mysql') {
            DB::statement('ALTER TABLE '.$table.' DISABLE TRIGGER USER');

            return;
        }
        if (! preg_match('/^mysql_test_[a-f0-9]{24}$/D', DB::getDatabaseName()) || ! preg_match('/^[a-z_]+$/D', $table) || DB::transactionLevel() !== 0) {
            throw new \LogicException('Trigger fixtures require an isolated test database outside a transaction.');
        }
        $triggers = DB::select('SELECT TRIGGER_NAME AS name FROM information_schema.triggers WHERE trigger_schema=DATABASE() AND event_object_table=? ORDER BY action_timing,event_manipulation,action_order', [$table]);
        $this->savedMySqlTriggers[$table] = [];
        foreach ($triggers as $trigger) {
            $definition = (array) DB::selectOne('SHOW CREATE TRIGGER `'.$trigger->name.'`');
            $this->savedMySqlTriggers[$table][$trigger->name] = $definition['SQL Original Statement'];
            $selected = $onlyGuard === null || in_array($trigger->name, array_map(function (string $event) use ($onlyGuard): string {
                $name = $onlyGuard.'_'.$event;

                return strlen($name) <= 64 ? $name : substr($name, 0, 47).'_'.substr(hash('sha256', $name), 0, 16);
            }, ['insert', 'update', 'delete']), true);
            if ($selected && ! preg_match('/_(?:checks|types)_(?:insert|update)$/D', $trigger->name) && $trigger->name !== 'seo_plan_transaction_default') {
                DB::unprepared('DROP TRIGGER `'.$trigger->name.'`');
            }
        }
    }

    protected function restoreHistoricalFixtureTriggers(string $table): void
    {
        if (DB::getDriverName() !== 'mysql') {
            DB::statement('ALTER TABLE '.$table.' ENABLE TRIGGER USER');

            return;
        }
        if (! isset($this->savedMySqlTriggers[$table]) || ! preg_match('/^mysql_test_[a-f0-9]{24}$/D', DB::getDatabaseName()) || DB::transactionLevel() !== 0) {
            throw new \LogicException('No isolated fixture trigger snapshot exists.');
        }
        foreach (DB::select('SELECT TRIGGER_NAME AS name FROM information_schema.triggers WHERE trigger_schema=DATABASE() AND event_object_table=?', [$table]) as $trigger) {
            DB::unprepared('DROP TRIGGER `'.$trigger->name.'`');
        }
        foreach ($this->savedMySqlTriggers[$table] as $definition) {
            DB::unprepared($definition);
        }
        unset($this->savedMySqlTriggers[$table]);
    }

    protected function setUp(): void
    {
        parent::setUp();
        // PostgreSQL also checks wall-clock lease expiry. A fixed historical
        // fixture clock makes every ownership test fail as time passes.
        $this->researchNow = CarbonImmutable::now('UTC')->addHour()->startOfSecond();
        CarbonImmutable::setTestNow($this->researchNow);
        if (config('database.default') === 'mysql') {
            $this->createMySqlTestDatabase();
            $this->researchSchema = $this->mysqlTestDatabase;
            app(MySqlApplicationSchema::class)->install();
            config(['database.connections.mysql_test.enforce_content_contracts' => true]);
            DB::purge('mysql_test');

            return;
        }
        $connection = config('database.connections.pgsql');
        $connection['database'] = getenv('FOUNDATION_TEST_DATABASE') ?: '9bnb_ai_content';
        $connection['url'] = null;
        $this->researchSchema = 'research_test_'.bin2hex(random_bytes(8));
        $connection['search_path'] = $this->researchSchema.',public';
        config(['database.connections.research_test' => $connection, 'database.default' => 'research_test']);
        DB::statement('CREATE SCHEMA '.$this->researchSchema);
        foreach (glob(database_path('migrations_postgresql/2026*.php')) as $path) {
            DB::transaction(fn () => (require $path)->up());
        }
    }

    protected function tearDown(): void
    {
        try {
            CarbonImmutable::setTestNow();
            if (isset($this->mysqlTestDatabase)) {
                $this->dropMySqlTestDatabase();

                return;
            }
            if (isset($this->researchSchema)) {
                DB::statement('DROP SCHEMA '.$this->researchSchema.' CASCADE');
                DB::purge('research_test');
            }
        } finally {
            parent::tearDown();
        }
    }
}
