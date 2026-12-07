<?php

namespace Tests\Feature;

use App\Domain\ContentOpportunity\BuildContentOpportunityInput;
use App\Domain\ContentOpportunity\ClaimContentOpportunity;
use App\Domain\ContentOpportunity\EvaluateContentOpportunity;
use App\Domain\ContentOpportunity\RecordAuthoritativeContentInventory;
use App\Models\ContentInventoryItem;
use App\Models\ContentInventoryScope;
use App\Models\ContentInventorySnapshot;
use App\Models\ContentOpportunity;
use App\Models\ContentOpportunityAttempt;
use App\Models\ContentOpportunityInput;
use Carbon\CarbonImmutable;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use InvalidArgumentException;
use Tests\Support\ContentOpportunityFixtures;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class ContentOpportunityInventoryTest extends TestCase
{
    use ContentOpportunityFixtures;
    use UsesResearchTestSchema;

    public function test_locale_filtered_scope_is_rejected_by_connector_and_database(): void
    {
        $finalization = $this->finalizedResearch();
        foreach (['en', 'es-MX', ''] as $locale) {
            try {
                app(RecordAuthoritativeContentInventory::class)->handle($finalization->destination_id, 'fixture-cms', $locale,
                    'filtered-version', [], $this->researchNow);
                $this->fail('Locale-filtered inventory claimed destination-wide absence.');
            } catch (InvalidArgumentException $error) {
                $this->assertStringContainsString('must cover all locales', $error->getMessage());
            }
            try {
                DB::transaction(fn () => ContentInventoryScope::create(['destination_id' => $finalization->destination_id,
                    'source_system' => 'fixture-cms', 'locale' => $locale]));
                $this->fail('Raw locale-filtered scope was accepted.');
            } catch (QueryException $error) {
                $this->assertStringContainsString('inventory_scope_all_locales', $error->getMessage());
            }
        }
        $this->assertSame(0, ContentInventoryScope::count());
        $this->assertSame(0, ContentInventorySnapshot::count());
        Http::assertNothingSent();
    }

    public function test_all_locales_are_candidates_and_updates_inherit_exact_target_locale(): void
    {
        $finalization = $this->finalizedResearch(classification: 'new_meaningful');
        $this->inventory($finalization, [
            array_replace($this->inventoryItem('faq', 'faq-en'), ['locale' => 'en']),
            array_replace($this->inventoryItem('faq', 'faq-es'), ['locale' => 'es-MX']),
            array_replace($this->inventoryItem('destination_guide', 'guide-fr'), ['locale' => 'fr']),
        ]);
        $target = ContentInventoryItem::where('external_content_id', 'faq-es')->sole();
        $this->assertNull(ContentInventoryScope::sole()->locale);
        $this->fakeOpportunities(function ($input) use ($target) {
            $this->assertSame('all_locales', $input['inventory']['coverage']);
            $this->assertNull($input['inventory']['locale']);
            $this->assertEqualsCanonicalizing(['en', 'es-MX', 'fr'], array_column($input['candidates'], 'locale'));
            $this->assertContains('faq', $input['policy']['create_blocked_types']);
            $this->assertContains('destination_guide', $input['policy']['create_blocked_types']);

            return [$this->decision($input, 'faq', 'update', $target->id)];
        });
        $this->assertSame('completed', $this->evaluate($finalization)->status);
        $this->assertSame($target->id, ContentOpportunity::sole()->target_existing_content_id);
        $this->assertSame('es-MX', ContentOpportunity::sole()->locale);
    }

    public function test_internal_cms_urls_and_preview_tokens_never_enter_the_manifest_or_model_request(): void
    {
        $finalization = $this->finalizedResearch(classification: 'new_meaningful');
        $normalUrl = 'https://example.test/puebla/guide';
        $previewUrl = 'https://cms.example/preview/123?token=FIXTURE_PRIVATE_PREVIEW&signature=FIXTURE_SIGNED_QUERY';
        $items = [array_replace($this->inventoryItem(), ['canonical_url' => $normalUrl]),
            array_replace($this->inventoryItem('article', 'private-preview', 'draft'), ['canonical_url' => $previewUrl, 'locale' => 'es-MX']),
            array_replace($this->inventoryItem('faq', 'scheduled-faq', 'scheduled'), ['canonical_url' => $previewUrl])];
        $snapshot = $this->inventory($finalization, $items);
        $target = ContentInventoryItem::where('external_content_id', 'private-preview')->sole();
        $this->assertSame($normalUrl, ContentInventoryItem::where('external_content_id', 'cms-guide-100')->sole()->canonical_url);
        $this->assertSame($previewUrl, $target->canonical_url);
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow);
        $engine = app(EvaluateContentOpportunity::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $manifest = ContentOpportunityInput::sole();
        $this->assertSame($owned->input->payload, $manifest->payload);
        $rebuilt = app(BuildContentOpportunityInput::class)->handle($evaluation->id, $snapshot->id, $this->researchNow);
        $this->assertSame($manifest->payload, $rebuilt->payload);
        foreach ($manifest->payload['candidates'] as $candidate) {
            $this->assertEqualsCanonicalizing(['id', 'content_type', 'title', 'locale', 'publication_status', 'metadata_fingerprint'], array_keys($candidate));
        }
        foreach (['canonical_url', $normalUrl, 'FIXTURE_PRIVATE_PREVIEW', 'FIXTURE_SIGNED_QUERY', 'cms.example'] as $private) {
            $this->assertStringNotContainsString($private, $owned->input->json());
        }
        $this->fakeOpportunities(function ($input) use ($manifest, $target) {
            $this->assertSame($manifest->payload, $input);

            return [$this->decision($input, 'article', 'update', $target->id)];
        });
        $this->assertTrue($engine->execute($owned));
        Http::assertSent(function ($request) use ($normalUrl) {
            foreach (['canonical_url', $normalUrl, 'FIXTURE_PRIVATE_PREVIEW', 'FIXTURE_SIGNED_QUERY', 'cms.example'] as $private) {
                $this->assertStringNotContainsString($private, $request->body());
            }

            return true;
        });
        Http::assertSentCount(1);
        $opportunity = ContentOpportunity::sole();
        $this->assertSame($target->id, $opportunity->target_existing_content_id);
        $this->assertSame('es-MX', $opportunity->locale);
        $this->assertSame($previewUrl, $target->fresh()->canonical_url);
        $this->travelTo($this->researchNow->addSecond());
        $items[1]['canonical_url'] = 'https://cms.example/preview/123?token=FIXTURE_ROTATED_PREVIEW';
        $newSnapshot = $this->inventory($finalization, $items);
        $newTarget = ContentInventoryItem::where('snapshot_id', $newSnapshot->id)->where('external_content_id', 'private-preview')->sole();
        $this->assertNotSame($target->metadata_fingerprint, $newTarget->metadata_fingerprint);
        $newSubject = DB::selectOne('SELECT `content_opportunity_fingerprint`(?, ?, \'article\', \'update\', ?, CAST(? AS JSON)) AS `value`',
            [$finalization->destination_id, $newTarget->locale, $newTarget->id, json_encode($opportunity->evidence_claim_ids)])->value;
        $this->assertSame($opportunity->subject_fingerprint, $newSubject);
    }

    public function test_inventory_change_during_provider_call_discards_create_and_retry_updates_new_target(): void
    {
        $finalization = $this->finalizedResearch();
        $first = $this->inventory($finalization);
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, $this->researchNow);
        $engine = app(EvaluateContentOpportunity::class);
        $owned = $engine->begin($evaluation->id, $evaluation->ownership_token, $this->researchNow);
        $this->fakeOpportunities(function ($input) use ($finalization, $first) {
            $this->assertSame($first->id, $input['inventory']['snapshot_id']);
            $this->travelTo($this->researchNow->addSecond());
            $this->inventory($finalization, [$this->inventoryItem()]);

            return [$this->decision($input)];
        });
        $this->assertFalse($engine->execute($owned));
        $this->assertSame(0, ContentOpportunity::count());
        $this->assertSame('inventory_changed', $evaluation->fresh()->reason_code);
        $this->assertSame(0, $evaluation->fresh()->failure_count);
        $this->assertSame('discarded', ContentOpportunityAttempt::sole()->status);
        $oldManifest = ContentOpportunityInput::sole()->getRawOriginal();
        $this->travelTo($evaluation->fresh()->retry_at);
        $this->fakeOpportunities(fn ($input) => [$this->decision($input, action: 'update', target: $input['candidates'][0]['id'])]);
        $done = $this->evaluate($finalization);
        $this->assertSame('completed', $done->status);
        $this->assertSame('update', ContentOpportunity::sole()->action);
        $this->assertSame(2, ContentOpportunityInput::count());
        $this->assertSame($oldManifest, ContentOpportunityInput::orderBy('attempt_id')->first()->getRawOriginal());
        $this->assertNotSame($owned->ownershipToken, ContentOpportunityAttempt::orderByDesc('id')->first()->ownership_token);
    }

    public function test_stale_inventory_is_operational_wait_and_duplicate_source_delivery_cannot_refresh_it(): void
    {
        $finalization = $this->finalizedResearch();
        $snapshot = $this->inventory($finalization, at: $this->researchNow->subDays(2));
        $same = app(RecordAuthoritativeContentInventory::class)->handle($finalization->destination_id, 'fixture-cms', null,
            $snapshot->source_version, [], $this->researchNow);
        $this->assertSame($snapshot->id, $same->id);
        $this->assertTrue($same->valid_until->lessThan($this->researchNow));
        $evaluation = $this->evaluate($finalization);
        $this->assertSame('inventory_wait', $evaluation->status);
        $this->assertNull($evaluation->outcome);
        $this->assertSame(0, ContentOpportunity::count());
        Http::assertNothingSent();
    }

    public function test_candidates_are_bounded_per_type_and_exclude_foreign_and_inactive_inventory(): void
    {
        $finalization = $this->finalizedResearch();
        $items = [];
        foreach (['destination_guide', 'destination_page', 'article', 'faq'] as $type) {
            for ($i = 0; $i < 12; $i++) {
                $items[] = $this->inventoryItem($type, $type.'-'.$i, $i === 0 ? 'archived' : ($i === 1 ? 'deleted' : 'draft'));
            }
        }
        $snapshot = $this->inventory($finalization, $items);
        $other = $this->finalizedResearch();
        $foreign = $this->inventory($other, [$this->inventoryItem()]);
        $evaluation = app(ClaimContentOpportunity::class)->handle($finalization->id, CarbonImmutable::now());
        $input = app(BuildContentOpportunityInput::class)->handle($evaluation->id, $snapshot->id, CarbonImmutable::now());
        $this->assertCount(32, $input->payload['candidates']);
        $this->assertSame(array_fill_keys(['article', 'destination_guide', 'destination_page', 'faq'], 8), array_count_values(array_column($input->payload['candidates'], 'content_type')));
        foreach ($input->payload['candidates'] as $candidate) {
            $item = ContentInventoryItem::findOrFail($candidate['id']);
            $this->assertSame($snapshot->id, $item->snapshot_id);
            $this->assertNotSame($foreign->id, $item->snapshot_id);
            $this->assertSame('draft', $item->publication_status);
        }
        $this->assertSame($input->json(), app(BuildContentOpportunityInput::class)->handle($evaluation->id, $snapshot->id, CarbonImmutable::now())->json());
        Http::assertNothingSent();
    }

    public function test_snapshot_items_and_source_identity_are_immutable_and_full_batch_failure_rolls_back(): void
    {
        $finalization = $this->finalizedResearch();
        $sourceInstant = $this->researchNow->setTimezone('Asia/Dubai');
        $snapshot = $this->inventory($finalization, [$this->inventoryItem() + ['source_updated_at' => $sourceInstant]], $sourceInstant);
        $item = ContentInventoryItem::sole();
        $this->assertTrue($snapshot->synchronized_at->equalTo($this->researchNow));
        $this->assertTrue($item->source_updated_at->equalTo($this->researchNow));
        foreach ([fn () => $item->update(['title' => 'Changed']), fn () => $snapshot->update(['item_count' => 99]),
            fn () => ContentInventoryScope::sole()->update(['source_system' => 'other-cms'])] as $mutation) {
            try {
                DB::transaction($mutation);
                $this->fail('Immutable inventory was changed.');
            } catch (QueryException) {
                $this->assertTrue(true);
            }
        }
        $this->travelTo($this->researchNow->addSecond());
        try {
            $this->inventory($finalization, [$this->inventoryItem(), $this->inventoryItem()], $this->researchNow->addSecond());
            $this->fail('Duplicate CMS identity accepted.');
        } catch (QueryException) {
            $this->assertSame(1, ContentInventorySnapshot::count());
            $this->assertSame($snapshot->id, ContentInventoryScope::sole()->current_snapshot_id);
        }
    }
}
