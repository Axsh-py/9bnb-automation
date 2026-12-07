<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentDraft;
use App\Models\ContentGenerationAttempt;
use App\Models\ContentGenerationInput;
use App\Models\ContentGenerationRequest;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

final class PersistContentDraft
{
    public function __construct(private DetectDraftSimilarity $similarity, private ValidateContentDraftResponse $validate) {}

    public function handle(OwnedContentGeneration $owned, array $response, CarbonImmutable $now): bool
    {
        $response = $this->validate->handle(json_encode($response, JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE), $owned->input);
        app(ReviewEditorialQuality::class)->assertClean($response, $owned->input);
        $body = isset($owned->input->payload['policy']['local_guide'])
            ? DB::selectOne('SELECT `render_grounded_content_body`(CAST(? AS JSON), CAST(? AS JSON)) AS `body`', [json_encode($response, JSON_THROW_ON_ERROR), $owned->input->json()])->body
            : $this->renderBody($response);
        $normalized = mb_strtolower(trim(preg_replace('/\s+/u', ' ', $body)));
        $hash = hash('sha256', $normalized);
        $wordCount = $this->wordCount($this->renderBody($response));
        $destinationId = (int) $owned->input->payload['destination']['id'];
        $maxSimilarity = $this->similarity->maxSimilarity($destinationId, $body, (int) $owned->input->payload['request_id']);
        $threshold = (float) ($owned->input->payload['policy']['similarity_threshold'] ?? 0.82);
        if ($maxSimilarity >= $threshold) {
            throw new ContentGenerationUnavailable('duplicate_draft');
        }

        return DB::transaction(function () use ($owned, $response, $now, $body, $hash, $wordCount, $maxSimilarity) {
            $evaluation = ContentGenerationOwnership::lockOwned($owned->evaluationId, $owned->ownershipToken, $now);
            if ($evaluation === null) {
                return false;
            }
            $manifest = ContentGenerationInput::where('attempt_id', $owned->attemptId)->where('input_token', $owned->inputToken)->where('input_hash', $owned->inputHash)->lockForUpdate()->first();
            if ($manifest === null || $manifest->payload !== $owned->input->payload) {
                throw new ContentGenerationUnavailable('generator_configuration');
            }
            if ((int) DB::table('content_generation_policy_state')->value('policy_id') !== $manifest->policy_id) {
                throw new ContentGenerationUnavailable('policy_changed');
            }
            $request = ContentGenerationRequest::whereKey($manifest->request_id)->lockForUpdate()->firstOrFail();
            if ($request->request_kind === 'property_topic' && ! app(DailyPropertyArticles::class)->enabled()) {
                throw new ContentGenerationUnavailable('feature_disabled');
            }
            if (! ContentGenerationSource::current($request)) {
                throw new ContentGenerationUnavailable('source_changed');
            }
            if (ContentDraft::where('request_id', $request->id)->exists()) {
                return false;
            }
            $draft = ContentDraft::create([
                'request_id' => $request->id, 'evaluation_id' => $evaluation->id, 'attempt_id' => $owned->attemptId, 'destination_id' => $request->destination_id,
                'property_snapshot_id' => $request->property_snapshot_id, 'opportunity_id' => $request->opportunity_id, 'target_content_id' => $request->target_content_id, 'locale' => $request->locale,
                'action' => $request->action, 'content_type' => $request->content_type, 'generation_mode' => $request->generation_mode, 'title' => $response['title'], 'excerpt' => $response['excerpt'],
                'body_markdown' => $body, 'body_hash' => $hash, 'word_count' => $wordCount, 'max_prior_similarity' => $maxSimilarity, 'provider' => 'anthropic', 'model_name' => $owned->input->payload['policy']['model'],
                'review_status' => 'needs_review', 'publication_status' => 'not_published', 'created_at' => $now,
            ]);
            foreach ($response['sections'] as $si => $section) {
                $paragraphRows = [];
                foreach ($section['paragraphs'] as $p) {
                    $paragraphRows[] = $p['text'];
                }
                DB::table('content_draft_sections')->insert(['draft_id' => $draft->id, 'position' => $si, 'heading' => $section['heading'], 'paragraphs' => json_encode($paragraphRows, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE)]);
                foreach ($section['paragraphs'] as $pi => $p) {
                    foreach (array_unique($p['local_evidence_ids'] ?? []) as $id) {
                        DB::table('content_draft_local_groundings')->insert(['draft_id' => $draft->id, 'section_position' => $si,
                            'paragraph_position' => $pi, 'local_evidence_id' => $id]);
                    }
                    foreach (array_values(array_unique($p['evidence_claim_ids'])) as $claimId) {
                        DB::table('content_draft_groundings')->insert(['draft_id' => $draft->id, 'section_position' => $si, 'paragraph_position' => $pi, 'source_kind' => 'evidence_claim', 'evidence_claim_id' => $claimId]);
                    }
                    foreach (array_values(array_unique($p['property_fact_paths'])) as $path) {
                        DB::table('content_draft_groundings')->insert(['draft_id' => $draft->id, 'section_position' => $si, 'paragraph_position' => $pi, 'source_kind' => 'property_fact', 'property_fact_path' => $path]);
                    }
                }
            }
            $this->persistLinks($draft, $request);
            ContentGenerationAttempt::whereKey($owned->attemptId)->update(['status' => 'completed', 'completed_at' => $now]);
            $evaluation->update(['status' => 'completed', 'reason_code' => 'draft_created', 'completed_at' => $now, 'ownership_token' => null, 'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null, 'retry_at' => null]);
            DB::afterCommit(fn () => Log::info('content.draft_generated', [
                'draft_id' => $draft->id, 'property_snapshot_id' => $draft->property_snapshot_id, 'destination_id' => $draft->destination_id,
            ]));

            return true;
        }, 3);
    }

    private function persistLinks(ContentDraft $draft, ContentGenerationRequest $request): void
    {
        $position = 0;
        if (in_array($request->request_kind, ['property', 'property_topic'], true)) {
            DB::table('content_draft_link_intents')->insert(['draft_id' => $draft->id, 'position' => $position++, 'target_kind' => 'origin_property', 'property_snapshot_id' => $request->property_snapshot_id, 'relation_reason' => 'origin_listing']);
            $origin = DB::table('property_snapshots')->where('id', $request->property_snapshot_id)->first(['id', 'property_type']);
            $related = DB::table('property_snapshots')->where('destination_id', $request->destination_id)->where('is_current', true)->where('id', '<>', $request->property_snapshot_id)
                ->orderByRaw('CASE WHEN property_type = ? THEN 0 ELSE 1 END', [$origin?->property_type])->orderBy('id')->limit(max(0, min(4, (int) config('content_generation.policy.related_property_limit', 4))))->pluck('id');
            foreach ($related as $id) {
                DB::table('content_draft_link_intents')->insert(['draft_id' => $draft->id, 'position' => $position++, 'target_kind' => 'related_property', 'property_snapshot_id' => $id, 'relation_reason' => $origin?->property_type !== null && DB::table('property_snapshots')->where('id', $id)->value('property_type') === $origin->property_type ? 'same_property_type' : 'same_destination']);
            }
        } else {
            $related = DB::table('property_snapshots')->where('destination_id', $request->destination_id)->where('is_current', true)
                ->orderBy('id')->limit(max(0, min(4, (int) config('content_generation.policy.related_property_limit', 4))))->pluck('id');
            foreach ($related as $id) {
                DB::table('content_draft_link_intents')->insert(['draft_id' => $draft->id, 'position' => $position++, 'target_kind' => 'related_property', 'property_snapshot_id' => $id, 'relation_reason' => 'same_destination']);
            }
        }
        $items = DB::table('content_inventory_items as i')->join('content_inventory_snapshots as s', 's.id', '=', 'i.snapshot_id')->join('content_inventory_scopes as c', 'c.current_snapshot_id', '=', 's.id')
            ->where('c.destination_id', $request->destination_id)->where('i.publication_status', 'published')->orderByRaw("CASE WHEN i.content_type IN ('destination_guide','destination_page') THEN 0 ELSE 1 END")->orderBy('i.id')->limit(max(0, 16 - $position))->pluck('i.id');
        foreach ($items as $id) {
            DB::table('content_draft_link_intents')->insert(['draft_id' => $draft->id, 'position' => $position++, 'target_kind' => 'destination_content', 'inventory_item_id' => $id, 'relation_reason' => 'destination_relevance']);
        }
    }

    private function wordCount(string $text): int
    {
        preg_match_all('/[\pL\pN]+(?:[’\'][\pL\pN]+)*/u', $text, $m);

        return count($m[0]);
    }

    private function renderBody(array $response): string
    {
        $parts = [];
        foreach ($response['sections'] as $section) {
            $parts[] = '## '.trim($section['heading']);
            foreach ($section['paragraphs'] as $p) {
                $parts[] = trim($p['text']);
            }
        }

        return implode("\n\n", $parts);
    }
}
