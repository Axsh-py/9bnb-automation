<?php

namespace App\Domain\ResearchEvidence;

use JsonException;

final class ValidateEvidenceAssessmentResponse
{
    public function handle(string $json, EvidenceAssessmentInput $input): array
    {
        try {
            $data = json_decode($json, true, 16, JSON_THROW_ON_ERROR);
        } catch (JsonException) {
            throw new EvidenceAssessmentUnavailable;
        }
        if (! is_array($data) || array_keys($data) !== ['decisions'] || ! is_array($data['decisions'])
            || ! array_is_list($data['decisions']) || count($data['decisions']) !== count($input->claims)) {
            throw new EvidenceAssessmentUnavailable;
        }
        $allowed = $input->allowedPriorIds();
        $validated = [];
        foreach ($data['decisions'] as $row) {
            if (! is_array($row)) {
                throw new EvidenceAssessmentUnavailable;
            }
            $keys = array_keys($row);
            sort($keys);
            if ($keys !== ['classification', 'evidence_claim_id', 'matched_prior_claim_id']
                || ! is_int($row['evidence_claim_id']) || ! array_key_exists($row['evidence_claim_id'], $allowed)
                || isset($validated[$row['evidence_claim_id']])) {
                throw new EvidenceAssessmentUnavailable;
            }
            $reason = match ($row['classification']) {
                'semantic_repeat' => 'semantic_prior_match',
                'new_nonmeaningful' => 'new_low_materiality',
                'new_meaningful' => 'new_material_change',
                default => throw new EvidenceAssessmentUnavailable,
            };
            $prior = $row['matched_prior_claim_id'];
            if ($row['classification'] === 'semantic_repeat'
                ? (! is_int($prior) || ! in_array($prior, $allowed[$row['evidence_claim_id']], true))
                : $prior !== null) {
                throw new EvidenceAssessmentUnavailable;
            }
            $validated[$row['evidence_claim_id']] = $row + ['decision_method' => 'model_assisted', 'reason_code' => $reason];
        }

        return $validated;
    }

    public static function schema(): array
    {
        return ['type' => 'object', 'additionalProperties' => false, 'required' => ['decisions'], 'properties' => [
            'decisions' => ['type' => 'array', 'items' => [
                'type' => 'object', 'additionalProperties' => false,
                'required' => ['evidence_claim_id', 'classification', 'matched_prior_claim_id'],
                'properties' => [
                    'evidence_claim_id' => ['type' => 'integer'],
                    'classification' => ['type' => 'string', 'enum' => ['semantic_repeat', 'new_nonmeaningful', 'new_meaningful']],
                    'matched_prior_claim_id' => ['type' => ['integer', 'null']],
                ],
            ]],
        ]];
    }
}
