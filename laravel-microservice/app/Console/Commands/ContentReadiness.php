<?php

namespace App\Console\Commands;

use App\Domain\ContentAutomation\AutomationReadiness;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;

final class ContentReadiness extends Command
{
    protected $signature = 'content:readiness';

    protected $description = 'Read-only automation readiness: pending migrations, policy, provider configuration and flag consistency (exit 1 when not ready; never calls a paid provider)';

    public function handle(AutomationReadiness $readiness): int
    {
        $report = $readiness->handle(CarbonImmutable::now());
        $this->line(json_encode($report, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR));

        return $report['ready'] ? self::SUCCESS : self::FAILURE;
    }
}
