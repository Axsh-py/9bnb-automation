<?php

namespace App\Infrastructure\Database;

use Illuminate\Database\Query\Builder;
use Illuminate\Database\UniqueConstraintViolationException;

class ContentMySqlQueryBuilder extends Builder
{
    public function insertOrIgnore(array $values): int
    {
        if ($values === []) {
            return 0;
        }

        if ($this->connection->pretending()) {
            return parent::insertOrIgnore($values);
        }

        $rows = is_array(reset($values)) ? $values : [$values];

        return $this->connection->transaction(function () use ($rows): int {
            $inserted = 0;
            foreach ($rows as $row) {
                try {
                    $inserted += (int) $this->connection->transaction(fn () => $this->insert($row));
                } catch (UniqueConstraintViolationException) {
                    // A savepoint removes this row's deferred checks without discarding accepted rows.
                }
            }

            return $inserted;
        });
    }
}
