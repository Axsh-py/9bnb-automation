<?php

namespace App\Http\Controllers;

use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\DestinationIntelligence\DestinationLocalTime;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Validation\ValidationException;

final class PropertyArticleController extends Controller
{
    public function index(Request $request)
    {
        $filters = $request->validate(['property' => 'nullable|uuid', 'from' => 'nullable|date_format:Y-m-d',
            'to' => 'nullable|date_format:Y-m-d', 'page' => 'sometimes|integer|min:1|max:100000']);
        abort_unless(Schema::hasTable('content_article_days'), 503, 'Daily article history is not installed yet.');
        $destinations = app(DailyPropertyArticles::class)->properties()
            ->when(! empty($filters['property']), fn ($q) => $q->where('p.public_id', $filters['property']))
            ->get(['d.city', 'd.region', 'd.country_code']);
        $dates = $destinations->map(fn ($d) => CarbonImmutable::now(app(DestinationLocalTime::class)->timezone($d) ?? 'UTC')->toDateString());
        $from = $filters['from'] ?? CarbonImmutable::parse($dates->min() ?? CarbonImmutable::now('UTC')->toDateString())->subDays(8)->toDateString();
        $to = $filters['to'] ?? $dates->max() ?? CarbonImmutable::now('UTC')->toDateString();
        if ($from > $to) {
            throw ValidationException::withMessages(['to' => 'The end date must be on or after the start date.']);
        }

        return DB::connection()->readSnapshot(function () use ($request, $filters, $from, $to) {
            $query = DB::table('content_article_days as day')->join('property_snapshots as p', 'p.id', '=', 'day.property_snapshot_id')
                ->join('destinations as d', 'd.id', '=', 'p.destination_id')
                ->leftJoin('content_article_topics as topic', 'topic.request_id', '=', 'day.request_id')
                ->leftJoin('content_generation_evaluations as e', 'e.request_id', '=', 'day.request_id')
                ->leftJoin('content_drafts as draft', 'draft.request_id', '=', 'day.request_id')
                ->where('day.source_system', config('property_ingestion.source_system'))
                ->whereBetween('day.scheduled_date', [$from, $to]);
            if (! empty($filters['property'])) {
                $property = DB::table('property_snapshots')->where('public_id', $filters['property'])->first(['source_system', 'source_property_id']);
                abort_if($property === null, 404);
                $query->where('day.source_system', $property->source_system)->where('day.source_property_id', $property->source_property_id);
            }
            $records = $query->orderByDesc('day.scheduled_date')->orderByDesc('day.id')
                ->select(['day.scheduled_date', 'day.timezone as scheduled_timezone', 'day.status', 'day.reason', 'day.checked_at', 'day.next_check_at', 'd.region', 'd.country_code', 'd.city as destination_city',
                    'p.title as property_name', 'p.public_id as property_id', 'p.city', 'topic.theme', DB::raw('app_json_scalar_text(app_json_get(`topic`.`brief`, \'title_hint\')) AS `topic_title`'),
                    'e.status as generation_status', 'e.reason_code', 'e.failure_count', 'e.retry_at', 'draft.id as draft_id',
                    'draft.title', 'draft.created_at as generated_at', 'draft.word_count', 'draft.publication_status'])
                ->paginate(25)->withQueryString();
            $records->through(function ($record) {
                $record->timezone = app(DestinationLocalTime::class)->timezone((object) ['city' => $record->destination_city, 'region' => $record->region, 'country_code' => $record->country_code]) ?? 'UTC';

                return $record;
            });
            $properties = app(DailyPropertyArticles::class)->properties()->orderBy('p.title')->get(['p.public_id', 'p.title']);
            $enabled = app(DailyPropertyArticles::class)->enabled();
            if ($request->expectsJson()) {
                return response()->json(['enabled' => $enabled, 'timezone' => 'destination_local', 'records' => $records]);
            }

            return response()->view('content-studio.articles', compact('records', 'properties', 'filters', 'from', 'to', 'enabled'));
        });
    }
}
