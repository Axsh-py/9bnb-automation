<?php

namespace App\Domain\ContentGeneration;

use Illuminate\Support\Facades\DB;

final class DetectDraftSimilarity
{
    public function maxSimilarity(int $destinationId, string $body, ?int $requestId = null): float
    {
        $query = DB::table('content_drafts')->where('destination_id', $destinationId);
        $revision = $requestId === null ? null : DB::table('content_property_draft_contexts as c')
            ->join('content_generation_requests as r', 'r.id', '=', 'c.request_id')->where('c.request_id', $requestId)
            ->whereNotNull('c.parent_draft_id')->first(['r.property_source_system', 'r.property_source_id']);
        if ($revision !== null) {
            // A database-validated changed-property revision can overlap its own
            // history. Cross-property similarity and exact body hashes stay strict.
            $query->whereNotIn('request_id', DB::table('content_generation_requests')
                ->where('property_source_system', $revision->property_source_system)
                ->where('property_source_id', $revision->property_source_id)->select('id'));
        }
        $max = 0.0;
        foreach ($query->orderByDesc('id')->limit(50)->pluck('body_markdown') as $prior) {
            $max = max($max, $this->jaccard($body, (string) $prior));
        }

        return $max;
    }

    private function jaccard(string $a, string $b): float
    {
        $sa = $this->shingles($a);
        $sb = $this->shingles($b);
        if (! $sa || ! $sb) {
            return 0.0;
        }
        $i = count(array_intersect_key($sa, $sb));
        $u = count($sa + $sb);

        return $u ? round($i / $u, 4) : 0.0;
    }

    private function shingles(string $text): array
    {
        $words = preg_split('/[^\pL\pN]+/u', mb_strtolower($text), -1, PREG_SPLIT_NO_EMPTY);
        $out = [];
        for ($i = 0; $i + 4 < count($words); $i++) {
            $out[implode(' ', array_slice($words, $i, 5))] = true;
        }

        return $out;
    }
}
