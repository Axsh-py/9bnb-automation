<?php

namespace App\Infrastructure\Anthropic;

use UnexpectedValueException;

/** Extract exactly one completed structured answer, never reasoning or tool output. */
final class StructuredAnthropicMessage
{
    public static function text(mixed $message): string
    {
        if (! is_array($message) || ($message['type'] ?? null) !== 'message'
            || ($message['role'] ?? null) !== 'assistant' || ($message['stop_reason'] ?? null) !== 'end_turn'
            || ! is_array($message['content'] ?? null) || ! array_is_list($message['content'])
            || count($message['content']) > 9) {
            throw new UnexpectedValueException('Invalid completed structured message envelope.');
        }
        $text = null;
        foreach ($message['content'] as $block) {
            if (! is_array($block) || $text !== null) {
                throw new UnexpectedValueException('Ambiguous structured message blocks.');
            }
            // Sonnet 5 defaults to adaptive thinking. Prefixes are transport metadata,
            // not evidence or article content; discard them without logging/persisting.
            if (($block['type'] ?? null) === 'thinking'
                && is_string($block['thinking'] ?? null) && is_string($block['signature'] ?? null)) {
                continue;
            }
            if (($block['type'] ?? null) === 'redacted_thinking' && is_string($block['data'] ?? null)) {
                continue;
            }
            if (($block['type'] ?? null) !== 'text' || ! is_string($block['text'] ?? null)) {
                throw new UnexpectedValueException('Unsupported structured message block.');
            }
            $text = $block['text'];
        }
        if ($text === null) {
            throw new UnexpectedValueException('Structured message has no final answer.');
        }

        return $text;
    }
}
