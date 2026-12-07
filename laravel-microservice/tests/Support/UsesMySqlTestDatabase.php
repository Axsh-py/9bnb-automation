<?php

namespace Tests\Support;

use Illuminate\Support\Facades\DB;

trait UsesMySqlTestDatabase
{
    protected string $mysqlTestDatabase;

    protected function createMySqlTestDatabase(): void
    {
        if (config('database.default') !== 'mysql' || ! getenv('MYSQL_TEST_ADMIN_USERNAME')) {
            $this->markTestSkipped('Requires the isolated MySQL validation stack.');
        }

        $this->mysqlTestDatabase = 'mysql_test_'.bin2hex(random_bytes(12));
        $admin = config('database.connections.mysql');
        $admin['url'] = null;
        $admin['enforce_content_contracts'] = false;
        $admin['username'] = getenv('MYSQL_TEST_ADMIN_USERNAME');
        $admin['password'] = getenv('MYSQL_TEST_ADMIN_PASSWORD');
        $admin['charset'] = 'utf8mb4';
        $admin['collation'] = 'utf8mb4_0900_bin';
        $admin['timezone'] = '+00:00';
        config(['database.connections.mysql_admin' => $admin]);
        DB::connection('mysql_admin')->statement("CREATE DATABASE `{$this->mysqlTestDatabase}` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin");

        $test = $admin;
        $test['database'] = $this->mysqlTestDatabase;
        config(['database.connections.mysql_test' => $test, 'database.default' => 'mysql_test']);
    }

    protected function dropMySqlTestDatabase(): void
    {
        if (! isset($this->mysqlTestDatabase)) {
            return;
        }
        if (! preg_match('/^mysql_test_[0-9a-f]{24}$/D', $this->mysqlTestDatabase)) {
            throw new \LogicException('Refusing to remove a database outside this test instance.');
        }
        DB::purge('mysql_test');
        DB::connection('mysql_admin')->statement("DROP DATABASE `{$this->mysqlTestDatabase}`");
        DB::purge('mysql_admin');
    }
}
