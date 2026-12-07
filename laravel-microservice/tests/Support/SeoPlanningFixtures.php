<?php

namespace Tests\Support;

use App\Domain\SeoContentPlanning\ClaimSeoContentPlan;
use App\Domain\SeoContentPlanning\DeterministicSeoStructure;
use App\Domain\SeoContentPlanning\EvaluateSeoContentPlan;
use App\Domain\SeoContentPlanning\OwnedSeoPlanning;
use App\Domain\SeoContentPlanning\PlanningInput;
use App\Domain\SeoContentPlanning\RecordSeoPlanningPolicy;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Models\ContentOpportunity;
use App\Models\SeoContentPlanningPolicy;
use Carbon\CarbonImmutable;
use Illuminate\Http\Client\Factory;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;

trait SeoPlanningFixtures
{
    use ContentOpportunityFixtures;

    protected function seoPolicy(array $overrides = []): SeoContentPlanningPolicy
    {
        config(['seo_content_planning.enabled' => true]);
        $policy = array_replace(config('seo_content_planning.policy'), ['enabled' => true, 'create_locale' => 'en'], $overrides);

        return app(RecordSeoPlanningPolicy::class)->handle($policy);
    }

    protected function seoOpportunity(string $type = 'destination_guide', string $action = 'create', ?string $classification = null, ?array $item = null): ContentOpportunity
    {
        $finalization = $this->finalizedResearch(classification: $classification ?? (in_array($type, ['article', 'faq'], true) ? 'new_meaningful' : null));
        $items = $action === 'create' ? [] : [$item ?? array_replace($this->inventoryItem($type), ['locale' => 'en'])];
        $this->inventory($finalization, $items);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, $type, $action, $action === 'update' ? $input['candidates'][0]['id'] : null,
            $classification === 'new_nonmeaningful' ? 'low' : 'medium')]);
        $evaluation = $this->evaluate($finalization);
        Http::swap(new Factory);
        Http::preventStrayRequests();

        return ContentOpportunity::where('evaluation_id', $evaluation->id)->sole();
    }

    protected function ownedSeo(ContentOpportunity $opportunity): OwnedSeoPlanning
    {
        $evaluation = app(ClaimSeoContentPlan::class)->handle($opportunity->id, CarbonImmutable::now());
        $this->assertNotNull($evaluation);
        $owned = app(EvaluateSeoContentPlan::class)->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now());
        $this->assertNotNull($owned);

        return $owned;
    }

    protected function fakeSeo(?callable $callback = null): void
    {
        Http::swap(new Factory);
        Http::preventStrayRequests();
        Http::fake([AnthropicDestinationResearchProvider::ENDPOINT => function ($request) use ($callback) {
            $this->assertSame(0, DB::transactionLevel());
            $this->assertArrayNotHasKey('tools', $request->data());
            $this->assertArrayNotHasKey('tool_choice', $request->data());
            $input = new PlanningInput(json_decode($request['messages'][0]['content'], true));
            $response = $callback === null ? app(DeterministicSeoStructure::class)->handle($input) : $callback($input, $request);

            return Http::response(['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
                'content' => [['type' => 'text', 'text' => json_encode($response, JSON_THROW_ON_ERROR)]]]);
        }]);
    }

    protected function upstreamAudit(): array
    {
        $tables = ['destination_research_states', 'destination_research_runs', 'destination_evidence_verifications',
            'destination_evidence_assessments', 'destination_research_fallbacks', 'destination_research_finalizations',
            'content_opportunity_evaluations', 'content_opportunity_attempts', 'content_opportunities', 'content_opportunity_evidence'];
        $audit = [];
        foreach ($tables as $table) {
            $audit[$table] = DB::table($table)->get()
                ->map(fn ($row) => (array) $row)
                ->sortBy(fn (array $row) => json_encode($row, JSON_THROW_ON_ERROR))
                ->values()->all();
        }

        return $audit;
    }
}
