<?php

namespace App\Domain\ContentAutomation;

use App\Domain\ContentGeneration\LocalGuideDraftSources;
use App\Domain\ContentGeneration\PropertyPreviewMedia;
use App\Domain\ContentGeneration\PublicContentArticle;
use App\Domain\DestinationIntelligence\DestinationLocalTime;
use App\Models\ContentDraft;
use Carbon\CarbonImmutable;
use Illuminate\Database\Query\Builder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/** Single persisted-state projection shared by the API, dashboard and SLA monitor. */
final class PropertyContentStatus
{
    public function query(): Builder
    {
        $query = DB::query()->fromRaw(<<<'SQL'
(SELECT `p`.`id` AS `id`,
             `p`.`public_id` AS `public_id`,
             `p`.`source_system` AS `source_system`,
             `p`.`source_property_id` AS `source_property_id`,
             `p`.`title` AS `title`,
             `p`.`property_status` AS `property_status`,
             `p`.`source_updated_at` AS `source_updated_at`,
             `p`.`snapshot_captured_at` AS `snapshot_captured_at`,
             `p`.`destination_id` AS `destination_id`,
             `d`.`name` AS `destination_name`,
             `d`.`city` AS `destination_city`,
             `d`.`region` AS `destination_region`,
             `d`.`country_code` AS `destination_country_code`,
             `s`.`status` AS `research_status`,
             `s`.`last_researched_at` AS `last_researched_at`,
             `s`.`next_research_at` AS `next_research_at`,
             `s`.`retry_at` AS `research_retry_at`,
             `s`.`updated_at` AS `research_updated_at`,
             `s`.`consecutive_unsuccessful_cycles` AS `consecutive_unsuccessful_cycles`,
             `run`.`started_at` AS `research_started_at`,
             `run`.`id` AS `current_run_id`,
             `v`.`status` AS `evidence_status`,
             `v`.`research_run_id` AS `evidence_run_id`,
             `v`.`retry_at` AS `evidence_retry_at`,
             `v`.`updated_at` AS `evidence_updated_at`,
             `v`.`verified_source_count` AS `verified_source_count`,
             `discovery`.`candidate_count` AS `evidence_total_pages`,
             (SELECT COUNT(*) AS `value` FROM `destination_source_evidence` AS `source` WHERE (`source`.`verification_id` = `v`.`id`)) AS `evidence_checked_pages`,
             (SELECT COUNT(*) AS `value` FROM `destination_local_evidence` AS `item` JOIN `destination_source_evidence` AS `source` ON (`source`.`id` = `item`.`source_evidence_id`) WHERE (`source`.`verification_id` = `v`.`id`)) AS `evidence_local_items`,
             `a`.`status` AS `assessment_status`,
             `a`.`updated_at` AS `assessment_updated_at`,
             `f`.`completed_at` AS `finalized_at`,
             `r`.`id` AS `request_id`,
             `r`.`property_snapshot_id` AS `request_snapshot_id`,
             `r`.`created_at` AS `requested_at`,
             `e`.`status` AS `generation_status`,
             `e`.`retry_at` AS `generation_retry_at`,
             `e`.`completed_at` AS `generation_completed_at`,
             `e`.`claimed_at` AS `generation_claimed_at`,
             `c`.`seo` AS `seo`,
             `c`.`created_at` AS `seo_completed_at`,
             `draft`.`id` AS `draft_id`,
             `draft`.`property_snapshot_id` AS `draft_snapshot_id`,
             `draft`.`created_at` AS `draft_generated_at`,
             `draft`.`review_status` AS `original_review_status`,
             `draft`.`publication_status` AS `publication_status`,
             `draft`.`word_count` AS `draft_word_count`,
             COALESCE(JSON_LENGTH(app_json_get(app_json_get(`draft_input`.`payload`, 'local_guide'), 'items')), 0) AS `local_guide_item_count`,
             app_json_scalar_text(app_json_get(app_json_get(`draft_input`.`payload`, 'local_guide'), 'status')) AS `local_guide_research_status`,
             (SELECT `sd`.`verdict` AS `verdict` FROM `content_semantic_candidates` AS `sc` JOIN `content_semantic_decisions` AS `sd` ON (`sd`.`candidate_id` = `sc`.`id`) WHERE ((`sc`.`attempt_id` = `draft`.`attempt_id`) AND (`sc`.`purpose` = 'generation'))) AS `semantic_status`,
             `review`.`action` AS `review_action`,
             `review`.`created_at` AS `reviewed_at`,
             (SELECT COUNT(*) AS `value` FROM `content_drafts` AS `cd` JOIN `content_generation_requests` AS `cr` ON (`cr`.`id` = `cd`.`request_id`) WHERE ((`cr`.`property_source_system` = `p`.`source_system`) AND (`cr`.`property_source_id` = `p`.`source_property_id`))) AS `version_count`,
             (CASE WHEN (`draft`.`id` IS NULL) THEN FALSE ELSE (`automation_property_facts_hash`(`p`.`id`) = `automation_property_facts_hash`(`draft`.`property_snapshot_id`)) END) AS `facts_match`
        FROM `property_snapshots` AS `p`
        JOIN `destinations` AS `d` ON (`d`.`id` = `p`.`destination_id`)
        LEFT JOIN `destination_research_states` AS `s` ON (`s`.`destination_id` = `d`.`id`)
        LEFT JOIN LATERAL (SELECT `destination_research_runs`.`id` AS `id`, `destination_research_runs`.`started_at` AS `started_at` FROM `destination_research_runs` AS `destination_research_runs` WHERE (`destination_research_runs`.`destination_id` = `d`.`id`) ORDER BY (`destination_research_runs`.`id` IS NULL) DESC, `destination_research_runs`.`id` DESC LIMIT 1) AS `run` ON TRUE
        LEFT JOIN LATERAL (SELECT `destination_research_discoveries`.`id` AS `id`, `destination_research_discoveries`.`candidate_count` AS `candidate_count` FROM `destination_research_discoveries` AS `destination_research_discoveries` WHERE (`destination_research_discoveries`.`research_run_id` = `run`.`id`) ORDER BY (`destination_research_discoveries`.`id` IS NULL) DESC, `destination_research_discoveries`.`id` DESC LIMIT 1) AS `discovery` ON TRUE
        LEFT JOIN LATERAL (SELECT `ev`.`id` AS `id`, `ev`.`status` AS `status`, `ev`.`research_run_id` AS `research_run_id`, `ev`.`retry_at` AS `retry_at`, `ev`.`updated_at` AS `updated_at`, `ev`.`verified_source_count` AS `verified_source_count` FROM `destination_evidence_verifications` AS `ev` WHERE ((`ev`.`discovery_id` = `discovery`.`id`) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_recoveries` AS `recovery` WHERE (`recovery`.`verification_id` = `ev`.`id`))))) AS `v` ON TRUE
        LEFT JOIN LATERAL (SELECT `destination_evidence_assessments`.`status` AS `status`, `destination_evidence_assessments`.`updated_at` AS `updated_at` FROM `destination_evidence_assessments` AS `destination_evidence_assessments` WHERE ((`destination_evidence_assessments`.`destination_id` = `d`.`id`) AND (`destination_evidence_assessments`.`research_run_id` = `run`.`id`)) ORDER BY (`destination_evidence_assessments`.`id` IS NULL) DESC, `destination_evidence_assessments`.`id` DESC LIMIT 1) AS `a` ON TRUE
        LEFT JOIN LATERAL (SELECT `destination_research_finalizations`.`completed_at` AS `completed_at` FROM `destination_research_finalizations` AS `destination_research_finalizations` WHERE ((`destination_research_finalizations`.`destination_id` = `d`.`id`) AND (`destination_research_finalizations`.`research_run_id` = `run`.`id`)) ORDER BY (`destination_research_finalizations`.`id` IS NULL) DESC, `destination_research_finalizations`.`id` DESC LIMIT 1) AS `f` ON TRUE
        LEFT JOIN LATERAL (SELECT `content_generation_requests`.`id` AS `id`, `content_generation_requests`.`property_snapshot_id` AS `property_snapshot_id`, `content_generation_requests`.`created_at` AS `created_at` FROM `content_generation_requests` AS `content_generation_requests` WHERE ((`content_generation_requests`.`property_source_system` = `p`.`source_system`) AND (`content_generation_requests`.`property_source_id` = `p`.`source_property_id`)) ORDER BY (`content_generation_requests`.`id` IS NULL) DESC, `content_generation_requests`.`id` DESC LIMIT 1) AS `r` ON TRUE
        LEFT JOIN `content_generation_evaluations` AS `e` ON (`e`.`request_id` = `r`.`id`)
        LEFT JOIN `content_property_draft_contexts` AS `c` ON (`c`.`request_id` = `r`.`id`)
        LEFT JOIN LATERAL (SELECT `cd`.* FROM `content_drafts` AS `cd` JOIN `content_generation_requests` AS `cr` ON (`cr`.`id` = `cd`.`request_id`) WHERE ((`cr`.`property_source_system` = `p`.`source_system`) AND (`cr`.`property_source_id` = `p`.`source_property_id`)) ORDER BY (`cd`.`id` IS NULL) DESC, `cd`.`id` DESC LIMIT 1) AS `draft` ON TRUE
        LEFT JOIN `content_generation_inputs` AS `draft_input` ON (`draft_input`.`attempt_id` = `draft`.`attempt_id`)
        LEFT JOIN LATERAL (SELECT `content_draft_review_events`.`action` AS `action`, `content_draft_review_events`.`created_at` AS `created_at` FROM `content_draft_review_events` AS `content_draft_review_events` WHERE ((`content_draft_review_events`.`draft_id` = `draft`.`id`) AND (`content_draft_review_events`.`action` IN ('approved', 'changes_requested'))) ORDER BY (`content_draft_review_events`.`id` IS NULL) DESC, `content_draft_review_events`.`id` DESC LIMIT 1) AS `review` ON TRUE
        WHERE ((`p`.`is_current` AND (LOCATE('__demo', `p`.`source_property_id`) = 0)) AND (`d`.`canonical_key` NOT LIKE 'mx/demo/%'))) AS `status_rows`
SQL)->where('source_system', config('property_ingestion.source_system'));
        $query->select('status_rows.*');
        if (Schema::hasTable('content_local_guide_upgrades')) {
            $query->selectSub(DB::table('content_local_guide_upgrades as upgrade')
                ->join('content_generation_policy_state as policy', 'policy.policy_id', '=', 'upgrade.policy_id')
                ->whereColumn('upgrade.property_snapshot_id', 'status_rows.id')
                ->whereNotExists(fn ($result) => $result->selectRaw('1')->from('content_local_guide_upgrade_results as result')->whereColumn('result.upgrade_id', 'upgrade.id'))
                ->select('upgrade.requested_at')->limit(1), 'local_guide_upgrade_requested_at');
        } else {
            $query->selectRaw('app_timestamp(NULL) AS `local_guide_upgrade_requested_at`');
        }

        return $query;
    }

    public function listing(int $page = 1, int $perPage = 25): array
    {
        $now = CarbonImmutable::now('UTC');
        $page = max(1, $page);
        $perPage = max(1, min(100, $perPage));
        $summary = ['total' => 0, 'ready_for_review' => 0, 'processing' => 0, 'needs_attention' => 0, 'up_to_date' => 0, 'overdue' => 0, 'research_overdue' => 0];
        // Stream the projection: no per-property queries and bounded memory.
        foreach ($this->query()->orderBy('id')->cursor() as $row) {
            $item = $this->normalize($row, $now);
            $summary['total']++;
            $summary['research_overdue'] += (int) $item['research_overdue'];
            if (in_array($item['status'], ['ready_for_review', 'needs_attention'], true)) {
                $summary[$item['status']]++;
            }
            if (in_array($item['status'], ['queued', 'researching', 'verifying', 'planning', 'generating', 'updating'], true)) {
                $summary['processing']++;
            }
            if (in_array($item['freshness_status'], ['up_to_date', 'overdue'], true)) {
                $summary[$item['freshness_status']]++;
            }
        }

        return ['schema' => '9bnb-content-automation-v1', 'observed_at' => $now->toIso8601String(),
            'scheduler' => app(SchedulerHealth::class)->status(),
            'publishing_enabled' => false, 'sla_days' => $this->slaDays(), 'summary' => $summary,
            'data' => $this->query()->orderBy('id')->forPage($page, $perPage)->get()->map(fn ($row) => $this->normalize($row, $now))->all(),
            'pagination' => ['page' => $page, 'per_page' => $perPage, 'total' => $summary['total'], 'last_page' => max(1, (int) ceil($summary['total'] / $perPage))]];
    }

    public function normalize(object $r, CarbonImmutable $now): array
    {
        $currentEvidence = $r->evidence_run_id !== null && $r->evidence_run_id === $r->current_run_id;
        $evidence = $currentEvidence ? $r->evidence_status : 'not_started';
        $currentGeneration = $r->request_snapshot_id === $r->id;
        $generation = $currentGeneration ? ($r->generation_status ?? ($r->request_id ? 'queued' : 'not_started')) : 'not_started';
        $upgradePending = ($r->local_guide_upgrade_requested_at ?? null) !== null;
        $upgradeWaiting = $upgradePending && $now->greaterThanOrEqualTo(CarbonImmutable::parse($r->local_guide_upgrade_requested_at)->addMinutes(45));
        $guideCount = (int) ($r->local_guide_item_count ?? 0);
        $semantic = $r->draft_id ? ($r->semantic_status ?? 'legacy_unverified') : 'not_started';
        $review = match ($r->review_action) {
            'approved' => 'approved', 'changes_requested' => 'changes_requested', default => $r->original_review_status ?? 'not_started'
        };
        $attention = match (true) {
            $evidence === 'exhausted' => 'Research sources need an operator check after repeated provider failures.',
            $r->assessment_status === 'exhausted' => 'Evidence assessment needs an operator check.',
            $generation === 'exhausted' => 'Draft generation needs an operator check after repeated unsuccessful attempts.',
            $generation === 'stale' => 'The current generation request was superseded before completion and needs an operator check.',
            in_array($r->research_status, ['failed', 'deferred'], true) && (int) $r->consecutive_unsuccessful_cycles >= 5 => 'Research needs an operator check after repeated unsuccessful cycles.',
            $r->property_status !== 'listed' => 'This property is not currently listed; content automation is paused.',
            $r->draft_id !== null && $semantic !== 'passed' && ! in_array($generation, ['queued', 'pending', 'running', 'retry_wait'], true) => 'This historical draft needs a replacement checked against its cited facts.',
            default => null,
        };
        $active = $attention === null && (in_array($r->research_status, ['pending', 'running', 'deferred', 'awaiting_verification', 'awaiting_assessment', 'awaiting_fallback'], true)
            || ($r->research_status === 'failed' && $r->research_retry_at !== null)
            || in_array($generation, ['queued', 'pending', 'running', 'retry_wait'], true));
        $detected = CarbonImmutable::parse($r->snapshot_captured_at)->utc();
        $deadline = $detected->addDays($this->slaDays());
        $overdue = ! $r->facts_match && $now->greaterThanOrEqualTo($deadline);
        $freshness = $r->facts_match ? 'up_to_date' : ($overdue ? 'overdue' : ($attention !== null ? 'needs_attention' : ($active ? 'updating' : 'awaiting_content')));
        $status = match (true) {
            $attention !== null => 'needs_attention',
            $overdue => 'overdue',
            in_array($generation, ['queued', 'pending', 'running', 'retry_wait'], true) => $r->draft_id ? 'updating' : 'generating',
            $upgradePending => 'updating',
            $r->facts_match && $review === 'approved' => 'approved',
            $r->facts_match && $review === 'changes_requested' => 'needs_attention',
            (bool) $r->facts_match => 'ready_for_review',
            $r->draft_id !== null && $active => 'updating',
            $r->research_status === 'running' => 'researching',
            in_array($r->research_status, ['awaiting_verification', 'awaiting_assessment'], true) => 'verifying',
            $r->finalized_at !== null => 'planning',
            $r->research_status !== null => 'queued',
            default => 'not_started',
        };
        if ($review === 'changes_requested' && $attention === null) {
            $attention = 'Editorial changes have been requested.';
        }
        $dates = array_filter([$r->research_updated_at, $r->research_started_at, $r->evidence_updated_at, $r->assessment_updated_at,
            $r->finalized_at, $r->requested_at, $r->generation_claimed_at, $r->generation_completed_at, $r->draft_generated_at, $r->local_guide_upgrade_requested_at ?? null]);
        $activity = $dates === [] ? null : collect($dates)->map(fn ($date) => CarbonImmutable::parse($date)->utc())->sort()->last()->toIso8601String();
        $research = $this->researchHealth($r, $now);

        return [
            'property_id' => $r->public_id, 'property_source_id' => $r->source_property_id, 'property_snapshot_id' => $r->id,
            'property_name' => $r->title, 'property_status' => $r->property_status,
            'destination' => ['name' => $r->destination_name, 'city' => $r->destination_city, 'region' => $r->destination_region,
                'timezone' => app(DestinationLocalTime::class)->timezone((object) ['city' => $r->destination_city, 'region' => $r->destination_region, 'country_code' => $r->destination_country_code])],
            'status' => $status, 'property_updated_at' => $this->date($r->source_updated_at), 'ai_detected_at' => $detected->toIso8601String(),
            'last_ai_activity_at' => $activity, 'last_research_at' => $this->date($r->last_researched_at),
            'last_reviewed_at' => $this->date($r->reviewed_at),
            'research_started_at' => $this->date($r->research_started_at), 'next_research_at' => $this->date($r->next_research_at),
            'next_retry_at' => $this->date($currentGeneration && $r->generation_retry_at ? $r->generation_retry_at : ($currentEvidence && $r->evidence_retry_at ? $r->evidence_retry_at : $r->research_retry_at)),
            'research_status' => $r->research_status ?? 'not_started', 'evidence_status' => $evidence,
            'research_health' => $research['status'], 'research_overdue' => $research['overdue'],
            'research_due_at' => $research['due_at'],
            'assessment_status' => $r->assessment_status ?? 'not_started', 'finalized_at' => $this->date($r->finalized_at),
            'source_check_progress' => $currentEvidence ? ['checked_pages' => (int) $r->evidence_checked_pages,
                'total_pages' => (int) $r->evidence_total_pages, 'local_items_found' => (int) $r->evidence_local_items,
                'retry_at' => $this->date($r->evidence_retry_at), 'last_activity_at' => $this->date($r->evidence_updated_at)] : null,
            'seo_status' => $r->seo !== null && ($currentGeneration || $r->facts_match) ? 'completed' : 'not_started',
            'seo_completed_at' => $this->date($r->seo_completed_at), 'generation_status' => $generation,
            'draft_status' => $r->draft_id ? 'generated' : 'not_started', 'review_status' => $review,
            'semantic_grounding_status' => $semantic,
            'local_guide_item_count' => $guideCount,
            'draft_word_count' => $r->draft_id ? (int) $r->draft_word_count : null,
            'draft_coverage' => $r->draft_id === null ? 'awaiting_draft' : ($guideCount > 0 ? 'local_guide' : ((int) $r->draft_word_count < 220 ? 'property_summary' : 'property_article')),
            'local_guide_status' => $upgradePending ? ($upgradeWaiting ? 'waiting_for_evidence' : 'upgrade_queued') : ($guideCount > 0 ? 'available' : ($r->local_guide_research_status ?? 'not_requested')),
            'local_guide_upgrade_requested_at' => $this->date($r->local_guide_upgrade_requested_at ?? null),
            'publication_status' => $r->publication_status ?? 'not_published', 'draft_generated_at' => $this->date($r->draft_generated_at),
            'latest_draft_id' => $r->draft_id, 'latest_version' => (int) $r->version_count,
            'draft_property_snapshot_id' => $r->draft_snapshot_id, 'exact_snapshot_match' => $r->id === $r->draft_snapshot_id,
            'property_facts_match' => (bool) $r->facts_match, 'freshness_status' => $freshness,
            'freshness_note' => $r->facts_match ? ($r->id === $r->draft_snapshot_id ? 'Content reflects the current property version.' : 'Content facts are unchanged; the listing has a newer snapshot.') : ($r->draft_id ? 'Property changed after current content was generated.' : 'The current property is awaiting its first draft.'),
            'sla_due_at' => $deadline->toIso8601String(), 'age_seconds' => (int) max(0, $detected->diffInSeconds($now, false)),
            'overdue' => $overdue, 'attention_reason' => $attention,
            'sources_verified' => $currentEvidence && $evidence === 'completed' ? (int) $r->verified_source_count : null,
        ];
    }

    public function detail(string $publicId, ?int $draftId = null): array
    {
        // Older snapshot links continue to resolve the current source identity.
        $identity = DB::table('property_snapshots')->where('public_id', $publicId)->first(['source_system', 'source_property_id']);
        abort_if($identity === null, 404);
        $row = $this->query()->where('source_system', $identity->source_system)->where('source_property_id', $identity->source_property_id)->first();
        abort_if($row === null, 404);
        $item = $this->normalize($row, CarbonImmutable::now('UTC'));
        $versionsQuery = DB::table('content_drafts as d')->join('content_generation_requests as r', 'r.id', '=', 'd.request_id')
            ->where('r.property_source_system', $row->source_system)->where('r.property_source_id', $row->source_property_id);
        $versions = (clone $versionsQuery)->orderByDesc('d.id')->limit(100)->get(['d.id', 'd.property_snapshot_id', 'd.created_at', 'd.title']);
        $item['versions'] = $versions->values()->map(fn ($v, $index) => ['draft_id' => $v->id, 'version' => (int) $row->version_count - $index,
            'property_snapshot_id' => $v->property_snapshot_id, 'generated_at' => $this->date($v->created_at), 'title' => $v->title])->all();
        $item['versions_truncated'] = (int) $row->version_count > 100;
        $draft = (clone $versionsQuery)->where('d.id', $draftId ?? $row->draft_id)->first(['d.id', 'd.request_id', 'd.property_snapshot_id', 'd.review_status', 'd.publication_status', 'd.title', 'd.excerpt', 'd.provider', 'd.model_name', 'd.created_at']);
        abort_if($draftId !== null && $draft === null, 404);
        $item['draft'] = $draft ? ['id' => $draft->id, 'title' => $draft->title, 'excerpt' => $draft->excerpt, 'provider' => $draft->provider, 'model' => $draft->model_name,
            'property_snapshot_id' => $draft->property_snapshot_id, 'is_latest' => $draft->id === $row->draft_id,
            'version' => (clone $versionsQuery)->where('d.id', '<=', $draft->id)->count(),
            'publication_status' => $draft->publication_status,
            'generated_at' => $this->date($draft->created_at), 'sections' => DB::table('content_draft_sections')->where('draft_id', $draft->id)->orderBy('position')->get(['heading', 'paragraphs'])
                ->map(fn ($section) => ['heading' => $section->heading, 'paragraphs' => json_decode($section->paragraphs, true, 32, JSON_THROW_ON_ERROR)])->all()] : null;
        if ($draft !== null) {
            $semantic = DB::table('content_semantic_candidates as c')->join('content_semantic_decisions as s', 's.candidate_id', '=', 'c.id')
                ->join('content_drafts as d', 'd.attempt_id', '=', 'c.attempt_id')->where('d.id', $draft->id)->where('c.purpose', 'generation')->value('s.verdict');
            $item['draft']['semantic_grounding_status'] = $semantic ?? 'legacy_unverified';
            $item['draft']['historical_semantic_verdict'] = DB::table('content_semantic_candidates as c')->join('content_semantic_decisions as s', 's.candidate_id', '=', 'c.id')
                ->where('c.historical_draft_id', $draft->id)->orderByDesc('c.id')->value('s.verdict');
            $decision = DB::table('content_draft_review_events')->where('draft_id', $draft->id)->whereIn('action', ['approved', 'changes_requested'])->orderByDesc('id')->value('action');
            $item['draft']['review_status'] = $decision ?? $draft->review_status;
            $item['draft']['property_facts_match'] = DB::selectOne('SELECT automation_property_facts_hash(?)=automation_property_facts_hash(?) AS matches', [$row->id, $draft->property_snapshot_id])->matches;
        }
        $seo = $draft ? DB::table('content_property_draft_contexts')->where('request_id', $draft->request_id)->value('seo') : $row->seo;
        $item['seo'] = $seo ? json_decode($seo, true, 32, JSON_THROW_ON_ERROR) : null;
        $item['local_guide'] = $draft ? app(LocalGuideDraftSources::class)->forDraft($draft->id)
            : ['status' => 'not_requested', 'verified_count' => 0, 'groups' => [], 'checked_at' => null, 'items' => [], 'paragraph_links' => []];
        $item['public_article'] = $draft ? app(PublicContentArticle::class)->forDraft(ContentDraft::findOrFail($draft->id), $item['local_guide']) : null;
        $images = DB::table('property_snapshots')->where('id', $row->id)->value('images');
        $item['image_url'] = app(PropertyPreviewMedia::class)->hero($images ? json_decode($images, true, 32, JSON_THROW_ON_ERROR) : []);
        $item['sources'] = $draft ? DB::table('content_draft_groundings as g')->join('destination_evidence_claims as c', 'c.id', '=', 'g.evidence_claim_id')
            ->join('destination_source_evidence as s', 's.id', '=', 'c.source_evidence_id')->where('g.draft_id', $draft->id)->where('s.verification_status', 'verified')
            ->distinct()->limit(50)->pluck('s.canonical_url')->map(fn ($url) => ['domain' => parse_url($url, PHP_URL_HOST)])->unique('domain')->values()->all() : [];
        $timeline = [];
        foreach (['property_updated_at' => 'Property updated', 'ai_detected_at' => 'AI detected property', 'research_started_at' => 'Research started',
            'last_research_at' => 'Research check completed', 'finalized_at' => 'Evidence assessment finalized', 'seo_completed_at' => 'SEO context prepared'] as $key => $label) {
            if ($item[$key]) {
                $timeline[] = ['at' => $item[$key], 'label' => $label];
            }
        }
        foreach ($item['versions'] as $v) {
            $timeline[] = ['at' => $v['generated_at'], 'label' => 'Draft V'.$v['version'].' generated'];
        }
        $runs = DB::table('destination_research_runs')->where('destination_id', $row->destination_id)->orderByDesc('id')->limit(25)->get(['status', 'started_at', 'completed_at']);
        foreach ($runs as $run) {
            $timeline[] = ['at' => $this->date($run->started_at), 'label' => 'Destination research started'];
            if ($run->completed_at !== null) {
                $timeline[] = ['at' => $this->date($run->completed_at), 'label' => match ($run->status) {
                    'deferred' => 'Research retry scheduled', 'failed','expired' => 'Research attempt ended without completion',
                    'awaiting_verification' => 'Research discovery ready for source checks',
                    'succeeded_changed' => 'Research completed with changes', 'succeeded_no_change' => 'Research completed without changes', default => 'Research stage finished',
                }];
            }
        }
        $checks = DB::table('destination_evidence_verifications')->where('destination_id', $row->destination_id)->orderByDesc('id')->limit(25)->get(['status', 'updated_at', 'completed_at', 'verified_source_count']);
        foreach ($checks as $check) {
            if ($check->status === 'completed') {
                $timeline[] = ['at' => $this->date($check->completed_at), 'label' => 'Source check completed: '.(int) $check->verified_source_count.' verified sources'];
            } elseif (in_array($check->status, ['retry_wait', 'exhausted'], true)) {
                $timeline[] = ['at' => $this->date($check->updated_at), 'label' => $check->status === 'retry_wait' ? 'Source check retry scheduled' : 'Source checks require operator attention'];
            }
        }
        foreach (DB::table('destination_evidence_recoveries')->where('destination_id', $row->destination_id)->orderByDesc('id')->limit(25)->get(['created_at']) as $recovery) {
            $timeline[] = ['at' => $this->date($recovery->created_at), 'label' => 'Operator authorized fresh destination research'];
        }
        $events = DB::table('content_draft_review_events')->whereIn('draft_id', $versions->pluck('id'))->orderByDesc('id')->limit(100)->get(['action', 'notes', 'created_at']);
        foreach ($events as $event) {
            $timeline[] = ['at' => $this->date($event->created_at), 'label' => match ($event->action) {
                'reviewed' => 'Review opened','approved' => 'Draft approved','changes_requested' => 'Changes requested','regenerate' => 'Regeneration requested'
            }, 'notes' => $event->notes];
        }
        $item['timeline'] = collect($timeline)->sortByDesc('at')->take(100)->values()->all();
        $item['daily'] = app(PropertyDailyActivity::class)->forSnapshot($row->id);
        $item['can_review'] = $row->draft_id !== null && $row->facts_match && $row->property_status === 'listed' && ($draftId === null || $draftId === $row->draft_id);
        $item['can_regenerate'] = $item['can_review'] && ! in_array($item['generation_status'], ['queued', 'pending', 'running', 'retry_wait'], true);
        $item['can_approve'] = $item['can_regenerate'] && ($item['draft']['semantic_grounding_status'] ?? null) === 'passed'
            && empty($item['public_article']['quality_notice']);

        return $item;
    }

    private function date(?string $value): ?string
    {
        return $value === null ? null : CarbonImmutable::parse($value)->utc()->toIso8601String();
    }

    /** Property facts matching a draft never prove that destination research is current. */
    private function researchHealth(object $row, CarbonImmutable $now): array
    {
        $blocked = (in_array($row->research_status, ['failed', 'deferred'], true) && (int) $row->consecutive_unsuccessful_cycles >= 5)
            || $row->evidence_status === 'exhausted' || $row->assessment_status === 'exhausted';
        $successful = in_array($row->research_status, ['succeeded_changed', 'succeeded_no_change'], true);
        $due = $successful ? $row->next_research_at : ($row->evidence_retry_at ?? $row->research_retry_at);
        if ($due === null && ! $successful) {
            $currentEvidence = $row->evidence_run_id !== null && $row->evidence_run_id === $row->current_run_id;
            $activity = array_filter([$row->research_updated_at, $currentEvidence ? $row->evidence_updated_at : null, $row->assessment_updated_at]);
            if ($activity !== []) {
                $due = collect($activity)->map(fn ($date) => CarbonImmutable::parse($date))->sort()->last()->addMinutes(15)->toIso8601String();
            }
        }
        // Allow the bounded dispatcher interval and normal queue startup latency.
        $overdue = $due !== null && $now->greaterThan(CarbonImmutable::parse($due)->addMinutes(10));

        return ['status' => $blocked ? 'needs_attention' : ($overdue ? 'overdue' : ($successful ? 'current' : 'checking')),
            'overdue' => $overdue, 'due_at' => $this->date($due)];
    }

    private function slaDays(): int
    {
        return max(1, min(30, (int) config('content_automation.sla_days', 3)));
    }
}
