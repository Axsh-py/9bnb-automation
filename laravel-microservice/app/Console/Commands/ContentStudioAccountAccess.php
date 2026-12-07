<?php

namespace App\Console\Commands;

use App\Domain\ContentAutomation\StudioPasswordRules;
use App\Models\ContentStudioAccount;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Validator;

final class ContentStudioAccountAccess extends Command
{
    protected $signature = 'content:studio-account {email} {--revoke : Disable this account and all its sessions} {--restore : Restore sign-in access} {--reset-password : Set a new password using a hidden interactive prompt}';

    protected $description = 'Manage an existing Content Studio account without exposing passwords in command arguments';

    public function handle(): int
    {
        $flags = array_filter(['revoke', 'restore', 'reset-password'], fn ($flag) => (bool) $this->option($flag));
        $account = ContentStudioAccount::where('email', mb_strtolower(trim($this->argument('email'))))->first();
        if (count($flags) !== 1 || $account === null) {
            $this->error('Choose one action and an existing account email.');

            return self::INVALID;
        }
        $password = null;
        if ($this->option('reset-password')) {
            if (! $this->input->isInteractive()) {
                $this->error('Password reset requires an interactive terminal.');

                return self::INVALID;
            }
            $password = $this->secret('New password');
            $confirmation = $this->secret('Confirm new password');
            $validator = Validator::make(['password' => $password, 'password_confirmation' => $confirmation],
                ['password' => StudioPasswordRules::for(true)]);
            if ($validator->fails()) {
                $this->error('Passwords must match and contain at least 12 characters, including letters and numbers.');

                return self::INVALID;
            }
        }
        DB::transaction(function () use ($account, $password) {
            $locked = ContentStudioAccount::whereKey($account->id)->lockForUpdate()->sole();
            if ($password !== null) {
                $locked->password = $password;
            } else {
                $locked->revoked_at = $this->option('revoke') ? CarbonImmutable::now('UTC') : null;
            }
            $locked->save();
            DB::table('content_studio_access_grants')->whereIn('id', DB::table('content_studio_account_grants')->where('account_id', $account->id)->select('grant_id'))
                ->whereNull('revoked_at')->update(['revoked_at' => CarbonImmutable::now('UTC')]);
        });
        $this->info('Account updated. Previous sessions were revoked; sign in again for access.');

        return self::SUCCESS;
    }
}
