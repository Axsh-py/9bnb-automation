<?php

namespace Tests\Support;

final class AnthropicResearchFixtures
{
    public static function source(string $url = 'https://www.gob.mx/sectur'): array
    {
        return ['type' => 'web_search_result', 'url' => $url, 'title' => 'Tourism source fixture',
            'page_age' => 'September 19, 2026', 'encrypted_content' => 'opaque-provider-content-never-persisted'];
    }

    public static function response(?array $sources = null): array
    {
        return ['type' => 'message', 'role' => 'assistant', 'id' => 'msg_fixture_01', 'model' => 'claude-sonnet-5',
            'stop_reason' => 'end_turn', 'usage' => ['input_tokens' => 120, 'output_tokens' => 60],
            'content' => [
                ['type' => 'server_tool_use', 'id' => 'srvtoolu_search_01', 'name' => 'web_search', 'input' => ['query' => 'fixture']],
                ['type' => 'web_search_tool_result', 'tool_use_id' => 'srvtoolu_search_01', 'content' => $sources ?? [self::source()]],
            ]];
    }

    public static function fetchBlocks(): array
    {
        return [
            ['type' => 'server_tool_use', 'id' => 'srvtoolu_fetch_01', 'name' => 'web_fetch', 'input' => ['url' => 'https://www.gob.mx/sectur']],
            ['type' => 'web_fetch_tool_result', 'tool_use_id' => 'srvtoolu_fetch_01', 'content' => [
                'type' => 'web_fetch_result', 'url' => 'https://www.gob.mx/sectur', 'retrieved_at' => '2026-09-20T11:59:00Z',
                'content' => ['type' => 'document', 'title' => 'Fetched tourism source fixture',
                    'source' => ['type' => 'text', 'media_type' => 'text/plain', 'data' => str_repeat('Short extracted factual fixture. ', 100)],
                    'citations' => ['enabled' => true]],
            ]],
        ];
    }
}
