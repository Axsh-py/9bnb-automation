<?php

namespace Tests\Feature;

use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use App\Jobs\EvaluateClaimedContentOpportunity;
use App\Models\ContentOpportunity;
use App\Models\ContentOpportunityInput;
use App\Models\DestinationResearchState;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityEngineTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    public function test_zero_baseline_completes_once_without_inventory_or_model(): void
    {
        $finalization = $this->finalizedResearch(0);
        $before = $finalization->getRawOriginal();
        $evaluation = $this->evaluate($finalization);
        $this->assertSame('no_content_action', $evaluation->outcome);
        $this->assertSame('baseline_zero_evidence', $evaluation->reason_code);
        $this->assertSame(0, $evaluation->opportunity_count);
        $this->assertNull($evaluation->provider);
        $this->assertNull(ContentOpportunityInput::sole()->inventory_snapshot_id);
        $this->assertSame(0, ContentOpportunity::count());
        $this->assertNull(app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow));
        $this->assertSame($before, $finalization->fresh()->getRawOriginal());
        Http::assertNothingSent();
    }

    public function test_baseline_facts_with_authoritative_empty_inventory_create_initial_guide_without_change_flag(): void
    {
        $finalization = $this->finalizedResearch();
        $snapshot = $this->inventory($finalization);
        $state = DestinationResearchState::where('destination_id', $finalization->destination_id)->sole()->getRawOriginal();
        $this->fakeOpportunities(fn ($input) => [$this->decision($input)]);
        $evaluation = $this->evaluate($finalization);
        $this->assertFalse($finalization->meaningful_change_detected);
        $this->assertSame('completed', $evaluation->status);
        $this->assertSame('opportunities', $evaluation->outcome);
        $opportunity = ContentOpportunity::sole();
        $this->assertSame('baseline_initial_surface_missing', $opportunity->reason_code);
        $this->assertSame($snapshot->id, $opportunity->inventory_snapshot_id);
        $this->assertSame(1, DB::table('content_opportunity_evidence')->count());
        $this->assertSame($state, DestinationResearchState::where('destination_id', $finalization->destination_id)->sole()->getRawOriginal());
        Http::assertSentCount(1);
    }

    public function test_unknown_inventory_defers_without_false_no_action_or_failure_then_retry_uses_authoritative_snapshot(): void
    {
        $finalization = $this->finalizedResearch();
        $evaluation = $this->evaluate($finalization);
        $this->assertSame('inventory_wait', $evaluation->status);
        $this->assertSame('inventory_unavailable', $evaluation->reason_code);
        $this->assertNull($evaluation->outcome);
        $this->assertSame(0, $evaluation->failure_count);
        $this->assertSame(0, ContentOpportunityInput::count());
        $this->assertNull(app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow));
        Http::assertNothingSent();
        $this->travelTo($evaluation->retry_at);
        $this->inventory($finalization);
        $this->fakeOpportunities(fn () => []);
        $done = $this->evaluate($finalization);
        $this->assertSame('no_content_action', $done->outcome);
        $this->assertSame(2, $done->attempt_count);
        $this->assertSame(0, $done->failure_count);
    }

    public function test_baseline_and_meaningful_reuse_supplied_existing_guide(): void
    {
        foreach ([null, 'new_meaningful'] as $classification) {
            $finalization = $this->finalizedResearch(classification: $classification);
            $snapshot = $this->inventory($finalization, [$this->inventoryItem()]);
            $target = DB::table('content_inventory_items')->where('snapshot_id', $snapshot->id)->value('id');
            $this->fakeOpportunities(fn ($input) => [$this->decision($input, action: 'update', target: $target)]);
            $evaluation = $this->evaluate($finalization);
            $opportunity = ContentOpportunity::where('evaluation_id', $evaluation->id)->sole();
            $this->assertSame('update', $opportunity->action);
            $this->assertSame($target, $opportunity->target_existing_content_id);
            $this->assertSame($classification === null ? 'baseline_existing_maintenance' : 'meaningful_existing_surface_update', $opportunity->reason_code);
        }
    }

    public function test_nonmeaningful_is_deterministic_no_action_without_targets_and_can_update_low_priority_existing_faq(): void
    {
        $finalization = $this->finalizedResearch(classification: 'new_nonmeaningful');
        $this->inventory($finalization);
        $this->assertSame('no_content_action', $this->evaluate($finalization)->outcome);
        Http::assertNothingSent();
        $second = $this->finalizedResearch(classification: 'new_nonmeaningful');
        $snapshot = $this->inventory($second, [$this->inventoryItem('faq')]);
        $target = DB::table('content_inventory_items')->where('snapshot_id', $snapshot->id)->value('id');
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'faq', 'update', $target, 'low')]);
        $this->assertSame('opportunities', $this->evaluate($second)->outcome);
        $this->assertSame('nonmeaningful_existing_maintenance', ContentOpportunity::sole()->reason_code);
    }

    public function test_meaningful_multi_surface_output_commits_all_evidence_atomically(): void
    {
        $finalization = $this->finalizedResearch(classification: 'new_meaningful');
        $this->inventory($finalization);
        $this->fakeOpportunities(fn ($input) => array_map(fn ($type) => $this->decision($input, $type), ['destination_guide', 'destination_page', 'article', 'faq']));
        $evaluation = $this->evaluate($finalization);
        $this->assertSame(4, $evaluation->opportunity_count);
        $this->assertSame(4, ContentOpportunity::count());
        $this->assertSame(4, DB::table('content_opportunity_evidence')->count());
    }

    public function test_distinct_meaningful_subjects_atomically_create_two_articles_with_distinct_fingerprints(): void
    {
        $finalization = $this->distinctMeaningfulFinalization();
        $this->inventory($finalization);
        $this->fakeOpportunities(function ($input) {
            $claims = array_column($input['claims'], null, 'category');
            $this->assertSame('new_meaningful', $claims['opening']['classification']);
            $this->assertSame('new_meaningful', $claims['event']['classification']);

            return array_map(fn ($category) => array_replace($this->decision($input, 'article'),
                ['evidence_claim_ids' => [$claims[$category]['evidence_claim_id']]]), ['opening', 'event']);
        });
        $evaluation = $this->evaluate($finalization);
        $this->assertSame('completed', $evaluation->status);
        $this->assertSame(2, $evaluation->opportunity_count);
        $rows = ContentOpportunity::orderBy('id')->get();
        $this->assertSame(['create', 'create'], $rows->pluck('action')->all());
        $this->assertSame(['article', 'article'], $rows->pluck('content_type')->all());
        $this->assertSame([$finalization->id], $rows->pluck('finalization_id')->unique()->values()->all());
        $this->assertNotSame($rows[0]->subject_fingerprint, $rows[1]->subject_fingerprint);
        $this->assertSame([], array_intersect($rows[0]->evidence_claim_ids, $rows[1]->evidence_claim_ids));
        $this->assertSame(2, DB::table('content_opportunity_evidence')->count());
    }

    public function test_distinct_article_updates_can_coexist_with_distinct_creates_at_the_four_opportunity_limit(): void
    {
        $finalization = $this->distinctMeaningfulFinalization();
        $this->inventory($finalization, [$this->inventoryItem('article', 'museum-article'), $this->inventoryItem('article', 'festival-article')]);
        $this->fakeOpportunities(function ($input) {
            $claims = array_column($input['claims'], null, 'category');
            $rows = [];
            foreach (['opening', 'event'] as $index => $category) {
                $row = array_replace($this->decision($input, 'article'), ['evidence_claim_ids' => [$claims[$category]['evidence_claim_id']]]);
                $rows[] = $row;
                $rows[] = array_replace($row, ['action' => 'update', 'target_existing_content_id' => $input['candidates'][$index]['id']]);
            }

            return $rows;
        });
        $this->assertSame(4, $this->evaluate($finalization)->opportunity_count);
        $this->assertSame(2, ContentOpportunity::where('action', 'create')->count());
        $this->assertSame(2, ContentOpportunity::where('action', 'update')->count());
        $this->assertCount(4, ContentOpportunity::pluck('subject_fingerprint')->unique());
        $this->assertSame(4, DB::table('content_opportunity_evidence')->count());
    }

    public function test_invalid_final_decision_rejects_entire_model_result_and_retries(): void
    {
        $finalization = $this->finalizedResearch(classification: 'new_meaningful');
        $this->inventory($finalization);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input), $this->decision($input, 'article'),
            array_replace($this->decision($input, 'faq'), ['evidence_claim_ids' => [999999]])]);
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow);
        (new EvaluateClaimedContentOpportunity($evaluation->id, $evaluation->ownership_token))->handle(app(EvaluateContentOpportunity::class));
        $this->assertSame('retry_wait', $evaluation->fresh()->status);
        $this->assertSame('classifier_invalid_response', $evaluation->fresh()->reason_code);
        $this->assertSame(0, ContentOpportunity::count());
        $this->assertSame(0, DB::table('content_opportunity_evidence')->count());
        $this->assertSame(1, ContentOpportunityInput::count());
    }

    public function test_verified_recent_access_change_can_authorize_urgent_maintenance_with_db_enforcement(): void
    {
        $eventDate = $this->researchNow->subDay()->toDateString();
        $finalization = $this->finalizedResearch(classification: 'new_meaningful',
            text: "Location: Puebla, Puebla, Mexico\nPublished: {$eventDate}\nPuebla ferry route resumed on {$eventDate}.");
        $this->inventory($finalization, [$this->inventoryItem()]);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, action: 'update', target: $input['candidates'][0]['id'], priority: 'urgent')]);
        $this->assertSame('opportunities', $this->evaluate($finalization)->outcome);
        $this->assertSame('urgent', ContentOpportunity::sole()->priority);
    }
}
