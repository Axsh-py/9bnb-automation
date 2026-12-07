<?php

namespace App\Infrastructure\Database;

use Illuminate\Support\Facades\DB;
use RuntimeException;

class SqlMigrationScript
{
    public function run(string $path): void
    {
        $foreignKeys = (int) DB::selectOne('SELECT @@SESSION.foreign_key_checks AS enabled')->enabled;
        try {
            $this->execute($path);
        } finally {
            DB::statement('SET SESSION FOREIGN_KEY_CHECKS='.$foreignKeys);
        }
    }

    private function execute(string $path): void
    {
        $contents = file_get_contents($path);
        if ($contents === false) {
            throw new RuntimeException('The database migration script could not be read.');
        }

        $delimiter = ';';
        $statement = '';
        foreach (preg_split('/\R/', $contents) as $line) {
            if (preg_match('/^DELIMITER (\S+)$/', trim($line), $match)) {
                if (trim($statement) !== '') {
                    throw new RuntimeException('A delimiter changed inside an unfinished SQL statement.');
                }
                $delimiter = $match[1];

                continue;
            }
            if (trim($statement) === '' && (trim($line) === '' || str_starts_with(ltrim($line), '--'))) {
                continue;
            }
            $statement .= $line."\n";
            if (str_ends_with(rtrim($statement), $delimiter)) {
                DB::unprepared(substr(rtrim($statement), 0, -strlen($delimiter)));
                $statement = '';
            }
        }
        if (trim($statement) !== '') {
            throw new RuntimeException('The SQL migration script has an unfinished statement.');
        }
    }
}
