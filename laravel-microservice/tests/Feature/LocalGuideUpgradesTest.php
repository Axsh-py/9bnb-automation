<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\PropertyContentStatus;
use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\FinishContentGenerationAttempt;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\LocalGuideDraftSources;
use App\Domain\ContentGeneration\LocalGuidePolicy;
use App\Domain\ContentGeneration\LocalGuideUpgrades;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\DestinationIntelligence\FindDestinationsDueForResearch;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Models\ContentDraft;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\LocalGuideFixtures;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class LocalGuideUpgradesTest extends TestCase
{
    use ContentOpportunityFixtures;
    use LocalGuideFixtures;
    use UsesResearchTestSchema;

    public function test_authorized_upgrade_reuses_research_preserves_history_and_creates_only_one_new_draft(): void
    {
        [$property, $old] = $this->existingArticle(true);
        $before = $old->getAttributes();
        $upgrades = app(LocalGuideUpgrades::class);
        $this->artisan('content:upgrade-local-guides')->assertSuccessful();
        $this->assertDatabaseCount('content_local_guide_upgrades', 0);
        $this->assertCount(1, $upgrades->candidates());
        $id = $upgrades->plan($property->id, 'test:operator', $this->researchNow);
        $this->assertSame('upgrade_queued', app(PropertyContentStatus::class)->listing()['data'][0]['local_guide_status']);
        $this->assertSame('updating', app(PropertyContentStatus::class)->listing()['data'][0]['status']);
        $this->assertSame($id, $upgrades->plan($property->id, 'test:operator', $this->researchNow));
        $this->assertSame(1, $upgrades->dispatch($this->researchNow));
        $this->assertSame(0, $upgrades->dispatch($this->researchNow));
        $result = DB::table('content_local_guide_upgrade_results')->sole();
        $draft = $this->generate($result->request_id);

        $this->assertSame($before, $old->fresh()->getAttributes());
        $this->assertSame('needs_review', $draft->review_status);
        $this->assertSame('not_published', $draft->publication_status);
        $this->assertStringContainsString('Patio Restaurant', $draft->body_markdown);
        $guide = app(LocalGuideDraftSources::class)->forDraft($draft->id);
        $source = $guide['paragraph_links'][0][1][0];
        $this->assertSame($source['url'].'#:~:text=Patio%20Restaurant', $source['supports'][0]['locate_url']);
        $this->assertSame('available', app(PropertyContentStatus::class)->listing()['data'][0]['local_guide_status']);
        $this->assertDatabaseCount('content_generation_requests', 2);
        $this->assertDatabaseCount('content_draft_review_events', 1);
        $this->assertSame($old->id, DB::table('content_property_draft_contexts')->where('request_id', $result->request_id)->value('parent_draft_id'));
        $this->assertSame(0, DB::table('content_studio_access_grants')->whereNull('revoked_at')->count());
        $this->assertSame([], $upgrades->candidates());
        $progress = $upgrades->status();
        $this->assertCount(1, $progress);
        $this->assertSame($draft->id, $progress[0]->draft_id);
        $this->assertSame(1, $progress[0]->local_items);
        $this->artisan('content:upgrade-local-guides', ['--status' => true])->assertSuccessful();
        $this->assertNull(app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow));
        try {
            DB::transaction(fn () => DB::table('content_local_guide_upgrades')->where('id', $id)->delete());
            $this->fail('Upgrade authorization was deleted.');
        } catch (QueryException $error) {
            $this->assertStringContainsString('immutable content audit', $error->getMessage());
        }
    }

    public function test_missing_research_preserves_the_existing_article_and_waits_without_resetting_destination_state(): void
    {
        [$property, $old] = $this->existingArticle(false);
        $before = $old->getAttributes();
        $at = $this->researchNow->addSecond();
        $upgrades = app(LocalGuideUpgrades::class);
        $state = DB::table('destination_research_states')->where('destination_id', $property->destination_id)->sole();
        $upgrades->plan($property->id, 'test:operator', $at);

        $this->assertTrue(app(FindDestinationsDueForResearch::class)->query($at)->where('destination_id', $property->destination_id)->exists());
        $this->assertSame((array) $state, (array) DB::table('destination_research_states')->where('destination_id', $property->destination_id)->sole());
        $this->assertSame(0, $upgrades->dispatch($at->addMinutes(44)));
        $this->assertDatabaseCount('content_generation_requests', 1);
        $this->travelTo($at->addMinutes(45));
        $this->assertSame(0, $upgrades->dispatch(CarbonImmutable::now()));
        $this->assertSame($before, $old->fresh()->getAttributes());
        $this->assertDatabaseCount('content_generation_requests', 1);
        $this->assertDatabaseCount('content_local_guide_upgrade_results', 0);
        $this->assertSame('waiting_for_evidence', app(PropertyContentStatus::class)->listing()['data'][0]['local_guide_status']);
    }

    public function test_property_change_while_waiting_supersedes_upgrade_without_regenerating_old_facts(): void
    {
        [$property] = $this->existingArticle(false);
        $upgrades = app(LocalGuideUpgrades::class);
        $upgrades->plan($property->id, 'test:operator', $this->researchNow);
        app(StorePropertySnapshot::class)->handle(array_replace($property->attributesToArray(), ['bedrooms' => 4,
            'source_updated_at' => $this->researchNow->toIso8601String()]), $property->destination_id);

        $this->assertSame(0, $upgrades->dispatch($this->researchNow));
        $this->assertDatabaseHas('content_local_guide_upgrade_results', ['status' => 'superseded', 'request_id' => null]);
        $this->assertDatabaseCount('content_generation_requests', 1);
        $this->assertDatabaseCount('content_draft_review_events', 0);
    }

    public function test_exhausted_upgrade_retains_three_failure_budget_without_creating_another_request(): void
    {
        [$property] = $this->existingArticle(true);
        $upgrades = app(LocalGuideUpgrades::class);
        $upgrades->plan($property->id, 'test:operator', $this->researchNow);
        $this->assertSame(1, $upgrades->dispatch($this->researchNow));
        $request = DB::table('content_local_guide_upgrade_results')->sole()->request_id;
        $at = $this->researchNow;
        for ($attempt = 1; $attempt <= 3; $attempt++) {
            $this->travelTo($at);
            $evaluation = app(ClaimContentGeneration::class)->handle($request, $at);
            // A counted failure: provider timeouts now defer without spending this budget (see ContentGenerationPlannedTest).
            app(FinishContentGenerationAttempt::class)->fail($evaluation->id, $evaluation->ownership_token, $at, 'generator_invalid_response');
            $evaluation->refresh();
            if ($attempt < 3) {
                $this->assertSame(900, (int) $at->diffInSeconds($evaluation->retry_at));
                $at = $evaluation->retry_at;
            }
        }
        $this->assertSame('exhausted', $evaluation->status);
        $this->assertSame(3, $evaluation->failure_count);
        $this->assertSame(0, $upgrades->dispatch($at->addHour()));
        $this->assertSame([], $upgrades->candidates());
        $this->assertDatabaseCount('content_generation_requests', 2);
    }

    public function test_waiting_property_does_not_block_a_ready_property_in_a_bounded_dispatch_batch(): void
    {
        [$waiting] = $this->existingArticle(false);
        $upgrades = app(LocalGuideUpgrades::class);
        $waitingId = $upgrades->plan($waiting->id, 'test:operator', $this->researchNow);
        [$ready] = $this->existingArticle(true, 'ready-property', 'Casa Garden');
        $readyId = $upgrades->plan($ready->id, 'test:operator', $this->researchNow);

        $this->assertSame(1, $upgrades->dispatch($this->researchNow, 1));
        $this->assertDatabaseHas('content_local_guide_upgrade_results', ['upgrade_id' => $readyId, 'status' => 'requested']);
        $this->assertDatabaseMissing('content_local_guide_upgrade_results', ['upgrade_id' => $waitingId]);
    }

    public function test_enabled_rollout_automatically_upgrades_an_existing_property_only_once(): void
    {
        [$property] = $this->existingArticle(true);
        config(['local_guide.upgrade_existing' => true]);
        $upgrades = app(LocalGuideUpgrades::class);

        $this->assertSame(1, $upgrades->dispatch($this->researchNow));
        $this->assertSame(0, $upgrades->dispatch($this->researchNow));
        $this->assertDatabaseCount('content_local_guide_upgrades', 1);
        $this->assertDatabaseHas('content_local_guide_upgrades', ['property_snapshot_id' => $property->id, 'requested_by' => 'automation:local-guide-upgrade']);
        $this->assertDatabaseCount('content_generation_requests', 2);
    }

    protected function existingArticle(bool $local, string $sourceId = 'upgrade-property', string $name = 'Casa Patio'): array
    {
        $this->fakeLocalEvidence($local ? [$this->localItem()] : []);
        $finalization = $this->finalizedResearch($local ? 1 : 0);
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full', 'content_generation.policy.enabled' => true,
            'local_guide.upgrade_existing' => false,
            'content_generation.policy.limits.min_words' => 80,
            'content_generation.policy.create_locale' => 'en', 'property_ingestion.source_system' => '9bnb_main_website']);
        app(RecordContentGenerationPolicy::class)->handle(config('content_generation.policy'));
        $property = app(StorePropertySnapshot::class)->handle([
            'source_system' => '9bnb_main_website', 'source_property_id' => $sourceId, 'title' => $name, 'property_type' => 'House',
            'property_status' => 'listed', 'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX', 'bedrooms' => 3,
            'bathrooms' => 2, 'guest_capacity' => 6, 'amenities' => ['Kitchen', 'Patio', 'Garden'],
            'description' => $name.' is a house in Puebla with a kitchen, a dining room, a living room, a patio, and a garden. The kitchen contains a stove, an oven, a refrigerator, a sink, cupboards, and a preparation counter. The dining room contains a wooden table and dining chairs. The living room contains a sofa, armchairs, a coffee table, bookshelves, lamps, and framed prints. The patio contains outdoor chairs and a table. The garden contains trees, shrubs, potted plants, stone paths, flower beds, and a small ornamental pond. The house also has bedrooms, bathrooms, storage cupboards, and a laundry room.',
            'source_updated_at' => $this->researchNow->subHour()->toIso8601String(),
        ], $finalization->destination_id);
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow);
        $old = $this->generate($request->id);
        app(RecordContentGenerationPolicy::class)->handle(LocalGuidePolicy::apply(config('content_generation.policy')));

        return [$property, $old];
    }

    private function generate(int $request): ContentDraft
    {
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                $local = isset($input->payload['policy']['local_guide']);
                $paragraphs = [['text' => collect($input->payload['property']['facts'])->firstWhere('path', 'description')['value'],
                    'property_fact_paths' => ['description'], 'evidence_claim_ids' => [], ...($local ? ['local_evidence_ids' => []] : [])]];
                foreach ($input->payload['local_guide']['items'] ?? [] as $item) {
                    $paragraphs[] = ['text' => $item['description'], 'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => [$item['local_evidence_id']]];
                }

                return ['title' => collect($input->payload['property']['facts'])->firstWhere('path', 'title')['value'].' in Puebla', 'excerpt' => 'Recorded details of a house in Puebla.',
                    'sections' => [['heading' => $local ? 'Property details' : 'Property overview', 'paragraphs' => $paragraphs]]];
            }
        });
        $evaluation = app(ClaimContentGeneration::class)->handle($request, CarbonImmutable::now());
        $engine = app(EvaluateContentGeneration::class);
        $this->assertTrue($engine->execute($engine->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now())));

        return ContentDraft::where('request_id', $request)->sole();
    }
}
