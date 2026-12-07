<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentGenerationRequest;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class ContentGenerationSource
{
    public static function current(ContentGenerationRequest $request): bool
    {
        $propertyId = $request->property_snapshot_id;
        if ($request->request_kind === 'opportunity') {
            if (! DB::table('content_opportunities')->where('id', $request->opportunity_id)->where('destination_id', $request->destination_id)->exists()) {
                return false;
            }
            $context = DB::table('content_generation_contexts')->where('request_id', $request->id)->first();
            $propertyId = $context?->property_snapshot_id;
        }

        if (($request->request_kind === 'property_topic' || DB::table('content_property_draft_contexts')->where('request_id', $request->id)->exists())
            && (! DB::table('destinations')->where('id', $request->destination_id)->where('status', 'active')->exists()
                || ! DB::table('property_snapshots')->where('id', $propertyId)->where('property_status', 'listed')->exists())) {
            return false;
        }

        if ($request->request_kind === 'property_topic'
            && ! DB::selectOne('SELECT `property_article_sources_current`(?, app_timestamp(?)) AS `valid`', [$request->id, CarbonImmutable::now()->toIso8601String()])->valid) {
            return false;
        }

        return $propertyId === null || DB::table('property_snapshots')->where('id', $propertyId)
            ->where('destination_id', $request->destination_id)->where('is_current', true)->exists();
    }
}
