<?php

namespace Tests\Feature;

use App\Models\ContentOpportunity;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityDeduplicationTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    public function test_exact_and_semantic_repeat_only_finalizations_complete_no_action_without_inventory_or_ai(): void
    {
        foreach ([null, 'semantic_repeat'] as $classification) {
            $this->travelTo($this->researchNow);
            $eventDate = $this->researchNow->addDay()->toDateString();
            $publishedDate = $this->researchNow->subDay()->toDateString();
            $statement = "Puebla festival begins on {$eventDate}.";
            $first = $this->finalizedResearch(text: "Location: Puebla, Puebla, Mexico\nPublished: {$publishedDate}\n".$statement);
            $this->inventory($first);
            $this->fakeOpportunities(fn () => []);
            $this->assertSame('completed', $this->evaluate($first)->status);
            $next = $this->continueFinalization($first, $classification === null ? $statement : "Puebla festival starts on {$eventDate}.", $classification);
            $this->assertSame($classification ?? 'exact_repeat', DB::table('destination_evidence_assessment_claims')->where('assessment_id', $next->assessment_id)->value('classification'));
            $evaluation = $this->evaluate($next);
            $this->assertSame('repeat_only', $evaluation->reason_code);
            $this->assertSame('no_content_action', $evaluation->outcome);
            $this->assertSame(0, ContentOpportunity::count());
            Http::assertNothingSent();
        }
    }

    public function test_pending_singletons_from_previous_finalization_block_equivalent_creates(): void
    {
        $first = $this->finalizedResearch(classification: 'new_meaningful');
        $this->inventory($first);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input), $this->decision($input, 'destination_page'), $this->decision($input, 'faq')]);
        $this->assertSame(3, $this->evaluate($first)->opportunity_count);
        $next = $this->continueFinalization($first, 'Puebla museum hours changed on '.$first->next_research_at->subDay()->toDateString().'.', 'new_meaningful');
        $this->inventory($next);
        $this->fakeOpportunities(function ($input) {
            $this->assertContains('destination_guide', $input['policy']['create_blocked_types']);
            $this->assertContains('destination_page', $input['policy']['create_blocked_types']);
            $this->assertContains('faq', $input['policy']['create_blocked_types']);

            return [];
        });
        $this->assertSame('no_content_action', $this->evaluate($next)->outcome);
        $this->assertSame(3, ContentOpportunity::count());
    }

    public function test_distinct_article_subjects_can_coexist_for_same_destination_without_title_based_identity(): void
    {
        $first = $this->finalizedResearch(classification: 'new_meaningful');
        $this->inventory($first);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article')]);
        $this->assertSame(1, $this->evaluate($first)->opportunity_count);
        $next = $this->continueFinalization($first, 'Puebla festival begins on '.$first->next_research_at->subDay()->toDateString().'.', 'new_meaningful');
        $this->inventory($next);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article')]);
        $this->assertSame(1, $this->evaluate($next)->opportunity_count);
        $this->assertSame(2, ContentOpportunity::where('destination_id', $first->destination_id)->where('content_type', 'article')->count());
        $this->assertCount(2, ContentOpportunity::pluck('subject_fingerprint')->unique());
    }

    public function test_equivalent_claim_hash_and_stable_cms_identity_have_same_fingerprint_across_versions(): void
    {
        $first = $this->finalizedResearch(sources: 2);
        $snapshot = $this->inventory($first, [$this->inventoryItem()]);
        $claims = DB::table('destination_evidence_claims')->where('verification_id', $first->verification_id)->orderBy('id')->pluck('id');
        $this->assertCount(2, $claims);
        $target1 = DB::table('content_inventory_items')->where('snapshot_id', $snapshot->id)->value('id');
        $this->travelTo($this->researchNow->addSecond());
        $new = $this->inventory($first, [array_replace($this->inventoryItem(), ['title' => 'Renamed guide'])]);
        $target2 = DB::table('content_inventory_items')->where('snapshot_id', $new->id)->value('id');
        $fingerprint = fn ($target, $claim) => DB::selectOne('SELECT `content_opportunity_fingerprint`(?, NULL, \'destination_guide\', \'update\', ?, CAST(? AS JSON)) AS `value`',
            [$first->destination_id, $target, json_encode([$claim])])->value;
        $this->assertSame($fingerprint($target1, $claims[0]), $fingerprint($target2, $claims[1]));
        $withBothSources = DB::selectOne('SELECT `content_opportunity_fingerprint`(?, NULL, \'destination_guide\', \'update\', ?, CAST(? AS JSON)) AS `value`',
            [$first->destination_id, $target2, json_encode($claims->all())])->value;
        $this->assertSame($fingerprint($target1, $claims[0]), $withBothSources);
        Http::assertNothingSent();
    }
}
