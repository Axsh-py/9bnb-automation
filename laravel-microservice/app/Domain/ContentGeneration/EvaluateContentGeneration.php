<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentGenerationAttempt;
use App\Models\ContentGenerationEvaluation;
use App\Models\ContentGenerationInput;
use App\Models\ContentGenerationRequest;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class EvaluateContentGeneration
{
    public function __construct(
        private BuildContentGenerationInput $builder,
        private ComposeContentDraft $composer,
        private PersistContentDraft $persist,
        private FinishContentGenerationAttempt $finish,
        private VerifyContentGrounding $grounding,
    ) {}

    public function begin(int $evaluationId, string $token, CarbonImmutable $now): ?OwnedContentGeneration
    {
        return DB::transaction(function () use ($evaluationId, $token, $now) {
            $evaluation = ContentGenerationOwnership::lockOwned($evaluationId, $token, $now);
            if ($evaluation === null || $evaluation->executing_at !== null) {
                return null;
            }
            $attempt = ContentGenerationAttempt::where('evaluation_id', $evaluationId)->where('attempt_number', $evaluation->attempt_count)->where('status', 'running')->lockForUpdate()->sole();
            $policyId = DB::table('content_generation_policy_state')->value('policy_id');
            if (! config('content_generation.enabled') || $policyId === null) {
                $this->finish->fail($evaluationId, $token, $now, 'policy_unavailable', 86400);

                return null;
            }
            $request = ContentGenerationRequest::findOrFail($evaluation->request_id);
            if ($request->request_kind === 'property_topic' && ! app(DailyPropertyArticles::class)->enabled()) {
                $this->finish->fail($evaluationId, $token, $now, 'feature_disabled', 86400);

                return null;
            }
            if (! $this->sourceCurrent($request)) {
                $this->finish->fail($evaluationId, $token, $now, 'source_changed');

                return null;
            }
            $input = $this->builder->handle($request->id, (int) $policyId, $now);
            $inputToken = (string) Str::uuid();
            $evaluation->update(['executing_at' => $now]);
            $attempt->update(['executing_at' => $now, 'input_token' => $inputToken]);
            $manifest = ContentGenerationInput::create(['attempt_id' => $attempt->id, 'evaluation_id' => $evaluationId, 'request_id' => $request->id, 'input_token' => $inputToken, 'policy_id' => (int) $policyId,
                'property_snapshot_id' => $request->property_snapshot_id, 'opportunity_id' => $request->opportunity_id, 'frozen_at' => $now, 'payload' => $input->payload])->fresh();

            // PostgreSQL jsonb canonicalizes object order and numeric types. Execute
            // the exact persisted representation, so strict replay fencing is valid.
            return new OwnedContentGeneration($evaluationId, $attempt->id, $token, $inputToken, $manifest->input_hash, new GenerationInput($manifest->payload));
        }, 3);
    }

    public function execute(OwnedContentGeneration $owned): bool
    {
        if (DB::transactionLevel() !== 0) {
            throw new ContentGenerationUnavailable('generator_configuration');
        }
        $manifest = ContentGenerationInput::where('attempt_id', $owned->attemptId)->where('evaluation_id', $owned->evaluationId)->where('input_token', $owned->inputToken)->where('input_hash', $owned->inputHash)->first();
        if ($manifest === null || $manifest->payload !== $owned->input->payload) {
            throw new ContentGenerationUnavailable('generator_configuration');
        }
        if (! ContentGenerationEvaluation::whereKey($owned->evaluationId)->where('status', 'running')->where('ownership_token', $owned->ownershipToken)->whereRaw('(`lease_expires_at` > UTC_TIMESTAMP(6))')->exists()) {
            return false;
        }
        $request = ContentGenerationRequest::findOrFail($manifest->request_id);
        if ($request->request_kind === 'property_topic' && ! app(DailyPropertyArticles::class)->enabled()) {
            $this->finish->fail($owned->evaluationId, $owned->ownershipToken, CarbonImmutable::now(), 'feature_disabled', 86400);

            return false;
        }
        if (! $this->sourceCurrent($request)) {
            $this->finish->fail($owned->evaluationId, $owned->ownershipToken, CarbonImmutable::now(), 'source_changed');

            return false;
        }
        $currentPolicy = DB::table('content_generation_policy_state')->value('policy_id');
        if (! config('content_generation.enabled') || (int) $currentPolicy !== $manifest->policy_id) {
            $this->finish->fail($owned->evaluationId, $owned->ownershipToken, CarbonImmutable::now(), 'policy_changed');

            return false;
        }
        $response = $this->composer->handle($owned->input);
        $this->grounding->generation($owned, $response);

        return $this->persist->handle($owned, $response, CarbonImmutable::now());
    }

    private function sourceCurrent(ContentGenerationRequest $request): bool
    {
        return ContentGenerationSource::current($request);
    }
}
