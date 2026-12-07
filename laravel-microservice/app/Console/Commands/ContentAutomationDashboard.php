<?php

namespace App\Console\Commands;

use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\URL;
use Illuminate\Support\Str;

final class ContentAutomationDashboard extends Command
{
    protected $signature = 'content:automation-dashboard {--hours=24} {--reviewer=operator} {--read-only} {--revoke=}';

    protected $description = 'Issue an expiring client review link, or revoke an existing access grant';

    public function handle(): int
    {
        if ($this->option('revoke')) {
            if (! Str::isUuid($this->option('revoke'))) {
                return self::INVALID;
            }
            $changed = DB::table('content_studio_access_grants')->where('id', $this->option('revoke'))->whereNull('revoked_at')->update(['revoked_at' => CarbonImmutable::now()]);
            $this->info($changed ? 'Access revoked.' : 'No active access grant found.');

            return self::SUCCESS;
        }
        $hours = filter_var($this->option('hours'), FILTER_VALIDATE_INT);
        $reviewer = trim((string) $this->option('reviewer'));
        if ($hours === false || $hours < 1 || $hours > 168 || $reviewer === '' || mb_strlen($reviewer) > 100) {
            $this->error('Use 1–168 hours and a reviewer label of 1–100 characters.');

            return self::INVALID;
        }
        $now = CarbonImmutable::now('UTC');
        $id = (string) Str::uuid();
        $expires = $now->addHours($hours);
        DB::table('content_studio_access_grants')->insert(['id' => $id, 'reviewer' => $reviewer, 'can_review' => ! $this->option('read-only'), 'created_at' => $now, 'expires_at' => $expires]);
        $this->line(json_encode(['grant_id' => $id, 'expires_at' => $expires->toIso8601String(),
            'url' => rtrim(config('app.url'), '/').URL::temporarySignedRoute('automation.dashboard', $expires, ['grant' => $id], absolute: false)], JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES));

        return self::SUCCESS;
    }
}
