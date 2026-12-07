<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentGenerationRequest;
use App\Models\Destination;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class BuildContentGenerationInput
{
    public function handle(int $requestId, int $policyId, ?CarbonImmutable $frozenAt = null): GenerationInput
    {
        $request = ContentGenerationRequest::findOrFail($requestId);
        $destination = Destination::findOrFail($request->destination_id);
        $policyRow = DB::table('content_generation_policies')->where('id', $policyId)->first();
        if ($policyRow === null) {
            throw new ContentGenerationUnavailable('policy_unavailable');
        }
        $policy = is_string($policyRow->policy) ? json_decode($policyRow->policy, true, 32, JSON_THROW_ON_ERROR) : (array) $policyRow->policy;
        $payload = [
            'request_id' => $request->id,
            'request_kind' => $request->request_kind,
            'destination' => [
                'id' => $destination->id, 'name' => $destination->name, 'location_type' => $destination->location_type,
                'city' => $destination->city, 'region' => $destination->region, 'country' => $destination->country, 'country_code' => $destination->country_code,
            ],
            'locale' => $request->locale,
            'action' => $request->action,
            'content_type' => $request->content_type,
            'generation_mode' => $request->generation_mode,
            'property' => null,
            'opportunity' => null,
            'seo_plan' => null,
            'claims' => [],
            'policy_id' => $policyId,
            'policy_fingerprint' => $policyRow->fingerprint,
            'policy' => $policy,
        ];
        if ($request->property_review_event_id !== null) {
            $payload['editorial_feedback'] = DB::table('content_draft_review_events')->where('id', $request->property_review_event_id)->sole()->notes;
        }

        if (in_array($request->request_kind, ['property', 'property_topic'], true)) {
            $property = PropertySnapshot::findOrFail($request->property_snapshot_id);
            $payload['property'] = [
                'snapshot_id' => $property->id,
                'source_system' => $property->source_system,
                'source_property_id' => $property->source_property_id,
                'facts' => $this->propertyFacts($property),
            ];
            $payload['claims'] = $this->propertyDestinationClaims($request->destination_id, (int) config('content_generation.policy.claim_limit', 24));
            $automatic = DB::table('content_property_draft_contexts')->where('request_id', $request->id)->first();
            if ($automatic !== null) {
                $payload['property'] = json_decode(DB::selectOne('SELECT generation_property_payload(?) AS payload', [$property->id])->payload, true, 32, JSON_THROW_ON_ERROR);
                $payload['property_editorial'] = [
                    'seo' => json_decode($automatic->seo, true, 32, JSON_THROW_ON_ERROR),
                    'parent_draft_id' => $automatic->parent_draft_id, 'facts_hash' => $automatic->facts_hash,
                ];
            }
        } else {
            $context = DB::table('content_generation_contexts')->where('request_id', $request->id)->first();
            if ($context !== null) {
                $plan = DB::table('seo_content_plans')->where('id', $context->seo_plan_id)->first();
                $payload['seo_plan'] = [
                    'id' => $plan->id, 'response_hash' => $plan->response_hash, 'slug' => $plan->slug_candidate,
                    'response' => json_decode($plan->response, true, 32, JSON_THROW_ON_ERROR),
                ];
                if ($context->property_snapshot_id !== null) {
                    $payload['property'] = json_decode(DB::selectOne('SELECT generation_property_payload(?) AS payload', [$context->property_snapshot_id])->payload, true, 32, JSON_THROW_ON_ERROR);
                }
            }
            $payload['opportunity'] = DB::table('content_opportunities')->where('id', $request->opportunity_id)
                ->select('id', 'action', 'content_type', 'target_existing_content_id', 'priority', 'reason_code', 'subject_fingerprint')->first();
            $payload['opportunity'] = $payload['opportunity'] ? (array) $payload['opportunity'] : null;
            $payload['claims'] = DB::table('content_opportunity_evidence as oe')
                ->join('destination_evidence_claims as c', 'c.id', '=', 'oe.evidence_claim_id')
                ->join('destination_evidence_assessment_claims as a', 'a.id', '=', 'oe.assessment_decision_id')
                ->where('oe.opportunity_id', $request->opportunity_id)
                ->orderBy('c.id')
                ->get(['c.id as evidence_claim_id', 'c.statement', 'c.category', 'c.event_date', 'a.classification'])
                ->map(fn ($x) => (array) $x)->all();
        }
        if ($payload['request_kind'] === 'opportunity' && $payload['claims'] === []) {
            throw new ContentGenerationUnavailable('generator_configuration');
        }

        if (isset($policy['semantic_grounding'])) {
            $payload['normalized_property_facts'] = json_decode(DB::selectOne('SELECT semantic_normalized_property_facts(?) AS facts', [$payload['property']['snapshot_id'] ?? null])->facts, true, 16, JSON_THROW_ON_ERROR);
        }

        if (isset($policy['local_guide'])) {
            $payload['local_guide'] = json_decode(DB::selectOne('SELECT `local_guide_input`(?, app_timestamp(?)) AS `input`', [
                $request->request_kind === 'property' ? $request->property_snapshot_id : null,
                ($frozenAt ?? CarbonImmutable::now())->toIso8601String(),
            ])->input, true, 32, JSON_THROW_ON_ERROR);
        }

        if ($request->request_kind === 'property_topic') {
            $payload = app(PropertyArticleInput::class)->apply($payload, $request->id, $frozenAt ?? CarbonImmutable::now());
        }

        return new GenerationInput($payload);
    }

    private function propertyFacts(PropertySnapshot $p): array
    {
        $facts = [];
        $add = static function (array &$items, string $path, mixed $value): void {
            if ($value !== null && $value !== '' && $value !== []) {
                $items[] = ['path' => $path, 'value' => is_scalar($value) ? (string) $value : $value];
            }
        };
        foreach (['title', 'description', 'property_type', 'listing_type', 'bedrooms', 'bathrooms', 'guest_capacity', 'city', 'region', 'country'] as $field) {
            $add($facts, $field, $p->{$field});
        }
        foreach (array_values(array_filter((array) $p->amenities, 'is_string')) as $i => $value) {
            $add($facts, "amenities.{$i}", $value);
        }
        foreach (array_values(array_filter((array) $p->features, 'is_string')) as $i => $value) {
            $add($facts, "features.{$i}", $value);
        }

        return array_slice($facts, 0, 80);
    }

    private function propertyDestinationClaims(int $destinationId, int $limit): array
    {
        return DB::table('destination_evidence_assessment_claims as a')
            ->join('destination_evidence_assessments as x', 'x.id', '=', 'a.assessment_id')
            ->join('destination_evidence_claims as c', 'c.id', '=', 'a.evidence_claim_id')
            ->where('x.status', 'completed')->where('c.destination_id', $destinationId)
            ->whereIn('a.classification', ['baseline_fact', 'new_nonmeaningful', 'new_meaningful'])
            ->orderByDesc('a.assessed_at')->orderByDesc('c.id')->limit(max(0, min(50, $limit)))
            ->get(['c.id as evidence_claim_id', 'c.statement', 'c.category', 'c.event_date', 'a.classification'])
            ->unique('evidence_claim_id')->values()->map(fn ($x) => (array) $x)->all();
    }
}
