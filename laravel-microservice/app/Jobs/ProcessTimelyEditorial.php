<?php

namespace App\Jobs;

use App\Domain\ContentGeneration\TimelyEditorials;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;

final class ProcessTimelyEditorial implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 240;

    public function __construct(public int $editorialId, public string $ownershipToken) {}

    public function handle(TimelyEditorials $editorials): void
    {
        $editorials->execute($this->editorialId, $this->ownershipToken);
    }
}
