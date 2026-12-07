<?php

namespace App\Console\Commands;

use App\Models\ContentDraft;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\URL;

final class PreviewContentDraft extends Command
{
    protected $signature = 'content:preview-draft {draft} {--hours=24}';

    protected $description = 'Issue an expiring private review link for a persisted content draft';

    public function handle(): int
    {
        $draft = ContentDraft::findOrFail($this->argument('draft'));
        $hours = filter_var($this->option('hours'), FILTER_VALIDATE_INT);
        if ($hours === false || $hours < 1 || $hours > 168) {
            $this->error('Choose a link lifetime between 1 and 168 hours.');

            return self::FAILURE;
        }
        $path = URL::temporarySignedRoute('content-studio.show', now()->addHours($hours), ['draft' => $draft->id], absolute: false);
        $this->line(rtrim(config('app.url'), '/').$path);

        return self::SUCCESS;
    }
}
