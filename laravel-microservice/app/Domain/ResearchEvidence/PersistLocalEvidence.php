<?php

namespace App\Domain\ResearchEvidence;

use App\Infrastructure\Anthropic\AnthropicLocalEvidenceExtractor;
use App\Models\DestinationSourceEvidence;
use Illuminate\Support\Facades\DB;

final class PersistLocalEvidence
{
    public function handle(DestinationSourceEvidence $source, array $result): void
    {
        DB::table('destination_local_evidence_checks')->insert([
            'source_evidence_id' => $source->id, 'status' => $result['status'], 'version' => $result['version'],
            'extractor_prompt_hash' => hash('sha256', AnthropicLocalEvidenceExtractor::EXTRACT_PROMPT),
            'verifier_prompt_hash' => hash('sha256', AnthropicLocalEvidenceExtractor::VERIFY_PROMPT),
            'model_name' => config('destination_research.anthropic.model'),
        ]);
        $seen = [];
        foreach ($result['items'] as $item) {
            $identity = mb_substr(EvidenceText::identity($item['name']), 0, 255);
            if (isset($seen[$item['category'].'/'.$identity])) {
                continue;
            }
            $seen[$item['category'].'/'.$identity] = true;
            $item['excerpts'] = json_encode($item['excerpts'], JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE);
            DB::table('destination_local_evidence')->insert($item + [
                'source_evidence_id' => $source->id, 'destination_id' => $source->destination_id, 'identity_key' => $identity,
                'source_url' => $source->canonical_url, 'checked_at' => $source->fetched_at, 'evidence_hash' => '',
            ]);
        }
    }
}
