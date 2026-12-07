<?php

namespace App\Jobs;

use App\Domain\LocalContentResearch\DailyTimelyResearch;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;

final class ProcessTimelyResearch implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 240;

    public function __construct(public int $taskId, public string $ownershipToken) {}

    public function handle(DailyTimelyResearch $research): void
    {
        $research->execute($this->taskId, $this->ownershipToken);
    }
}
