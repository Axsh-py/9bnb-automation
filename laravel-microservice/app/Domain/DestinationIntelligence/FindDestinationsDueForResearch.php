<?php

namespace App\Domain\DestinationIntelligence;

use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\Schema;

final class FindDestinationsDueForResearch
{
    public function query(CarbonImmutable $now): Builder
    {
        return DestinationResearchState::query()
            ->whereHas('destination', fn (Builder $q) => $q->where('status', 'active')->where('country_code', 'MX'))
            ->whereNotExists(fn ($q) => $q->selectRaw('1')->from('destination_research_discoveries')
                ->whereColumn('destination_research_discoveries.destination_id', 'destination_research_states.destination_id')
                ->where('verification_pending', true))
            ->where(function (Builder $q) use ($now) {
                $q->where(function (Builder $q) use ($now) {
                    $q->where('status', 'pending')->whereNull('initial_researched_at')
                        ->where(fn (Builder $q) => $q->whereNull('next_research_at')->orWhere('next_research_at', '<=', $now));
                })->orWhere(function (Builder $q) use ($now) {
                    $q->whereIn('status', ['succeeded_changed', 'succeeded_no_change'])
                        ->whereNotNull('initial_researched_at')->where(function (Builder $due) use ($now) {
                            $due->where('next_research_at', '<=', $now);
                            if (config('local_guide.enabled')) {
                                $due->orWhereExists(fn ($demand) => $demand->selectRaw('1')->from('content_local_research_demands as demand')
                                    ->whereColumn('demand.destination_id', 'destination_research_states.destination_id')
                                    ->whereColumn('demand.requested_at', '>', 'destination_research_states.last_researched_at'));
                                if (Schema::hasTable('content_local_guide_upgrades')) {
                                    $due->orWhereExists(fn ($upgrade) => $upgrade->selectRaw('1')->from('content_local_guide_upgrades as upgrade')
                                        ->join('content_generation_policy_state as policy', 'policy.policy_id', '=', 'upgrade.policy_id')
                                        ->join('property_snapshots as property', 'property.id', '=', 'upgrade.property_snapshot_id')
                                        ->where('property.is_current', true)->where('property.property_status', 'listed')
                                        ->whereRaw('(JSON_LENGTH(`local_guide_catalogue`(`property`.`id`, ?)) = 0)', [$now])
                                        ->whereColumn('upgrade.destination_id', 'destination_research_states.destination_id')
                                        ->whereColumn('upgrade.requested_at', '>', 'destination_research_states.last_researched_at')
                                        ->whereNotExists(fn ($result) => $result->selectRaw('1')->from('content_local_guide_upgrade_results as result')->whereColumn('result.upgrade_id', 'upgrade.id')));
                                }
                            }
                        });
                })->orWhere(function (Builder $q) use ($now) {
                    $q->whereIn('status', ['failed', 'deferred'])->where('retry_at', '<=', $now)
                        ->where('consecutive_unsuccessful_cycles', '<', ScheduleDestinationResearchRetry::MAX_UNSUCCESSFUL_CYCLES);
                })->orWhere(function (Builder $q) use ($now) {
                    $q->where('status', 'running')->where(fn (Builder $q) => $q->where('lease_expires_at', '<=', $now)->orWhereNull('lease_expires_at'));
                });
            });
    }

    public function handle(CarbonImmutable $now, int $limit = 100): Collection
    {
        return $this->query($now)
            ->orderByRaw("CASE WHEN status = 'running' THEN lease_expires_at WHEN status IN ('failed', 'deferred') THEN retry_at ELSE COALESCE(next_research_at, created_at) END ASC")
            ->orderBy('id')->limit(max(1, min(100, $limit)))->pluck('id');
    }
}
