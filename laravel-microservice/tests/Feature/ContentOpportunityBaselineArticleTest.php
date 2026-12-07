<?php

namespace Tests\Feature;

use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use App\Domain\ContentOpportunity\OpportunityUnavailable;
use App\Models\ContentOpportunity;
use App\Models\DestinationResearchState;
use Illuminate\Support\Facades\DB;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityBaselineArticleTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    public static function surfaces(): array
    {
        return [['article', 'low'], ['article', 'medium'], ['destination_guide', 'medium'], ['destination_page', 'medium']];
    }

    #[DataProvider('surfaces')]
    public function test_baseline_create_preserves_research_history(string $type, string $priority): void
    {
        $finalization = $this->finalizedResearch();
        $this->inventory($finalization);
        $before = $finalization->getRawOriginal();
        $state = DestinationResearchState::where('destination_id', $finalization->destination_id)->sole()->getRawOriginal();
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, $type, priority: $priority)]);
        $this->assertSame('completed', $this->evaluate($finalization)->status);
        $opportunity = ContentOpportunity::sole();
        $this->assertSame('create', $opportunity->action);
        $this->assertSame($type, $opportunity->content_type);
        $this->assertSame($priority, $opportunity->priority);
        $this->assertNull($opportunity->target_existing_content_id);
        $this->assertSame('baseline_initial_surface_missing', $opportunity->reason_code);
        $this->assertFalse($finalization->fresh()->meaningful_change_detected);
        $this->assertSame($before, $finalization->fresh()->getRawOriginal());
        $this->assertSame($state, DestinationResearchState::where('destination_id', $finalization->destination_id)->sole()->getRawOriginal());
        $this->assertSame($opportunity->evidence_claim_ids, DB::table('content_opportunity_evidence')->where('opportunity_id', $opportunity->id)->pluck('evidence_claim_id')->all());
        $this->assertNull(app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow));
        $this->assertSame(1, ContentOpportunity::count());
    }

    public function test_baseline_cannot_update_an_existing_article_through_model_or_raw_sql(): void
    {
        $finalization = $this->finalizedResearch();
        $snapshot = $this->inventory($finalization, [$this->inventoryItem('article')]);
        $target = DB::table('content_inventory_items')->where('snapshot_id', $snapshot->id)->value('id');
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow);
        $engine = app(EvaluateContentOpportunity::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article', 'update', $target)]);
        try {
            $engine->execute($owned);
            $this->fail('Baseline article update accepted.');
        } catch (OpportunityUnavailable $e) {
            $this->assertSame(0, ContentOpportunity::count());
        }
        $this->rejectRaw($owned, ['action' => 'update', 'target_existing_content_id' => $target]);
    }

    public function test_baseline_high_priority_and_foreign_evidence_are_rejected_by_database(): void
    {
        $foreign = $this->finalizedResearch();
        $foreignClaim = DB::table('destination_evidence_claims')->where('verification_id', $foreign->verification_id)->value('id');
        $finalization = $this->finalizedResearch();
        $this->inventory($finalization);
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow);
        $owned = app(EvaluateContentOpportunity::class)->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->rejectRaw($owned, ['priority' => 'high']);
        $this->rejectRaw($owned, ['evidence_claim_ids' => json_encode([$foreignClaim])]);
    }

    public function test_baseline_article_fingerprint_reservation_and_rollback_are_enforced(): void
    {
        $finalization = $this->finalizedResearch(sources: 2);
        $this->inventory($finalization);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, 'article')]);
        $this->evaluate($finalization);
        $opportunity = ContentOpportunity::sole();
        $claims = DB::table('destination_evidence_claims')->where('verification_id', $finalization->verification_id)->orderBy('id')->pluck('id')->all();
        $this->assertCount(2, $claims);
        $fingerprint = fn ($ids) => DB::selectOne('SELECT `content_opportunity_fingerprint`(?, NULL, \'article\', \'create\', NULL, CAST(? AS JSON)) AS `value`', [$finalization->destination_id, json_encode($ids)])->value;
        $this->assertSame($opportunity->subject_fingerprint, $fingerprint(array_reverse($claims)));
        $this->assertSame($fingerprint([$claims[0]]), $fingerprint([$claims[1]]));
        $migration = require database_path('migrations/2026_12_05_090230_create_mysql_application_schema.php');
        try {
            DB::transaction(fn () => $migration->down());
            $this->fail('Rollback erased an active baseline policy.');
        } catch (\LogicException $e) {
            $this->assertStringContainsString('immutable history', $e->getMessage());
        }
        $this->assertSame(1, ContentOpportunity::count());
    }

    private function rejectRaw($owned, array $changes): void
    {
        $p = $owned->input->payload;
        $row = $changes + [
            'evaluation_id' => $owned->evaluationId, 'finalization_id' => $p['finalization']['id'],
            'destination_id' => $p['destination']['id'], 'attempt_id' => $owned->attemptId,
            'inventory_snapshot_id' => $p['inventory']['snapshot_id'], 'locale' => null,
            'action' => 'create', 'content_type' => 'article', 'target_existing_content_id' => null,
            'priority' => 'medium', 'evidence_claim_ids' => json_encode(array_column($p['claims'], 'evidence_claim_id')),
            'created_at' => $this->researchNow,
        ];
        $calculated = DB::selectOne('SELECT `content_opportunity_fingerprint`(?, ?, ?, ?, ?, CAST(? AS JSON)) AS `fingerprint`, `content_opportunity_reason`(?, ?, CAST(? AS JSON)) AS `reason`', [
            $row['destination_id'], $row['locale'], $row['content_type'], $row['action'], $row['target_existing_content_id'], $row['evidence_claim_ids'],
            $row['evaluation_id'], $row['action'], $row['evidence_claim_ids'],
        ]);
        try {
            DB::transaction(fn () => DB::table('content_opportunities')->insert($row + ['subject_fingerprint' => $calculated->fingerprint, 'reason_code' => $calculated->reason]));
            $this->fail('Raw invalid article was accepted.');
        } catch (\PDOException $e) {
            $this->assertSame('45000', $e->errorInfo[0]);
        }
        $this->assertSame(0, ContentOpportunity::count());
    }
}
