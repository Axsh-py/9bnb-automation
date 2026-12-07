<?php

namespace Tests\Feature;

use App\Domain\SeoContentPlanning\DeterministicSeoStructure;
use App\Domain\SeoContentPlanning\PlanningUnavailable;
use App\Domain\SeoContentPlanning\ValidateSeoPlanResponse;
use Illuminate\Support\Facades\DB;
use Tests\Support\SeoPlanningFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class SeoEditorialQualityTest extends TestCase
{
    use SeoPlanningFixtures;
    use UsesResearchTestSchema;

    public function test_locale_catalogue_does_not_copy_raw_evidence_and_foreign_text_fails_both_validators(): void
    {
        $opportunity = $this->seoOpportunity('article');
        $this->seoPolicy();
        $owned = $this->ownedSeo($opportunity);
        $claim = $owned->input->payload['claims'][0];
        $this->assertNotContains($claim['statement'], array_column($owned->input->payload['catalogue']['phrases'], 'text'));
        $response = app(DeterministicSeoStructure::class)->handle($owned->input);
        $response['meta_description'] = ['text' => $claim['statement'], 'evidence_claim_ids' => [$claim['evidence_claim_id']]];
        $this->assertSame(0, DB::selectOne('SELECT `seo_validate_response`(CAST(? AS JSON), CAST(? AS JSON)) AS `valid`', [$owned->input->json(), json_encode($response)])->valid);
        $this->expectException(PlanningUnavailable::class);
        app(ValidateSeoPlanResponse::class)->handle(json_encode($response), $owned->input);
    }

    public function test_configured_non_english_locale_is_used_without_geographic_language_guessing(): void
    {
        $opportunity = $this->seoOpportunity('article');
        $this->seoPolicy(['create_locale' => 'es', 'locales' => ['es' => [
            'topics' => ['Información para visitar {destination}'], 'headings' => ['Información del destino'],
            'questions' => ['¿Qué deben saber los visitantes de {destination}?'],
        ]]]);
        $owned = $this->ownedSeo($opportunity);
        $response = app(DeterministicSeoStructure::class)->handle($owned->input);
        $this->assertSame('es', $owned->input->payload['locale']);
        $this->assertSame('Información para visitar Puebla', $response['seo_title']['text']);
        $this->assertSame($response, app(ValidateSeoPlanResponse::class)->handle(json_encode($response), $owned->input));
    }

    public function test_slug_uses_public_names_and_omits_internal_keys_and_repeated_place_tokens(): void
    {
        $opportunity = $this->seoOpportunity('article');
        DB::table('destinations')->where('id', $opportunity->destination_id)->update(['city' => 'San José', 'region' => 'San José']);
        $this->seoPolicy();
        $owned = $this->ownedSeo($opportunity);
        $slug = DB::selectOne('SELECT seo_slug_candidate(?,?,100) AS slug', [$opportunity->id, $owned->input->payload['inventory']['snapshot_id']])->slug;
        $this->assertSame('san-jose', $slug);
        $this->assertSame($slug, DB::selectOne('SELECT seo_slug_candidate(?,?,100) AS slug', [$opportunity->id, $owned->input->payload['inventory']['snapshot_id']])->slug);
    }
}
