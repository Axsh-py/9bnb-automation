<?php

namespace Tests\Unit;

use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\RejectRepeatedFaqs;
use PHPUnit\Framework\TestCase;

class RepeatedFaqTest extends TestCase
{
    private function section(string $heading, string $answer, array $paths = []): array
    {
        return ['heading' => $heading, 'paragraphs' => [['text' => $answer,
            'evidence_claim_ids' => $paths === [] ? [7] : [], 'property_fact_paths' => $paths]]];
    }

    public function test_identical_answers_with_different_questions_are_rejected(): void
    {
        $text = 'The house includes a kitchen and outdoor dining area for guests to use during their stay.';
        $this->expectException(ContentGenerationUnavailable::class);
        (new RejectRepeatedFaqs)->handle([
            $this->section('Can guests cook?', $text, ['amenities.0']),
            $this->section('Is cooking possible?', $text, ['amenities.0']),
        ]);
    }

    public function test_trivially_reordered_equivalent_answers_are_rejected(): void
    {
        $this->expectException(ContentGenerationUnavailable::class);
        (new RejectRepeatedFaqs)->handle([
            $this->section('What can guests use?', 'Guests can use the kitchen and outdoor dining area during their stay in the house.', ['amenities.0']),
            $this->section('Which facilities are available?', 'During their stay in the house, guests can use the outdoor dining area and kitchen.', ['amenities.0']),
        ]);
    }

    public function test_distinct_answers_remain_even_with_the_same_source(): void
    {
        $sections = [
            $this->section('Can guests cook?', 'The house includes a kitchen and an outdoor dining area for preparing meals during a stay.'),
            $this->section('Is parking available?', 'The listing records parking on the premises; guests should confirm the arrangements before arrival.'),
        ];
        (new RejectRepeatedFaqs)->handle($sections);
        $this->assertCount(2, $sections);
    }

    public function test_duplicate_answers_are_detected_without_english_question_words(): void
    {
        $text = 'La casa cuenta con cocina y comedor exterior para los huéspedes durante su estancia.';
        $this->expectException(ContentGenerationUnavailable::class);
        (new RejectRepeatedFaqs)->handle([
            $this->section('¿Hay cocina?', $text), $this->section('¿Se puede cocinar?', $text),
        ]);
    }
}
