<?php

namespace App\Domain\ContentAutomation;

use App\Domain\ContentGeneration\EditorialEvidencePolicy;
use App\Models\ContentDraft;
use App\Models\ContentGenerationRequest;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use InvalidArgumentException;

final class ReviewPropertyDraft
{
    public function handle(int $draftId, string $grantId, string $action, string $notes, string $key): object
    {
        if (! in_array($action, ['reviewed', 'approved', 'changes_requested', 'regenerate'], true)
            || mb_strlen($notes) > 2000 || (in_array($action, ['changes_requested', 'regenerate'], true) && mb_strlen(trim($notes)) < 3)) {
            throw new InvalidArgumentException('Choose a valid review action and provide feedback for changes or regeneration.');
        }

        return DB::transaction(function () use ($draftId, $grantId, $action, $notes, $key) {
            $draft = DB::table('content_drafts')->where('id', $draftId)->first();
            if ($draft === null) {
                throw new InvalidArgumentException('Draft is unavailable.');
            }
            if ($action === 'approved' && ! DB::table('content_semantic_candidates as c')->join('content_semantic_decisions as s', 's.candidate_id', '=', 'c.id')
                ->where('c.attempt_id', $draft->attempt_id)->where('c.purpose', 'generation')->where('s.verdict', 'passed')->exists()) {
                throw new InvalidArgumentException('This historical draft requires a new version checked against its cited facts before approval.');
            }
            DB::table('destinations')->where('id', $draft->destination_id)->lockForUpdate()->sole();
            $prior = DB::table('content_draft_review_events')->where('idempotency_key', $key)->first();
            if ($prior !== null) {
                if ($prior->draft_id !== $draftId || $prior->grant_id !== $grantId || $prior->action !== $action || $prior->notes !== $notes) {
                    throw new InvalidArgumentException('This action key was already used for a different review.');
                }

                return $prior;
            }
            if ($action === 'approved' && EditorialEvidencePolicy::forDraft(ContentDraft::with('sections')->findOrFail($draftId)) !== []) {
                throw new InvalidArgumentException('This version has an editorial source or duplicate-place hold. Review the evidence and create a corrected version before approval.');
            }
            $origin = DB::table('property_snapshots')->where('id', $draft->property_snapshot_id)->first();
            if ($origin === null) {
                throw new InvalidArgumentException('This draft does not support property review.');
            }
            $property = DB::table('property_snapshots')->where('source_system', $origin->source_system)
                ->where('source_property_id', $origin->source_property_id)->where('is_current', true)->sharedLock()->sole();
            $now = CarbonImmutable::now('UTC');
            $event = DB::table('content_draft_review_events')->insertGetId([
                'draft_id' => $draftId, 'property_snapshot_id' => $property->id, 'grant_id' => $grantId,
                'action' => $action, 'notes' => $notes, 'idempotency_key' => $key, 'created_at' => $now,
            ]);
            if ($action === 'regenerate') {
                $request = ContentGenerationRequest::create([
                    'request_kind' => 'property', 'destination_id' => $property->destination_id,
                    'property_snapshot_id' => $property->id, 'property_source_system' => $property->source_system,
                    'property_source_id' => $property->source_property_id, 'locale' => $draft->locale,
                    'action' => 'create', 'content_type' => 'article', 'generation_mode' => 'full_draft',
                    'property_review_event_id' => $event, 'created_at' => $now,
                ]);
                $finalization = DB::table('destination_research_finalizations')->where('destination_id', $property->destination_id)->orderByDesc('id')->value('id');
                DB::insert('INSERT INTO content_property_draft_contexts (request_id,research_finalization_id,parent_draft_id,facts_hash,seo) VALUES (?,?,?,automation_property_facts_hash(?),automation_property_seo(?))',
                    [$request->id, $finalization, $draftId, $property->id, $property->id]);
            }
            DB::afterCommit(fn () => Log::info('content.review_recorded', ['draft_id' => $draftId, 'action' => $action, 'event_id' => $event]));

            return DB::table('content_draft_review_events')->where('id', $event)->sole();
        }, 3);
    }
}
