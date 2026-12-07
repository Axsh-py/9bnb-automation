<?php

namespace App\Console\Commands;

use App\Domain\ContentAutomation\AutomationReadiness;
use App\Domain\ContentAutomation\SchedulerHealth;
use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\TimelyEditorials;
use App\Domain\LocalContentResearch\DailyTimelyResearch;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

final class ContentAutomationStatus extends Command
{
    protected $signature = 'content:automation-status';

    protected $description = 'Report backend automation readiness and waiting work without exposing credentials';

    public function handle(): int
    {
        $migrated = Schema::hasTable('content_property_draft_contexts');
        $out = [
            'scheduler' => app(SchedulerHealth::class)->status(),
            'generation_enabled' => (bool) config('content_generation.enabled'),
            'generation_scope' => config('content_generation.scope'),
            'daily_articles_enabled' => app(DailyPropertyArticles::class)->enabled(),
            'timely_research_enabled' => app(DailyTimelyResearch::class)->enabled(),
            'timely_editorial_enabled' => app(TimelyEditorials::class)->enabled(),
            'timely_research_today' => Schema::hasTable('destination_timely_runs')
                ? DB::table('destination_timely_runs as r')->join('destination_timely_tasks as t', 't.run_id', '=', 'r.id')
                    ->whereRaw('(`r`.`scheduled_date` = app_date((app_local_time(app_timestamp(?), (app_json_scalar_text(app_json_get(`r`.`scope`, \'timezone\')))))))', [CarbonImmutable::now()->toIso8601String()])
                    ->selectRaw('t.status,count(*) AS total')->groupBy('t.status')->pluck('total', 't.status') : [],
            'daily_articles_saved' => Schema::hasTable('content_article_topics')
                ? DB::table('content_article_topics as topic')->join('content_drafts as draft', 'draft.request_id', '=', 'topic.request_id')->count() : 0,
            'research_maintenance' => (bool) config('destination_research.maintenance'),
            'opportunity_enabled' => (bool) config('content_opportunity.enabled'),
            'seo_enabled' => (bool) config('seo_content_planning.enabled'),
            'property_ingestion_enabled' => (bool) config('property_ingestion.enabled'),
            'google_places_enabled' => (bool) config('google_places.enabled'),
            'new_location_verification' => config('property_ingestion.location_resolver') === '9bnb_source' ? 'authenticated_first_party_provenance' : (config('google_places.enabled') ? 'provider_enabled' : 'verified_cache_only'),
            'publishing' => 'not_implemented_drafts_only',
            'property_automation_migrated' => $migrated,
            'eligible_property_snapshots' => $migrated ? app(RequestAutomaticPropertyDraft::class)->candidates()->count() : null,
            'automatic_property_requests' => $migrated ? DB::table('content_property_draft_contexts')->count() : 0,
            'historical_demo_snapshots_excluded' => DB::table('property_snapshots')->where('is_current', true)->whereRaw('LOCATE(?, source_property_id) > 0', ['__demo'])->count(),
            'current_source_properties' => DB::table('property_snapshots')->where('is_current', true)->where('source_system', config('property_ingestion.source_system'))
                ->whereRaw('LOCATE(?, source_property_id) = 0', ['__demo'])->count(),
            'verified_location_cache_entries' => DB::table('property_location_resolutions')->count(),
            'generation_states' => DB::table('content_generation_evaluations')->selectRaw('status,count(*) AS total')->groupBy('status')->pluck('total', 'status'),
            'opportunity_states' => DB::table('content_opportunity_evaluations')->selectRaw('status,count(*) AS total')->groupBy('status')->pluck('total', 'status'),
            'seo_states' => DB::table('seo_content_plan_evaluations')->selectRaw('status,count(*) AS total')->groupBy('status')->pluck('total', 'status'),
            'expired_inventory_scopes' => DB::table('content_inventory_scopes as s')->leftJoin('content_inventory_snapshots as i', 'i.id', '=', 's.current_snapshot_id')
                ->where(fn ($q) => $q->whereNull('i.id')->orWhereRaw('(`i`.`valid_until` <= UTC_TIMESTAMP(6))'))->count(),
            'failed_jobs' => DB::table('failed_jobs')->count(),
        ];
        $readiness = app(AutomationReadiness::class)->handle(CarbonImmutable::now());
        $out['topic_selection'] = $readiness['topic_selection'];
        $out['readiness'] = ['ready' => $readiness['ready'], 'problems' => $readiness['problems'],
            'warnings' => $readiness['warnings'], 'alerts' => $readiness['alerts'], 'budget' => $readiness['budget']];
        $this->line(json_encode($out, JSON_PRETTY_PRINT | JSON_THROW_ON_ERROR));

        return self::SUCCESS;
    }
}
