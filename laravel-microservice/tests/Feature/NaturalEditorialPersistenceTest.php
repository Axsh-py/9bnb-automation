<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\EnsureLocalGuideResearch;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use Illuminate\Support\Facades\DB;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\EditorialCompositionFixtures;
use Tests\Support\LocalGuideFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class NaturalEditorialPersistenceTest extends TestCase
{
    use ContentOpportunityFixtures;
    use EditorialCompositionFixtures;
    use LocalGuideFixtures;
    use UsesResearchTestSchema;

    public function test_current_composition_policies_wait_for_missing_local_research_before_the_bounded_fallback(): void
    {
        $this->fakeLocalEvidence([]);
        $finalization = $this->finalizedResearch(0);
        foreach ([EditorialCompositionPolicy::COMPACT_VERSION, EditorialCompositionPolicy::GROUNDED_VERSION, EditorialCompositionPolicy::NATURAL_VERSION, EditorialCompositionPolicy::DEVELOPED_VERSION] as $version) {
            app(RecordContentGenerationPolicy::class)->handle(SharedEditorialWritingPolicy::apply($this->compositionInput()->payload['policy'], $version));
            $property = app(StorePropertySnapshot::class)->handle([
                'source_system' => '9bnb_main_website', 'source_property_id' => $version, 'title' => 'Casa Patio',
                'property_type' => 'House', 'property_status' => 'listed', 'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
                'source_updated_at' => $this->researchNow->subHour()->toIso8601String(),
            ], $finalization->destination_id);
            $research = app(EnsureLocalGuideResearch::class);
            $this->assertFalse($research->ready($property, $this->researchNow->addSecond()), $version);
            $this->assertFalse($research->ready($property, $this->researchNow->addMinutes(44)), $version);
            $this->assertTrue($research->ready($property, $this->researchNow->addMinutes(46)), $version);
            $this->assertSame(1, DB::table('content_local_research_demands')->where('property_snapshot_id', $property->id)->count());
        }
        $this->assertDatabaseCount('content_generation_requests', 0);
    }

    public function test_natural_policy_reuses_fresh_completed_local_research_without_another_demand(): void
    {
        $this->fakeLocalEvidence([$this->localItem()]);
        $finalization = $this->finalizedResearch(1);
        app(RecordContentGenerationPolicy::class)->handle(SharedEditorialWritingPolicy::apply($this->compositionInput()->payload['policy'], EditorialCompositionPolicy::NATURAL_VERSION));
        $property = app(StorePropertySnapshot::class)->handle([
            'source_system' => '9bnb_main_website', 'source_property_id' => 'fresh-natural-property', 'title' => 'Casa Patio',
            'property_type' => 'House', 'property_status' => 'listed', 'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'source_updated_at' => $this->researchNow->subHour()->toIso8601String(),
        ], $finalization->destination_id);

        $this->assertTrue(app(EnsureLocalGuideResearch::class)->ready($property, $this->researchNow));
        $this->assertDatabaseCount('content_local_research_demands', 0);
        $this->assertDatabaseCount('content_generation_requests', 0);
    }

    public function test_natural_policy_is_stored_with_identical_v44_semantic_scope_and_no_draft(): void
    {
        $payload = $this->compositionInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::NATURAL_VERSION);
        $policy = app(RecordContentGenerationPolicy::class)->handle($payload['policy']);
        $article = json_encode($this->cleanComposition(), JSON_THROW_ON_ERROR);
        $next = DB::selectOne('SELECT `semantic_scoped_units`(CAST(? AS JSON), CAST(? AS JSON)) AS `units`', [json_encode($payload), $article]);
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::GROUNDED_VERSION);
        $prior = DB::selectOne('SELECT `semantic_scoped_units`(CAST(? AS JSON), CAST(? AS JSON)) AS `units`', [json_encode($payload), $article]);

        $this->assertSame(EditorialCompositionPolicy::NATURAL_VERSION, $policy->version);
        $this->assertSame(json_decode($prior->units, true), json_decode($next->units, true));
        $this->assertDatabaseCount('content_drafts', 0);
        $this->assertDatabaseCount('content_generation_requests', 0);
    }

    public function test_database_refuses_a_forged_natural_writer_fingerprint(): void
    {
        $policy = SharedEditorialWritingPolicy::apply($this->compositionInput()->payload['policy'], EditorialCompositionPolicy::NATURAL_VERSION);
        $policy['editorial_writing']['prompt_sha256'] = str_repeat('0', 64);

        $this->assertSame(0, DB::selectOne('SELECT `editorial_writing_policy_valid`(CAST(? AS JSON)) AS `valid`', [json_encode($policy)])->valid);
        $this->assertDatabaseCount('content_generation_policies', 0);
    }

    public function test_developed_policy_preserves_exact_semantic_scope_and_rejects_changed_contracts(): void
    {
        $payload = $this->compositionInput()->payload;
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::DEVELOPED_VERSION);
        $policy = app(RecordContentGenerationPolicy::class)->handle($payload['policy']);
        $article = json_encode($this->cleanComposition(), JSON_THROW_ON_ERROR);
        $next = DB::selectOne('SELECT `semantic_scoped_units`(CAST(? AS JSON), CAST(? AS JSON)) AS `units`', [json_encode($payload), $article]);
        $payload['policy'] = SharedEditorialWritingPolicy::apply($payload['policy'], EditorialCompositionPolicy::NATURAL_VERSION);
        $previous = DB::selectOne('SELECT `semantic_scoped_units`(CAST(? AS JSON), CAST(? AS JSON)) AS `units`', [json_encode($payload), $article]);

        $this->assertSame(EditorialCompositionPolicy::DEVELOPED_VERSION, $policy->version);
        $this->assertSame(json_decode($previous->units, true), json_decode($next->units, true));
        $forged = $policy->policy;
        $forged['editorial_composition']['max_rewrites'] = 5;
        $this->assertSame(0, DB::selectOne('SELECT `editorial_writing_policy_valid`(CAST(? AS JSON)) AS `valid`', [json_encode($forged)])->valid);
        $this->assertDatabaseCount('content_drafts', 0);
    }
}
