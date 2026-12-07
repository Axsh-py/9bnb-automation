<?php

namespace App\Domain\ResearchEvidence;

use App\Infrastructure\Anthropic\AnthropicConfiguration;
use App\Jobs\VerifyClaimedResearchEvidence;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\DB;
use Throwable;

final class DispatchEvidenceVerification
{
    public function __construct(private ClaimEvidenceVerification $claim, private FinishEvidenceVerificationAttempt $finish) {}

    public function handle(CarbonImmutable $now, int $limit = 25): int
    {
        // Maintenance, a broken configuration or a shared provider cooldown defers every verification
        // without claiming it, so none of them spends an attempt.
        if (config('destination_research.maintenance')
            || app(AnthropicConfiguration::class)->routeProblems(['research']) !== []
            || DB::table('evidence_provider_cooldowns')->where('paused_until', '>', $now)->exists()) {
            return 0;
        }
        $ids = DB::table('destination_research_discoveries as d')
            ->leftJoin('destination_evidence_verifications as v', 'v.discovery_id', '=', 'd.id')
            ->where('d.verification_pending', true)
            ->where(fn ($q) => $q->whereNull('v.id')->orWhere('v.status', 'pending')
                ->orWhere(fn ($q) => $q->where('v.status', 'retry_wait')->where('v.retry_at', '<=', $now))
                ->orWhere(fn ($q) => $q->where('v.status', 'running')->where('v.lease_expires_at', '<=', $now)))
            ->orderBy('d.id')->limit(max(1, min(25, $limit)))->pluck('d.id');
        $count = 0;
        foreach ($ids as $id) {
            $verification = $this->claim->handle($id, $now);
            if ($verification === null) {
                continue;
            }
            try {
                Bus::dispatch(new VerifyClaimedResearchEvidence($id, $verification->ownership_token));
                $count++;
            } catch (Throwable) {
                $this->finish->fail($id, $verification->ownership_token, CarbonImmutable::now(),
                    new EvidenceVerificationUnavailable('dispatch_failed'));
            }
        }

        return $count;
    }
}
