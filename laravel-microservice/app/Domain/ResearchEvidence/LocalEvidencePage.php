<?php

namespace App\Domain\ResearchEvidence;

use InvalidArgumentException;

final class LocalEvidencePage
{
    /** Number bounded verbatim page fragments; models select IDs, never rewrite quotations. */
    public static function chunks(string $text): array
    {
        $chunks = [];
        foreach (preg_split('/\R/u', $text) as $line) {
            while ($line !== '') {
                $piece = mb_substr($line, 0, 600);
                $line = mb_substr($line, mb_strlen($piece));
                if (trim($piece) !== '') {
                    $chunks[] = $piece;
                }
            }
        }

        return $chunks;
    }

    public static function schema(): array
    {
        $schema = LocalEvidenceContract::schema();
        $item = &$schema['properties']['items']['items'];
        unset($item['properties']['geography_excerpt'], $item['properties']['excerpts']);
        $item['properties']['geography_chunk_id'] = ['type' => 'integer'];
        $item['properties']['excerpt_chunk_ids'] = ['type' => 'array', 'items' => ['type' => 'integer']];
        $item['required'] = array_keys($item['properties']);

        return $schema;
    }

    public static function bind(array $data, array $chunks): array
    {
        if (array_keys($data) !== ['items'] || ! is_array($data['items']) || ! array_is_list($data['items']) || count($data['items']) > 6) {
            throw new InvalidArgumentException('Invalid local extraction shape.');
        }
        $keys = self::schema()['properties']['items']['items']['required'];
        sort($keys);
        foreach ($data['items'] as &$item) {
            $actual = is_array($item) ? array_keys($item) : [];
            sort($actual);
            if ($actual !== $keys || ! is_array($item['excerpt_chunk_ids']) || ! array_is_list($item['excerpt_chunk_ids'])
                || count($item['excerpt_chunk_ids']) < 1 || count($item['excerpt_chunk_ids']) > 8) {
                throw new InvalidArgumentException('Invalid local extraction references.');
            }
            foreach ([$item['geography_chunk_id'], ...$item['excerpt_chunk_ids']] as $id) {
                if (! is_int($id) || ! array_key_exists($id, $chunks)) {
                    throw new InvalidArgumentException('Unknown fetched page fragment.');
                }
            }
            $item['geography_excerpt'] = $chunks[$item['geography_chunk_id']];
            $item['excerpts'] = array_map(fn ($id) => $chunks[$id], array_values(array_unique($item['excerpt_chunk_ids'])));
            unset($item['geography_chunk_id'], $item['excerpt_chunk_ids']);
        }

        return $data;
    }
}
