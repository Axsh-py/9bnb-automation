<?php

namespace App\Console\Commands;

use App\Domain\ContentGeneration\ContentGenerationUnavailable;
use App\Domain\ContentGeneration\RemediateSemanticGrounding as Remediate;
use App\Domain\ContentGeneration\VerifyContentGrounding;
use Illuminate\Console\Command;

final class RemediateSemanticGrounding extends Command
{
    protected $signature = 'content:remediate-semantic-grounding {draft* : Exact existing draft IDs} {--audit-only : Record the historical semantic check without requesting a new version} {--retry-unavailable : Append a fresh historical check after an unavailable check; retain all prior decisions}';

    protected $description = 'Audit exact historical drafts and request unpublished replacements through the operator review contract';

    public function handle(VerifyContentGrounding $verify, Remediate $remediate): int
    {
        foreach ($this->argument('draft') as $raw) {
            if (! ctype_digit($raw) || (int) $raw < 1) {
                $this->error('Provide positive draft IDs.');

                return self::INVALID;
            }
        }
        foreach (array_unique($this->argument('draft')) as $raw) {
            try {
                $result = $this->option('audit-only') ? $verify->historical((int) $raw, (bool) $this->option('retry-unavailable')) : $remediate->handle((int) $raw, (bool) $this->option('retry-unavailable'));
                $this->line(json_encode(['draft_id' => (int) $raw, 'audit_only' => (bool) $this->option('audit-only'),
                    'candidate_id' => $result->candidate_id, 'verdict' => $result->verdict ?? null, 'category' => $result->category ?? null,
                    'request_id' => $result->request_id ?? null], JSON_THROW_ON_ERROR));
            } catch (ContentGenerationUnavailable $e) {
                $this->error('Semantic check could not complete: '.$e->reason.'. No replacement was authorized.');

                return self::FAILURE;
            } catch (\Throwable) {
                $this->error('The draft state changed or does not allow remediation. Inspect the safe status projection.');

                return self::FAILURE;
            }
        }

        return self::SUCCESS;
    }
}
