<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentGenerationEvaluation;
use Carbon\CarbonImmutable;

final class ContentGenerationOwnership
{
    public static function lockOwned(int $evaluationId, string $token, CarbonImmutable $now): ?ContentGenerationEvaluation
    {
        return ContentGenerationEvaluation::query()
            ->whereKey($evaluationId)
            ->where('status', 'running')
            ->where('ownership_token', $token)
            ->where('lease_expires_at', '>', $now)
            ->lockForUpdate()
            ->first();
    }
}
