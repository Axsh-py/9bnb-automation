<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\AutomationReadiness;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class AutomationReadinessTest extends TestCase
{
    private function report(): array
    {
        return app(AutomationReadiness::class)->handle(CarbonImmutable::now());
    }

    public function test_unmigrated_database_is_reported_without_running_migrations_or_paid_calls(): void
    {
        Http::fake();

        $report = $this->report();

        $this->assertFalse($report['ready']);
        $this->assertStringContainsString('run the migrations manually', implode(' ', $report['problems']));
        $this->assertFalse(app('migrator')->repositoryExists(), 'Readiness must never run migrations.');
        Http::assertNothingSent();
    }

    public function test_inconsistent_flags_and_missing_provider_configuration_are_problems(): void
    {
        config(['destination_research.provider' => 'anthropic', 'destination_research.anthropic.api_key' => '',
            'content_generation.enabled' => false, 'property_articles.enabled' => true,
            'timely_research.enabled' => false, 'timely_research.editorial_enabled' => true]);

        $problems = implode("\n", $this->report()['problems']);

        $this->assertStringContainsString('ANTHROPIC_API_KEY is missing', $problems);
        $this->assertStringContainsString('Daily articles are enabled but generation is disabled', $problems);
        $this->assertStringContainsString('Timely editorials are enabled but timely research is disabled', $problems);
    }

    public function test_blank_generation_model_and_missing_policy_are_reported(): void
    {
        config(['content_generation.enabled' => true, 'destination_research.anthropic.api_key' => 'readiness-test-key',
            'anthropic.models.generation' => '']);

        $problems = implode("\n", $this->report()['problems']);

        $this->assertStringContainsString('The generation model is empty', $problems);
    }

    public function test_maintenance_is_a_clear_warning_and_topic_selection_mode_is_explicit(): void
    {
        config(['destination_research.maintenance' => true, 'property_articles.admin_choice' => false]);
        $report = $this->report();
        $this->assertStringContainsString('MAINTENANCE is on', implode(' ', $report['warnings']));
        $this->assertSame('automatic', $report['topic_selection']);

        config(['property_articles.admin_choice' => true, 'property_articles.admin_choice_timeout_hours' => 6]);
        $this->assertSame('editor_choice_then_automatic_after_6h', $this->report()['topic_selection']);
    }

    public function test_readiness_command_exits_non_zero_when_not_ready(): void
    {
        $this->artisan('content:readiness')->assertExitCode(1);
    }
}
