<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentGenerationRequest;
use Carbon\CarbonImmutable;
use Illuminate\Database\Query\Builder;
use Illuminate\Support\Facades\DB;

final class RequestAutomaticPropertyDraft
{
    /** A bounded durable scan also recovers events received during a worker outage. */
    public function candidates(): Builder
    {
        return DB::table('property_snapshots as p')
            ->join('destinations as d', 'd.id', '=', 'p.destination_id')
            ->where('p.is_current', true)->where('p.property_status', 'listed')->where('d.status', 'active')
            ->where('p.source_system', config('property_ingestion.source_system'))
            // Historical demo copies are not separate production properties.
            ->whereRaw('LOCATE(?, p.source_property_id) = 0', ['__demo'])
            ->where('d.canonical_key', 'not like', 'mx/demo/%')
            ->whereExists(fn ($q) => $q->selectRaw('1')->from('destination_research_finalizations as f')->whereColumn('f.destination_id', 'p.destination_id'))
            ->whereNotExists(fn ($q) => $q->selectRaw('1')->from('content_generation_requests as r')->where('r.request_kind', 'property')->whereColumn('r.property_snapshot_id', 'p.id'))
            // Compare with the latest draft so reverting an earlier edit still
            // creates a revision against the currently saved article.
            ->whereRaw(<<<'SQL'
NOT ((SELECT automation_property_facts_hash(prior.property_snapshot_id)
 FROM content_drafts draft JOIN content_generation_requests prior ON prior.id=draft.request_id
 WHERE prior.property_source_system=p.source_system AND prior.property_source_id=p.source_property_id
 ORDER BY draft.id DESC LIMIT 1)
 <=> automation_property_facts_hash(p.id))
SQL);
    }

    public function handle(int $snapshotId, string $locale, CarbonImmutable $now): ?ContentGenerationRequest
    {
        // Additional locales need reviewed SEO templates, never inferred geography.
        if ($locale !== 'en') {
            return null;
        }

        return DB::transaction(function () use ($snapshotId, $locale, $now) {
            $identity = DB::table('property_snapshots')->where('id', $snapshotId)->first();
            if ($identity === null) {
                return null;
            }
            DB::table('destinations')->where('id', $identity->destination_id)->lockForUpdate()->first();
            DB::table('property_snapshots')->where('id', $snapshotId)->sharedLock()->first();
            $property = $this->candidates()->where('p.id', $snapshotId)->first(['p.*']);
            if ($property === null) {
                return null;
            }
            if (! app(EnsureLocalGuideResearch::class)->ready($property, $now)) {
                return null;
            }
            $finalizationId = DB::table('destination_research_finalizations')->where('destination_id', $property->destination_id)->orderByDesc('id')->value('id');
            $parent = DB::table('content_drafts as d')->join('content_generation_requests as r', 'r.id', '=', 'd.request_id')
                ->where('r.property_source_system', $property->source_system)->where('r.property_source_id', $property->source_property_id)
                ->orderByDesc('d.id')->value('d.id');
            $request = ContentGenerationRequest::create([
                'request_kind' => 'property', 'destination_id' => $property->destination_id,
                'property_snapshot_id' => $property->id, 'property_source_system' => $property->source_system,
                'property_source_id' => $property->source_property_id, 'locale' => $locale,
                'action' => 'create', 'content_type' => 'article', 'generation_mode' => 'full_draft', 'created_at' => $now,
            ]);
            // A refreshed unpublished article is a new draft, never a CMS UPDATE request.
            DB::insert('INSERT INTO content_property_draft_contexts (request_id,research_finalization_id,parent_draft_id,facts_hash,seo) VALUES (?,?,?,automation_property_facts_hash(?),automation_property_seo(?))',
                [$request->id, $finalizationId, $parent, $property->id, $property->id]);

            return $request;
        }, 3);
    }
}
