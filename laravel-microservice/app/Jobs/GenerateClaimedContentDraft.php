<?php

namespace App\Jobs;

use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\FinishContentGenerationAttempt;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\Log;
use Throwable;

class GenerateClaimedContentDraft implements ShouldQueue
{
    use Queueable;

    public int $tries = 1;

    public int $timeout = 450;

    public bool $failOnTimeout = true;

    public function __construct(public readonly int $evaluationId, public readonly string $ownershipToken)
    {
        $this->onConnection('redis')->onQueue('content-generation');
    }

    public function handle(EvaluateContentGeneration $evaluate): void
    {
        try {
            $owned = $evaluate->begin($this->evaluationId, $this->ownershipToken, CarbonImmutable::now());
            if ($owned !== null) {
                $evaluate->execute($owned);
            }
        } catch (Throwable $e) {
            $this->release($e instanceof ContentGenerationUnavailable ? $e : new ContentGenerationUnavailable('worker_failed'));
        }
    }

    public function failed(?Throwable $error): void
    {
        $this->release(new ContentGenerationUnavailable('worker_failed'));
    }

    private function release(ContentGenerationUnavailable $e): void
    {
        Log::warning('Content generation attempt did not complete.', ['evaluation_id' => $this->evaluationId, 'reason' => $e->reason,
            'validation_rule' => $e->validationRule, 'field_path' => $e->validationPath, 'observed_words' => $e->observedWords]);
        try {
            app(FinishContentGenerationAttempt::class)->fail($this->evaluationId, $this->ownershipToken, CarbonImmutable::now(), $e->reason, $e->retryAfter);
        } catch (Throwable) {
            // Report a controlled error to Horizon; never leak provider transport or SQL payloads.
            throw new ContentGenerationUnavailable('worker_failed');
        }
    }
}
