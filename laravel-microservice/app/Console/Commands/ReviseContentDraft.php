<?php

namespace App\Console\Commands;

use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\FinishContentGenerationAttempt;
use App\Domain\ContentGeneration\RequestEditorialRevision;
use App\Domain\ContentGeneration\RequestPlannedContentDraft;
use App\Domain\SeoContentPlanning\ClaimSeoContentPlan;
use App\Domain\SeoContentPlanning\FinishSeoPlanningAttempt;
use App\Domain\SeoContentPlanning\RequestSeoEditorialCorrection;
use App\Jobs\EvaluateClaimedSeoContentPlan;
use App\Jobs\GenerateClaimedContentDraft;
use App\Models\ContentDraft;
use Carbon\CarbonImmutable;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;

final class ReviseContentDraft extends Command
{
    protected $signature = 'content:revise-draft {draft : Parent draft to preserve} {--reason=editorial_quality}';

    protected $description = 'Advance an explicit editorial revision through the existing SEO and generation queues';

    public function handle(): int
    {
        if (! config('seo_content_planning.enabled') || ! config('content_generation.enabled')) {
            $this->error('SEO planning and content generation must be enabled.');

            return self::FAILURE;
        }
        $parent = ContentDraft::findOrFail($this->argument('draft'));
        $revision = app(RequestEditorialRevision::class)->handle($parent->id, $this->option('reason'));
        app(RequestSeoEditorialCorrection::class)->handle($revision->id);
        $evaluation = DB::table('seo_content_plan_evaluations')->where('editorial_revision_id', $revision->id)->orderByDesc('id')->first();
        $plan = $evaluation === null ? null : DB::table('seo_content_plans')->where('evaluation_id', $evaluation->id)->first();
        if ($plan === null) {
            $claim = app(ClaimSeoContentPlan::class)->handle($parent->opportunity_id, CarbonImmutable::now(), $revision->id);
            if ($claim !== null) {
                return $this->enqueue(new EvaluateClaimedSeoContentPlan($claim->id, $claim->ownership_token), $claim, FinishSeoPlanningAttempt::class, 'SEO');
            }
            $this->line('Revision SEO is owned, awaiting backoff/policy, or terminal; no retry budget was reset.');

            return self::SUCCESS;
        }
        $context = DB::table('content_generation_contexts')->where('request_id', $parent->request_id)->sole();
        $request = app(RequestPlannedContentDraft::class)->handle($plan->id, $context->property_snapshot_id, $revision->id);
        $draft = ContentDraft::where('request_id', $request->id)->first();
        if ($draft !== null) {
            $this->info('Persisted revision ready for review: '.$draft->id.' (parent '.$parent->id.')');

            return self::SUCCESS;
        }
        $claim = app(ClaimContentGeneration::class)->handle($request->id, CarbonImmutable::now());
        if ($claim !== null) {
            return $this->enqueue(new GenerateClaimedContentDraft($claim->id, $claim->ownership_token), $claim, FinishContentGenerationAttempt::class, 'Draft');
        }
        $this->line('Revision generation is owned, awaiting backoff, or terminal; no retry budget was reset.');

        return self::SUCCESS;
    }

    private function enqueue(object $job, object $claim, string $finish, string $stage): int
    {
        try {
            Bus::dispatch($job);
            $this->info($stage.' revision queued: '.$claim->id);

            return self::SUCCESS;
        } catch (\Throwable) {
            app($finish)->fail($claim->id, $claim->ownership_token, CarbonImmutable::now(), 'dispatch_failed');
            $this->error('Queue dispatch failed. Retry accounting was recorded.');

            return self::FAILURE;
        }
    }
}
