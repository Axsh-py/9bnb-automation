<?php

namespace Tests\Unit;

use App\Infrastructure\Anthropic\StructuredAnthropicMessage;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\TestCase;
use UnexpectedValueException;

class StructuredAnthropicMessageTest extends TestCase
{
    private static function message(array $content): array
    {
        return ['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn', 'content' => $content];
    }

    public function test_omitted_summarized_and_redacted_thinking_never_become_structured_content(): void
    {
        $answer = ['type' => 'text', 'text' => '{"decisions":[]}'];
        foreach ([[], [['type' => 'thinking', 'thinking' => '', 'signature' => 'opaque']],
            [['type' => 'thinking', 'thinking' => 'Do not persist reasoning.', 'signature' => 'opaque']],
            [['type' => 'redacted_thinking', 'data' => 'opaque']],
            [['type' => 'thinking', 'thinking' => '', 'signature' => 'opaque'], ['type' => 'redacted_thinking', 'data' => 'opaque']],
        ] as $prefixes) {
            $this->assertSame($answer['text'], StructuredAnthropicMessage::text(self::message([...$prefixes, $answer])));
        }
    }

    #[DataProvider('invalidMessages')]
    public function test_incomplete_ambiguous_and_tool_responses_fail_closed(mixed $message): void
    {
        $this->expectException(UnexpectedValueException::class);
        StructuredAnthropicMessage::text($message);
    }

    public static function invalidMessages(): array
    {
        $text = ['type' => 'text', 'text' => '{}'];
        $thinking = ['type' => 'thinking', 'thinking' => '', 'signature' => 'opaque'];

        return [
            [null], [self::message([])], [self::message([$thinking])], [self::message([$text, $text])],
            [self::message([$text, $thinking])], [self::message([['type' => 'tool_use'], $text])],
            [self::message([['type' => 'server_tool_use'], $text])], [self::message([['type' => 'thinking', 'thinking' => 1], $text])],
            [self::message([['type' => 'redacted_thinking'], $text])], [self::message([['type' => 'text', 'text' => []]])],
            [array_replace(self::message([$text]), ['stop_reason' => 'max_tokens'])],
            [array_replace(self::message([$text]), ['stop_reason' => 'refusal'])],
            [array_replace(self::message([$text]), ['role' => 'user'])],
            [self::message([...array_fill(0, 9, $thinking), $text])],
        ];
    }
}
