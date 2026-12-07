<?php

namespace App\Domain\ContentGeneration;

use App\Domain\DestinationIntelligence\DestinationLocalTime;
use App\Models\Destination;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Throwable;

/**
 * Dated editions for past local days that have stored verified evidence but no article.
 * The topic comes from the evidence as it stood on that day; the article is written now with the same writer,
 * validator, editorial policy and semantic fact check as daily articles. The edition date and the real writing time are both kept.
 */
final class RetrospectiveEditions
{
    // The edition date is shown by the page, not written into the text: a date absent from the evidence fails validation.
    public const ANGLE = ' This is a dated edition, written afterwards from evidence verified on its edition day. Describe only what was announced or scheduled, using the past tense where dates have passed (for example "was scheduled for"). Never invite readers to attend or imply the event is still ahead, and omit prices, tickets, admission and opening times. Do not state the edition date or any date that is not in the evidence.';

    public const PLACE_ANGLE = ' This is a dated edition, written afterwards from place details verified on its edition day. Develop every verified detail about each place fully and naturally. Omit prices, tickets, admission and opening times, which may have changed since. Do not state the edition date or any date that is not in the evidence.';

    public const MAX_ATTEMPTS = 3;

    public function __construct(private ComposeContentDraft $composer, private SemanticGroundingVerifier $verifier) {}

    /**
     * Free, read-only planning: one topic per property and past day, never repeating an entity already written about.
     *
     * @return list<array{property:object,edition_date:string,timezone:string,as_of:CarbonImmutable,topic:array}>
     */
    public function candidates(string $from, string $to, CarbonImmutable $now): array
    {
        $candidates = [];
        foreach (app(DailyPropertyArticles::class)->properties()->orderBy('p.id')->get(['p.*', 'd.city as destination_city', 'd.region as destination_region', 'd.country_code as destination_country_code']) as $property) {
            $timezone = app(DestinationLocalTime::class)->timezone((object) ['city' => $property->destination_city, 'region' => $property->destination_region, 'country_code' => $property->destination_country_code]);
            if ($timezone === null) {
                continue;
            }
            $today = $now->setTimezone($timezone)->toDateString();
            $used = DB::table('content_retrospective_articles')->where('source_system', $property->source_system)
                ->where('source_property_id', $property->source_property_id)->where('status', 'ready')->pluck('entity_keys')
                ->flatMap(fn ($keys) => json_decode($keys, true, 8, JSON_THROW_ON_ERROR))->flip()->all();
            for ($date = CarbonImmutable::parse($from, $timezone); $date->toDateString() <= $to && $date->toDateString() < $today; $date = $date->addDay()) {
                $day = $date->toDateString();
                if ($this->covered($property, $day)) {
                    continue;
                }
                // The evidence exactly as it stood at moments within that local day: just after each verified check, and at its end.
                $best = null;
                foreach ($this->moments($property->destination_id, $day, $timezone) as $asOf) {
                    foreach (app(PropertyArticleTopicPlanner::class)->options($property, $asOf)['options'] as $topic) {
                        if (array_intersect_key(array_flip($topic['entity_keys']), $used) === []) {
                            // More verified items wins; on a tie, the planner's own priority (events, news, dated updates, then places).
                            if ($best === null || [count($topic['items']) + count($topic['claims']), -$this->rank($topic)]
                                > [count($best['topic']['items']) + count($best['topic']['claims']), -$this->rank($best['topic'])]) {
                                $best = ['property' => $property, 'edition_date' => $day, 'timezone' => $timezone, 'as_of' => $asOf, 'topic' => $topic];
                            }
                            break;
                        }
                    }
                }
                if ($best !== null) {
                    $used += array_flip($best['topic']['entity_keys']);
                    $candidates[] = $best;
                }
            }
        }

        return $candidates;
    }

    /** One paid attempt per property and day; a failure is recorded and never retried automatically. */
    public function generate(array $candidate, CarbonImmutable $now): object
    {
        $property = $candidate['property'];
        $topic = $candidate['topic'];
        $id = DB::table('content_retrospective_articles')->insertGetId([
            'property_snapshot_id' => $property->id, 'source_system' => $property->source_system, 'source_property_id' => $property->source_property_id,
            'edition_date' => $candidate['edition_date'], 'timezone' => $candidate['timezone'], 'evidence_as_of' => $candidate['as_of'],
            'attempt' => DB::table('content_retrospective_articles')->where('source_system', $property->source_system)
                ->where('source_property_id', $property->source_property_id)->where('edition_date', $candidate['edition_date'])->count() + 1,
            'theme' => $topic['brief']['theme'], 'topic_key' => $topic['brief']['topic_key'],
            'entity_keys' => json_encode($topic['entity_keys'], JSON_THROW_ON_ERROR), 'evidence' => json_encode($topic['items'], JSON_THROW_ON_ERROR),
            'model_name' => (string) config('content_generation.model', config('destination_research.anthropic.model')), 'created_at' => $now,
        ]);
        try {
            $payload = $this->payload($property, $candidate['edition_date'], $topic);
            $response = $this->composer->handle(new GenerationInput($payload));
            $units = json_decode(DB::selectOne('SELECT `semantic_scoped_units`(CAST(? AS JSON), `semantic_canonical_response`(CAST(? AS JSON))) AS `units`', [
                json_encode($payload, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE), json_encode($response, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE),
            ])->units, true, 32, JSON_THROW_ON_ERROR);
            $decisions = $this->verifier->verify($units, $payload['policy']['semantic_grounding']);
            if (! array_is_list($decisions) || count($decisions) !== count($units)) {
                throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'semantic_unavailable');
            }
            foreach ($decisions as $decision) {
                if (($decision['verdict'] ?? null) !== 'passed') {
                    throw new ContentGenerationUnavailable('grounding_failed', validationRule: ($decision['verdict'] ?? null) === 'rejected' ? 'semantic_unsupported' : 'semantic_unavailable');
                }
            }
            $sections = array_map(fn (array $section) => ['heading' => $section['heading'], 'paragraphs' => array_map(
                fn (array $paragraph) => ['text' => $paragraph['text'], 'local_evidence_ids' => $paragraph['local_evidence_ids'] ?? []], $section['paragraphs'])], $response['sections']);
            preg_match_all('/[\pL\pN]+/u', implode(' ', array_merge(...array_map(fn ($s) => array_column($s['paragraphs'], 'text'), $sections))), $words);
            DB::table('content_retrospective_articles')->where('id', $id)->update(['status' => 'ready', 'title' => $response['title'], 'excerpt' => $response['excerpt'],
                'sections' => json_encode($sections, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE), 'word_count' => count($words[0]),
                'semantic_decisions' => json_encode($decisions, JSON_THROW_ON_ERROR), 'finished_at' => CarbonImmutable::now()]);
        } catch (ContentGenerationUnavailable $error) {
            $this->fail($id, $error->validationRule ? $error->reason.':'.$error->validationRule : $error->reason);
        } catch (Throwable) {
            $this->fail($id, 'generation_unavailable');
        }

        return DB::table('content_retrospective_articles')->where('id', $id)->sole();
    }

    /**
     * Points in time inside the local day: one minute after each verified events/news check, then the day's last minute.
     *
     * @return list<CarbonImmutable>
     */
    private function moments(int $destinationId, string $day, string $timezone): array
    {
        $end = CarbonImmutable::parse($day.' 23:59:00', $timezone);
        $start = CarbonImmutable::parse($day.' 00:00:00', $timezone);
        $moments = DB::table('destination_timely_checks')->where('destination_id', $destinationId)->where('status', 'verified')
            ->whereBetween('checked_at', [$start, $end->subMinute()])->orderBy('checked_at')->limit(40)->pluck('checked_at')
            ->map(fn ($at) => CarbonImmutable::parse($at)->addMinute())->all();

        return [...$moments, $end];
    }

    private function rank(array $topic): int
    {
        $order = array_flip(['upcoming_events', 'visitor_news', 'dated_events']);

        return $order[$topic['brief']['theme']] ?? 3;
    }

    /** A real daily article or an existing edition already covers this day. */
    private function covered(object $property, string $day): bool
    {
        return DB::table('content_retrospective_articles')->where('source_system', $property->source_system)
            ->where('source_property_id', $property->source_property_id)->where('edition_date', $day)
            ->where(fn ($q) => $q->where('status', 'ready')->orWhereRaw('attempt >= ?', [self::MAX_ATTEMPTS]))->exists()
            || DB::table('content_article_days as a')->join('content_drafts as d', 'd.request_id', '=', 'a.request_id')
                ->where('a.source_system', $property->source_system)->where('a.source_property_id', $property->source_property_id)
                ->where('a.scheduled_date', $day)->exists();
    }

    /** The same input shape a daily topic article receives, with the dated-edition instruction added to its brief. */
    private function payload(object $property, string $editionDate, array $topic): array
    {
        $policyRow = DB::table('content_generation_policy_state as s')->join('content_generation_policies as p', 'p.id', '=', 's.policy_id')->first(['p.id', 'p.policy', 'p.fingerprint']);
        if ($policyRow === null) {
            throw new ContentGenerationUnavailable('policy_unavailable');
        }
        $policy = json_decode($policyRow->policy, true, 32, JSON_THROW_ON_ERROR);
        if (! isset($policy['semantic_grounding'], $policy['local_guide'])) {
            throw new ContentGenerationUnavailable('policy_unavailable');
        }
        $destination = Destination::findOrFail($property->destination_id);
        $brief = $topic['brief'];
        $timely = in_array($brief['theme'], ['upcoming_events', 'visitor_news', 'dated_events'], true);
        $brief['angle'] .= $timely ? self::ANGLE : self::PLACE_ANGLE;

        return [
            'request_id' => null, 'request_kind' => 'property_topic',
            'destination' => ['id' => $destination->id, 'name' => $destination->name, 'location_type' => $destination->location_type,
                'city' => $destination->city, 'region' => $destination->region, 'country' => $destination->country, 'country_code' => $destination->country_code],
            'locale' => 'en', 'action' => 'create', 'content_type' => 'article', 'generation_mode' => 'full_draft',
            'property' => json_decode(DB::selectOne('SELECT generation_property_payload(?) AS payload', [$property->id])->payload, true, 32, JSON_THROW_ON_ERROR),
            'opportunity' => null, 'seo_plan' => null, 'claims' => $topic['claims'],
            'policy_id' => $policyRow->id, 'policy_fingerprint' => $policyRow->fingerprint, 'policy' => $policy,
            'normalized_property_facts' => json_decode(DB::selectOne('SELECT semantic_normalized_property_facts(?) AS facts', [$property->id])->facts, true, 16, JSON_THROW_ON_ERROR),
            'local_guide' => ['version' => 'verified-local-evidence-v1', 'status' => 'completed', 'items' => $topic['items']],
            'article_topic' => $brief,
        ];
    }

    private function fail(int $id, string $reason): void
    {
        DB::table('content_retrospective_articles')->where('id', $id)->update(['status' => 'failed',
            'reason' => preg_match('/^[a-z0-9_:]{3,64}$/D', $reason) ? $reason : 'generation_unavailable', 'finished_at' => CarbonImmutable::now()]);
    }
}
