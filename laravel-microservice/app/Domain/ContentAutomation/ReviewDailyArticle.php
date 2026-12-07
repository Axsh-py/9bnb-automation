<?php

namespace App\Domain\ContentAutomation;

use App\Domain\ContentGeneration\EditorialEvidencePolicy;
use App\Models\ContentDraft;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

/** Records an editor's decision on a daily topic article; approval only makes it visible on the demo website. */
final class ReviewDailyArticle
{
    public function handle(int $draftId, string $grantId, string $action, string $notes, string $key): object
    {
        if (! in_array($action, ['approved', 'changes_requested'], true) || mb_strlen($notes) > 2000
            || ($action === 'changes_requested' && mb_strlen(trim($notes)) < 3)) {
            throw new InvalidArgumentException('Choose approve, or request changes with at least three characters of feedback.');
        }

        return DB::transaction(function () use ($draftId, $grantId, $action, $notes, $key): object {
            $prior = DB::table('content_article_reviews')->where('idempotency_key', $key)->first();
            if ($prior !== null) {
                if ($prior->draft_id !== $draftId || $prior->grant_id !== $grantId || $prior->action !== $action || $prior->notes !== $notes) {
                    throw new InvalidArgumentException('This action key was already used for a different review.');
                }

                return $prior;
            }
            $draft = ContentDraft::with('sections')->lockForUpdate()->find($draftId);
            if ($draft === null) {
                throw new InvalidArgumentException('Draft is unavailable.');
            }
            if ($action === 'approved' && EditorialEvidencePolicy::forDraft($draft) !== []) {
                throw new InvalidArgumentException('This article has an editorial source or duplicate-place hold and cannot be approved.');
            }
            $id = DB::table('content_article_reviews')->insertGetId(['draft_id' => $draftId, 'grant_id' => $grantId, 'action' => $action,
                'notes' => $notes, 'idempotency_key' => $key, 'created_at' => CarbonImmutable::now('UTC')]);

            return DB::table('content_article_reviews')->where('id', $id)->sole();
        }, 3);
    }

    /** The latest editorial decision for a daily article, or null when it has not been reviewed. */
    public static function decision(int $draftId): ?string
    {
        return DB::table('content_article_reviews')->where('draft_id', $draftId)->orderByDesc('id')->value('action');
    }
}
