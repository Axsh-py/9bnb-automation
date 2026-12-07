<?php

namespace App\Domain\ContentOpportunity;

use App\Models\ContentInventoryScope;
use App\Models\ContentInventorySnapshot;
use App\Models\ContentOpportunity;
use App\Models\ContentOpportunityAttempt;
use App\Models\ContentOpportunityInput;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class PersistContentOpportunity
{
    public function __construct(private BuildContentOpportunityInput $builder, private FinishContentOpportunityAttempt $finish) {}

    public function handle(OwnedContentOpportunity $owned, array $decisions, ?OpportunityClassification $classification, ?string $deterministicReason, CarbonImmutable $now): bool
    {
        return DB::transaction(function () use ($owned, $decisions, $classification, $deterministicReason, $now) {
            $evaluation = ContentOpportunityOwnership::lockOwned($owned->evaluationId, $owned->ownershipToken, $now);
            if ($evaluation === null) {
                return false;
            }
            $attempt = ContentOpportunityAttempt::whereKey($owned->attemptId)->where('evaluation_id', $evaluation->id)
                ->where('attempt_number', $evaluation->attempt_count)->where('ownership_token', $owned->ownershipToken)
                ->where('input_token', $owned->inputToken)->where('status', 'running')->whereNotNull('executing_at')->lockForUpdate()->first();
            $manifest = ContentOpportunityInput::where('attempt_id', $owned->attemptId)->where('evaluation_id', $evaluation->id)
                ->where('input_token', $owned->inputToken)->where('input_hash', $owned->inputHash)->first();
            if ($attempt === null || $manifest === null || $owned->input->payload !== $manifest->payload) {
                return false;
            }
            if (! ContentOpportunityOwnership::processable($evaluation->finalization_id)) {
                $this->finish->release($evaluation, $now, 'discarded', 'destination_unavailable');

                return false;
            }
            $scope = ContentInventoryScope::where('destination_id', $evaluation->destination_id)->first();
            $inventoryValid = $manifest->inventory_snapshot_id === null || ($scope?->current_snapshot_id === $manifest->inventory_snapshot_id
                && ContentInventorySnapshot::whereKey($manifest->inventory_snapshot_id)->where('status', 'complete')
                    ->where('valid_until', '>', $now)->whereRaw('(`valid_until` > UTC_TIMESTAMP(6))')->exists());
            $current = $this->builder->handle($evaluation->id, $manifest->inventory_snapshot_id, $manifest->frozen_at);
            if (! $inventoryValid || $current->payload !== $manifest->payload) {
                $this->finish->release($evaluation, $now, 'discarded', 'inventory_changed', 300);

                return false;
            }
            // Revalidate the complete list before any INSERT, including direct domain callers.
            $decisions = (new ValidateContentOpportunityResponse)->handle(json_encode(['decisions' => $decisions], JSON_THROW_ON_ERROR), $owned->input);
            $claimMap = array_column($manifest->payload['claims'], null, 'evidence_claim_id');
            $candidates = array_column($manifest->payload['candidates'], null, 'id');
            $created = 0;
            $suppressed = false;
            foreach ($decisions as $decision) {
                // Updates inherit the exact CMS item's locale. Creates reserve a
                // destination surface; language selection belongs to later approval.
                $locale = $decision['action'] === 'update' ? $candidates[$decision['target_existing_content_id']]['locale'] : null;
                $ids = json_encode($decision['evidence_claim_ids'], JSON_THROW_ON_ERROR);
                $subject = DB::selectOne('SELECT `content_opportunity_fingerprint`(?, ?, ?, ?, ?, CAST(? AS JSON)) AS `fingerprint`, `content_opportunity_reason`(?, ?, CAST(? AS JSON)) AS `reason`', [
                    $evaluation->destination_id, $locale, $decision['content_type'], $decision['action'], $decision['target_existing_content_id'], $ids,
                    $evaluation->id, $decision['action'], $ids,
                ]);
                if (ContentOpportunity::where('subject_fingerprint', $subject->fingerprint)->exists()) {
                    $suppressed = true;

                    continue;
                }
                $opportunity = ContentOpportunity::create($decision + [
                    'evaluation_id' => $evaluation->id, 'finalization_id' => $evaluation->finalization_id,
                    'destination_id' => $evaluation->destination_id, 'attempt_id' => $attempt->id,
                    'inventory_snapshot_id' => $manifest->inventory_snapshot_id, 'locale' => $locale,
                    'reason_code' => $subject->reason, 'subject_fingerprint' => $subject->fingerprint, 'created_at' => $now,
                ]);
                foreach ($decision['evidence_claim_ids'] as $claimId) {
                    DB::table('content_opportunity_evidence')->insert([
                        'opportunity_id' => $opportunity->id, 'assessment_decision_id' => $claimMap[$claimId]['assessment_decision_id'],
                        'evidence_claim_id' => $claimId,
                    ]);
                }
                $created++;
            }
            $attempt->update(['status' => 'completed', 'completed_at' => $now]);
            $evaluation->update([
                'status' => 'completed', 'ownership_token' => null, 'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null,
                'completed_at' => $now, 'outcome' => $created > 0 ? 'opportunities' : 'no_content_action', 'opportunity_count' => $created,
                'reason_code' => $created > 0 ? 'opportunities_identified' : ($deterministicReason ?? ($suppressed ? 'duplicate_pending_opportunity' : 'insufficient_content_value')),
                'policy_version' => 'content-opportunity-v1', 'provider' => $classification?->provider, 'model_name' => $classification?->model,
            ]);

            return true;
        }, 3);
    }
}
