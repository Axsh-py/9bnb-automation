<?php

namespace App\Console\Commands;

use App\Domain\ContentOpportunity\ImportWebsiteContentInventory;
use Illuminate\Console\Command;

final class ImportWebsiteInventory extends Command
{
    protected $signature = 'content:import-website-inventory {destination} {export : Path to a fresh complete website export}';

    protected $description = 'Import an operator-trusted complete website content inventory through the domain boundary';

    public function handle(ImportWebsiteContentInventory $import): int
    {
        $path = $this->argument('export');
        if (! is_file($path) || filesize($path) > 10485760) {
            $this->error('A bounded, complete website inventory export is required.');

            return self::FAILURE;
        }
        try {
            $export = json_decode(file_get_contents($path), true, 32, JSON_THROW_ON_ERROR);
            $snapshot = $import->handle((int) $this->argument('destination'), $export);
        } catch (\InvalidArgumentException|\JsonException $e) {
            $this->error('Inventory export rejected: '.$e->getMessage());

            return self::FAILURE;
        }
        $this->line(json_encode(['snapshot_id' => $snapshot->id, 'item_count' => $snapshot->item_count, 'status' => $snapshot->status]));

        return self::SUCCESS;
    }
}
