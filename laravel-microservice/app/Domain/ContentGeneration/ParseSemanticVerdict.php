<?php

namespace App\Domain\ContentGeneration;

use Throwable;

final class ParseSemanticVerdict
{
    public function handle(string $json, string $text): array
    {
        try {
            if (strlen($json) > 16384) {
                throw new \UnexpectedValueException;
            }
            // Reject duplicate JSON keys instead of accepting the last provider value.
            preg_match_all('/"(?:\\\\.|[^"\\\\])*"|[\[\]{},:]/s', $json, $tokens);
            $stack = [];
            foreach ($tokens[0] as $token) {
                if ($token === '{' || $token === '[') {
                    $stack[] = ['object' => $token === '{', 'key' => $token === '{', 'seen' => []];
                } elseif ($token === '}' || $token === ']') {
                    array_pop($stack);
                } elseif ($stack) {
                    $i = array_key_last($stack);
                    if ($token === ',' && $stack[$i]['object']) {
                        $stack[$i]['key'] = true;
                    } elseif ($token[0] === '"' && $stack[$i]['key']) {
                        $key = json_decode($token, true, 4, JSON_THROW_ON_ERROR);
                        if (isset($stack[$i]['seen'][$key])) {
                            throw new \UnexpectedValueException;
                        }
                        $stack[$i]['seen'][$key] = true;
                        $stack[$i]['key'] = false;
                    }
                }
            }
            $data = json_decode($json, true, 12, JSON_THROW_ON_ERROR);
            $keys = array_keys($data);
            sort($keys);
            if ($keys !== ['supported', 'unsupported'] || ! is_bool($data['supported']) || ! is_array($data['unsupported']) || ! array_is_list($data['unsupported']) || count($data['unsupported']) > 32 || $data['supported'] !== ($data['unsupported'] === [])) {
                throw new \UnexpectedValueException;
            }
            $spans = [];
            foreach ($data['unsupported'] as $item) {
                $keys = array_keys($item);
                sort($keys);
                if ($keys !== ['category', 'span'] || ! is_string($item['span']) || $item['span'] === '' || ! in_array($item['category'], SemanticGroundingPolicy::CATEGORIES, true) || ($start = strpos($text, $item['span'])) === false) {
                    throw new \UnexpectedValueException;
                }
                // Store byte offsets into the immutable candidate, not arbitrary provider prose.
                $spans[] = ['start' => $start, 'length' => strlen($item['span']), 'category' => $item['category']];
            }

            return ['verdict' => $data['supported'] ? 'passed' : 'rejected', 'category' => $spans[0]['category'] ?? null, 'spans' => $spans];
        } catch (Throwable) {
            return ['verdict' => 'unavailable', 'category' => 'semantic_malformed', 'spans' => []];
        }
    }
}
