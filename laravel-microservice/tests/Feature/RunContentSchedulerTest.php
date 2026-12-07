<?php

namespace Tests\Feature;

use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Process;
use Illuminate\Support\Sleep;
use Tests\TestCase;

class RunContentSchedulerTest extends TestCase
{
    private ?string $heartbeat = null;

    protected function tearDown(): void
    {
        if ($this->heartbeat !== null && is_file($this->heartbeat)) {
            unlink($this->heartbeat);
        }
        parent::tearDown();
    }

    public function test_missing_configuration_refuses_to_run_an_unmonitored_worker(): void
    {
        config(['content_automation.heartbeat_file' => null]);
        Process::fake();

        $this->artisan('content:run-scheduler')->expectsOutputToContain('Configure a writable')->assertFailed();

        Process::assertNothingRan();
    }

    public function test_a_stalled_heartbeat_exits_after_the_startup_grace_so_docker_can_restart_it(): void
    {
        $this->prepare();
        file_put_contents($this->heartbeat, (string) now()->getTimestamp());
        Process::fake(["'".PHP_BINARY."' 'artisan' 'schedule:work' '--no-interaction'" => Process::describe()->iterations(40)]);

        $this->artisan('content:run-scheduler')->expectsOutputToContain('Scheduler heartbeat stalled.')->assertFailed();

        Sleep::assertSleptTimes(21);
        $this->assertSame('', file_get_contents($this->heartbeat), 'An old heartbeat must not mask a stalled replacement worker.');
        Process::assertRanTimes([PHP_BINARY, 'artisan', 'schedule:work', '--no-interaction'], 1);
    }

    public function test_fresh_heartbeats_keep_the_worker_running_past_the_recovery_deadline(): void
    {
        $this->prepare();
        Process::fake(["'".PHP_BINARY."' 'artisan' 'schedule:work' '--no-interaction'" => Process::describe()->iterations(45)]);
        $ticks = 0;
        Sleep::whenFakingSleep(function () use (&$ticks): void {
            // A concurrent file replacement may briefly expose an empty value after a healthy tick.
            file_put_contents($this->heartbeat, ++$ticks === 21 ? '' : (string) CarbonImmutable::now()->getTimestamp());
        });

        $this->artisan('content:run-scheduler')->doesntExpectOutputToContain('Scheduler heartbeat stalled.')
            ->expectsOutputToContain('Scheduler worker exited.')->assertFailed();

        Sleep::assertSleptTimes(45);
        Process::assertRanTimes([PHP_BINARY, 'artisan', 'schedule:work', '--no-interaction'], 1);
    }

    public function test_future_heartbeats_cannot_keep_a_stalled_worker_alive(): void
    {
        $this->prepare();
        Process::fake(["'".PHP_BINARY."' 'artisan' 'schedule:work' '--no-interaction'" => Process::describe()->iterations(40)]);
        Sleep::whenFakingSleep(fn () => file_put_contents($this->heartbeat, (string) CarbonImmutable::now()->addHour()->getTimestamp()));

        $this->artisan('content:run-scheduler')->expectsOutputToContain('Scheduler heartbeat stalled.')->assertFailed();

        Sleep::assertSleptTimes(21);
        Process::assertRanTimes([PHP_BINARY, 'artisan', 'schedule:work', '--no-interaction'], 1);
    }

    private function prepare(): void
    {
        $this->travelTo(CarbonImmutable::parse('2026-10-08T10:00:00Z'));
        $this->heartbeat = tempnam(sys_get_temp_dir(), 'scheduler-test-');
        config(['content_automation.heartbeat_file' => $this->heartbeat]);
        Sleep::fake(syncWithCarbon: true);
        Process::preventStrayProcesses();
    }
}
