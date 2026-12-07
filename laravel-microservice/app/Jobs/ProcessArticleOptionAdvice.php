<?php

namespace App\Jobs;

use App\Domain\ContentGeneration\ArticleOptionAdvisor;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;

final class ProcessArticleOptionAdvice implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 120;

    public function __construct(public int $adviceId, public string $ownershipToken) {}

    public function handle(ArticleOptionAdvisor $advisor): void
    {
        $advisor->execute($this->adviceId, $this->ownershipToken);
    }
}
