<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\PropertyContentStatus;
use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\LocalGuidePolicy;
use App\Domain\ContentGeneration\PublicContentArticle;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Models\ContentDraft;
use App\Models\ContentDraftSection;
use App\Models\ContentStudioAccount;
use App\Models\PropertySnapshot;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Facades\URL;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\LocalGuideFixtures;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class PublicContentArticleTest extends TestCase
{
    use ContentOpportunityFixtures;
    use LocalGuideFixtures;
    use UsesResearchTestSchema;

    public function test_public_preview_excludes_audit_data_while_admin_preserves_paragraph_evidence(): void
    {
        $draft = $this->generateDraft('reputable_editorial');
        $before = $draft->getAttributes();
        $rawEvidence = DB::table('destination_local_evidence')->orderBy('id')->get()->toJson();
        Queue::fake();
        $property = PropertySnapshot::findOrFail($draft->property_snapshot_id);

        $detail = app(PropertyContentStatus::class)->detail($property->public_id);
        $public = $detail['public_article'];
        $response = $this->get($this->previewUrl($draft));

        $response->assertOk()->assertHeader('X-Robots-Tag', 'noindex, nofollow, noarchive');
        $this->assertSame(['title', 'excerpt', 'locale', 'sections', 'sources'], array_keys($public));
        foreach (['Supporting passage', 'Published travel source', 'Source checked', 'Raw museum evidence retained for reviewers.', 'evidence_hash', 'local_evidence_id', 'checked_at', 'semantic', 'scoped_units'] as $private) {
            $response->assertDontSee($private);
            $this->assertStringNotContainsString($private, json_encode($public));
        }
        $this->assertSame(['https://puebla.gob.mx/news/0'], array_column($public['sources'], 'url'));
        $this->assertSame('Patio Museum', $public['sections'][1]['paragraphs'][0]['heading']);
        $this->assertSame([], $public['sections'][1]['paragraphs'][1]['links']);
        $this->assertSame([], $public['sections'][2]['paragraphs'][0]['links']);
        $this->assertNull($public['sections'][2]['paragraphs'][0]['heading']);
        $response->assertDontSee('Places to eat')->assertDontSee('Essentials')->assertDontSee('Frequently asked questions');
        $document = new \DOMDocument;
        @$document->loadHTML($response->getContent());
        $xpath = new \DOMXPath($document);
        $this->assertSame(1, $xpath->query('//h1')->length);
        $this->assertSame(4, $xpath->query('//article//h2')->length);
        $this->assertSame(2, $xpath->query('//article//h3')->length);
        $this->assertSame(0, $xpath->query('//article//blockquote | //article//details')->length);
        $this->assertSame(2, $xpath->query('//article//a')->length);
        foreach ($xpath->query('//article//a') as $link) {
            $this->assertSame('https://puebla.gob.mx/news/0', $link->getAttribute('href'));
            $this->assertSame('_blank', $link->getAttribute('target'));
            $this->assertSame('noopener noreferrer', $link->getAttribute('rel'));
        }
        $admin = $this->get(URL::temporarySignedRoute('content-studio.show', now()->addHour(), ['draft' => $draft->id], absolute: false));
        $admin->assertSee('View evidence')->assertSee('Supporting passage: Patio Museum')->assertSee('Raw museum evidence retained for reviewers.')
            ->assertSee('Category: museum')->assertSee('Operating status: listed')->assertSee('Source checked')->assertSee('Semantic grounding: passed')
            ->assertSee('Most local evidence comes from one non-official domain');
        $this->assertSame('description', $detail['local_guide']['paragraph_evidence'][0][0][0]['label']);
        $this->assertSame(1, $detail['local_guide']['quality']['domain_count']);
        $this->assertFalse(app(PropertyContentStatus::class)->listing()['publishing_enabled']);
        $this->assertSame($before, $draft->fresh()->getAttributes());
        $this->assertSame($rawEvidence, DB::table('destination_local_evidence')->orderBy('id')->get()->toJson());
        Queue::assertNothingPushed();
    }

    public function test_one_official_domain_does_not_receive_a_non_official_concentration_warning(): void
    {
        $draft = $this->generateDraft('government');
        $property = PropertySnapshot::findOrFail($draft->property_snapshot_id);

        $detail = app(PropertyContentStatus::class)->detail($property->public_id);

        $this->assertSame(1, $detail['local_guide']['quality']['domain_count']);
        $this->assertNull($detail['local_guide']['quality']['warning']);
        $this->assertSame('passed', $detail['draft']['semantic_grounding_status']);
        $this->assertSame('needs_review', $detail['draft']['review_status']);
        $this->assertSame('not_published', $detail['draft']['publication_status']);
    }

    public function test_property_only_preview_omits_empty_local_sections_and_sources(): void
    {
        $draft = $this->generateDraft(null);

        $response = $this->get($this->previewUrl($draft));

        $response->assertSee('About the stay')->assertDontSee('Things to see and do')->assertDontSee('A suggested plan')
            ->assertDontSee('Sources')->assertDontSee('Places to eat')->assertDontSee('Essentials')->assertDontSee('Frequently asked questions');
        $this->assertSame([], app(PublicContentArticle::class)->forDraft($draft)['sources']);
    }

    public function test_editorial_preview_requires_an_unexpired_signature_and_cannot_change_draft_ids(): void
    {
        $draft = $this->generateDraft(null);

        $this->get('/content-studio/drafts/'.$draft->id.'/article')->assertForbidden();
        $this->get(URL::temporarySignedRoute('content-studio.article', now()->subMinute(), ['draft' => $draft->id], absolute: false))->assertForbidden();
        $this->get(str_replace('/'.$draft->id.'/article', '/999999/article', $this->previewUrl($draft)))->assertForbidden();
        $this->get(URL::temporarySignedRoute('content-studio.article', now()->addHour(), ['draft' => 999999], absolute: false))->assertNotFound();
    }

    public function test_website_preview_requires_studio_login_and_preserves_the_selected_draft(): void
    {
        $draft = $this->generateDraft(null);
        $before = $draft->getAttributes();
        $url = route('studio.article', ['draft' => $draft->id], absolute: false);
        $this->get($url)->assertRedirect(route('login'));
        $account = ContentStudioAccount::create(['name' => 'Preview reviewer', 'email' => 'preview@example.test', 'password' => 'Fixture-preview-password-41', 'can_review' => false]);

        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-preview-password-41'])->assertRedirect('/content-studio/dashboard');
        $this->get($url)->assertOk()->assertSee('In this story')->assertSee('Website preview')->assertSee($draft->title)
            ->assertHeader('X-Robots-Tag', 'noindex, nofollow, noarchive');

        $this->assertSame($before, $draft->fresh()->getAttributes());
        $this->assertSame('not_published', $draft->publication_status);
    }

    public function test_question_sections_use_one_faq_heading_and_all_public_text_is_escaped(): void
    {
        $draft = $this->generateDraft(null);
        $draft->title = '<script>alert("title")</script>';
        $draft->excerpt = '<img src=x onerror=alert(1)>';
        $draft->setRelation('sections', collect([
            new ContentDraftSection(['position' => 0, 'heading' => 'How many guests can stay?', 'paragraphs' => ['Six guests.']]),
            new ContentDraftSection(['position' => 1, 'heading' => 'What amenities are available?', 'paragraphs' => ['<script>alert("body")</script>']]),
            new ContentDraftSection(['position' => 2, 'heading' => 'What type of property is this?', 'paragraphs' => ['A house.']]),
        ]));

        $public = app(PublicContentArticle::class)->forDraft($draft);
        $html = view('content-studio.editorial-preview', ['publicArticle' => $public])->render();

        $this->assertSame('Frequently asked questions', $public['sections'][0]['heading']);
        $this->assertCount(1, $public['sections']);
        $this->assertCount(3, $public['sections'][0]['paragraphs']);
        $this->assertSame(1, substr_count($html, '<h1'));
        $this->assertSame(3, substr_count($html, '<h3'));
        $this->assertStringNotContainsString('<script>', $html);
        $this->assertStringNotContainsString('<img src=x', $html);
        $this->assertStringContainsString('&lt;script&gt;', $html);
    }

    private function previewUrl(ContentDraft $draft): string
    {
        return URL::temporarySignedRoute('content-studio.article', now()->addHour(), ['draft' => $draft->id], absolute: false);
    }

    private function generateDraft(?string $authority): ContentDraft
    {
        $this->fakeLocalEvidence($authority === null ? [] : [
            $this->localItem(['name' => 'Patio Museum', 'category' => 'museum', 'source_authority' => $authority,
                'description' => 'Patio Museum displays regional pottery in Puebla.', 'excerpts' => ['Raw museum evidence retained for reviewers.']]),
            $this->localItem(['name' => 'Jardin Central', 'category' => 'park', 'source_authority' => $authority,
                'description' => 'Jardin Central has a sculpture collection in Puebla.', 'excerpts' => ['Raw park evidence retained for reviewers.']]),
        ]);
        $finalization = $this->finalizedResearch($authority === null ? 0 : 1, text: $this->sourceText()."\nRaw museum evidence retained for reviewers.\nRaw park evidence retained for reviewers.");
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full', 'content_generation.policy.enabled' => true,
            'content_generation.policy.create_locale' => 'en', 'property_ingestion.source_system' => '9bnb_main_website']);
        app(RecordContentGenerationPolicy::class)->handle(LocalGuidePolicy::apply(config('content_generation.policy')));
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $property = app(StorePropertySnapshot::class)->handle([
            'source_system' => '9bnb_main_website', 'source_property_id' => 'editorial-property', 'title' => 'Casa Patio', 'property_type' => 'House',
            'property_status' => 'listed', 'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX', 'bedrooms' => 3,
            'bathrooms' => 2, 'guest_capacity' => 6, 'amenities' => ['Kitchen', 'Patio', 'Garden'],
            'description' => 'Casa Patio is a house in Puebla with a kitchen, a dining room, a living room, a patio, and a garden. The kitchen contains a stove, an oven, a refrigerator, a sink, cupboards, and a preparation counter. The dining room contains a wooden table and dining chairs. The living room contains a sofa, armchairs, a coffee table, bookshelves, lamps, and framed prints. The patio contains outdoor chairs and a table. The garden contains trees, shrubs, potted plants, stone paths, flower beds, and a small ornamental pond.',
            'source_updated_at' => $this->researchNow->subHour()->toIso8601String(),
        ], $finalization->destination_id);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                $sections = [['heading' => 'About the stay', 'paragraphs' => [['text' => collect($input->payload['property']['facts'])->firstWhere('path', 'description')['value'],
                    'property_fact_paths' => ['description'], 'evidence_claim_ids' => [], 'local_evidence_ids' => []]]]];
                $items = $input->payload['local_guide']['items'];
                if ($items !== []) {
                    $sections[] = ['heading' => 'Things to see and do', 'paragraphs' => array_map(fn ($item) => [
                        'text' => $item['description'], 'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => [$item['local_evidence_id']],
                    ], $items)];
                    $sections[] = ['heading' => 'A suggested plan', 'paragraphs' => [['text' => 'You could consider Patio Museum, then Jardin Central.',
                        'property_fact_paths' => [], 'evidence_claim_ids' => [], 'local_evidence_ids' => array_column($items, 'local_evidence_id')]]];
                }

                return ['title' => 'Casa Patio in Puebla', 'excerpt' => 'Property details for Casa Patio in Puebla.', 'sections' => $sections];
            }
        });
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', $this->researchNow);
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, $this->researchNow);
        $engine = app(EvaluateContentGeneration::class);
        $this->assertTrue($engine->execute($engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow)));

        return ContentDraft::where('request_id', $request->id)->sole();
    }
}
