<?php

namespace Tests\Feature;

use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use App\Domain\ContentOpportunity\FinishContentOpportunityAttempt;
use App\Domain\ContentOpportunity\OwnedContentOpportunity;
use App\Models\ContentInventoryItem;
use App\Models\ContentOpportunity;
use App\Models\ContentOpportunityAttempt;
use App\Models\ContentOpportunityEvaluation;
use App\Models\ContentOpportunityInput;
use App\Models\DestinationResearchFinalization;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use PDOException;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityDatabaseTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    private function owned(?string $classification = null, bool $distinct = false): OwnedContentOpportunity
    {
        $finalization = $distinct ? $this->distinctMeaningfulFinalization() : $this->finalizedResearch(classification: $classification);
        $this->inventory($finalization);
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow);

        return app(EvaluateContentOpportunity::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
    }

    private function rawOpportunity(OwnedContentOpportunity $owned, array $override = []): array
    {
        $input = $owned->input->payload;
        $ids = array_column($input['claims'], 'evidence_claim_id');
        $row = $override + [
            'evaluation_id' => $owned->evaluationId, 'finalization_id' => $input['finalization']['id'],
            'destination_id' => $input['destination']['id'], 'attempt_id' => $owned->attemptId,
            'inventory_snapshot_id' => $input['inventory']['snapshot_id'], 'locale' => $input['inventory']['locale'],
            'action' => 'create', 'content_type' => 'destination_guide', 'target_existing_content_id' => null,
            'priority' => 'medium', 'evidence_claim_ids' => json_encode($ids), 'created_at' => $this->researchNow,
        ];
        $calculated = DB::selectOne('SELECT `content_opportunity_fingerprint`(?, ?, ?, ?, ?, CAST(? AS JSON)) AS `fingerprint`, `content_opportunity_reason`(?, ?, CAST(? AS JSON)) AS `reason`', [
            $row['destination_id'], $row['locale'], $row['content_type'], $row['action'], $row['target_existing_content_id'], $row['evidence_claim_ids'],
            $row['evaluation_id'], $row['action'], $row['evidence_claim_ids'],
        ]);

        return $row + ['subject_fingerprint' => $calculated->fingerprint, 'reason_code' => $calculated->reason];
    }

    private function rejected(callable $mutation, ?string $message = null): void
    {
        try {
            DB::transaction($mutation);
            $this->fail('Forbidden database write committed.');
        } catch (PDOException $error) {
            if ($message !== null) {
                $this->assertStringContainsString($message, $error->getMessage());
            } else {
                $this->assertTrue(true);
            }
        }
    }

    private function rawComplete(OwnedContentOpportunity $owned, int $count): void
    {
        ContentOpportunityAttempt::findOrFail($owned->attemptId)->update(['status' => 'completed', 'completed_at' => $this->researchNow]);
        ContentOpportunityEvaluation::findOrFail($owned->evaluationId)->update([
            'status' => 'completed', 'ownership_token' => null, 'claimed_at' => null, 'lease_expires_at' => null, 'executing_at' => null,
            'completed_at' => $this->researchNow, 'outcome' => $count > 0 ? 'opportunities' : 'no_content_action', 'opportunity_count' => $count,
            'reason_code' => $count > 0 ? 'opportunities_identified' : 'insufficient_content_value', 'policy_version' => 'content-opportunity-v1',
            'provider' => 'anthropic', 'model_name' => 'claude-sonnet-5',
        ]);
    }

    public function test_raw_duplicate_article_create_is_rejected_by_the_unique_subject_fingerprint(): void
    {
        $owned = $this->owned(distinct: true);
        $row = $this->rawOpportunity($owned, ['content_type' => 'article']);
        $reordered = $this->rawOpportunity($owned, ['content_type' => 'article',
            'evidence_claim_ids' => json_encode(array_reverse(json_decode($row['evidence_claim_ids'], true)))]);
        $this->assertSame($row['subject_fingerprint'], $reordered['subject_fingerprint']);
        $this->rejected(function () use ($row, $reordered) {
            DB::table('content_opportunities')->insert($row);
            DB::table('content_opportunities')->insert($reordered);
        }, 'subject_fingerprint_key');
        $this->assertSame(0, ContentOpportunity::count());
        $this->assertSame('running', ContentOpportunityAttempt::sole()->status);
    }

    public function test_raw_baseline_article_cannot_duplicate_an_equivalent_pending_subject(): void
    {
        $owned = $this->owned();
        $row = $this->rawOpportunity($owned, ['content_type' => 'article']);
        $this->rejected(function () use ($row) {
            DB::table('content_opportunities')->insert($row);
            DB::table('content_opportunities')->insert($row);
        }, 'subject_fingerprint_key');
        $this->assertSame(0, ContentOpportunity::count());
    }

    public function test_raw_fifth_distinct_article_subject_cannot_bypass_the_four_opportunity_limit(): void
    {
        $owned = $this->owned(distinct: true);
        $ids = array_column($owned->input->payload['claims'], 'evidence_claim_id');
        $this->assertCount(3, $ids);
        $subjects = [[$ids[0]], [$ids[1]], [$ids[2]], [$ids[0], $ids[1]], [$ids[1], $ids[2]]];
        $this->rejected(function () use ($owned, $subjects) {
            foreach ($subjects as $index => $subject) {
                $this->assertSame($index, ContentOpportunity::count());
                DB::table('content_opportunities')->insert($this->rawOpportunity($owned,
                    ['content_type' => 'article', 'evidence_claim_ids' => json_encode($subject)]));
            }
        }, 'excessive opportunity');
        $this->assertSame(0, ContentOpportunity::count());
    }

    public function test_raw_duplicate_article_update_target_is_rejected_for_different_claim_subjects(): void
    {
        $finalization = $this->distinctMeaningfulFinalization();
        $this->inventory($finalization, [$this->inventoryItem('article', 'article-target')]);
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow);
        $owned = app(EvaluateContentOpportunity::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $target = ContentInventoryItem::sole()->id;
        $ids = array_column($owned->input->payload['claims'], 'evidence_claim_id');
        $this->rejected(function () use ($owned, $ids, $target) {
            foreach (array_slice($ids, 0, 2) as $claim) {
                DB::table('content_opportunities')->insert($this->rawOpportunity($owned, ['action' => 'update', 'content_type' => 'article',
                    'target_existing_content_id' => $target, 'evidence_claim_ids' => json_encode([$claim])]));
            }
        }, 'duplicate or excessive opportunity');
        $this->assertSame(0, ContentOpportunity::count());
    }

    public function test_failure_of_second_distinct_article_rolls_back_the_first_and_retry_can_complete_both(): void
    {
        $owned = $this->owned(distinct: true);
        DB::unprepared(<<<'SQL'
CREATE TRIGGER reject_second_test_article BEFORE INSERT ON content_opportunities FOR EACH ROW
BEGIN
    IF NEW.content_type='article' AND EXISTS (SELECT 1 FROM content_opportunities WHERE evaluation_id=NEW.evaluation_id AND content_type='article')
    THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='injected second article failure'; END IF;
END
SQL);
        $this->fakeOpportunities(fn ($input) => array_map(fn ($claim) => array_replace($this->decision($input, 'article'),
            ['evidence_claim_ids' => [$claim['evidence_claim_id']]]), array_slice($input['claims'], 0, 2)));
        try {
            app(EvaluateContentOpportunity::class)->execute($owned);
            $this->fail('Second article failure was ignored.');
        } catch (PDOException $error) {
            $this->assertStringContainsString('injected second article failure', $error->getMessage());
        }
        $this->assertSame(0, ContentOpportunity::count());
        $this->assertSame(0, DB::table('content_opportunity_evidence')->count());
        $this->assertSame('running', ContentOpportunityAttempt::sole()->status);
        $this->assertSame(1, ContentOpportunityInput::count());
        DB::unprepared('DROP TRIGGER reject_second_test_article');
        app(FinishContentOpportunityAttempt::class)->fail($owned->evaluationId, $owned->ownershipToken, $this->researchNow);
        $this->travelTo(ContentOpportunityEvaluation::sole()->retry_at);
        $first = DestinationResearchFinalization::findOrFail($owned->input->payload['finalization']['id']);
        $this->assertSame(2, $this->evaluate($first)->opportunity_count);
        $this->assertSame(['failed', 'completed'], ContentOpportunityAttempt::orderBy('id')->pluck('status')->all());
        $this->assertSame(2, DB::table('content_opportunity_evidence')->count());
    }

    public function test_pending_faq_reservation_rejects_raw_create_from_later_finalization(): void
    {
        $owned = $this->owned('new_meaningful');
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'faq')]);
        $this->assertTrue(app(EvaluateContentOpportunity::class)->execute($owned));
        $first = DestinationResearchFinalization::findOrFail($owned->input->payload['finalization']['id']);
        $next = $this->continueFinalization($first, 'Puebla museum hours changed on '.$first->next_research_at->subDay()->toDateString().'.', 'new_meaningful');
        $this->inventory($next);
        $evaluation = app(ClaimContentOpportunity::class)->handle($next->id, CarbonImmutable::now());
        $current = app(EvaluateContentOpportunity::class)->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now());
        $this->assertContains('faq', $current->input->payload['policy']['create_blocked_types']);
        $row = $this->rawOpportunity($current, ['content_type' => 'faq', 'created_at' => CarbonImmutable::now()]);
        $this->rejected(fn () => DB::table('content_opportunities')->insert($row), 'create conflicts with inventory or evidence policy');
        $this->assertSame(1, ContentOpportunity::count());
        $this->assertSame('running', $evaluation->fresh()->status);
        $index = DB::select("SELECT s.NON_UNIQUE AS non_unique,c.GENERATION_EXPRESSION AS expression FROM information_schema.statistics s JOIN information_schema.columns c ON c.TABLE_SCHEMA=s.TABLE_SCHEMA AND c.TABLE_NAME=s.TABLE_NAME AND c.COLUMN_NAME=s.COLUMN_NAME WHERE s.TABLE_SCHEMA=DATABASE() AND s.TABLE_NAME='content_opportunities' AND s.INDEX_NAME='opportunity_singleton_reservation' ORDER BY s.SEQ_IN_INDEX");
        $this->assertCount(2, $index);
        $this->assertSame([0, 0], array_column($index, 'non_unique'));
        $this->assertStringContainsString('faq', $index[0]->expression);
        $this->assertStringContainsString('destination_id', $index[0]->expression);
        $this->assertStringContainsString('content_type', $index[1]->expression);
    }

    public function test_database_rejects_forged_update_locale_and_two_faq_targets_in_one_evaluation(): void
    {
        $finalization = $this->finalizedResearch(classification: 'new_meaningful');
        $this->inventory($finalization, [
            array_replace($this->inventoryItem('faq', 'faq-en'), ['locale' => 'en']),
            array_replace($this->inventoryItem('faq', 'faq-es'), ['locale' => 'es']),
        ]);
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow);
        $owned = app(EvaluateContentOpportunity::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $targets = ContentInventoryItem::orderBy('id')->get();
        $first = $this->rawOpportunity($owned, ['action' => 'update', 'content_type' => 'faq', 'target_existing_content_id' => $targets[0]->id, 'locale' => 'en']);
        $second = $this->rawOpportunity($owned, ['action' => 'update', 'content_type' => 'faq', 'target_existing_content_id' => $targets[1]->id, 'locale' => 'es']);
        foreach (['es', null] as $forged) {
            $this->rejected(fn () => DB::table('content_opportunities')->insert(array_replace($first, ['locale' => $forged])), 'stale or mismatched opportunity input');
        }
        $this->rejected(function () use ($first, $second) {
            DB::table('content_opportunities')->insert($first);
            DB::table('content_opportunities')->insert($second);
        }, 'duplicate or excessive opportunity');
        $this->assertSame(0, ContentOpportunity::count());
        Http::assertNothingSent();
    }

    public function test_partial_opportunity_and_missing_evidence_cannot_commit_even_with_raw_sql(): void
    {
        $owned = $this->owned();
        $row = $this->rawOpportunity($owned);
        $this->rejected(fn () => DB::table('content_opportunities')->insert($row), 'partial opportunity commit forbidden');
        $this->rejected(function () use ($owned, $row) {
            DB::table('content_opportunities')->insert($row);
            $this->rawComplete($owned, 1);
        }, 'complete evidence');
        $this->assertSame(0, ContentOpportunity::count());
        $this->assertSame('running', ContentOpportunityEvaluation::sole()->status);
        Http::assertNothingSent();
    }

    public function test_database_rejects_wrong_finalization_destination_claim_target_and_action_shapes(): void
    {
        $owned = $this->owned();
        $other = $this->finalizedResearch();
        $otherSnapshot = $this->inventory($other, [$this->inventoryItem()]);
        $foreignTarget = DB::table('content_inventory_items')->where('snapshot_id', $otherSnapshot->id)->value('id');
        $foreignClaim = DB::table('destination_evidence_assessment_claims')->where('assessment_id', $other->assessment_id)->value('evidence_claim_id');
        foreach ([['finalization_id' => $other->id], ['destination_id' => $other->destination_id], ['evidence_claim_ids' => json_encode([$foreignClaim])],
            ['action' => 'update'], ['target_existing_content_id' => $foreignTarget], ['action' => 'update', 'target_existing_content_id' => $foreignTarget],
            ['priority' => 'urgent'], ['subject_fingerprint' => str_repeat('0', 64)], ['reason_code' => 'meaningful_new_surface']] as $override) {
            $row = $this->rawOpportunity($owned, $override);
            $this->rejected(fn () => DB::table('content_opportunities')->insert($row));
        }
        $this->assertSame(0, ContentOpportunity::count());
    }

    public function test_duplicate_evaluation_forged_identity_and_aggregate_are_rejected(): void
    {
        $owned = $this->owned();
        $other = $this->finalizedResearch();
        $this->rejected(fn () => ContentOpportunityEvaluation::create([
            'finalization_id' => $owned->input->payload['finalization']['id'], 'assessment_id' => $owned->input->payload['finalization']['assessment_id'],
            'destination_id' => $owned->input->payload['destination']['id'],
        ]));
        $this->rejected(fn () => ContentOpportunityEvaluation::create([
            'finalization_id' => $other->id, 'assessment_id' => $other->assessment_id, 'destination_id' => $owned->input->payload['destination']['id'],
        ]), 'exact completed finalization');
        $this->rejected(fn () => $this->rawComplete($owned, 3), 'atomic opportunity completion');
        $this->assertSame(1, ContentOpportunityEvaluation::count());
        $this->assertSame(0, ContentOpportunity::count());
    }

    public function test_inputs_completed_evaluations_opportunities_attempts_and_evidence_are_immutable(): void
    {
        $owned = $this->owned();
        $this->fakeOpportunities(fn ($input) => [$this->decision($input)]);
        $this->assertTrue(app(EvaluateContentOpportunity::class)->execute($owned));
        foreach ([fn () => ContentOpportunityEvaluation::sole()->update(['opportunity_count' => 0]),
            fn () => ContentOpportunity::sole()->update(['priority' => 'high']),
            fn () => ContentOpportunityInput::sole()->update(['payload' => []]),
            fn () => ContentOpportunityAttempt::sole()->update(['reason_code' => 'worker_failed']),
            fn () => DB::table('content_opportunity_evidence')->delete(),
            fn () => ContentOpportunity::sole()->delete()] as $mutation) {
            $this->rejected($mutation, 'immutable');
        }
    }

    public function test_database_failure_after_valid_first_opportunity_rolls_back_all_rows_and_retry_can_complete(): void
    {
        $owned = $this->owned('new_meaningful');
        DB::unprepared("CREATE TRIGGER reject_test_article BEFORE INSERT ON content_opportunities FOR EACH ROW BEGIN IF NEW.content_type='article' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='injected persistence failure'; END IF; END");
        $this->fakeOpportunities(fn ($input) => [$this->decision($input), $this->decision($input, 'article')]);
        try {
            app(EvaluateContentOpportunity::class)->execute($owned);
            $this->fail('Injected persistence failure was ignored.');
        } catch (PDOException $error) {
            $this->assertStringContainsString('injected persistence failure', $error->getMessage());
        }
        $this->assertSame(0, ContentOpportunity::count());
        $this->assertSame(0, DB::table('content_opportunity_evidence')->count());
        $this->assertSame('running', ContentOpportunityAttempt::sole()->status);
        DB::unprepared('DROP TRIGGER reject_test_article');
        // Simulate normal job failure release; replacement must rebuild its own manifest.
        app(FinishContentOpportunityAttempt::class)->fail($owned->evaluationId, $owned->ownershipToken, $this->researchNow);
        $this->travelTo(ContentOpportunityEvaluation::sole()->retry_at);
        $finalization = DestinationResearchFinalization::findOrFail($owned->input->payload['finalization']['id']);
        $this->assertSame(2, $this->evaluate($finalization)->opportunity_count);
    }
}
