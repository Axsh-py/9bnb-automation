<?php

namespace App\Domain\ContentGeneration;

use App\Domain\ContentAutomation\ReviewPropertyDraft;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class RemediateSemanticGrounding
{
    public function __construct(private VerifyContentGrounding $verify, private ReviewPropertyDraft $review) {}

    public function handle(int $draftId, bool $retryUnavailable = false): object
    {
        $version = SemanticGroundingPolicy::VERSION;
        $prior = DB::table('content_semantic_remediations')->where('draft_id', $draftId)->where('verifier_version', $version)->first();
        if ($prior !== null) {
            return $prior;
        }
        $decision = $this->verify->historical($draftId, $retryUnavailable);
        if ($decision->verdict === 'unavailable') {
            throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'semantic_unavailable');
        }

        return DB::transaction(function () use ($draftId, $version, $decision) {
            $draft = DB::table('content_drafts')->where('id', $draftId)->sole();
            DB::table('destinations')->where('id', $draft->destination_id)->lockForUpdate()->sole();
            $prior = DB::table('content_semantic_remediations')->where('draft_id', $draftId)->where('verifier_version', $version)->first();
            if ($prior !== null) {
                return $prior;
            }
            $active = DB::table('content_generation_policies as p')->join('content_generation_policy_state as s', 's.policy_id', '=', 'p.id')->value('p.policy');
            if ((json_decode($active, true)['semantic_grounding']['version'] ?? null) !== $version) {
                throw new ContentGenerationUnavailable('policy_unavailable');
            }
            $grant = (string) Str::uuid();
            $now = CarbonImmutable::now('UTC');
            DB::table('content_studio_access_grants')->insert(['id' => $grant, 'reviewer' => 'operator:semantic-grounding', 'can_review' => true, 'created_at' => $now, 'expires_at' => $now->addHour()]);
            $notes = 'Operator semantic-grounding remediation under '.$version.'. Preserve the previous version. Write only directly supported facts using each paragraph\'s exact citations. Omit inferred suitability, booking terms, convenience and opaque enum expansions. Keep the replacement unpublished and awaiting review.';
            $event = $this->review->handle($draftId, $grant, 'regenerate', $notes, (string) Str::uuid());
            DB::table('content_studio_access_grants')->where('id', $grant)->update(['revoked_at' => $now]);
            $request = DB::table('content_generation_requests')->where('property_review_event_id', $event->id)->sole();
            $id = DB::table('content_semantic_remediations')->insertGetId(['draft_id' => $draftId, 'candidate_id' => $decision->candidate_id, 'verifier_version' => $version, 'review_event_id' => $event->id, 'request_id' => $request->id]);

            return DB::table('content_semantic_remediations')->where('id', $id)->sole();
        }, 3);
    }
}
