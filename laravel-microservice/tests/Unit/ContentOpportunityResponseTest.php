<?php

namespace Tests\Unit;

use App\Domain\ContentOpportunity\OpportunityInput;
use App\Domain\ContentOpportunity\OpportunityUnavailable;
use App\Domain\ContentOpportunity\ValidateContentOpportunityResponse;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class ContentOpportunityResponseTest extends TestCase
{
    public static function input(string $classification = 'new_meaningful'): OpportunityInput
    {
        return new OpportunityInput([
            'finalization' => ['id' => 1, 'assessment_id' => 2, 'research_scope' => $classification === 'baseline_fact' ? 'baseline' : 'recent_changes'],
            'destination' => ['id' => 3, 'name' => 'Fixture destination'],
            'inventory' => ['snapshot_id' => 10, 'locale' => null],
            'claims' => [['evidence_claim_id' => 11, 'assessment_decision_id' => 12, 'classification' => $classification,
                'category' => 'opening', 'statement' => 'Verified fixture statement.', 'event_date' => '2026-09-19', 'claim_hash' => str_repeat('a', 64)]],
            'candidates' => [['id' => 21, 'content_type' => 'destination_guide']],
            'policy' => ['version' => 'content-opportunity-v1', 'frozen_date' => '2026-09-20', 'create_blocked_types' => ['destination_guide']],
        ]);
    }

    public static function row(): array
    {
        return ['action' => 'update', 'content_type' => 'destination_guide', 'target_existing_content_id' => 21,
            'priority' => 'medium', 'evidence_claim_ids' => [11]];
    }

    public function test_accepts_exact_update_and_truthful_empty_list(): void
    {
        $validator = new ValidateContentOpportunityResponse;
        $this->assertSame([self::row()], $validator->handle(json_encode(['decisions' => [self::row()]]), self::input()));
        $this->assertSame([], $validator->handle('{"decisions":[]}', self::input()));
    }

    #[DataProvider('invalidResponses')]
    public function test_invalid_response_is_rejected_as_a_whole(string $json): void
    {
        $this->expectException(OpportunityUnavailable::class);
        (new ValidateContentOpportunityResponse)->handle($json, self::input());
    }

    public static function invalidResponses(): array
    {
        $cases = [];
        foreach (['action' => 'publish', 'content_type' => 'seo_page', 'priority' => 'critical', 'target_existing_content_id' => 999,
            'evidence_claim_ids' => [999]] as $field => $value) {
            $cases[$field] = [json_encode(['decisions' => [array_replace(self::row(), [$field => $value])]])];
        }
        foreach (['empty_evidence' => [], 'duplicate_evidence' => [11, 11], 'string_id' => ['11'], 'float_id' => [11.0], 'boolean_id' => [true]] as $key => $ids) {
            $cases[$key] = [json_encode(['decisions' => [array_replace(self::row(), ['evidence_claim_ids' => $ids])]], JSON_PRESERVE_ZERO_FRACTION)];
        }
        $cases['missing_target'] = [json_encode(['decisions' => [array_replace(self::row(), ['target_existing_content_id' => null])]])];
        $cases['create_with_target'] = [json_encode(['decisions' => [array_replace(self::row(), ['action' => 'create'])]])];
        $cases['singleton_conflict'] = [json_encode(['decisions' => [array_replace(self::row(), ['action' => 'create', 'target_existing_content_id' => null])]])];
        $cases['wrong_type_target'] = [json_encode(['decisions' => [array_replace(self::row(), ['content_type' => 'faq'])]])];
        $cases['unsupported_urgency'] = [json_encode(['decisions' => [array_replace(self::row(), ['priority' => 'urgent'])]])];
        $cases['duplicate_decision'] = [json_encode(['decisions' => [self::row(), self::row()]])];
        $cases['excessive'] = [json_encode(['decisions' => array_fill(0, 5, self::row())])];
        $cases['extra_row_field'] = [json_encode(['decisions' => [self::row() + ['title' => 'Generated title']]])];
        $partial = self::row();
        unset($partial['priority']);
        $cases['partial'] = [json_encode(['decisions' => [self::row(), $partial]])];
        $cases['duplicate_top_field'] = ['{"decisions":[],"decisions":[]}'];
        $cases['escaped_duplicate_field'] = ['{"decisions":[],"decis\\u0069ons":[]}'];
        $cases['duplicate_row_field'] = [str_replace('"priority":"medium"', '"priority":"urgent","priority":"medium"', json_encode(['decisions' => [self::row()]]))];
        $cases['numeric_evidence_object'] = [str_replace('"evidence_claim_ids":[11]', '"evidence_claim_ids":{"0":11}', json_encode(['decisions' => [self::row()]]))];
        foreach (['malformed' => '{', 'top_extra' => '{"decisions":[],"reason":"text"}', 'no_decisions' => '{}',
            'object_list' => '{"decisions":{}}', 'null_list' => '{"decisions":null}', 'list_top' => '[]',
            'prose' => 'Here is the result: {"decisions":[]}', 'code_fence' => "```json\n{\"decisions\":[]}\n```"] as $name => $json) {
            $cases[$name] = [$json];
        }

        return $cases;
    }

    public function test_repeat_and_nonmeaningful_cannot_create_article(): void
    {
        foreach (['exact_repeat', 'semantic_repeat', 'new_nonmeaningful'] as $classification) {
            $row = array_replace(self::row(), [
                'action' => 'create',
                'content_type' => 'article',
                'target_existing_content_id' => null,
            ]);

            try {
                (new ValidateContentOpportunityResponse)->handle(
                    json_encode(['decisions' => [$row]]),
                    self::input($classification)
                );

                $this->fail('Ineligible article accepted.');
            } catch (OpportunityUnavailable) {
                $this->assertTrue(true);
            }
        }
    }

    public function test_baseline_fact_can_create_grounded_article(): void
    {
        $row = array_replace(self::row(), [
            'action' => 'create',
            'content_type' => 'article',
            'target_existing_content_id' => null,
        ]);

        $validated = (new ValidateContentOpportunityResponse)->handle(
            json_encode(['decisions' => [$row]]),
            self::input('baseline_fact')
        );

        $this->assertCount(1, $validated);
        $this->assertSame('create', $validated[0]['action']);
        $this->assertSame('article', $validated[0]['content_type']);
        $this->assertSame([11], $validated[0]['evidence_claim_ids']);
    }

    public function test_faq_is_a_singleton_even_when_different_locale_targets_are_supplied(): void
    {
        $payload = self::input()->payload;
        $payload['candidates'] = [['id' => 21, 'content_type' => 'faq', 'locale' => 'en'],
            ['id' => 22, 'content_type' => 'faq', 'locale' => 'es']];
        $payload['policy']['create_blocked_types'] = ['faq'];
        $first = array_replace(self::row(), ['content_type' => 'faq']);
        foreach ([[$first, array_replace($first, ['target_existing_content_id' => 22])],
            [array_replace($first, ['action' => 'create', 'target_existing_content_id' => null])]] as $decisions) {
            try {
                (new ValidateContentOpportunityResponse)->handle(json_encode(['decisions' => $decisions]), new OpportunityInput($payload));
                $this->fail('Duplicate FAQ surface accepted.');
            } catch (OpportunityUnavailable) {
                $this->assertTrue(true);
            }
        }
    }

    public function test_baseline_article_respects_blocked_types_and_priority(): void
    {
        foreach (['blocked', 'high', 'urgent'] as $mode) {
            $payload = self::input('baseline_fact')->payload;
            if ($mode === 'blocked') {
                $payload['policy']['create_blocked_types'][] = 'article';
            }
            $row = array_replace(self::row(), ['action' => 'create', 'content_type' => 'article', 'target_existing_content_id' => null, 'priority' => $mode === 'blocked' ? 'low' : $mode]);
            try {
                (new ValidateContentOpportunityResponse)->handle(json_encode(['decisions' => [$row]]), new OpportunityInput($payload));
                $this->fail('Blocked or excessive-priority baseline article accepted.');
            } catch (OpportunityUnavailable) {
                $this->assertTrue(true);
            }
        }
    }

    public function test_distinct_article_creates_and_different_article_updates_can_share_one_response(): void
    {
        $payload = self::input()->payload;
        $payload['claims'][] = array_replace($payload['claims'][0], ['evidence_claim_id' => 12, 'claim_hash' => str_repeat('b', 64)]);
        $payload['candidates'] = [['id' => 21, 'content_type' => 'article'], ['id' => 22, 'content_type' => 'article']];
        $first = array_replace(self::row(), ['content_type' => 'article', 'action' => 'create', 'target_existing_content_id' => null]);
        $second = array_replace($first, ['evidence_claim_ids' => [12]]);
        $rows = [$first, $second, array_replace($first, ['action' => 'update', 'target_existing_content_id' => 21]),
            array_replace($second, ['action' => 'update', 'target_existing_content_id' => 22])];
        $this->assertSame($rows, (new ValidateContentOpportunityResponse)->handle(json_encode(['decisions' => $rows]), new OpportunityInput($payload)));
    }

    #[DataProvider('duplicateArticleSubjects')]
    public function test_equivalent_article_create_subjects_are_rejected(array $firstIds, array $secondIds): void
    {
        $payload = self::input()->payload;
        $payload['claims'][] = array_replace($payload['claims'][0], ['evidence_claim_id' => 12]); // Same fact, another source.
        $payload['claims'][] = array_replace($payload['claims'][0], ['evidence_claim_id' => 13, 'claim_hash' => str_repeat('b', 64)]);
        $row = array_replace(self::row(), ['content_type' => 'article', 'action' => 'create', 'target_existing_content_id' => null]);
        $this->expectException(OpportunityUnavailable::class);
        (new ValidateContentOpportunityResponse)->handle(json_encode(['decisions' => [
            array_replace($row, ['evidence_claim_ids' => $firstIds]), array_replace($row, ['evidence_claim_ids' => $secondIds]),
        ]]), new OpportunityInput($payload));
    }

    public static function duplicateArticleSubjects(): array
    {
        return ['identical' => [[11], [11]], 'same_hash_other_source' => [[11], [12]],
            'redundant_source' => [[11], [11, 12]], 'reordered_subject' => [[11, 13], [13, 11]],
            'equivalent_subject' => [[11, 13], [13, 12]]];
    }

    public function test_duplicate_article_update_target_is_rejected_even_with_different_evidence(): void
    {
        $payload = self::input()->payload;
        $payload['claims'][] = array_replace($payload['claims'][0], ['evidence_claim_id' => 12, 'claim_hash' => str_repeat('b', 64)]);
        $payload['candidates'] = [['id' => 21, 'content_type' => 'article']];
        $row = array_replace(self::row(), ['content_type' => 'article']);
        $this->expectException(OpportunityUnavailable::class);
        (new ValidateContentOpportunityResponse)->handle(json_encode(['decisions' => [$row, array_replace($row, ['evidence_claim_ids' => [12]])]]), new OpportunityInput($payload));
    }

    public function test_five_distinct_article_subjects_exceed_the_total_limit(): void
    {
        $payload = self::input()->payload;
        $rows = [];
        for ($id = 11; $id <= 15; $id++) {
            $payload['claims'][] = array_replace($payload['claims'][0], ['evidence_claim_id' => $id, 'claim_hash' => hash('sha256', (string) $id)]);
            $rows[] = array_replace(self::row(), ['action' => 'create', 'content_type' => 'article', 'target_existing_content_id' => null, 'evidence_claim_ids' => [$id]]);
        }
        $this->expectException(OpportunityUnavailable::class);
        (new ValidateContentOpportunityResponse)->handle(json_encode(['decisions' => $rows]), new OpportunityInput($payload));
    }

    public function test_urgent_requires_explicit_current_meaningful_access_or_operating_evidence(): void
    {
        $data = self::input()->payload;
        $data['claims'][0]['category'] = 'access_update';
        $data['claims'][0]['event_date'] = '2026-09-20';
        $row = array_replace(self::row(), ['priority' => 'urgent']);
        $this->assertSame([$row], (new ValidateContentOpportunityResponse)->handle(json_encode(['decisions' => [$row]]), new OpportunityInput($data)));
    }
}
