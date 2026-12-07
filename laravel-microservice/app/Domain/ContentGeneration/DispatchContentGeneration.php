<?php

namespace App\Domain\ContentGeneration;

use App\Jobs\GenerateClaimedContentDraft;
use Carbon\CarbonImmutable;
use Illuminate\Database\Query\Builder;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Throwable;

final class DispatchContentGeneration
{
    public function __construct(private ClaimContentGeneration $claim, private FinishContentGenerationAttempt $finish) {}

    public function handle(CarbonImmutable $now): int
    {
        if (! config('content_generation.enabled') || ! Schema::hasTable('content_generation_requests')) {
            return 0;
        }

        $policyId = DB::table('content_generation_policy_state')->value('policy_id');
        if (! is_int($policyId) && ! ctype_digit((string) $policyId)) {
            return 0;
        }

        $policy = DB::table('content_generation_policies')->where('id', $policyId)->value('policy');
        $policy = is_string($policy) ? json_decode($policy, true, 32, JSON_THROW_ON_ERROR) : $policy;
        $locale = is_array($policy) ? ($policy['create_locale'] ?? null) : null;
        if (! is_array($policy) || ($policy['enabled'] ?? false) !== true || ! is_string($locale) || trim($locale) === '') {
            return 0;
        }

        $scope = strtolower(trim((string) config('content_generation.scope', 'pilot')));
        if (! in_array($scope, ['pilot', 'full'], true)) {
            return 0;
        }

        $pilot = $this->pilotTargets();
        if ($scope === 'pilot' && ! $pilot['has_target']) {
            return 0;
        }

        if ($scope === 'pilot') {
            $this->seedPilotRequests($locale, $pilot);
        } else {
            app(LocalGuideUpgrades::class)->dispatch($now);
            $this->seedAllPropertyRequests($locale);
            $this->seedAllOpportunityRequests($locale);
        }

        $limit = max(1, min(25, (int) config('content_generation.policy.dispatch_limit', 20)));
        $query = DB::table('content_generation_requests as r')
            ->leftJoin('content_generation_evaluations as e', 'e.request_id', '=', 'r.id')
            ->where(function ($q) use ($now) {
                $q->whereNull('e.id')->orWhere('e.status', 'pending')
                    ->orWhere(fn ($x) => $x->where('e.status', 'retry_wait')->where('e.retry_at', '<=', $now))
                    ->orWhere(fn ($x) => $x->where('e.status', 'running')->where('e.lease_expires_at', '<=', $now));
            });

        if ($scope === 'pilot') {
            $this->applyPilotScope($query, $pilot);
        } else {
            $query->where(function ($eligible) {
                $eligible->whereExists(fn ($q) => $q->selectRaw('1')->from('content_property_draft_contexts as automatic')->whereColumn('automatic.request_id', 'r.id'))
                    ->orWhere('r.request_kind', 'opportunity');
                if (app(DailyPropertyArticles::class)->enabled()) {
                    $eligible->orWhere('r.request_kind', 'property_topic');
                }
            });
        }

        // One evaluation runs per destination at a time, so requests for a busy destination are skipped here
        // instead of filling the batch, and each batch takes at most one request per destination.
        $query->whereNotExists(fn ($busy) => $busy->selectRaw('1')->from('content_generation_evaluations as live')
            ->whereColumn('live.destination_id', 'r.destination_id')->whereColumn('live.request_id', '<>', 'r.id')
            ->where('live.status', 'running')->where('live.lease_expires_at', '>', $now));
        $ids = $query->orderBy('r.created_at')->orderBy('r.id')->limit($limit * 4)->get(['r.id', 'r.destination_id'])
            ->unique('destination_id')->take($limit)->pluck('id');

        $count = 0;
        foreach ($ids as $id) {
            $evaluation = $this->claim->handle((int) $id, $now);
            if ($evaluation === null) {
                continue;
            }
            try {
                Bus::dispatch(new GenerateClaimedContentDraft($evaluation->id, $evaluation->ownership_token));
                $count++;
            } catch (Throwable) {
                $this->finish->fail($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now(), 'dispatch_failed');
            }
        }

        return $count;
    }

    /**
     * @return array{property_source_system:?string,property_source_id:?string,opportunity_id:?int,has_target:bool}
     */
    private function pilotTargets(): array
    {
        $sourceSystem = trim((string) config('content_generation.pilot.property_source_system', ''));
        $sourceId = trim((string) config('content_generation.pilot.property_source_id', ''));
        $rawOpportunityId = config('content_generation.pilot.opportunity_id');
        $opportunityId = null;

        if (is_int($rawOpportunityId) && $rawOpportunityId > 0) {
            $opportunityId = $rawOpportunityId;
        } elseif (is_string($rawOpportunityId) && ctype_digit($rawOpportunityId) && (int) $rawOpportunityId > 0) {
            $opportunityId = (int) $rawOpportunityId;
        }

        $hasPropertyTarget = $sourceSystem !== '' && $sourceId !== '';

        return [
            'property_source_system' => $hasPropertyTarget ? $sourceSystem : null,
            'property_source_id' => $hasPropertyTarget ? $sourceId : null,
            'opportunity_id' => $opportunityId,
            'has_target' => $hasPropertyTarget || $opportunityId !== null,
        ];
    }

    /** @param array{property_source_system:?string,property_source_id:?string,opportunity_id:?int,has_target:bool} $pilot */
    private function seedPilotRequests(string $locale, array $pilot): void
    {
        if ($pilot['opportunity_id'] === null && $pilot['property_source_system'] !== null && $pilot['property_source_id'] !== null) {
            $this->seedPropertyRequest($locale, $pilot['property_source_system'], $pilot['property_source_id']);
        }

        if ($pilot['opportunity_id'] !== null) {
            $propertyId = null;
            if ($pilot['property_source_system'] !== null) {
                $propertyId = DB::table('property_snapshots')->where('source_system', $pilot['property_source_system'])
                    ->where('source_property_id', $pilot['property_source_id'])->where('is_current', true)->value('id');
                if ($propertyId === null) {
                    return;
                }
            }
            $this->seedOpportunityRequest($pilot['opportunity_id'], $propertyId);
        }
    }

    /** @param array{property_source_system:?string,property_source_id:?string,opportunity_id:?int,has_target:bool} $pilot */
    private function applyPilotScope(Builder $query, array $pilot): void
    {
        $query->where(function (Builder $scope) use ($pilot) {
            $hasBranch = false;

            if ($pilot['opportunity_id'] === null && $pilot['property_source_system'] !== null && $pilot['property_source_id'] !== null) {
                $property = function (Builder $q) use ($pilot) {
                    $q->where('r.request_kind', 'property')
                        ->where('r.property_source_system', $pilot['property_source_system'])
                        ->where('r.property_source_id', $pilot['property_source_id'])
                        ->whereIn('r.property_snapshot_id', function (Builder $snapshots) use ($pilot) {
                            $snapshots->select('id')->from('property_snapshots')
                                ->where('source_system', $pilot['property_source_system'])
                                ->where('source_property_id', $pilot['property_source_id'])
                                ->where('is_current', true);
                        });
                };
                $scope->where($property);
                $hasBranch = true;
            }

            if ($pilot['opportunity_id'] !== null) {
                $opportunity = fn (Builder $q) => $q->where('r.request_kind', 'opportunity')
                    ->where('r.opportunity_id', $pilot['opportunity_id']);
                $hasBranch ? $scope->orWhere($opportunity) : $scope->where($opportunity);
            }
        });
    }

    private function seedPropertyRequest(string $locale, string $sourceSystem, string $sourceId): void
    {
        DB::transaction(function () use ($locale, $sourceSystem, $sourceId) {
            $property = DB::table('property_snapshots as p')->where('p.is_current', true)
                ->whereNotNull('p.destination_id')->where('p.source_system', $sourceSystem)->where('p.source_property_id', $sourceId)
                ->whereNotExists(fn ($q) => $q->selectRaw('1')->from('content_drafts as d')
                    ->join('content_generation_requests as r', 'r.id', '=', 'd.request_id')
                    ->where('r.request_kind', 'property')->whereColumn('r.property_source_system', 'p.source_system')->whereColumn('r.property_source_id', 'p.source_property_id'))
                ->whereNotExists(fn ($q) => $q->selectRaw('1')->from('content_generation_requests as r')->whereColumn('r.property_snapshot_id', 'p.id'))
                ->lockForUpdate()->first();
            if ($property !== null) {
                DB::table('content_generation_requests')->insertOrIgnore([
                    'request_kind' => 'property', 'destination_id' => $property->destination_id, 'property_snapshot_id' => $property->id,
                    'property_source_system' => $property->source_system, 'property_source_id' => $property->source_property_id,
                    'locale' => $locale, 'action' => 'create', 'content_type' => 'article', 'generation_mode' => 'full_draft',
                ]);
            }
        });
    }

    private function seedOpportunityRequest(int $opportunityId, ?int $propertySnapshotId = null): void
    {
        $planId = DB::table('seo_content_plans as s')->join('seo_content_plan_evaluations as e', 'e.id', '=', 's.evaluation_id')
            ->where('s.opportunity_id', $opportunityId)->whereNull('e.editorial_revision_id')->value('s.id');
        if ($planId !== null) {
            app(RequestPlannedContentDraft::class)->handle($planId, $propertySnapshotId);
        }
    }

    private function seedAllPropertyRequests(string $locale): void
    {
        $automatic = app(RequestAutomaticPropertyDraft::class);
        $limit = max(1, min(25, (int) config('content_generation.policy.dispatch_limit', 20)));
        foreach ($automatic->candidates()->orderBy('p.id')->limit($limit)->pluck('p.id') as $id) {
            $automatic->handle($id, $locale, CarbonImmutable::now());
        }
    }

    private function seedAllOpportunityRequests(string $fallbackLocale): void
    {
        $ids = DB::table('seo_content_plans as s')->whereNotExists(fn ($q) => $q->selectRaw('1')
            ->from('content_generation_requests as r')->whereColumn('r.opportunity_id', 's.opportunity_id'))
            ->join('seo_content_plan_evaluations as e', 'e.id', '=', 's.evaluation_id')
            ->join('seo_content_planning_policies as policy', 'policy.id', '=', 's.policy_id')
            ->where('policy.payload->version', 'seo-planning-v2')
            ->where('e.status', 'completed')->whereNull('e.editorial_revision_id')
            ->orderBy('s.id')->limit(25)->pluck('s.id');
        foreach ($ids as $id) {
            app(RequestPlannedContentDraft::class)->handle($id);
        }
    }
}
