<?php

namespace App\Console\Commands;

use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\FinishContentGenerationAttempt;
use App\Domain\ContentGeneration\RequestPlannedContentDraft;
use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\FinishContentOpportunityAttempt;
use App\Domain\ContentOpportunity\RequestArticleEditorialReview;
use App\Domain\SeoContentPlanning\ClaimSeoContentPlan;
use App\Domain\SeoContentPlanning\FinishSeoPlanningAttempt;
use App\Jobs\EvaluateClaimedContentOpportunity;
use App\Jobs\EvaluateClaimedSeoContentPlan;
use App\Jobs\GenerateClaimedContentDraft;
use App\Models\ContentOpportunity;
use App\Models\DestinationResearchFinalization;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;

final class AdvanceContentFinalization extends Command
{
    protected $signature = 'content:advance-finalization {finalization} {--property-snapshot= : Exact current property to bind to article generation} {--request-article : Explicit bounded article intent after a completed general evaluation without an article}';

    protected $description = 'Advance only this finalized research through the normal opportunity, SEO and generation queues';

    public function handle(): int
    {
        $finalization = DestinationResearchFinalization::findOrFail($this->argument('finalization'));
        $propertyId = $this->option('property-snapshot');
        if ($propertyId !== null) {
            $property = PropertySnapshot::whereKey($propertyId)->where('destination_id', $finalization->destination_id)->where('is_current', true)->first();
            if ($property === null) {
                $this->error('The property must be a current snapshot in this exact destination.');

                return self::FAILURE;
            }
            $propertyId = $property->id;
        }
        $evaluation = DB::table('content_opportunity_evaluations')->where('finalization_id', $finalization->id)->whereNull('editorial_request_id')->first();
        $editorialRequestId = null;
        if ($this->option('request-article')) {
            if (! config('content_opportunity.enabled')) {
                return $this->unavailable('Content opportunity is disabled.');
            }
            $evaluation = app(RequestArticleEditorialReview::class)->handle($finalization->id);
            $editorialRequestId = $evaluation->editorial_request_id;
        } else {
            $requested = DB::table('content_opportunity_evaluations')->where('finalization_id', $finalization->id)->whereNotNull('editorial_request_id')->first();
            if ($requested !== null) {
                $evaluation = $requested;
                $editorialRequestId = $requested->editorial_request_id;
            }
        }
        if ($evaluation?->status !== 'completed') {
            if (! config('content_opportunity.enabled')) {
                return $this->unavailable('Content opportunity is disabled.');
            }
            $claim = app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now(), $editorialRequestId);
            if ($claim !== null) {
                if (! $this->enqueue(new EvaluateClaimedContentOpportunity($claim->id, $claim->ownership_token), $claim, 'opportunity')) {
                    return self::FAILURE;
                }
                $this->info('Opportunity evaluation queued: '.$claim->id);
            } else {
                $this->line('Opportunity evaluation is already owned, awaiting backoff, or terminal.');
            }

            return self::SUCCESS;
        }
        $opportunities = ContentOpportunity::where('evaluation_id', $evaluation->id)->where('content_type', 'article')->orderBy('id')->get();
        if ($opportunities->isEmpty()) {
            $this->line('No article opportunity was selected by the classifier. Outcome: '.$evaluation->reason_code);

            return self::SUCCESS;
        }
        foreach ($opportunities as $opportunity) {
            $planId = DB::table('seo_content_plans as s')->join('seo_content_plan_evaluations as e', 'e.id', '=', 's.evaluation_id')
                ->where('s.opportunity_id', $opportunity->id)->whereNull('e.editorial_revision_id')->value('s.id');
            if ($planId === null) {
                if (! config('seo_content_planning.enabled')) {
                    return $this->unavailable('SEO planning is disabled.');
                }
                $claim = app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now());
                if ($claim !== null) {
                    if (! $this->enqueue(new EvaluateClaimedSeoContentPlan($claim->id, $claim->ownership_token), $claim, 'seo')) {
                        return self::FAILURE;
                    }
                    $this->info('SEO evaluation queued: '.$claim->id);
                } else {
                    $this->line('SEO evaluation is already owned, awaiting policy/backoff, or terminal.');
                }

                continue;
            }
            if (! config('content_generation.enabled')) {
                return $this->unavailable('Content generation is disabled.');
            }
            $request = app(RequestPlannedContentDraft::class)->handle($planId, $propertyId);
            $draftId = DB::table('content_drafts')->where('request_id', $request->id)->value('id');
            if ($draftId !== null) {
                $this->info('Persisted draft ready for review: '.$draftId);

                continue;
            }
            $claim = app(ClaimContentGeneration::class)->handle($request->id, CarbonImmutable::now());
            if ($claim !== null) {
                if (! $this->enqueue(new GenerateClaimedContentDraft($claim->id, $claim->ownership_token), $claim, 'generation')) {
                    return self::FAILURE;
                }
                $this->info('Draft generation queued: '.$claim->id);
            } else {
                $this->line('Draft generation is already owned, awaiting backoff, or terminal.');
            }
        }

        return self::SUCCESS;
    }

    private function unavailable(string $message): int
    {
        $this->error($message);

        return self::FAILURE;
    }

    private function enqueue(object $job, object $claim, string $stage): bool
    {
        try {
            Bus::dispatch($job);

            return true;
        } catch (\Throwable) {
            $finish = match ($stage) {
                'opportunity' => FinishContentOpportunityAttempt::class,
                'seo' => FinishSeoPlanningAttempt::class,
                'generation' => FinishContentGenerationAttempt::class,
            };
            app($finish)->fail($claim->id, $claim->ownership_token, CarbonImmutable::now(), 'dispatch_failed');
            $this->error('Queue dispatch failed. Retry accounting was recorded.');

            return false;
        }
    }
}
