<?php

namespace App\Domain\ContentGeneration;

use Illuminate\Support\Facades\DB;
use Throwable;

final class VerifyContentGrounding
{
    public function __construct(private SemanticGroundingVerifier $verifier) {}

    public function generation(OwnedContentGeneration $owned, array $response): int
    {
        $policy = $owned->input->payload['policy']['semantic_grounding'] ?? null;
        if (! is_array($policy)) {
            throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'semantic_unavailable');
        }
        $candidate = $this->candidate($owned->attemptId, $owned->inputHash, $response, $policy, null);
        $decision = $this->decide($candidate);
        if ($decision->verdict !== 'passed') {
            throw new ContentGenerationUnavailable('grounding_failed', validationRule: $decision->verdict === 'rejected' ? 'semantic_unsupported' : 'semantic_unavailable');
        }

        return $candidate->id;
    }

    public function historical(int $draftId, bool $retryUnavailable = false): object
    {
        $draft = DB::table('content_drafts')->where('id', $draftId)->sole();
        $input = DB::table('content_generation_inputs')->where('attempt_id', $draft->attempt_id)->sole();
        $prior = DB::table('content_semantic_candidates')->where('historical_draft_id', $draftId)->orderByDesc('check_number')->first();
        $number = 1;
        if ($prior !== null) {
            $decision = DB::table('content_semantic_decisions')->where('candidate_id', $prior->id)->first();
            if (! $retryUnavailable || ($decision !== null && $decision->verdict !== 'unavailable')) {
                return $this->decide($prior);
            }
            $number = $prior->check_number + 1;
        }
        $response = json_decode(DB::selectOne('SELECT semantic_draft_response(?) AS response', [$draftId])->response, true, 32, JSON_THROW_ON_ERROR);
        $candidate = $this->candidate($draft->attempt_id, $input->input_hash, $response, config('content_generation.policy.semantic_grounding'), $draftId, $number);

        return $this->decide($candidate);
    }

    private function candidate(int $attemptId, string $inputHash, array $response, array $policy, ?int $historical, int $number = 1): object
    {
        $purpose = $historical === null ? 'generation' : 'historical';
        $responseJson = json_encode($response, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE);
        $policyJson = json_encode($policy, JSON_THROW_ON_ERROR);
        DB::table('content_semantic_candidates')->insertOrIgnore([
            'attempt_id' => $attemptId, 'historical_draft_id' => $historical, 'purpose' => $purpose,
            'input_hash' => $inputHash, 'response' => $responseJson, 'response_hash' => '',
            'verifier_policy' => $policyJson, 'scoped_units' => '[]', 'scoped_input_hash' => '', 'check_number' => $number,
        ]);
        $candidate = DB::table('content_semantic_candidates')->where('attempt_id', $attemptId)->where('purpose', $purpose)->where('check_number', $number)->sole();
        $matches = DB::selectOne('SELECT (((`content_semantic_candidates`.`response` = `semantic_canonical_response`(CAST(? AS JSON))) AND (`content_semantic_candidates`.`verifier_policy` = CAST(? AS JSON))) AND (`content_semantic_candidates`.`input_hash` = ?)) AS `matches` FROM `content_semantic_candidates` AS `content_semantic_candidates` WHERE (`content_semantic_candidates`.`id` = ?)', [$responseJson, $policyJson, $inputHash, $candidate->id])->matches;
        if (! $matches) {
            throw new ContentGenerationUnavailable('grounding_failed', validationRule: 'semantic_malformed');
        }

        return $candidate;
    }

    private function decide(object $candidate): object
    {
        $existing = DB::table('content_semantic_decisions')->where('candidate_id', $candidate->id)->first();
        if ($existing !== null) {
            return $existing;
        }
        $units = json_decode($candidate->scoped_units, true, 32, JSON_THROW_ON_ERROR);
        $policy = json_decode($candidate->verifier_policy, true, 16, JSON_THROW_ON_ERROR);
        try {
            $decisions = $this->verifier->verify($units, $policy);
            if (! array_is_list($decisions) || count($decisions) !== count($units)) {
                throw new \UnexpectedValueException;
            }
            foreach ($decisions as $decision) {
                if (! is_array($decision) || ! in_array($decision['verdict'] ?? null, ['passed', 'rejected', 'unavailable'], true)) {
                    throw new \UnexpectedValueException;
                }
            }
        } catch (Throwable) {
            $decisions = array_fill(0, count($units), ['verdict' => 'unavailable', 'category' => 'semantic_unavailable', 'spans' => []]);
        }
        if (in_array('semantic_deferred', array_column($decisions, 'category'), true)) {
            // A throttled or unreachable verifier decides nothing: record no verdict and retry later.
            throw new ContentGenerationUnavailable('generator_rate_limited', 900);
        }
        $verdict = 'passed';
        $category = null;
        foreach ($decisions as $decision) {
            if ($decision['verdict'] !== 'passed' && ($verdict === 'passed' || $decision['verdict'] === 'unavailable')) {
                $verdict = $decision['verdict'];
                $category = $decision['category'];
            }
        }
        DB::table('content_semantic_decisions')->insertOrIgnore(['candidate_id' => $candidate->id, 'verdict' => $verdict, 'category' => $category, 'unit_decisions' => json_encode($decisions, JSON_THROW_ON_ERROR)]);

        return DB::table('content_semantic_decisions')->where('candidate_id', $candidate->id)->sole();
    }
}
