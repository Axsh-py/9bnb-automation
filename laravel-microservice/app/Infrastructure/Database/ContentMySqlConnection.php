<?php

namespace App\Infrastructure\Database;

use Closure;
use Illuminate\Database\MySqlConnection;
use LogicException;
use Throwable;

class ContentMySqlConnection extends MySqlConnection
{
    private bool $readingSnapshot = false;

    public function readSnapshot(Closure $reader): mixed
    {
        if ($this->transactionLevel() !== 0) {
            throw new LogicException('A read snapshot must start before an application transaction.');
        }

        parent::statement('SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY');
        $this->readingSnapshot = true;
        try {
            return $this->transaction($reader);
        } finally {
            $this->readingSnapshot = false;
        }
    }

    public function query(): ContentMySqlQueryBuilder
    {
        return new ContentMySqlQueryBuilder($this, $this->getQueryGrammar(), $this->getPostProcessor());
    }

    public function beginTransaction(): void
    {
        parent::beginTransaction();

        if ($this->contractsEnabled() && $this->transactionLevel() === 1) {
            try {
                parent::statement('SET @app_transaction_id = UUID_SHORT()');
            } catch (Throwable $error) {
                $this->rollBack();
                throw $error;
            }
        }
    }

    public function transaction(Closure $callback, $attempts = 1): mixed
    {
        try {
            return parent::transaction(function ($connection) use ($callback) {
                $result = $callback($connection);

                if ($this->contractsEnabled() && ! $this->readingSnapshot && $this->transactionLevel() === 1) {
                    $this->validateContentContracts();
                }

                return $result;
            }, $attempts);
        } finally {
            $this->clearCompletedTransactionIdentity();
        }
    }

    public function commit(): void
    {
        if ($this->contractsEnabled() && ! $this->readingSnapshot && $this->transactionLevel() === 1) {
            try {
                $this->validateContentContracts();
            } catch (Throwable $error) {
                $this->rollBack();
                throw $error;
            }
        }

        parent::commit();
        $this->clearCompletedTransactionIdentity();
    }

    public function rollBack($toLevel = null): void
    {
        parent::rollBack($toLevel);
        $this->clearCompletedTransactionIdentity();
    }

    public function validateContentContracts(): void
    {
        if ($this->transactionLevel() === 0) {
            throw new LogicException('Content contracts must be validated inside their transaction.');
        }

        parent::statement('CALL app_validate_transaction()');
    }

    protected function run($query, $bindings, Closure $callback): mixed
    {
        if ($this->contractsEnabled() && ! $this->pretending()) {
            if ($this->transactionLevel() > 0 && preg_match('/^\s*(ALTER|CREATE|DROP|TRUNCATE|RENAME|LOCK|UNLOCK|GRANT|REVOKE)\b/i', $query)) {
                throw new LogicException('Schema changes cannot implicitly commit a content transaction.');
            }

            if ($this->transactionLevel() === 0 && preg_match('/^\s*(INSERT|UPDATE|DELETE|REPLACE|WITH)\b/i', $query)) {
                return $this->transaction(fn () => parent::run($query, $bindings, $callback));
            }
        }

        return parent::run($query, $bindings, $callback);
    }

    private function contractsEnabled(): bool
    {
        return $this->getConfig('enforce_content_contracts') === true;
    }

    private function clearCompletedTransactionIdentity(): void
    {
        if ($this->contractsEnabled() && $this->transactionLevel() === 0 && $this->getRawPdo() !== null) {
            parent::statement('SET @app_transaction_id = NULL');
        }
    }
}
