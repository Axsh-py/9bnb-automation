<?php

namespace App\Console\Commands;

use App\Domain\ContentGeneration\LocalGuideUpgrades;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;

final class UpgradeLocalGuides extends Command
{
    protected $signature = 'content:upgrade-local-guides {--apply : Queue the displayed eligible properties} {--status : Show saved upgrade progress} {--limit=100} {--operator=operator:local-guide-upgrade}';

    protected $description = 'Preview or authorize idempotent local-guide upgrades as new unpublished property drafts';

    public function handle(LocalGuideUpgrades $upgrades): int
    {
        $limit = filter_var($this->option('limit'), FILTER_VALIDATE_INT);
        $operator = trim((string) $this->option('operator'));
        if ($limit === false || $limit < 1 || $limit > 100 || $operator === '' || mb_strlen($operator) > 100) {
            $this->error('Use a limit of 1–100 and an operator label of 1–100 characters.');

            return self::INVALID;
        }
        $rows = [];
        if ($this->option('status')) {
            if ($this->option('apply')) {
                $this->error('Use --status or --apply, not both.');

                return self::INVALID;
            }
            $this->line(json_encode(['upgrades' => $upgrades->status($limit)], JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE));

            return self::SUCCESS;
        }
        foreach ($upgrades->candidates($limit) as $candidate) {
            $id = $this->option('apply') ? $upgrades->plan($candidate->id, $operator, CarbonImmutable::now()) : null;
            $rows[] = ['property_snapshot_id' => $candidate->id, 'property' => $candidate->title,
                'parent_draft_id' => $candidate->draft_id, 'upgrade_id' => $id];
        }
        $this->line(json_encode(['applied' => (bool) $this->option('apply'), 'count' => count($rows), 'properties' => $rows], JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE));

        return self::SUCCESS;
    }
}
