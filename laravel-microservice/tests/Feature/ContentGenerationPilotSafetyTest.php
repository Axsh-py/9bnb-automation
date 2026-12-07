<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\ClaimContentGeneration;
use App\Domain\ContentGeneration\DispatchContentGeneration;
use App\Domain\ContentGeneration\RecordContentGenerationPolicy;
use App\Domain\PropertyIntelligence\StorePropertySnapshot;
use App\Jobs\GenerateClaimedContentDraft;
use App\Models\ContentGenerationAttempt;
use App\Models\ContentGenerationEvaluation;
use App\Models\ContentGenerationRequest;
use App\Models\Destination;
use App\Models\PropertySnapshot;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentGenerationPilotSafetyTest extends TestCase
{
    use UsesResearchTestSchema;

    private function destination(): Destination
    {
        return Destination::create([
            'canonical_key' => 'mx/quintana-roo/tulum/pilot-generation',
            'name' => 'Tulum Pilot',
            'slug' => 'tulum-pilot-generation',
            'location_type' => 'city',
            'city' => 'Tulum',
            'region' => 'Quintana Roo',
            'country' => 'Mexico',
            'country_code' => 'MX',
        ]);
    }

    private function property(Destination $destination, string $sourceId): PropertySnapshot
    {
        return app(StorePropertySnapshot::class)->handle([
            'source_system' => '9bnb',
            'source_property_id' => $sourceId,
            'title' => 'Pilot property '.$sourceId,
            'description' => 'Grounded pilot property description.',
            'property_type' => 'villa',
            'listing_type' => 'short_term_rental',
            'bedrooms' => 2,
            'bathrooms' => 2,
            'guest_capacity' => 4,
            'city' => 'Tulum',
            'region' => 'Quintana Roo',
            'country' => 'Mexico',
            'country_code' => 'MX',
            'currency' => 'MXN',
            'latitude' => 20.2114,
            'longitude' => -87.4654,
            'amenities' => ['wifi', 'pool'],
            'features' => ['private terrace'],
        ], $destination->id);
    }

    private function activatePilot(?string $sourceSystem = null, ?string $sourceId = null): void
    {
        config([
            'content_generation.enabled' => true,
            'content_generation.scope' => 'pilot',
            'content_generation.pilot.property_source_system' => $sourceSystem,
            'content_generation.pilot.property_source_id' => $sourceId,
            'content_generation.pilot.opportunity_id' => null,
            'content_generation.policy.enabled' => true,
            'content_generation.policy.create_locale' => 'en',
        ]);

        app(RecordContentGenerationPolicy::class)->handle(config('content_generation.policy'));
    }

    public function test_pilot_scope_with_no_exact_target_is_fail_closed(): void
    {
        $destination = $this->destination();
        $this->property($destination, 'pilot-a');
        $this->property($destination, 'pilot-b');
        $this->activatePilot();
        Bus::fake();

        $this->assertSame(0, app(DispatchContentGeneration::class)->handle($this->researchNow));
        $this->assertSame(0, ContentGenerationRequest::count());
        $this->assertSame(0, ContentGenerationEvaluation::count());
        $this->assertSame(0, ContentGenerationAttempt::count());
        Bus::assertNothingDispatched();
    }

    public function test_pilot_scope_seeds_and_dispatches_only_the_exact_property_identity(): void
    {
        $destination = $this->destination();
        $target = $this->property($destination, 'pilot-target');
        $other = $this->property($destination, 'pilot-other');
        $this->activatePilot('9bnb', 'pilot-target');
        Bus::fake();

        $this->assertSame(1, app(DispatchContentGeneration::class)->handle($this->researchNow));
        $request = ContentGenerationRequest::sole();
        $this->assertSame('property', $request->request_kind);
        $this->assertSame($target->id, $request->property_snapshot_id);
        $this->assertSame('9bnb', $request->property_source_system);
        $this->assertSame('pilot-target', $request->property_source_id);
        $this->assertSame('en', $request->locale);
        $this->assertNotSame($other->id, $request->property_snapshot_id);
        $this->assertSame(1, ContentGenerationEvaluation::count());
        $this->assertSame(1, ContentGenerationAttempt::count());
        $this->assertSame('running', ContentGenerationEvaluation::sole()->status);
        $this->assertSame('running', ContentGenerationAttempt::sole()->status);
        Bus::assertDispatched(GenerateClaimedContentDraft::class, 1);
    }

    public function test_pilot_scope_does_not_dispatch_a_preexisting_out_of_scope_request(): void
    {
        $destination = $this->destination();
        $target = $this->property($destination, 'pilot-target-existing');
        $other = $this->property($destination, 'pilot-other-existing');

        ContentGenerationRequest::create([
            'request_kind' => 'property',
            'destination_id' => $destination->id,
            'property_snapshot_id' => $other->id,
            'property_source_system' => $other->source_system,
            'property_source_id' => $other->source_property_id,
            'locale' => 'en',
            'action' => 'create',
            'content_type' => 'article',
            'generation_mode' => 'full_draft',
            'created_at' => $this->researchNow,
        ]);

        $this->activatePilot('9bnb', 'pilot-target-existing');
        Bus::fake();

        $this->assertSame(1, app(DispatchContentGeneration::class)->handle($this->researchNow));
        $this->assertSame(2, ContentGenerationRequest::count());
        $this->assertSame(1, ContentGenerationEvaluation::count());
        $this->assertSame($target->id, ContentGenerationEvaluation::query()
            ->join('content_generation_requests as r', 'r.id', '=', 'content_generation_evaluations.request_id')
            ->value('r.property_snapshot_id'));
        $this->assertSame(0, ContentGenerationEvaluation::query()
            ->join('content_generation_requests as r', 'r.id', '=', 'content_generation_evaluations.request_id')
            ->where('r.property_snapshot_id', $other->id)
            ->count());
        Bus::assertDispatched(GenerateClaimedContentDraft::class, 1);
    }

    public function test_expired_generation_leases_consume_budget_and_observe_backoff(): void
    {
        $destination = $this->destination();
        $this->property($destination, 'lease-budget');
        $this->activatePilot('9bnb', 'lease-budget');
        Bus::fake();
        app(DispatchContentGeneration::class)->handle($this->researchNow);
        $request = ContentGenerationRequest::sole();
        $claim = app(ClaimContentGeneration::class);
        for ($failure = 1; $failure <= 3; $failure++) {
            $evaluation = ContentGenerationEvaluation::sole();
            $this->travelTo($evaluation->lease_expires_at->addSecond());
            $this->assertNull($claim->handle($request->id, CarbonImmutable::now()));
            $evaluation->refresh();
            $this->assertSame($failure, $evaluation->failure_count);
            $this->assertSame($failure, $evaluation->attempt_count);
            $this->assertNull($claim->handle($request->id, CarbonImmutable::now()));
            if ($failure < 3) {
                $this->assertSame('retry_wait', $evaluation->status);
                $this->travelTo($evaluation->retry_at);
                $this->assertNotNull($claim->handle($request->id, CarbonImmutable::now()));
            } else {
                $this->assertSame('exhausted', $evaluation->status);
            }
        }
        $this->assertSame(3, ContentGenerationAttempt::where('status', 'expired')->count());
    }
}
