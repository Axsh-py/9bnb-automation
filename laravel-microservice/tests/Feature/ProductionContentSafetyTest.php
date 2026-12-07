<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\EditorialEvidencePolicy;
use App\Domain\ContentGeneration\EffectiveContentWordRange;
use App\Domain\ContentGeneration\GenerationInput;
use Carbon\CarbonImmutable;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class ProductionContentSafetyTest extends TestCase
{
    public function test_reviewed_aliases_select_primary_evidence_without_merging_other_cities_or_event_occurrences(): void
    {
        $location = ['city' => 'Monterrey', 'region' => 'Nuevo León', 'country_code' => 'MX'];
        $items = [$this->item(1, 'Fundidora Park', 'directory'), $this->item(2, 'Parque Fundidora', 'government')];
        $unique = EditorialEvidencePolicy::uniqueItems($items, $location);
        $this->assertCount(1, $unique);
        $this->assertSame(2, $unique[0]['local_evidence_id']);
        $this->assertCount(1, EditorialEvidencePolicy::uniqueItems($items, [...$location, 'region' => null]));
        $this->assertCount(2, EditorialEvidencePolicy::uniqueItems($items, [...$location, 'region' => 'Yucatan']));
        $this->assertCount(2, EditorialEvidencePolicy::uniqueItems($items, ['city' => 'Puebla', 'region' => 'Puebla', 'country_code' => 'MX']));
        $items[0]['timely'] = ['kind' => 'event', 'starts_on' => '2026-10-15'];
        $items[1]['timely'] = ['kind' => 'event', 'starts_on' => '2026-10-16'];
        $this->assertCount(2, EditorialEvidencePolicy::uniqueItems($items, $location));
    }

    public static function practicalSources(): array
    {
        return [['directory', 1, false, 'primary_source_required'], ['government', 37, false, 'primary_source_required'],
            ['official_business', 1, false, null], ['government', 1, true, 'news_attendance_claim']];
    }

    #[DataProvider('practicalSources')]
    public function test_practical_details_require_current_primary_event_evidence(string $authority, int $age, bool $news, ?string $rule): void
    {
        $item = $this->item(1, 'City Hall', $authority);
        $item['checked_at'] = CarbonImmutable::now()->subHours($age)->toIso8601String();
        if ($news) {
            $item['timely'] = ['kind' => 'news'];
        }
        $issues = EditorialEvidencePolicy::issues($this->article('Tickets cost 200 MXN.', [1]), ['local_guide' => ['items' => [$item]]]);
        $this->assertSame($rule === null ? [] : [$rule], array_column($issues, 'rule'));
    }

    public function test_even_a_source_supported_ranking_is_held_and_duplicate_place_paragraphs_are_flagged(): void
    {
        $items = [$this->item(1, 'Fundidora Park', 'government'), $this->item(2, 'Parque Fundidora', 'government')];
        $payload = ['destination' => ['city' => 'Monterrey', 'region' => 'Nuevo León', 'country_code' => 'MX'], 'local_guide' => ['items' => $items]];
        $article = $this->article('The largest flag in Mexico.', [1]);
        $article['sections'][0]['paragraphs'][] = ['text' => 'Parque Fundidora has exhibition spaces.', 'local_evidence_ids' => [2]];
        $this->assertSame(['unsupported_superlative', 'duplicate_place'], array_column(EditorialEvidencePolicy::issues($article, $payload), 'rule'));
    }

    public function test_short_timely_articles_have_a_storage_safe_range_without_lowering_evergreen_policy(): void
    {
        $payload = ['request_kind' => 'property_topic', 'article_topic' => ['theme' => 'upcoming_events'],
            'local_guide' => ['items' => [['description' => str_repeat('programme ', 42)]]], 'policy' => ['limits' => ['min_words' => 320, 'max_words' => 1800]]];
        $this->assertSame(['min' => 50, 'max' => 100], EffectiveContentWordRange::for(new GenerationInput($payload)));
        $payload['article_topic']['theme'] = 'museums_and_culture';
        $this->assertSame(['min' => 320, 'max' => 1800], EffectiveContentWordRange::for(new GenerationInput($payload)));
    }

    public function test_ai_authority_labels_cannot_promote_an_unreviewed_publisher_or_uncited_metadata(): void
    {
        $item = $this->item(1, 'City Hall', 'government');
        $item['source_url'] = 'https://puebla.gob.mx.fake.test/events';
        $this->assertFalse(EditorialEvidencePolicy::primary($item));
        $item['source_url'] = 'https://unreviewed-travel.test/events';
        $item['source_authority'] = 'official_business';
        $this->assertFalse(EditorialEvidencePolicy::primary($item));
        $article = $this->article('The hall hosts a pottery programme.', [1]);
        $article['excerpt'] = 'Tickets cost 200 MXN.';
        $this->assertSame(['primary_source_required'], array_column(EditorialEvidencePolicy::issues($article, ['local_guide' => ['items' => [$item]]]), 'rule'));
    }

    private function item(int $id, string $name, string $authority): array
    {
        return ['local_evidence_id' => $id, 'identity_key' => 'place-'.$id, 'name' => $name, 'description' => 'A documented cultural place.',
            'source_url' => $authority === 'official_business' ? 'https://www.parquefundidora.org/contacto/' : 'https://puebla.gob.mx/events',
            'source_authority' => $authority, 'checked_at' => CarbonImmutable::now()->subHour()->toIso8601String()];
    }

    private function article(string $text, array $ids): array
    {
        return ['title' => 'Local places', 'excerpt' => 'A cultural programme.', 'sections' => [['heading' => 'Programme',
            'paragraphs' => [['text' => $text, 'local_evidence_ids' => $ids]]]]];
    }
}
