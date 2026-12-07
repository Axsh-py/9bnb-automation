<?php

namespace Tests\Feature;

use App\Domain\ContentAutomation\DemoJournal;
use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\EvaluateContentGeneration;
use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentGeneration\GenerationInput;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\ContentGeneration\RequestAutomaticPropertyDraft;
use App\Domain\ContentGeneration\SemanticGroundingVerifier;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Models\ContentDraft;
use App\Models\ContentStudioAccount;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Str;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\PassingSemanticVerifier;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class DemoJournalTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    public function test_demo_and_update_endpoints_require_an_active_studio_session(): void
    {
        $url = '/content-studio/demo/stories/'.Str::uuid();
        $this->get('/content-studio/demo')->assertRedirect('/login');
        $this->get($url)->assertRedirect('/login');
        $this->getJson('/content-studio/demo/updates')->assertUnauthorized();
        $this->signIn();
        $this->get('/content-studio/demo')->assertSee('The first story is on its way.');
        $this->get($url)->assertNotFound();
        DB::table('content_studio_access_grants')->where('id', session('studio_grant_id'))->update(['revoked_at' => now()]);
        $this->getJson('/content-studio/demo/updates')->assertUnauthorized();
    }

    public function test_real_saved_article_is_readable_without_publishing_or_triggering_paid_work(): void
    {
        $property = $this->property();
        $draft = $this->generate($property);
        $before = $draft->getRawOriginal();
        $this->signIn();
        Queue::fake();
        Http::preventStrayRequests();

        $index = $this->get('/content-studio/demo');
        $index->assertOk()->assertSee($draft->title)->assertSee('Casa Patio')->assertSee('DEMO WEBSITE')
            ->assertHeader('X-Robots-Tag', 'noindex, nofollow, noarchive');
        $this->assertStringContainsString('no-store', $index->headers->get('Cache-Control'));
        $article = $this->get('/content-studio/demo/stories/'.$property->public_id);
        $article->assertOk()->assertSee('About the stay')->assertSee($property->description)
            ->assertDontSee('ownership_token')->assertDontSee('semantic')->assertDontSee('publication_status');
        $document = new \DOMDocument;
        @$document->loadHTML($article->getContent());
        $xpath = new \DOMXPath($document);
        $this->assertSame(1, $xpath->query('//h1')->length);
        $this->assertSame(1, $xpath->query('//article[@id="article"]')->length);
        $article->assertSee('Destination illustration')->assertSee('Mobile article sections');
        $this->assertSame($before, $draft->fresh()->getRawOriginal());
        $this->assertSame('not_published', $draft->publication_status);
        $this->assertDatabaseCount('content_generation_requests', 1);
        $this->assertDatabaseCount('content_draft_review_events', 0);
        Queue::assertNothingPushed();
    }

    public function test_filters_and_pagination_cover_current_properties_without_test_or_other_source_leaks(): void
    {
        $property = $this->property();
        for ($i = 1; $i <= 12; $i++) {
            $this->property(['source_property_id' => 'journal-'.$i, 'title' => 'Casa Patio '.$i], $property->destination_id);
        }
        $hidden = $this->property(['source_property_id' => 'hidden__demo', 'title' => 'Hidden fixture'], $property->destination_id);
        $other = $this->property(['source_system' => 'other-source', 'source_property_id' => 'external', 'title' => 'External secret'], $property->destination_id);
        $this->signIn();

        $first = $this->get('/content-studio/demo?city=Puebla&q=Casa');
        $first->assertOk()->assertViewHas('stories', fn ($stories) => $stories->total() === 13 && $stories->count() === 12)
            ->assertSee('Next')->assertSee('city=Puebla', false)->assertDontSee('Hidden fixture')->assertDontSee('External secret');
        $this->get('/content-studio/demo?city=Puebla&q=Casa&page=2')
            ->assertViewHas('stories', fn ($stories) => $stories->count() === 1)->assertSee('Page 2 of 2');
        $this->get('/content-studio/demo?q=Patio+12')->assertViewHas('stories', fn ($stories) => $stories->total() === 1);
        $this->get('/content-studio/demo?q=%25')->assertSee('A different place, perhaps?');
        $this->get('/content-studio/demo?city=Unknown')->assertViewHas('stories', fn ($stories) => $stories->total() === 0);
        $this->get('/content-studio/demo/stories/'.$hidden->public_id)->assertNotFound();
        $this->get('/content-studio/demo/stories/'.$other->public_id)->assertNotFound();
    }

    public function test_original_link_follows_new_snapshots_and_latest_drafts_while_old_versions_remain_immutable(): void
    {
        $property = $this->property();
        $old = $this->generate($property);
        $before = $old->getRawOriginal();
        $this->signIn();
        $journal = app(DemoJournal::class);
        $revision = $journal->revision($property->public_id);
        $url = '/content-studio/demo/stories/'.$property->public_id;
        config(['property_media.allowed_hosts' => ['9bnb.com']]);
        $photo = $this->property(['images' => ['https://9bnb.com/real-property.jpg'], 'source_updated_at' => $this->researchNow->toIso8601String()], $property->destination_id);
        $this->get($url)->assertSee('https://9bnb.com/real-property.jpg', false)->assertSee($old->title);
        $this->assertNotSame($revision, $journal->revision($property->public_id));
        $this->assertSame($old->id, $journal->story($photo->public_id)['draft_id']);

        $changed = $this->property(['title' => 'Casa Garden',
            'description' => 'This house has two bedrooms and a bathroom on the upper floor. Each bedroom contains a bed, a wardrobe, a mirror, and a desk. Downstairs there is a lounge with a sofa and a television, next to a dining area with a table and four chairs. A separate laundry room has a washing machine and a drying rack. Outside, a covered terrace contains a bench and a small table. A staircase connects the two floors, and a hallway leads from the front door to the lounge and the dining area. The entrance includes storage space for shoes, coats, bags, and other personal belongings.',
            'source_updated_at' => $this->researchNow->addMinute()->toIso8601String()], $property->destination_id);
        $this->get($url)->assertSee('A new story for this stay is being prepared.')->assertDontSee($old->title);
        $latest = $this->generate($changed);
        $this->get($url)->assertSee($latest->title)->assertDontSee($old->title);
        $this->assertSame($latest->id, $journal->story($property->public_id)['draft_id']);
        $this->assertSame($before, $old->fresh()->getRawOriginal());
        $this->assertDatabaseCount('content_drafts', 2);
        $this->assertSame(0, ContentDraft::where('publication_status', '!=', 'not_published')->count());
    }

    public function test_untrusted_titles_search_and_images_are_escaped_or_excluded(): void
    {
        $title = '<script>alert("private")</script>';
        $property = $this->property(['title' => $title, 'images' => ['https://evil.example/private.jpg']]);
        $this->signIn();

        $this->get('/content-studio/demo')->assertSee($title)->assertDontSee($title, false)->assertDontSee('evil.example');
        $this->get('/content-studio/demo/stories/'.$property->public_id)->assertSee($title)->assertDontSee($title, false);
        $this->get('/content-studio/demo?q='.rawurlencode('"><img src=x onerror=alert(1)>'))
            ->assertDontSee('<img src=x', false)->assertSee('A different place, perhaps?');
        $this->getJson('/content-studio/demo?q[]=bad')->assertUnprocessable()->assertJsonValidationErrors('q');
        $this->getJson('/content-studio/demo?city[]=bad')->assertUnprocessable()->assertJsonValidationErrors('city');
        $this->getJson('/content-studio/demo?page=0')->assertUnprocessable()->assertJsonValidationErrors('page');
        $this->getJson('/content-studio/demo/updates?property=bad')->assertUnprocessable()->assertJsonValidationErrors('property');
    }

    public function test_revision_changes_when_a_real_new_article_becomes_available_and_exposes_no_private_state(): void
    {
        $property = $this->property();
        $this->signIn();
        $before = $this->getJson('/content-studio/demo/updates')->assertOk()->json('revision');
        $this->generate($property);

        $response = $this->getJson('/content-studio/demo/updates');

        $response->assertExactJson(['revision' => app(DemoJournal::class)->revision()]);
        $this->assertNotSame($before, $response->json('revision'));
        $this->assertSame(64, strlen($response->json('revision')));
    }

    private function signIn(): void
    {
        $account = ContentStudioAccount::create(['name' => 'Demo viewer', 'email' => 'demo-viewer@example.test', 'password' => 'Fixture-journal-password-41', 'can_review' => false]);
        $this->post('/login', ['email' => $account->email, 'password' => 'Fixture-journal-password-41'])->assertRedirect('/content-studio/dashboard');
    }

    private function property(array $changes = [], ?int $destination = null): PropertySnapshot
    {
        $destination ??= $this->finalizedResearch(0)->destination_id;
        config(['content_generation.enabled' => true, 'content_generation.scope' => 'full', 'content_generation.policy.enabled' => true,
            'content_generation.policy.create_locale' => 'en', 'content_generation.policy.limits.min_words' => 80,
            'property_ingestion.source_system' => '9bnb_main_website']);
        app(RecordContentGenerationPolicy::class)->handle(config('content_generation.policy'));

        return app(StorePropertySnapshot::class)->handle(array_replace([
            'source_system' => '9bnb_main_website', 'source_property_id' => 'journal-property', 'title' => 'Casa Patio', 'property_type' => 'House',
            'property_status' => 'listed', 'city' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'bedrooms' => 3, 'bathrooms' => 2, 'guest_capacity' => 6, 'amenities' => ['Kitchen', 'Patio'],
            'description' => 'The house has a kitchen, a dining room, a living room, a patio, and a garden. The kitchen contains a stove, an oven, a refrigerator, a sink, cupboards, and a preparation counter. The dining room contains a wooden table and dining chairs. The living room contains a sofa, armchairs, a coffee table, bookshelves, lamps, and framed prints. The patio contains outdoor chairs and a table. The garden contains trees, shrubs, potted plants, stone paths, flower beds, and a small ornamental pond.',
            'source_updated_at' => $this->researchNow->subHour()->toIso8601String(),
        ], $changes), $destination);
    }

    private function generate(PropertySnapshot $property): ContentDraft
    {
        $this->app->instance(SemanticGroundingVerifier::class, new PassingSemanticVerifier);
        $this->app->instance(GenerateContentDraft::class, new class implements GenerateContentDraft
        {
            public function handle(GenerationInput $input): array
            {
                $facts = collect($input->payload['property']['facts']);

                return ['title' => $facts->firstWhere('path', 'title')['value'].' in Puebla', 'excerpt' => 'Property details for a house in Puebla.',
                    'sections' => [['heading' => 'About the stay', 'paragraphs' => [['text' => $facts->firstWhere('path', 'description')['value'],
                        'property_fact_paths' => ['description'], 'evidence_claim_ids' => []]]]]];
            }
        });
        $request = app(RequestAutomaticPropertyDraft::class)->handle($property->id, 'en', CarbonImmutable::now());
        $evaluation = app(ClaimContentGeneration::class)->handle($request->id, CarbonImmutable::now());
        $engine = app(EvaluateContentGeneration::class);
        $this->assertTrue($engine->execute($engine->begin($evaluation->id, $evaluation->ownership_token, CarbonImmutable::now())));

        return ContentDraft::where('request_id', $request->id)->sole();
    }
}
