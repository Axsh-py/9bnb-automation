<?php

namespace App\Console\Commands;

use App\Domain\ResearchEvidence\RecoverExhaustedEvidence as Recover;
use Illuminate\Console\Command;
use Illuminate\Database\QueryException;
use InvalidArgumentException;

final class RecoverExhaustedEvidence extends Command
{
    protected $signature = 'destinations:recover-exhausted-evidence {verificationId} {--actor=operator:cli}';

    protected $description = 'Record exhausted transient evidence recovery and queue a fresh research cycle';

    public function handle(Recover $recover): int
    {
        $id = (string) $this->argument('verificationId');
        if (! ctype_digit($id) || (int) $id < 1) {
            $this->error('A positive verification ID is required.');

            return self::FAILURE;
        }
        try {
            $result = $recover->handle((int) $id, (string) $this->option('actor'));
        } catch (InvalidArgumentException $error) {
            $this->error($error->getMessage());

            return self::FAILURE;
        } catch (QueryException) {
            $this->error('Recovery refused: current-cycle authorization no longer matches. No state was changed.');

            return self::FAILURE;
        }
        $this->line(json_encode($result, JSON_THROW_ON_ERROR));

        return self::SUCCESS;
    }
}
