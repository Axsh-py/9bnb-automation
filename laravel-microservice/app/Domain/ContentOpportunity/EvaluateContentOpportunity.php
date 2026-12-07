<?php

namespace App\Domain\ContentOpportunity;

use App\Models\ContentInventoryScope;
use App\Models\ContentInventorySnapshot;
use App\Models\ContentOpportunityAttempt;
use App\Models\ContentOpportunityInput;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class EvaluateContentOpportunity
{
    public function __construct(
        private BuildContentOpportunityInput $builder,
        private FinishContentOpportunityAttempt $finish,
        private ClassifyContentOpportunity $classifier,
        private ValidateContentOpportunityResponse $validate,
        private PersistContentOpportunity $persist,
    ) {}

    public function begin(int $evaluationId, string $token, CarbonImmutable $now): ?OwnedContentOpportunity
    {
        return DB::transaction(function () use ($evaluationId, $token, $now) {
            $evaluation = ContentOpportunityOwnership::lockOwned($evaluationId, $token, $now);
            if ($evaluation === null || $evaluation->executing_at !== null) {
                return null;
            }
            if (! ContentOpportunityOwnership::processable($evaluation->finalization_id)) {
                $this->finish->release($evaluation, $now, 'deferred', 'destination_unavailable');

                return null;
            }
            $input = $this->builder->handle($evaluationId, null, $now);
            $snapshot = null;
            if ($input->payload['claims'] !== []) {
                $scope = ContentInventoryScope::where('destination_id', $evaluation->destination_id)->first();
                $snapshot = $scope === null ? null : ContentInventorySnapshot::whereKey($scope->current_snapshot_id)
                    ->where('status', 'complete')->where('synchronized_at', '<=', $now)->where('valid_until', '>', $now)
                    ->whereRaw('(`valid_until` > UTC_TIMESTAMP(6))')->first();
                if ($snapshot === null) {
                    $this->finish->release($evaluation, $now, 'deferred', 'inventory_unavailable');

                    return null;
                }
                $input = $this->builder->handle($evaluationId, $snapshot->id, $now);
            }
            $attempt = ContentOpportunityAttempt::where('evaluation_id', $evaluationId)->where('ownership_token', $token)
                ->where('attempt_number', $evaluation->attempt_count)->where('status', 'running')->lockForUpdate()->firstOrFail();
            $inputToken = (string) Str::uuid();
            $evaluation->update(['executing_at' => $now]);
            $attempt->update(['executing_at' => $now, 'input_token' => $inputToken]);
            $manifest = ContentOpportunityInput::create([
                'attempt_id' => $attempt->id, 'evaluation_id' => $evaluationId, 'input_token' => $inputToken,
                'inventory_snapshot_id' => $snapshot?->id, 'frozen_at' => $now, 'payload' => $input->payload,
            ])->fresh();

            return new OwnedContentOpportunity($evaluationId, $attempt->id, $token, $inputToken, $manifest->input_hash, $input);
        }, 3);
    }

    public function execute(OwnedContentOpportunity $owned): bool
    {
        if (DB::transactionLevel() !== 0) {
            throw new OpportunityUnavailable('classifier_configuration');
        }
        $input = $owned->input;
        $reason = $this->deterministicReason($input);
        $classification = $reason === null ? $this->classifier->handle($input) : null;
        $decisions = $classification === null ? [] : $this->validate->handle(json_encode(['decisions' => $classification->decisions], JSON_THROW_ON_ERROR), $input);

        return $this->persist->handle($owned, $decisions, $classification, $reason, CarbonImmutable::now());
    }

    private function deterministicReason(OpportunityInput $input): ?string
    {
        $payload = $input->payload;
        if ($payload['claims'] === []) {
            return $payload['finalization']['research_scope'] === 'baseline' ? 'baseline_zero_evidence' : 'repeat_only';
        }
        $meaningful = in_array('new_meaningful', array_column($payload['claims'], 'classification'), true);
        $baseline = $payload['finalization']['research_scope'] === 'baseline';
        if (! $meaningful && ! $baseline && ! array_filter($payload['candidates'], fn ($c) => $c['content_type'] !== 'article')) {
            return 'insufficient_content_value';
        }
        if ($baseline && $payload['candidates'] === [] && ! array_diff(['destination_guide', 'destination_page', 'article'], $payload['policy']['create_blocked_types'])) {
            return 'duplicate_pending_opportunity';
        }

        return null;
    }
}
