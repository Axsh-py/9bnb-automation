<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Infrastructure\Anthropic\AnthropicConfiguration;
use Tests\TestCase;

class AnthropicConfigurationTest extends TestCase
{
    private array $saved = [];

    protected function tearDown(): void
    {
        foreach ($this->saved as $name => $value) {
            $value === false ? putenv($name) : putenv("{$name}={$value}");
            unset($_ENV[$name], $_SERVER[$name]);
        }
        parent::tearDown();
    }

    private function loadWith(array $variables): array
    {
        foreach ($variables as $name => $value) {
            $this->saved[$name] ??= getenv($name);
            putenv("{$name}={$value}");
            $_ENV[$name] = $_SERVER[$name] = $value;
        }

        return require config_path('anthropic.php');
    }

    public function test_blank_model_variables_fall_back_instead_of_becoming_empty_strings(): void
    {
        $config = $this->loadWith(['ANTHROPIC_MODEL' => '', 'CONTENT_GENERATION_MODEL' => '  ', 'CONTENT_GROUNDING_MODEL' => '']);

        $this->assertSame('claude-sonnet-5', $config['model']);
        foreach ($config['models'] as $model) {
            $this->assertSame('claude-sonnet-5', $model);
        }
    }

    public function test_one_model_setting_reaches_every_route_and_overrides_stay_optional(): void
    {
        $config = $this->loadWith(['ANTHROPIC_MODEL' => 'claude-sonnet-5-5', 'CONTENT_GENERATION_MODEL' => '', 'EVIDENCE_ASSESSMENT_MODEL' => 'claude-haiku-5-5']);

        $this->assertSame('claude-sonnet-5-5', $config['models']['research']);
        $this->assertSame('claude-sonnet-5-5', $config['models']['generation']);
        $this->assertSame('claude-sonnet-5-5', $config['models']['grounding']);
        $this->assertSame('claude-haiku-5-5', $config['models']['assessment']);
    }

    public function test_policy_recorded_before_explicit_writer_settings_keeps_its_reviewed_request_shape(): void
    {
        $configuration = app(AnthropicConfiguration::class);

        $this->assertSame(['thinking' => ['type' => 'disabled'], 'effort' => 'medium', 'max_tokens' => 12000],
            $configuration->writerRequest(['version' => EditorialCompositionPolicy::DEVELOPED_VERSION, 'model' => 'claude-sonnet-5']));
        $this->assertSame(['max_tokens' => 12000],
            $configuration->writerRequest(['version' => EditorialCompositionPolicy::DEVELOPED_VERSION, 'model' => 'claude-sonnet-5-5']));
        $this->assertSame(['max_tokens' => 16000, 'thinking' => ['type' => 'adaptive'], 'effort' => 'low'],
            $configuration->writerRequest(['version' => EditorialCompositionPolicy::DEVELOPED_VERSION, 'model' => 'claude-sonnet-5-5', 'writer' => ['thinking' => 'adaptive', 'effort' => 'low', 'max_tokens' => 16000]]));
        $this->assertSame(['max_tokens' => 12000],
            $configuration->writerRequest(['version' => EditorialCompositionPolicy::DEVELOPED_VERSION, 'model' => 'claude-sonnet-5-5', 'writer' => ['thinking' => 'default', 'effort' => null, 'max_tokens' => 12000]]));
    }

    public function test_settings_a_model_would_reject_are_configuration_errors(): void
    {
        $configuration = app(AnthropicConfiguration::class);

        $this->assertSame([], $configuration->writerProblems('claude-sonnet-5', ['thinking' => 'disabled', 'effort' => 'medium', 'max_tokens' => 12000]));
        $this->assertNotSame([], $configuration->writerProblems('claude-sonnet-5-5', ['thinking' => 'disabled', 'effort' => 'medium', 'max_tokens' => 12000]));
        $this->assertSame([], $configuration->writerProblems('claude-sonnet-5-5', ['thinking' => 'between_tools', 'effort' => 'medium', 'max_tokens' => 12000]));
        $this->assertNotSame([], $configuration->writerProblems('claude-sonnet-5-5', ['thinking' => 'between_tools', 'effort' => 'max', 'max_tokens' => 12000]));
        $this->assertNotSame([], $configuration->writerProblems('claude-sonnet-5', ['thinking' => 'between_tools', 'effort' => 'medium', 'max_tokens' => 12000]));
        $this->assertNotSame([], $configuration->writerProblems('claude-sonnet-5', ['thinking' => 'sometimes', 'effort' => 'medium', 'max_tokens' => 12000]));
        $this->assertNotSame([], $configuration->writerProblems('claude-sonnet-5', ['thinking' => 'disabled', 'effort' => 'extreme', 'max_tokens' => 12000]));
        $this->assertNotSame([], $configuration->writerProblems('claude-sonnet-5', ['thinking' => 'disabled', 'effort' => 'medium', 'max_tokens' => 0]));
        $this->assertFalse($configuration->supportsForcedToolChoice('claude-sonnet-5-5'));
        $this->assertTrue($configuration->supportsForcedToolChoice('claude-sonnet-5'));
    }

    public function test_missing_key_or_blank_model_is_reported_before_paid_work(): void
    {
        config(['destination_research.anthropic.api_key' => '', 'anthropic.models.generation' => '']);

        $problems = app(AnthropicConfiguration::class)->problems();

        $this->assertContains('ANTHROPIC_API_KEY is missing or malformed.', $problems);
        $this->assertContains('The generation model is empty or not a Claude model ID.', $problems);
    }

    public function test_configure_generation_policy_refuses_a_blank_model_without_recording_anything(): void
    {
        config(['content_generation.policy.model' => '']);

        $this->artisan('content:configure-generation-policy')
            ->expectsOutputToContain('No policy was recorded.')
            ->assertExitCode(1);
    }

    public function test_returned_model_identifiers_are_validated_not_compared_with_the_alias(): void
    {
        $this->assertTrue(AnthropicConfiguration::validModel('claude-sonnet-5-5'));
        $this->assertTrue(AnthropicConfiguration::validModel('claude-sonnet-5-20260115'));
        $this->assertFalse(AnthropicConfiguration::validModel(''));
        $this->assertFalse(AnthropicConfiguration::validModel('gpt-x'));
        $this->assertFalse(AnthropicConfiguration::validModel(null));
    }
}
