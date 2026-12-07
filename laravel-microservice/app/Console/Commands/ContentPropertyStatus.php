<?php

namespace App\Console\Commands;

use App\Domain\ContentAutomation\PropertyContentStatus;
use Illuminate\Console\Command;

final class ContentPropertyStatus extends Command
{
    protected $signature = 'content:property-status {--page=1}';

    protected $description = 'Read the client property status projection without credentials or internal ownership data';

    public function handle(PropertyContentStatus $status): int
    {
        $page = filter_var($this->option('page'), FILTER_VALIDATE_INT);
        if ($page === false || $page < 1 || $page > 100000) {
            $this->error('Choose a page between 1 and 100000.');

            return self::INVALID;
        }
        $this->line(json_encode($status->listing($page, 100), JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR));

        return self::SUCCESS;
    }
}
