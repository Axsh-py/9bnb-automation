<?php

namespace App\Console\Commands;

use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Process;
use Illuminate\Support\Sleep;

final class RunContentScheduler extends Command
{
    protected $signature = 'content:run-scheduler';

    protected $description = 'Run the scheduler with a local heartbeat watchdog and graceful shutdown';

    public function handle(): int
    {
        $path = config('content_automation.heartbeat_file');
        if (! is_string($path) || $path === '' || ! is_writable(dirname($path))) {
            $this->error('Configure a writable CONTENT_SCHEDULER_HEARTBEAT_FILE before starting the supervised scheduler.');

            return self::FAILURE;
        }
        if (file_put_contents($path, '', LOCK_EX) === false) {
            $this->error('Scheduler heartbeat could not be initialized.');

            return self::FAILURE;
        }
        $stopping = false;
        $this->trap([SIGTERM, SIGINT, SIGQUIT], function () use (&$stopping): void {
            $stopping = true;
        });
        $startedAt = CarbonImmutable::now()->getTimestamp();
        $lastSeen = $startedAt;
        // Dispatch details and failures remain in application logs and persisted job state.
        // Disabling buffered child output bounds memory for an indefinitely running supervisor.
        $process = Process::path(base_path())->forever()->quietly()
            ->start([PHP_BINARY, 'artisan', 'schedule:work', '--no-interaction']);
        $this->info('Scheduler watchdog started. Missing heartbeats trigger recovery after five minutes.');

        try {
            while ($process->running()) {
                if ($stopping) {
                    $this->info('Stopping scheduler after active dispatchers finish.');

                    return self::SUCCESS;
                }
                $now = CarbonImmutable::now()->getTimestamp();
                $value = is_file($path) ? file_get_contents($path) : false;
                $timestamp = is_string($value) && preg_match('/^[1-9][0-9]{0,10}$/D', $value)
                    ? filter_var($value, FILTER_VALIDATE_INT) : false;
                if (is_int($timestamp) && $timestamp >= $startedAt && $timestamp <= $now + 5) {
                    $lastSeen = max($lastSeen, $timestamp);
                }
                if ($now - $lastSeen > 300) {
                    $this->error('Scheduler heartbeat stalled. Exiting so the container restart policy can recover it.');

                    return self::FAILURE;
                }
                Sleep::for(15)->seconds();
            }
            $this->error('Scheduler worker exited. Returning failure for automatic container recovery.');

            return self::FAILURE;
        } finally {
            // This grace period fits inside the container's 360-second stop window.
            $process->stop(330);
        }
    }
}
