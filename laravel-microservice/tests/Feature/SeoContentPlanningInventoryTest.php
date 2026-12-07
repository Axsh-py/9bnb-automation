<?php

namespace Tests\Feature;

use App\Domain\SeoContentPlanning\ClaimSeoContentPlan;
use App\Domain\SeoContentPlanning\DeterministicSeoStructure;
use App\Domain\SeoContentPlanning\DispatchSeoContentPlans;
use App\Domain\SeoContentPlanning\EvaluateSeoContentPlan;
use App\Domain\SeoContentPlanning\PlanningInput;
use App\Models\ContentInventoryItem;
use App\Models\ContentOpportunity;
use App\Models\DestinationResearchFinalization;
use App\Models\SeoContentPlan;
use App\Models\SeoContentPlanEvaluation;
use App\Models\SeoContentPlanInput;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\SeoPlanningFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class SeoContentPlanningInventoryTest extends TestCase
{
    use SeoPlanningFixtures;
    use UsesResearchTestSchema;

    private function replaceInventory(ContentOpportunity $opportunity, array $items): void
    {
        $this->travelTo(CarbonImmutable::now()->addSecond());
        $this->inventory(DestinationResearchFinalization::findOrFail($opportunity->finalization_id), $items);
    }

    public function test_update_resolves_new_snapshot_by_stable_identity_preserves_locale_and_url(): void
    {
        $item = array_replace($this->inventoryItem(), ['locale' => 'en', 'canonical_url' => 'https://cms.example/preview?token=secret-preview-fixture', 'publication_status' => 'draft']);
        $opportunity = $this->seoOpportunity(action: 'update', item: $item);
        $this->seoPolicy(['create_locale' => null]);
        $this->replaceInventory($opportunity, [array_replace($item, ['title' => 'Revised destination title'])]);
        $owned = $this->ownedSeo($opportunity);
        $this->assertNotSame($opportunity->target_existing_content_id, $owned->input->payload['target']['id']);
        $this->assertSame('en', $owned->input->payload['locale']);
        $this->fakeSeo(function (PlanningInput $input, $request) use ($item) {
            $wire = json_encode($request->data());
            $this->assertStringNotContainsString('canonical_url', $wire);
            $this->assertStringNotContainsString('cms.example', $wire);
            $this->assertStringNotContainsString('secret-preview-fixture', $wire);
            $this->assertSame(SeoContentPlanInput::sole()->payload, $input->payload);
            $this->assertSame($item['canonical_url'], ContentInventoryItem::findOrFail($input->payload['target']['id'])->canonical_url);

            return app(DeterministicSeoStructure::class)->handle($input);
        });
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($owned));
        $plan = SeoContentPlan::sole();
        $this->assertTrue($plan->preserve_existing_slug);
        $this->assertNull($plan->slug_candidate);
        $this->assertSame('update', $plan->action);
        $this->assertSame('en', $plan->locale);
        $this->assertSame($owned->input->payload['target']['id'], $plan->target_content_id);
    }

    public static function targetConflicts(): array
    {
        return ['deleted' => ['deleted'], 'archived' => ['archived'], 'missing' => ['missing'], 'different ID same title' => ['identity'],
            'changed locale' => ['locale'], 'changed type' => ['type']];
    }

    #[DataProvider('targetConflicts')]
    public function test_unavailable_exact_update_target_requires_reconciliation_without_ai(string $change): void
    {
        $item = array_replace($this->inventoryItem(), ['locale' => 'en']);
        $opportunity = $this->seoOpportunity(action: 'update', item: $item);
        $this->seoPolicy();
        $items = match ($change) {
            'missing' => [], 'identity' => [array_replace($item, ['external_content_id' => 'another-item'])],
            'locale' => [array_replace($item, ['locale' => 'es'])], 'type' => [array_replace($item, ['content_type' => 'article'])],
            default => [array_replace($item, ['publication_status' => $change])],
        };
        $this->replaceInventory($opportunity, $items);
        $evaluation = app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now());
        $this->assertNull(app(EvaluateSeoContentPlan::class)->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now()));
        $this->assertSame('reconciliation_required', $evaluation->fresh()->status);
        $this->assertSame('target_unavailable', $evaluation->fresh()->reason_code);
        $this->assertSame('update', $opportunity->fresh()->action);
        $this->assertSame(0, SeoContentPlan::count());
        $this->assertSame(0, $evaluation->fresh()->failure_count);
        Http::assertNothingSent();
    }

    public function test_manual_singleton_create_conflict_never_changes_action_and_can_reconcile_after_inventory_recovery(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy(['mode' => 'deterministic']);
        $this->replaceInventory($opportunity, [array_replace($this->inventoryItem(), ['locale' => 'es'])]);
        $evaluation = app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now());
        $this->assertNull(app(EvaluateSeoContentPlan::class)->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now()));
        $this->assertSame('singleton_conflict', $evaluation->fresh()->reason_code);
        $this->assertSame('reconciliation_required', $evaluation->fresh()->status);
        $this->travelTo($evaluation->fresh()->retry_at);
        Bus::fake();
        $this->assertSame(0, app(DispatchSeoContentPlans::class)->handle(CarbonImmutable::now()));
        $this->replaceInventory($opportunity, []);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($this->ownedSeo($opportunity)));
        $this->assertSame('create', SeoContentPlan::sole()->action);
        Http::assertNothingSent();
    }

    public function test_inventory_change_during_ai_discards_every_plan_row_and_retry_uses_new_snapshot(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy();
        $owned = $this->ownedSeo($opportunity);
        $this->fakeSeo(function (PlanningInput $input) use ($opportunity) {
            $this->replaceInventory($opportunity, []);

            return app(DeterministicSeoStructure::class)->handle($input);
        });
        $this->assertFalse(app(EvaluateSeoContentPlan::class)->execute($owned));
        $evaluation = SeoContentPlanEvaluation::sole();
        $this->assertSame('inventory_changed', $evaluation->reason_code);
        $this->assertSame(0, $evaluation->failure_count);
        $this->assertSame(0, SeoContentPlan::count());
        $this->travelTo($evaluation->retry_at);
        $next = $this->ownedSeo($opportunity);
        $this->assertNotSame($owned->input->payload['inventory']['snapshot_id'], $next->input->payload['inventory']['snapshot_id']);
        $this->fakeSeo();
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($next));
        $this->assertSame(2, SeoContentPlanInput::count());
    }

    public function test_stale_inventory_before_begin_waits_and_makes_zero_calls(): void
    {
        $opportunity = $this->seoOpportunity();
        $this->seoPolicy();
        $this->travelTo($this->researchNow->addDays(2));
        $evaluation = app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now());
        $this->assertNull(app(EvaluateSeoContentPlan::class)->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now()));
        $this->assertSame('inventory_wait', $evaluation->fresh()->status);
        $this->assertSame('inventory_unavailable', $evaluation->fresh()->reason_code);
        $this->assertSame(0, SeoContentPlanInput::count());
        Http::assertNothingSent();
    }

    public function test_create_slug_detects_current_inventory_collision_without_exposing_url(): void
    {
        $opportunity = $this->seoOpportunity(type: 'article');
        $this->seoPolicy(['mode' => 'deterministic']);
        $owned = $this->ownedSeo($opportunity);
        $candidate = DB::selectOne('SELECT seo_slug_candidate(?,?,100) AS slug', [$opportunity->id, $owned->input->payload['inventory']['snapshot_id']])->slug;
        $this->replaceInventory($opportunity, [array_replace($this->inventoryItem('article'), ['canonical_url' => 'https://cms.example/'.$candidate.'?token=private'])]);
        $this->assertFalse(app(EvaluateSeoContentPlan::class)->execute($owned));
        $this->travelTo(SeoContentPlanEvaluation::sole()->retry_at);
        $this->assertTrue(app(EvaluateSeoContentPlan::class)->execute($this->ownedSeo($opportunity)));
        $this->assertSame($candidate.'-1', SeoContentPlan::sole()->slug_candidate);
        Http::assertNothingSent();
    }
}
