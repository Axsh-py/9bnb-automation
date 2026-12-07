<?php

namespace App\Console\Commands;

use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class ContentStudioInvite extends Command
{
    protected $signature = 'content:studio-invite {--email= : Restrict setup to this email} {--read-only : Create a viewer account} {--hours=24 : Setup link lifetime, maximum 168 hours}';

    protected $description = 'Issue a single-use account setup link for permanent Content Studio sign-in';

    public function handle(): int
    {
        $hours = filter_var($this->option('hours'), FILTER_VALIDATE_INT);
        $email = mb_strtolower(trim((string) $this->option('email')));
        if ($hours === false || $hours < 1 || $hours > 168 || ($email !== '' && (! filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 254))) {
            $this->error('Use a valid email address and a lifetime of 1–168 hours.');

            return self::INVALID;
        }
        if ($email !== '' && DB::table('content_studio_accounts')->where('email', $email)->exists()) {
            $this->error('This account already exists. Use the sign-in page.');

            return self::INVALID;
        }
        $id = (string) Str::uuid();
        $token = bin2hex(random_bytes(32));
        $now = CarbonImmutable::now('UTC');
        $expires = $now->addHours($hours);
        DB::table('content_studio_invitations')->insert([
            'id' => $id, 'token_hash' => hash('sha256', $token), 'email' => $email ?: null,
            'can_review' => ! $this->option('read-only'), 'created_at' => $now, 'expires_at' => $expires,
        ]);
        $this->line(json_encode(['expires_at' => $expires->toIso8601String(),
            'url' => rtrim(config('app.url'), '/').route('studio.setup', ['token' => $token], absolute: false)], JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES));

        return self::SUCCESS;
    }
}
