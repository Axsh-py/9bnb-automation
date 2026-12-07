<?php

namespace App\Domain\ContentAutomation;

use App\Domain\DestinationIntelligence\ScheduleDestinationResearchRetry;
use App\Infrastructure\Anthropic\AnthropicConfiguration;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Laravel\Horizon\Contracts\MasterSupervisorRepository;
use Throwable;

/**
 * Separates "the processes are up" from "the automation can actually produce work".
 *
 * Read-only: it inspects configuration and the database only. It never runs migrations,
 * claims work or calls a paid provider, so it is safe for health checks and monitoring.
 */
final class AutomationReadiness
{
    /**
     * @return array{ready:bool,process:array<string,mixed>,problems:list<string>,warnings:list<string>,alerts:list<string>,topic_selection:string,budget:array<string,mixed>|null}
     */
    public function handle(CarbonImmutable $now): array
    {
        $problems = $warnings = $alerts = [];

        $pending = $this->pendingMigrations();
        if ($pending === null) {
            $problems[] = 'The migrations table is missing: run the migrations manually before starting automation.';
        } elseif ($pending !== []) {
            $problems[] = count($pending).' migration(s) are pending and must be run manually: '.implode(', ', array_slice($pending, 0, 5)).(count($pending) > 5 ? ', ...' : '').'.';
        }

        $configuration = app(AnthropicConfiguration::class);
        $maintenance = (bool) config('destination_research.maintenance');
        $research = config('destination_research.provider') === 'anthropic';
        $generation = (bool) config('content_generation.enabled');
        if ($maintenance) {
            $warnings[] = 'DESTINATION_RESEARCH_MAINTENANCE is on: research, verification, timely research and daily articles are paused.';
        }
        if (! $research) {
            $warnings[] = 'DESTINATION_RESEARCH_PROVIDER is not anthropic: no destination research runs.';
        }
        $routes = array_merge($research ? ['research', 'assessment'] : [], $generation ? ['generation', 'grounding'] : [],
            config('content_opportunity.enabled') ? ['opportunity'] : [], config('seo_content_planning.enabled') ? ['seo'] : []);
        if ($routes !== []) {
            array_push($problems, ...$configuration->routeProblems($routes));
        }

        if ($generation) {
            $policy = $pending === null ? null : $this->activeGenerationPolicy();
            if ($policy === null) {
                $problems[] = 'Generation is enabled but no generation policy is active: run php artisan content:configure-generation-policy.';
            } elseif (($policy['enabled'] ?? false) !== true || ! is_string($policy['create_locale'] ?? null) || $policy['create_locale'] === '') {
                $problems[] = 'The active generation policy is disabled or has no locale: set CONTENT_GENERATION_ENABLED and CONTENT_GENERATION_CREATE_LOCALE, then reconfigure the policy.';
            } elseif (! AnthropicConfiguration::validModel($policy['model'] ?? null)) {
                $problems[] = 'The active generation policy has no valid model: reconfigure the policy.';
            }
        }
        if (config('property_articles.enabled') && (! $generation || config('content_generation.scope') !== 'full')) {
            $problems[] = 'Daily articles are enabled but generation is disabled or not in full scope (CONTENT_GENERATION_ENABLED, CONTENT_GENERATION_SCOPE=full).';
        }
        if (config('timely_research.editorial_enabled') && ! config('timely_research.enabled')) {
            $problems[] = 'Timely editorials are enabled but timely research is disabled (TIMELY_RESEARCH_ENABLED).';
        }

        if ($pending !== null && Schema::hasTable('destination_research_states')) {
            // Destinations that serve a current, non-demo property; historical demo destinations are not automated.
            $served = fn (string $column) => fn ($query) => $query->selectRaw('1')->from('property_snapshots as p')
                ->whereColumn('p.destination_id', $column)->where('p.is_current', true)
                ->where('p.source_system', config('property_ingestion.source_system'))->whereRaw('LOCATE(?, p.source_property_id) = 0', ['__demo']);
            $exhausted = DB::table('destination_research_states as s')->join('destinations as d', 'd.id', '=', 's.destination_id')
                ->where('d.status', 'active')->whereExists($served('d.id'))->whereIn('s.status', ['failed', 'deferred'])
                ->where('s.consecutive_unsuccessful_cycles', '>=', ScheduleDestinationResearchRetry::MAX_UNSUCCESSFUL_CYCLES)->pluck('d.name');
            if ($exhausted->isNotEmpty()) {
                $alerts[] = 'Research is stopped for '.$exhausted->implode(', ').': investigate, then run destinations:recover-research.';
            }
            $stuck = DB::table('destination_evidence_verifications as v')->join('destination_research_discoveries as d', 'd.id', '=', 'v.discovery_id')
                ->join('destinations as dest', 'dest.id', '=', 'v.destination_id')->where('d.verification_pending', true)->where('v.status', 'exhausted')
                ->where('dest.status', 'active')->whereExists($served('dest.id'))
                // Only the newest verification per destination blocks it; older exhausted rows are superseded history.
                ->whereRaw('v.id = (select max(latest.id) from destination_evidence_verifications as latest where latest.destination_id = v.destination_id)')
                ->orderBy('v.id')->get(['v.id', 'dest.name']);
            if ($stuck->isNotEmpty()) {
                $alerts[] = 'Evidence verification is exhausted for '.$stuck->map(fn ($row) => $row->name.' (verification '.$row->id.')')->implode(', ')
                    .': investigate, then run destinations:recover-exhausted-evidence.';
            }
        }

        $budget = null;
        if ($pending !== null && Schema::hasTable('provider_usage_days')) {
            $day = DB::table('provider_usage_days')->where('day', $now->setTimezone('UTC')->toDateString())->first();
            $budget = ['day' => $now->setTimezone('UTC')->toDateString(), 'calls' => (int) ($day->calls ?? 0), 'call_limit' => (int) config('anthropic.daily_budget.calls'),
                'tokens' => (int) ($day->used_tokens ?? 0) + (int) ($day->reserved_tokens ?? 0), 'token_limit' => (int) config('anthropic.daily_budget.tokens')];
            if ($budget['calls'] >= $budget['call_limit'] || $budget['tokens'] >= $budget['token_limit'] * 0.95) {
                $alerts[] = 'Today\'s provider budget is spent: paid work resumes at 00:00 UTC.';
            }
            // Read from the call ledger: no request is made to find out.
            $rejected = DB::table('provider_calls')->whereIn('http_status', [401, 403])->where('created_at', '>=', $now->subDay())->count();
            if ($rejected > 0) {
                $alerts[] = "Anthropic rejected {$rejected} request(s) in the last 24 hours with HTTP 401/403: check the API key, billing and workspace access.";
            }
        }

        return [
            'ready' => $problems === [],
            'process' => ['scheduler' => app(SchedulerHealth::class)->status(), 'horizon_running' => $this->horizonRunning()],
            'problems' => $problems,
            'warnings' => $warnings,
            'alerts' => $alerts,
            'topic_selection' => config('property_articles.admin_choice')
                ? 'editor_choice_then_automatic_after_'.max(1, (int) config('property_articles.admin_choice_timeout_hours', 6)).'h'
                : 'automatic',
            'budget' => $budget,
        ];
    }

    /**
     * @return list<string>|null null when the migrations table itself is missing
     */
    private function pendingMigrations(): ?array
    {
        $migrator = app('migrator');
        if (! $migrator->repositoryExists()) {
            return null;
        }
        $files = array_keys($migrator->getMigrationFiles([database_path('migrations')]));

        return array_values(array_diff($files, $migrator->getRepository()->getRan()));
    }

    /**
     * @return array<string, mixed>|null
     */
    private function activeGenerationPolicy(): ?array
    {
        if (! Schema::hasTable('content_generation_policy_state')) {
            return null;
        }
        $policy = DB::table('content_generation_policy_state as s')->join('content_generation_policies as p', 'p.id', '=', 's.policy_id')->value('p.policy');
        $policy = is_string($policy) ? json_decode($policy, true, 32, JSON_THROW_ON_ERROR) : $policy;

        return is_array($policy) ? $policy : null;
    }

    private function horizonRunning(): bool
    {
        try {
            return collect(app(MasterSupervisorRepository::class)->all())->contains(fn ($master) => ($master->status ?? null) === 'running');
        } catch (Throwable) {
            return false;
        }
    }
}
