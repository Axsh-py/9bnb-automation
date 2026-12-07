<?php

namespace App\Domain\ContentGeneration;

use App\Domain\ContentAutomation\PropertyContentStatus;
use App\Domain\ContentAutomation\ReviewPropertyDraft;
use Carbon\CarbonImmutable;
use Illuminate\Database\Query\Builder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;
use InvalidArgumentException;

final class LocalGuideUpgrades
{
    public function candidates(int $limit = 100): array
    {
        $policy = $this->activePolicy();
        if ($policy === null) {
            return [];
        }

        return $this->candidateQuery($policy)->orderBy('status_rows.id')->limit(max(1, min(100, $limit)))
            ->get(['status_rows.id', 'status_rows.title', 'status_rows.destination_id', 'status_rows.draft_id'])->all();
    }

    private function candidateQuery(int $policy): Builder
    {
        return app(PropertyContentStatus::class)->query()->where('property_status', 'listed')->where('facts_match', true)
            ->whereExists(fn ($q) => $q->selectRaw('1')->from('destinations as active_destination')->whereColumn('active_destination.id', 'status_rows.destination_id')->where('active_destination.status', 'active'))
            ->whereNotNull('draft_id')->where('publication_status', 'not_published')
            ->whereNotExists(fn ($q) => $q->selectRaw('1')->from('content_local_guide_upgrades as upgrade')
                ->whereColumn('upgrade.property_snapshot_id', 'status_rows.id')->where('upgrade.policy_id', $policy))
            ->whereNotExists(fn ($q) => $q->selectRaw('1')->from('content_drafts as current_draft')
                ->join('content_generation_inputs as input', 'input.attempt_id', '=', 'current_draft.attempt_id')
                ->whereColumn('current_draft.id', 'status_rows.draft_id')->whereRaw('(COALESCE(JSON_LENGTH(app_json_get(app_json_get(`input`.`payload`, \'local_guide\'), \'items\')), 0) > 0)'));
    }

    public function status(int $limit = 100): array
    {
        if (! Schema::hasTable('content_local_guide_upgrades')) {
            return [];
        }

        return DB::table('content_local_guide_upgrades as u')->join('property_snapshots as p', 'p.id', '=', 'u.property_snapshot_id')
            ->leftJoin('content_local_guide_upgrade_results as outcome', 'outcome.upgrade_id', '=', 'u.id')
            ->leftJoin('content_generation_evaluations as evaluation', 'evaluation.request_id', '=', 'outcome.request_id')
            ->leftJoin('content_drafts as draft', 'draft.request_id', '=', 'outcome.request_id')
            ->leftJoin('content_generation_inputs as input', 'input.attempt_id', '=', 'draft.attempt_id')
            ->orderByDesc('u.id')->limit(max(1, min(100, $limit)))
            ->get(['u.id', 'p.title', 'u.property_snapshot_id', 'u.parent_draft_id', 'u.requested_at', 'u.fallback_after as evidence_wait_notice_at',
                'outcome.status as outcome', 'outcome.request_id', 'evaluation.status as generation_status', 'evaluation.failure_count', 'evaluation.retry_at', 'evaluation.reason_code',
                'draft.id as draft_id', 'draft.word_count', 'draft.publication_status',
                DB::raw('COALESCE(JSON_LENGTH(app_json_get(app_json_get(`input`.`payload`, \'local_guide\'), \'items\')), 0) AS `local_items`')])->all();
    }

    public function plan(int $snapshotId, string $operator, CarbonImmutable $now): ?int
    {
        if (trim($operator) === '' || mb_strlen($operator) > 100) {
            throw new InvalidArgumentException('Provide an operator label of 1–100 characters.');
        }

        return DB::transaction(function () use ($snapshotId, $operator, $now) {
            $policy = $this->activePolicy();
            if ($policy === null) {
                return null;
            }
            $property = DB::table('property_snapshots')->where('id', $snapshotId)->first();
            if ($property === null) {
                return null;
            }
            DB::table('destinations')->where('id', $property->destination_id)->lockForUpdate()->first();
            $existing = DB::table('content_local_guide_upgrades')->where('property_snapshot_id', $snapshotId)->where('policy_id', $policy)->value('id');
            if ($existing !== null) {
                return $existing;
            }
            $candidate = $this->candidateQuery($policy)->where('status_rows.id', $snapshotId)
                ->first(['status_rows.id', 'status_rows.destination_id', 'status_rows.draft_id']);
            if ($candidate === null) {
                return null;
            }

            return DB::table('content_local_guide_upgrades')->insertGetId([
                'property_snapshot_id' => $snapshotId, 'destination_id' => $candidate->destination_id,
                'parent_draft_id' => $candidate->draft_id, 'policy_id' => $policy, 'idempotency_key' => (string) Str::uuid(),
                'requested_by' => $operator, 'requested_at' => $now, 'fallback_after' => $now->addMinutes(45),
            ]);
        }, 3);
    }

    public function dispatch(CarbonImmutable $now, int $limit = 20): int
    {
        if (! config('content_generation.enabled') || config('content_generation.scope') !== 'full' || $this->activePolicy() === null) {
            return 0;
        }
        if (config('local_guide.upgrade_existing')) {
            foreach ($this->candidates(max(1, min(25, $limit))) as $candidate) {
                $this->plan($candidate->id, 'automation:local-guide-upgrade', $now);
            }
        }
        $ids = DB::table('content_local_guide_upgrades as u')->where('policy_id', $this->activePolicy())
            ->join('property_snapshots as property', 'property.id', '=', 'u.property_snapshot_id')
            ->join('destinations as destination', 'destination.id', '=', 'u.destination_id')
            ->whereNotExists(fn ($q) => $q->selectRaw('1')->from('content_local_guide_upgrade_results as result')->whereColumn('result.upgrade_id', 'u.id'))
            ->whereRaw('(((((((NOT `property`.`is_current`) OR (`property`.`property_status` <> \'listed\')) OR (`destination`.`status` <> \'active\')) OR (JSON_LENGTH(`local_guide_catalogue`(`property`.`id`, ?)) > 0)) OR EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `latest` JOIN `content_generation_inputs` AS `input` ON (`input`.`attempt_id` = `latest`.`attempt_id`) WHERE ((`latest`.`id` = (SELECT MAX(`cd`.`id`) AS `value` FROM `content_drafts` AS `cd` JOIN `content_generation_requests` AS `cr` ON (`cr`.`id` = `cd`.`request_id`) WHERE ((`cr`.`property_source_system` = `property`.`source_system`) AND (`cr`.`property_source_id` = `property`.`source_property_id`)))) AND (((`latest`.`publication_status` <> \'not_published\') OR (COALESCE(JSON_LENGTH(app_json_get(app_json_get(`input`.`payload`, \'local_guide\'), \'items\')), 0) > 0))))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_requests` AS `active_request` LEFT JOIN `content_generation_evaluations` AS `evaluation` ON (`evaluation`.`request_id` = `active_request`.`id`) WHERE ((((`active_request`.`property_source_system` = `property`.`source_system`) AND (`active_request`.`property_source_id` = `property`.`source_property_id`)) AND (`active_request`.`id` > COALESCE((SELECT MAX(`cd`.`request_id`) AS `value` FROM `content_drafts` AS `cd` JOIN `content_generation_requests` AS `cr` ON (`cr`.`id` = `cd`.`request_id`) WHERE ((`cr`.`property_source_system` = `property`.`source_system`) AND (`cr`.`property_source_id` = `property`.`source_property_id`))), 0))) AND (((`evaluation`.`id` IS NULL) OR (`evaluation`.`status` IN (\'pending\', \'running\', \'retry_wait\'))))))))', [$now])
            ->orderBy('u.id')->limit(max(1, min(25, $limit)))->pluck('u.id');
        $count = 0;
        foreach ($ids as $id) {
            $count += (int) $this->advance($id, $now);
        }

        return $count;
    }

    private function advance(int $id, CarbonImmutable $now): bool
    {
        return DB::transaction(function () use ($id, $now) {
            $identity = DB::table('content_local_guide_upgrades')->where('id', $id)->sole();
            DB::table('destinations')->where('id', $identity->destination_id)->lockForUpdate()->sole();
            $upgrade = DB::table('content_local_guide_upgrades')->where('id', $id)->lockForUpdate()->sole();
            if (DB::table('content_local_guide_upgrade_results')->where('upgrade_id', $id)->exists()) {
                return false;
            }
            $property = DB::table('property_snapshots')->where('id', $upgrade->property_snapshot_id)->sharedLock()->sole();
            if (! $property->is_current || $property->property_status !== 'listed'
                || ! DB::table('destinations')->where('id', $property->destination_id)->where('status', 'active')->exists()) {
                $this->finish($id, 'superseded', $now);

                return false;
            }
            $latest = DB::table('content_drafts as d')->join('content_generation_requests as r', 'r.id', '=', 'd.request_id')
                ->where('r.property_source_system', $property->source_system)->where('r.property_source_id', $property->source_property_id)
                ->orderByDesc('d.id')->first(['d.id', 'd.request_id', 'd.attempt_id', 'd.publication_status']);
            if ($latest === null || $latest->publication_status !== 'not_published') {
                $this->finish($id, 'superseded', $now);

                return false;
            }
            $hasGuide = DB::table('content_generation_inputs')->where('attempt_id', $latest->attempt_id)
                ->whereRaw('(COALESCE(JSON_LENGTH(app_json_get(app_json_get(`payload`, \'local_guide\'), \'items\')), 0) > 0)')->exists();
            if ($hasGuide) {
                $this->finish($id, 'already_enriched', $now);

                return false;
            }
            $processing = DB::table('content_generation_requests as r')->leftJoin('content_generation_evaluations as e', 'e.request_id', '=', 'r.id')
                ->where('r.property_source_system', $property->source_system)->where('r.property_source_id', $property->source_property_id)
                ->where('r.id', '>', $latest->request_id)->where(fn ($q) => $q->whereNull('e.id')->orWhereIn('e.status', ['pending', 'running', 'retry_wait']))->exists();
            $ready = DB::selectOne('SELECT (JSON_LENGTH(`local_guide_catalogue`(?, ?)) > 0) AS `ready`', [$property->id, $now])->ready;
            // An upgrade already has a usable previous article. Never spend a generation attempt on another property-only fallback.
            if ($processing || ! $ready) {
                return false;
            }
            if ($this->activePolicy() !== $upgrade->policy_id) {
                return false;
            }
            $grant = (string) Str::uuid();
            DB::table('content_studio_access_grants')->insert(['id' => $grant, 'reviewer' => $upgrade->requested_by, 'can_review' => true,
                'created_at' => $now, 'expires_at' => $now->addHour()]);
            $event = app(ReviewPropertyDraft::class)->handle($latest->id, $grant, 'regenerate',
                'Authorized local-guide upgrade. Preserve recorded property facts and all previous versions. Use the fresh verified local catalogue for useful dining, attractions, food and optional planning. Use only exact supported details, names and topic headings. Combine property details concisely without repetition. Keep the length evidence-dependent and omit unsupported sections. Keep the new draft unpublished.',
                $upgrade->idempotency_key);
            DB::table('content_studio_access_grants')->where('id', $grant)->update(['revoked_at' => CarbonImmutable::now()]);
            $request = DB::table('content_generation_requests')->where('property_review_event_id', $event->id)->value('id');
            $this->finish($id, 'requested', CarbonImmutable::now(), $request);

            return true;
        }, 3);
    }

    private function finish(int $id, string $status, CarbonImmutable $now, ?int $request = null): void
    {
        DB::table('content_local_guide_upgrade_results')->insert(['upgrade_id' => $id, 'status' => $status, 'request_id' => $request, 'completed_at' => $now]);
    }

    private function activePolicy(): ?int
    {
        if (! config('local_guide.enabled') || ! Schema::hasTable('content_local_guide_upgrades')) {
            return null;
        }

        return DB::table('content_generation_policy_state as s')->join('content_generation_policies as p', 'p.id', '=', 's.policy_id')
            ->whereIn('p.version', LocalGuidePolicy::supportedVersions())->value('p.id');
    }
}
