<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentDraft;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

/**
 * Create or reuse an explicit editorial revision.
 *
 * A parent draft may receive a new numbered revision only after the
 * immediately previous revision exhausted generation because of thin
 * content. Historical revisions/evaluations remain immutable.
 */
final class RequestEditorialRevision
{
    public function handle(int $draftId, string $reason): object
    {
        if (! in_array($reason, ['editorial_quality', 'locale_quality', 'seo_quality'], true)) {
            throw new InvalidArgumentException('Choose an allowed editorial revision reason.');
        }

        return DB::transaction(function () use ($draftId, $reason) {
            $draft = ContentDraft::findOrFail($draftId);

            DB::table('destinations')
                ->where('id', $draft->destination_id)
                ->lockForUpdate()
                ->sole();

            $latest = DB::table('content_editorial_revisions')
                ->where('parent_draft_id', $draftId)
                ->orderByDesc('revision_number')
                ->lockForUpdate()
                ->first();

            if ($latest !== null) {
                $request = DB::table('content_generation_requests')
                    ->where('editorial_revision_id', $latest->id)
                    ->first();

                if ($request === null) {
                    return $latest;
                }

                $evaluation = DB::table('content_generation_evaluations')
                    ->where('request_id', $request->id)
                    ->first();

                if (
                    $evaluation === null
                    || $evaluation->status !== 'exhausted'
                    || $evaluation->reason_code !== 'thin_content'
                ) {
                    return $latest;
                }

                $revisionNumber = (int) $latest->revision_number + 1;
            } else {
                if (
                    $draft->publication_status !== 'not_published'
                    || $draft->review_status !== 'needs_review'
                    || $draft->opportunity_id === null
                    || ! DB::table('content_generation_contexts')
                        ->where('request_id', $draft->request_id)
                        ->exists()
                ) {
                    throw new InvalidArgumentException(
                        'Revision requires a completed unpublished planned draft.'
                    );
                }

                $revisionNumber = 1;
            }

            $id = DB::table('content_editorial_revisions')->insertGetId([
                'parent_draft_id' => $draftId,
                'revision_number' => $revisionNumber,
                'reason_code' => $reason,
                'created_at' => CarbonImmutable::now(),
            ]);

            return DB::table('content_editorial_revisions')
                ->where('id', $id)
                ->sole();
        }, 3);
    }
}