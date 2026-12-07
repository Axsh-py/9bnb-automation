<?php

namespace App\Console\Commands;

use App\Infrastructure\Database\MySqlApplicationSchema;
use Generator;
use Illuminate\Console\Attributes\Description;
use Illuminate\Console\Attributes\Signature;
use Illuminate\Console\Command;
use Illuminate\Database\QueryException;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use RuntimeException;
use Throwable;

#[Signature('database:import-postgresql {snapshot : Consistent NDJSON export} {--sha256= : Required SHA256 of the export} {--target= : Required target database name} {--connection=mysql_migrator : Explicit migration connection} {--verify-only : Read-only comparison of an existing target}')]
#[Description('Import and verify historical PostgreSQL data into a new empty MySQL database')]
class ImportPostgresqlSnapshot extends Command
{
    private array $contract;

    private array $sequences = [];

    public function handle(): int
    {
        $this->sequences = [];
        $originalConnection = DB::getDefaultConnection();
        try {
            $path = realpath($this->argument('snapshot'));
            $expectedHash = strtolower((string) $this->option('sha256'));
            if ($path === false || ! is_file($path) || ! preg_match('/^[a-f0-9]{64}$/D', $expectedHash)
                || ! hash_equals($expectedHash, hash_file('sha256', $path))) {
                throw new RuntimeException('Supply an existing export and its matching SHA256.');
            }
            $this->contract = json_decode(file_get_contents(database_path('schema/mysql-source-contract.json')), true, flags: JSON_THROW_ON_ERROR);
            $counts = $this->preflight($path);
            $connection = config('database.connections.'.$this->option('connection'));
            if (! is_array($connection) || ($connection['driver'] ?? null) !== 'mysql'
                || ($connection['database'] ?? null) !== $this->option('target')
                || ! preg_match('/^[a-zA-Z0-9_]+$/D', (string) $this->option('target'))) {
                throw new RuntimeException('The explicit target must match the configured MySQL migration connection.');
            }
            $connection['enforce_content_contracts'] = false;
            $connection['url'] = null;
            config(['database.connections.mysql_import' => $connection]);
            DB::setDefaultConnection('mysql_import');
            if ($this->option('verify-only')) {
                DB::connection()->readSnapshot(function () use ($path): void {
                    $this->validateConstraints();
                    $this->verifyEveryRow($path);
                });
                $this->info('Read-only verification passed for '.count($counts).' tables and '.array_sum($counts).' historical rows.');

                return self::SUCCESS;
            }
            if ((int) DB::selectOne('SELECT COUNT(*) AS total FROM information_schema.tables WHERE table_schema=DATABASE()')->total !== 0) {
                throw new RuntimeException('Target is not empty. No existing database will be overwritten.');
            }

            app(MySqlApplicationSchema::class)->createStructure();
            Schema::create('migrations', function (Blueprint $table): void {
                $table->increments('id');
                $table->string('migration');
                $table->integer('batch');
            });
            $tables = array_column($this->contract['tables'], null, 'name');
            $foreignChecks = (int) DB::selectOne('SELECT @@SESSION.foreign_key_checks AS value')->value;
            DB::statement('SET SESSION foreign_key_checks=0');
            try {
                DB::transaction(function () use ($path, $tables): void {
                    foreach ($this->records($path) as $record) {
                        if ($record['kind'] !== 'row') {
                            continue;
                        }
                        $table = $tables[$record['table']];
                        $values = [];
                        foreach ($table['columns'] as $index => $column) {
                            if (! $column['generated']) {
                                $value = $record['values'][$index];
                                $values[$column['name']] = $column['pg_type'] === 'boolean' && $value !== null
                                    ? match ($value) {
                                        'true' => 1, 'false' => 0, default => throw new RuntimeException('Invalid source boolean.')
                                    } : $value;
                            }
                        }
                        DB::table($table['name'])->insert($values);
                    }
                    $this->validateConstraints();
                });
            } finally {
                DB::statement('SET SESSION foreign_key_checks='.$foreignChecks);
            }
            $digests = $this->verifyEveryRow($path);
            foreach ($this->sequences as $table => $next) {
                DB::statement('ALTER TABLE `'.$table.'` AUTO_INCREMENT='.$next);
            }
            if (! hash_equals($expectedHash, hash_file('sha256', $path))) {
                throw new RuntimeException('Export changed during import. Target is not approved for use.');
            }
            app(MySqlApplicationSchema::class)->installContracts();
            $baseline = '2026_12_05_090230_create_mysql_application_schema';
            DB::table('migrations')->insert(['migration' => $baseline, 'batch' => 1 + (int) DB::table('migrations')->max('batch')]);
            $report = ['status' => 'verified', 'source_sha256' => $expectedHash, 'source_schema_sha256' => $this->contract['schema_sha256'], 'target' => $this->option('target'), 'verified_at' => now('UTC')->toIso8601String(), 'row_counts' => $counts, 'row_digests' => $digests, 'checks' => ['all_source_rows_equal' => true, 'all_foreign_keys_valid' => true, 'all_row_constraints_valid' => true, 'guards_installed' => true]];
            $directory = storage_path('app/private/mysql-migration');
            if (! is_dir($directory) && ! mkdir($directory, 0700, true) && ! is_dir($directory)) {
                throw new RuntimeException('Could not create migration report directory.');
            }
            $reportPath = $directory.'/'.$expectedHash.'.json';
            if (file_put_contents($reportPath, json_encode($report, JSON_THROW_ON_ERROR | JSON_PRETTY_PRINT)."\n", LOCK_EX) === false) {
                throw new RuntimeException('Could not save migration verification report.');
            }
            $this->info('Verified '.count($counts).' tables and '.array_sum($counts).' historical rows. Report: '.$reportPath);

            return self::SUCCESS;
        } catch (Throwable $error) {
            $this->error($error instanceof RuntimeException && ! $error instanceof QueryException
                ? $error->getMessage() : 'Migration failed ('.class_basename($error).'). Target remains unapproved; no source data was modified.');

            return self::FAILURE;
        } finally {
            DB::setDefaultConnection($originalConnection);
            DB::purge('mysql_import');
        }
    }

    private function records(string $path): Generator
    {
        $file = fopen($path, 'rb');
        if ($file === false) {
            throw new RuntimeException('Cannot read export.');
        }
        try {
            while (($line = fgets($file)) !== false) {
                $record = json_decode($line, true, flags: JSON_THROW_ON_ERROR);
                if (! is_array($record) || ! isset($record['kind'])) {
                    throw new RuntimeException('Invalid export record.');
                }
                yield $record;
            }
            if (! feof($file)) {
                throw new RuntimeException('Could not read complete export.');
            }
        } finally {
            fclose($file);
        }
    }

    private function preflight(string $path): array
    {
        $position = -1;
        $active = null;
        $remaining = 0;
        $complete = false;
        $header = false;
        $counts = [];
        foreach ($this->records($path) as $record) {
            if ($complete) {
                throw new RuntimeException('Unexpected data after export completion.');
            }
            if (! $header) {
                if ($record['kind'] !== 'header' || ($record['format'] ?? null) !== $this->contract['format']
                    || ($record['schema_sha256'] ?? null) !== $this->contract['schema_sha256']) {
                    throw new RuntimeException('Export does not match the reviewed source schema.');
                }
                $header = true;

                continue;
            }
            if ($record['kind'] === 'table' && $active === null) {
                $table = $this->contract['tables'][++$position] ?? null;
                if ($table === null || $record['name'] !== $table['name'] || ! is_int($record['count']) || $record['count'] < 0) {
                    throw new RuntimeException('Invalid table inventory.');
                }
                $active = $table;
                $counts[$table['name']] = $remaining = $record['count'];
                if (($record['sequence_next'] ?? null) !== null) {
                    if (! is_string($record['sequence_next']) || ! preg_match('/^[1-9][0-9]{0,18}$/D', $record['sequence_next'])) {
                        throw new RuntimeException('Invalid sequence checkpoint.');
                    }
                    $this->sequences[$table['name']] = $record['sequence_next'];
                }
            } elseif ($record['kind'] === 'row' && $active !== null && $remaining > 0) {
                if ($record['table'] !== $active['name'] || ! is_array($record['values']) || ! array_is_list($record['values']) || count($record['values']) !== count($active['columns'])) {
                    throw new RuntimeException('Export row does not match its table contract.');
                }
                foreach ($record['values'] as $value) {
                    if ($value !== null && ! is_string($value)) {
                        throw new RuntimeException('Export values must preserve source text or SQL NULL.');
                    }
                }
                $remaining--;
            } elseif ($record['kind'] === 'end_table' && $active !== null && $remaining === 0 && $record['name'] === $active['name']) {
                $active = null;
            } elseif ($record['kind'] === 'complete' && $active === null && $record['tables'] === count($this->contract['tables']) && count($counts) === $record['tables']) {
                $complete = true;
            } else {
                throw new RuntimeException('Incomplete or out-of-order export.');
            }
        }
        if (! $complete) {
            throw new RuntimeException('Export is incomplete. Nothing was imported.');
        }

        return $counts;
    }

    private function validateConstraints(): void
    {
        foreach ($this->contract['tables'] as $table) {
            foreach ($table['checks'] as $check) {
                if (DB::table($table['name'])->whereRaw('('.$check['sql'].') IS FALSE')->exists()) {
                    throw new RuntimeException('Imported rows violate '.$check['name']);
                }
            }
            foreach ($table['foreign_keys'] as $key) {
                $query = DB::table($table['name'].' as child');
                foreach ($key['columns'] as $column) {
                    $query->whereNotNull('child.'.$column);
                }
                $query->whereNotExists(function ($parent) use ($key): void {
                    $parent->selectRaw('1')->from($key['target_table'].' as parent');
                    foreach ($key['columns'] as $index => $column) {
                        $parent->whereColumn('parent.'.$key['target_columns'][$index], 'child.'.$column);
                    }
                });
                if ($query->exists()) {
                    throw new RuntimeException('Imported rows violate '.$key['name']);
                }
            }
        }
    }

    private function verifyEveryRow(string $path): array
    {
        $tables = array_column($this->contract['tables'], null, 'name');
        $digests = [];
        $hash = null;
        foreach ($this->records($path) as $record) {
            if ($record['kind'] === 'table') {
                $addedBaseline = $record['name'] === 'migrations'
                    ? DB::table('migrations')->where('migration', '2026_12_05_090230_create_mysql_application_schema')->count() : 0;
                if ($addedBaseline > 1 || DB::table($record['name'])->count() !== $record['count'] + $addedBaseline) {
                    throw new RuntimeException('Row count mismatch: '.$record['name']);
                }
                $hash = hash_init('sha256');
            } elseif ($record['kind'] === 'row') {
                $table = $tables[$record['table']];
                $query = DB::table($table['name']);
                foreach ($table['columns'] as $index => $column) {
                    $query->selectRaw($column['target_sql'].' AS `'.$column['name'].'`');
                    if (in_array($column['name'], $table['primary_key'], true)) {
                        $value = $record['values'][$index];
                        $query->where($column['name'], $column['pg_type'] === 'boolean' ? ($value === 'true' ? 1 : 0) : $value);
                    }
                }
                $actual = $query->first();
                if ($actual === null || array_values((array) $actual) !== $record['values']) {
                    throw new RuntimeException('Historical value mismatch: '.$table['name'].'. No cutover is allowed.');
                }
                hash_update($hash, json_encode($record['values'], JSON_THROW_ON_ERROR)."\n");
            } elseif ($record['kind'] === 'end_table') {
                $digests[$record['name']] = hash_final($hash);
            }
        }

        return $digests;
    }
}
