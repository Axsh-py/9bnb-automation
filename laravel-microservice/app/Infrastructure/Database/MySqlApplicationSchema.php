<?php

namespace App\Infrastructure\Database;

use DateTimeZone;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use LogicException;

class MySqlApplicationSchema
{
    public function install(): void
    {
        $this->createStructure();
        $this->installContracts();
    }

    /** Only the offline, empty-target importer may load history before installing guards. */
    public function createStructure(): void
    {
        if (DB::getDriverName() !== 'mysql') {
            throw new LogicException('The native MySQL schema requires MySQL 8.0.');
        }
        if (DB::connection()->getConfig('enforce_content_contracts') === true) {
            throw new LogicException('Install the schema with the separate mysql_migrator connection, not the runtime application account.');
        }

        if (Schema::hasTable('destinations') || Schema::hasTable('app_deferred_contract_checks')) {
            throw new LogicException('Use a new empty MySQL target database. Existing application data must be imported through the verified migration process.');
        }

        foreach (['primitives', 'tables', 'transaction-support', 'transaction-functions', 'expression-functions', 'type-normalizers'] as $file) {
            app(SqlMigrationScript::class)->run(database_path('schema/mysql-'.$file.'.sql'));
        }

        foreach (array_chunk(DateTimeZone::listIdentifiers(DateTimeZone::ALL_WITH_BC), 200) as $names) {
            DB::table('app_time_zones')->insert(array_map(fn (string $name) => ['name' => $name], $names));
        }
    }

    public function installContracts(): void
    {
        foreach (['immediate-triggers', 'deferred-procedures', 'deferred-triggers', 'row-checks', 'views'] as $file) {
            app(SqlMigrationScript::class)->run(database_path('schema/mysql-'.$file.'.sql'));
        }
    }
}
