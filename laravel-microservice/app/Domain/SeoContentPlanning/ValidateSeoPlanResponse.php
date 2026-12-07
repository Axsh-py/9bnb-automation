<?php

namespace App\Domain\SeoContentPlanning;

use JsonException;

final class ValidateSeoPlanResponse
{
    public function handle(string $json, PlanningInput $input): array
    {
        if (strlen($json) > 65536) {
            throw new PlanningUnavailable;
        }
        try {
            $object = json_decode($json, false, 24, JSON_THROW_ON_ERROR);
            $this->rejectDuplicateKeys($json);
            $this->shape($object, self::schema($input));
            $data = json_decode($json, true, 24, JSON_THROW_ON_ERROR);
        } catch (JsonException) {
            throw new PlanningUnavailable;
        }
        $payload = $input->payload;
        $limits = $payload['policy']['limits'];
        if (count($data['supporting_topics']) > $limits['topics'] || count($data['outline']) < 1 || count($data['outline']) > $limits['sections']
            || count($data['faq_questions']) > $limits['faqs'] || ($payload['opportunity']['content_type'] === 'faq' && $data['faq_questions'] === [])
            || count($data['schema_intents']) < 1 || count($data['schema_intents']) > 3 || count(array_unique($data['schema_intents'])) !== count($data['schema_intents'])) {
            throw new PlanningUnavailable;
        }
        foreach ($data['outline'] as $section) {
            if (count($section['h3']) > $limits['h3']) {
                throw new PlanningUnavailable;
            }
        }
        $seen = [];
        $allowedIds = array_column($payload['claims'], 'evidence_claim_id');
        foreach (self::fields($data) as $field) {
            $node = $field['node'];
            $kind = $field['kind'];
            $limit = match ($field['path']) {
                'seo_title' => $limits['title'], 'meta_description' => $limits['meta'], 'h1' => $limits['h1'],
                default => $limits[match ($kind) {
                    'topic' => 'topic', 'faq' => 'question', default => 'heading'
                }],
            };
            $catalogue = $payload['catalogue'][match ($kind) {
                'h2', 'h3' => 'headings', 'faq' => 'questions', default => 'phrases'
            }];
            if (mb_strlen($node['text']) < 1 || mb_strlen($node['text']) > $limit
                || ! array_filter($catalogue, fn ($entry) => $entry['text'] === $node['text'] && $entry['evidence_claim_ids'] === $node['evidence_claim_ids'])
                || array_diff($node['evidence_claim_ids'], $allowedIds)
                || count(array_unique($node['evidence_claim_ids'])) !== count($node['evidence_claim_ids'])
                || preg_match('/[\x00-\x1f\x7f]|:\/\/|www\.|```|<[^>]+>|\b(search.?volume|keyword.?difficulty|CPC|ranking|traffic|popularity)\b/iu', $node['text'])) {
                throw new PlanningUnavailable;
            }
            if (in_array($kind, ['topic', 'faq'], true)) {
                $normalized = $kind.':'.mb_strtolower(preg_replace('/\s+/u', ' ', trim($node['text'])));
                if (isset($seen[$normalized])) {
                    throw new PlanningUnavailable;
                }
                $seen[$normalized] = true;
            }
        }

        return $data;
    }

    /** Enumerate every field once; positions match the DB's independently enforced hierarchy. */
    public static function fields(array $response): array
    {
        $fields = [];
        foreach (['primary_topic', 'seo_title', 'meta_description', 'h1'] as $key) {
            $fields[] = ['path' => $key, 'kind' => $key === 'primary_topic' ? 'topic' : 'metadata', 'position' => 0, 'parent_position' => null, 'node' => $response[$key]];
        }
        foreach ($response['supporting_topics'] as $index => $node) {
            $fields[] = ['path' => "supporting_topics.{$index}", 'kind' => 'topic', 'position' => $index + 1, 'parent_position' => null, 'node' => $node];
        }
        $position = 0;
        foreach ($response['outline'] as $index => $section) {
            $parent = $position++;
            $fields[] = ['path' => "outline.{$index}.h2", 'kind' => 'h2', 'position' => $parent, 'parent_position' => null, 'node' => $section['h2']];
            foreach ($section['h3'] as $childIndex => $node) {
                $fields[] = ['path' => "outline.{$index}.h3.{$childIndex}", 'kind' => 'h3', 'position' => $position++, 'parent_position' => $parent, 'node' => $node];
            }
        }
        foreach ($response['faq_questions'] as $index => $node) {
            $fields[] = ['path' => "faq_questions.{$index}", 'kind' => 'faq', 'position' => $index, 'parent_position' => null, 'node' => $node];
        }

        return $fields;
    }

    public static function schema(PlanningInput $input): array
    {
        $object = static fn (array $properties) => ['type' => 'object', 'additionalProperties' => false, 'required' => array_keys($properties), 'properties' => $properties];
        $list = static fn (array $items) => ['type' => 'array', 'items' => $items];
        $limits = $input->payload['policy']['limits'];
        $node = static function (string $group, int $limit) use ($input, $object, $list): array {
            $texts = array_values(array_unique(array_column(array_filter($input->payload['catalogue'][$group],
                static fn (array $entry) => mb_strlen($entry['text']) <= $limit), 'text')));
            if ($texts === []) {
                throw new PlanningUnavailable('planner_configuration');
            }

            return $object(['text' => ['type' => 'string', 'enum' => $texts],
                'evidence_claim_ids' => $list(['type' => 'integer', 'enum' => array_column($input->payload['claims'], 'evidence_claim_id')])]);
        };
        $topic = $node('phrases', $limits['topic']);
        $heading = $node('headings', $limits['heading']);
        $question = $node('questions', $limits['question']);

        return $object([
            'search_intent' => ['type' => 'string', 'enum' => $input->payload['allowed_search_intents']],
            'primary_topic' => $topic, 'supporting_topics' => $list($topic),
            'seo_title' => $node('phrases', $limits['title']), 'meta_description' => $node('phrases', $limits['meta']), 'h1' => $node('phrases', $limits['h1']),
            'update_scope' => ['type' => 'string', 'enum' => $input->payload['allowed_update_scopes']],
            'outline' => $list($object(['h2' => $heading, 'h3' => $list($heading)])), 'faq_questions' => $list($question),
            'schema_intents' => $list(['type' => 'string', 'enum' => $input->payload['allowed_schema_intents']]),
        ]);
    }

    private function shape(mixed $value, array $schema): void
    {
        $valid = match ($schema['type']) {
            'object' => is_object($value), 'array' => is_array($value), 'string' => is_string($value), 'integer' => is_int($value) && $value > 0,
            default => false,
        };
        if (! $valid || (isset($schema['enum']) && ! in_array($value, $schema['enum'], true))) {
            throw new PlanningUnavailable;
        }
        if ($schema['type'] === 'object') {
            $keys = array_keys(get_object_vars($value));
            $expected = $schema['required'];
            sort($keys);
            sort($expected);
            if ($keys !== $expected) {
                throw new PlanningUnavailable;
            }
            foreach ($schema['properties'] as $key => $childSchema) {
                $this->shape($value->{$key}, $childSchema);
            }
        } elseif ($schema['type'] === 'array') {
            foreach ($value as $item) {
                $this->shape($item, $schema['items']);
            }
        }
    }

    /** Reject duplicate and escaped-equivalent keys at every object depth. */
    private function rejectDuplicateKeys(string $json): void
    {
        preg_match_all('/"(?:\\\\.|[^"\\\\])*"|[\[\]{},:]/s', $json, $tokens);
        $stack = [];
        foreach ($tokens[0] as $token) {
            if ($token === '{' || $token === '[') {
                $stack[] = ['object' => $token === '{', 'key' => $token === '{', 'seen' => []];
            } elseif ($token === '}' || $token === ']') {
                array_pop($stack);
            } elseif ($stack !== []) {
                $index = array_key_last($stack);
                if ($token === ',' && $stack[$index]['object']) {
                    $stack[$index]['key'] = true;
                } elseif ($token[0] === '"' && $stack[$index]['key']) {
                    $key = json_decode($token, true, 4, JSON_THROW_ON_ERROR);
                    if (isset($stack[$index]['seen'][$key])) {
                        throw new PlanningUnavailable;
                    }
                    $stack[$index]['seen'][$key] = true;
                    $stack[$index]['key'] = false;
                }
            }
        }
    }
}
