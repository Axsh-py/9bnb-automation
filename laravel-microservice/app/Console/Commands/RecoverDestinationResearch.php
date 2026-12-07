<?php

namespace App\Console\Commands;

use App\Domain\DestinationIntelligence\RecoverDestinationResearch as Recover;
use Illuminate\Console\Command;
use InvalidArgumentException;

final class RecoverDestinationResearch extends Command
{
    protected $signature = 'destinations:recover-research {stateId} {--actor=operator:cli} {--reason=}';

    protected $description = 'Audit and rearm an investigated exhausted transient research failure';

    public function handle(Recover $recover): int
    {
        $id = (string) $this->argument('stateId');
        if (! ctype_digit($id) || (int) $id < 1) {
            $this->error('A positive research state ID is required.');

            return self::FAILURE;
        }
        try {
            $recoveryId = $recover->handle((int) $id, (string) $this->option('actor'), (string) $this->option('reason'));
        } catch (InvalidArgumentException $error) {
            $this->error($error->getMessage());

            return self::FAILURE;
        }
        $this->line(json_encode(['recovery_id' => $recoveryId, 'state_id' => (int) $id, 'status' => 'retry_scheduled'], JSON_THROW_ON_ERROR));

        return self::SUCCESS;
    }
}
