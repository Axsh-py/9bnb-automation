<?php

namespace App\Http\Controllers;

use App\Domain\ContentGeneration\LocalGuideDraftSources;
use App\Domain\ContentGeneration\PropertyPreviewMedia;
use App\Domain\ContentGeneration\PublicContentArticle;
use App\Models\ContentDraft;
use App\Models\Destination;
use App\Models\PropertySnapshot;
use App\Models\SeoContentPlan;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\URL;

final class ContentStudioController extends Controller
{
    public function show(Request $request, int $draft)
    {
        $draft = ContentDraft::findOrFail($draft);
        $draft->load(['sections', 'groundings']);
        $context = DB::table('content_generation_contexts')->where('request_id', $draft->request_id)->first();
        $property = PropertySnapshot::find($draft->property_snapshot_id ?? $context?->property_snapshot_id);
        $plan = $context === null ? null : SeoContentPlan::findOrFail($context->seo_plan_id);
        if ($plan === null) {
            $automatic = DB::table('content_property_draft_contexts')->where('request_id', $draft->request_id)->first();
            if ($automatic !== null) {
                $seo = json_decode($automatic->seo, true, 32, JSON_THROW_ON_ERROR);
                $plan = (object) ['locale' => $seo['locale'], 'slug_candidate' => $seo['slug'], 'response' => [
                    'seo_title' => ['text' => $seo['seo_title']], 'meta_description' => ['text' => $seo['meta_description']],
                    'h1' => ['text' => $seo['h1']], 'primary_topic' => ['text' => $seo['h1']],
                    'search_intent' => 'informational', 'supporting_topics' => [], 'outline' => [],
                ]];
            }
        }
        $destination = Destination::findOrFail($draft->destination_id);
        $heroImage = app(PropertyPreviewMedia::class)->hero($property?->images);
        if ($property !== null) {
            $current = PropertySnapshot::where('source_system', $property->source_system)
                ->where('source_property_id', $property->source_property_id)->where('is_current', true)->first();
            if ($current !== null && $current->id !== $property->id
                && DB::selectOne('SELECT automation_property_facts_hash(?)=automation_property_facts_hash(?) AS same_facts', [$current->id, $property->id])->same_facts) {
                // A photo-only update can refresh media without rewriting the article.
                $heroImage = app(PropertyPreviewMedia::class)->hero($current->images);
            }
        }
        $claims = DB::table('destination_evidence_claims')->whereIn('id', $draft->groundings->pluck('evidence_claim_id')->filter()->unique())->get();
        $sources = DB::table('destination_source_evidence')->whereIn('id', $claims->pluck('source_evidence_id')->unique())->where('verification_status', 'verified')->get();
        $domains = $sources->map(fn ($source) => parse_url($source->canonical_url, PHP_URL_HOST))->filter()->unique()->values();
        $download = URL::temporarySignedRoute('content-studio.download', CarbonImmutable::createFromTimestamp((int) $request->query('expires')), ['draft' => $draft->id] + ($request->query('grant') !== null ? ['grant' => $request->query('grant')] : []), absolute: false);
        $localGuide = app(LocalGuideDraftSources::class)->forDraft($draft->id);
        $publicArticle = app(PublicContentArticle::class)->forDraft($draft, $localGuide);
        $editorialPreview = URL::temporarySignedRoute('content-studio.article', CarbonImmutable::createFromTimestamp((int) $request->query('expires')), ['draft' => $draft->id] + ($request->query('grant') !== null ? ['grant' => $request->query('grant')] : []), absolute: false);
        $semanticStatus = DB::table('content_semantic_candidates as c')->join('content_semantic_decisions as s', 's.candidate_id', '=', 'c.id')
            ->where('c.attempt_id', $draft->attempt_id)->where('c.purpose', 'generation')->value('s.verdict') ?? 'legacy_unverified';
        $sourceCount = $sources->pluck('canonical_url')->merge(array_column($localGuide['items'], 'source_url'))->unique()->count();

        return response()->view('content-studio.show', compact('draft', 'property', 'plan', 'destination', 'claims', 'sources', 'domains', 'download', 'heroImage', 'localGuide', 'sourceCount', 'publicArticle', 'editorialPreview', 'semanticStatus'))
            ->withHeaders($this->headers());
    }

    public function article(int $draft)
    {
        $draft = ContentDraft::findOrFail($draft);
        $publicArticle = app(PublicContentArticle::class)->forDraft($draft);
        $property = PropertySnapshot::find($draft->property_snapshot_id);
        if ($property !== null) {
            $current = PropertySnapshot::where('source_system', $property->source_system)
                ->where('source_property_id', $property->source_property_id)->where('is_current', true)->first();
            if ($current !== null && $current->id !== $property->id
                && DB::selectOne('SELECT automation_property_facts_hash(?)=automation_property_facts_hash(?) AS same_facts', [$current->id, $property->id])->same_facts) {
                $property = $current;
            }
        }
        $heroImage = app(PropertyPreviewMedia::class)->hero($property?->images);
        $destination = Destination::find($draft->destination_id);
        $readingMinutes = max(1, (int) ceil($draft->word_count / 200));
        $propertyUrl = $property?->source_property_url;
        $parts = is_string($propertyUrl) ? parse_url($propertyUrl) : false;
        if (! is_array($parts) || ($parts['scheme'] ?? '') !== 'https'
            || ! in_array(strtolower($parts['host'] ?? ''), ['9bnb.com', 'www.9bnb.com'], true)
            || isset($parts['user']) || isset($parts['pass']) || (isset($parts['port']) && $parts['port'] !== 443)) {
            $propertyUrl = null;
        }

        return response()->view('content-studio.editorial-preview', compact('publicArticle', 'heroImage', 'destination', 'readingMinutes', 'propertyUrl'))->withHeaders($this->headers());
    }

    public function download(int $draft)
    {
        $draft = ContentDraft::findOrFail($draft);

        return response('# '.$draft->title."\n\n".$draft->excerpt."\n\n".$draft->body_markdown."\n", 200, $this->headers() + [
            'Content-Type' => 'text/markdown; charset=UTF-8',
            'Content-Disposition' => 'attachment; filename="9bnb-draft-'.$draft->id.'.md"',
        ]);
    }

    private function headers(): array
    {
        return [
            'Cache-Control' => 'private, no-store, max-age=0',
            'X-Robots-Tag' => 'noindex, nofollow, noarchive',
            'Referrer-Policy' => 'no-referrer',
            'X-Content-Type-Options' => 'nosniff',
            'Content-Security-Policy' => "default-src 'none'; style-src 'self'; img-src 'self' ".implode(' ', array_map(fn ($host) => 'https://'.$host, app(PropertyPreviewMedia::class)->hosts()))."; font-src 'self'; script-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
        ];
    }
}
