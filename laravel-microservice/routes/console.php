<?php

use App\Domain\ContentAutomation\SchedulerHealth;
use App\Domain\ContentGeneration\DispatchContentGeneration;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentOpportunity\DispatchContentOpportunity;
use App\Domain\DestinationIntelligence\DispatchDueDestinationResearch;
use App\Domain\ResearchEvidence\DispatchAssessedResearchLifecycle;
use App\Domain\ResearchEvidence\DispatchEvidenceAssessment;
use App\Domain\ResearchEvidence\DispatchEvidenceVerification;
use App\Domain\SeoContentPlanning\DispatchSeoContentPlans;
use App\Domain\SeoContentPlanning\RecordSeoPlanningPolicy;
use App\Infrastructure\Anthropic\AnthropicConfiguration;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;
use Illuminate\Support\Facades\Schema;

// Run before the dispatchers so a stalled scheduler cannot appear healthy merely
// because the dashboard or a queue worker is receiving requests.
Schedule::call(fn () => app(SchedulerHealth::class)->record())
    ->name('content:scheduler-heartbeat')->everyMinute();

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

Artisan::command('destinations:dispatch-research', function () {
    $count = app(DispatchDueDestinationResearch::class)->handle(CarbonImmutable::now());
    $this->info("Dispatched {$count} destination research runs.");
})->purpose('Claim and dispatch a bounded batch of due Mexico destination research');

Schedule::command('destinations:dispatch-research')->everyFiveMinutes()
    ->withoutOverlapping(10)->onOneServer();

Artisan::command('destinations:dispatch-evidence', function () {
    if (! Schema::hasTable('destination_evidence_verifications')) {
        $this->info('Evidence verification migration is not applied yet.');

        return;
    }
    $count = app(DispatchEvidenceVerification::class)->handle(CarbonImmutable::now());
    $this->info("Dispatched {$count} evidence verification attempts.");
})->purpose('Claim bounded due evidence verification work on research-evidence');

Schedule::command('destinations:dispatch-evidence')->everyMinute()
    ->withoutOverlapping(5)->onOneServer();

Artisan::command('destinations:dispatch-assessments', function () {
    if (! Schema::hasTable('destination_evidence_assessment_inputs')) {
        $this->info('Assessment execution migration is not applied yet.');

        return;
    }
    $count = app(DispatchEvidenceAssessment::class)->handle(CarbonImmutable::now());
    $this->info("Dispatched {$count} evidence assessment attempts.");
})->purpose('Claim bounded independent evidence assessment work');

Schedule::command('destinations:dispatch-assessments')->everyMinute()->withoutOverlapping(5)->onOneServer();

Artisan::command('destinations:advance-assessed-research', function () {
    if (! Schema::hasTable('destination_research_finalizations')) {
        $this->info('Assessed research lifecycle migration is not applied yet.');

        return;
    }
    $count = app(DispatchAssessedResearchLifecycle::class)->handle(CarbonImmutable::now());
    $this->info("Dispatched {$count} assessed research lifecycle operations.");
})->purpose('Advance exact completed assessments and independently authorized fallback discovery');

Schedule::command('destinations:advance-assessed-research')->everyMinute()->withoutOverlapping(5)->onOneServer();

Artisan::command('content:dispatch-opportunities', function () {
    if (! Schema::hasTable('content_opportunity_inputs')) {
        $this->info('Content opportunity migration is not applied yet.');

        return;
    }
    $count = app(DispatchContentOpportunity::class)->handle(CarbonImmutable::now());
    $this->info("Dispatched {$count} content opportunity evaluations.");
})->purpose('Evaluate bounded exact research finalizations on content-planning');

Schedule::command('content:dispatch-opportunities')->everyMinute()->withoutOverlapping(5)->onOneServer();

Artisan::command('content:configure-seo-policy', function () {
    if (! Schema::hasTable('seo_content_planning_policy_state')) {
        $this->error('SEO planning migrations are not applied.');

        return 1;
    }
    $policy = app(RecordSeoPlanningPolicy::class)->handle(config('seo_content_planning.policy'));
    $this->info("Active SEO planning policy: {$policy->fingerprint}");
})->purpose('Explicitly activate the configured immutable SEO planning policy');

Artisan::command('content:dispatch-seo-plans', function () {
    if (! Schema::hasTable('seo_content_plan_inputs')) {
        $this->info('SEO planning migrations are not applied yet.');

        return;
    }
    $count = app(DispatchSeoContentPlans::class)->handle(CarbonImmutable::now());
    $this->info("Dispatched {$count} SEO planning attempts.");
})->purpose('Plan exact content opportunities on the existing content-planning queue');

Schedule::command('content:dispatch-seo-plans')->everyMinute()->withoutOverlapping(5)->onOneServer();

Artisan::command('content:configure-generation-policy', function () {
    $configured = config('content_generation.policy');
    $problems = AnthropicConfiguration::validModel($configured['model'] ?? null)
        && AnthropicConfiguration::validModel($configured['semantic_grounding']['model'] ?? null)
        ? app(AnthropicConfiguration::class)->writerProblems($configured['model'], $configured['writer'] ?? [])
        : ['The generation or grounding model is empty or not a Claude model ID.'];
    if ($problems !== []) {
        foreach ($problems as $problem) {
            $this->error($problem);
        }
        $this->error('No policy was recorded.');

        return 1;
    }
    if (! Schema::hasTable('content_generation_policy_state')) {
        $this->error('Content generation migrations are not applied.');

        return 1;
    }
    $policy = app(RecordContentGenerationPolicy::class)->handle($configured);
    $this->info("Active content generation policy: {$policy->fingerprint}");
})->purpose('Explicitly activate the immutable blog and destination draft-generation policy');

Artisan::command('content:dispatch-generation', function () {
    if (! Schema::hasTable('content_generation_requests')) {
        $this->info('Content generation migrations are not applied yet.');

        return;
    }
    $count = app(DispatchContentGeneration::class)->handle(CarbonImmutable::now());
    $this->info("Dispatched {$count} content generation attempts.");
})->purpose('Generate grounded property and destination drafts on content-generation');

Schedule::command('content:dispatch-generation')->everyMinute()->withoutOverlapping(5)->onOneServer();

Schedule::command('content:monitor-freshness')->everyFifteenMinutes()->withoutOverlapping(10)->onOneServer();

// Independent daily article planning. The existing 3-day/7-day research policy is unchanged.
Schedule::command('content:daily-articles')->everyFiveMinutes()->withoutOverlapping(10)->onOneServer();

Schedule::command('content:timely-research')->everyFiveMinutes()->withoutOverlapping(10)->onOneServer();
