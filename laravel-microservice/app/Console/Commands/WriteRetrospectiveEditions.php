<?php

namespace App\Console\Commands;

use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\ContentGeneration\RetrospectiveEditions;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Schema;

final class WriteRetrospectiveEditions extends Command
{
    protected $signature = 'content:retrospective-editions
        {--from= : First local edition date (Y-m-d)}
        {--to= : Last local edition date (Y-m-d), before today}
        {--limit=10 : Maximum paid editions in this run (1-12)}
        {--dry-run : List the days and topics without any paid request}';

    protected $description = 'Operator-run: write dated editions for past days that have stored verified evidence but no article (never scheduled)';

    public function handle(RetrospectiveEditions $editions): int
    {
        $from = (string) $this->option('from');
        $to = (string) $this->option('to');
        $limit = filter_var($this->option('limit'), FILTER_VALIDATE_INT, ['options' => ['min_range' => 1, 'max_range' => 12]]);
        if (! preg_match('/^\d{4}-\d{2}-\d{2}$/D', $from) || ! preg_match('/^\d{4}-\d{2}-\d{2}$/D', $to) || $from > $to || $limit === false) {
            $this->error('Use --from and --to as Y-m-d (from <= to) and --limit between 1 and 12.');

            return self::INVALID;
        }
        if (! Schema::hasTable('content_retrospective_articles') || ! app(DailyPropertyArticles::class)->enabled()) {
            $this->error('Daily articles are not enabled or the editions table is missing.');

            return self::FAILURE;
        }
        $candidates = array_slice($editions->candidates($from, $to, CarbonImmutable::now()), 0, $limit);
        if ($candidates === []) {
            $this->info('No past day in this range has unused verified evidence without an article.');

            return self::SUCCESS;
        }
        foreach ($candidates as $candidate) {
            $line = $candidate['property']->title.' · '.$candidate['edition_date'].' · '.$candidate['topic']['brief']['title_hint'].' ('.count($candidate['topic']['items']).' verified items)';
            if ($this->option('dry-run')) {
                $this->line('[plan] '.$line);

                continue;
            }
            $row = $editions->generate($candidate, CarbonImmutable::now());
            $this->line('['.$row->status.'] '.$line.($row->status === 'ready' ? ' → "'.$row->title.'", '.$row->word_count.' words' : ' → '.$row->reason));
        }

        return self::SUCCESS;
    }
}
