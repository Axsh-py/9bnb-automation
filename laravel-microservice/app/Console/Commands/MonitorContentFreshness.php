<?php

namespace App\Console\Commands;

use App\Domain\ContentAutomation\PropertyContentStatus;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Schema;

final class MonitorContentFreshness extends Command
{
    protected $signature = 'content:monitor-freshness';

    protected $description = 'Record only changes in persisted property content freshness';

    public function handle(PropertyContentStatus $status): int
    {
        if (! Schema::hasTable('content_property_freshness_events')) {
            $this->info('Content freshness migration is not applied yet.');

            return self::SUCCESS;
        }
        $changed = 0;
        $status->query()->orderBy('id')->chunkById(100, function ($rows) use ($status, &$changed) {
            foreach ($rows as $row) {
                $changed += DB::transaction(function () use ($row, $status) {
                    DB::table('property_snapshots')->where('id', $row->id)->lockForUpdate()->sole();
                    $current = $status->query()->where('id', $row->id)->first();
                    if ($current === null) {
                        return 0;
                    }
                    $now = CarbonImmutable::now('UTC');
                    $freshness = $status->normalize($current, $now)['freshness_status'];
                    $last = DB::table('content_property_freshness_events')->where('property_snapshot_id', $row->id)->orderByDesc('id')->value('freshness_status');
                    if ($last === $freshness) {
                        return 0;
                    }
                    DB::table('content_property_freshness_events')->insert(['property_snapshot_id' => $row->id, 'freshness_status' => $freshness, 'observed_at' => $now]);
                    DB::afterCommit(fn () => Log::info('content.freshness_changed', ['property_snapshot_id' => $row->id, 'from' => $last, 'to' => $freshness]));

                    return 1;
                }, 3);
            }
        });
        $this->info("Recorded {$changed} freshness transitions.");

        return self::SUCCESS;
    }
}
