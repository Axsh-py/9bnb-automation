<?php

namespace App\Domain\SeoContentPlanning;

use App\Models\SeoContentPlanningPolicy;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

final class RecordSeoPlanningPolicy
{
    /** Explicit operator action only; jobs never publish their cached configuration. */
    public function handle(array $policy): SeoContentPlanningPolicy
    {
        $json = json_encode($policy, JSON_THROW_ON_ERROR);
        if (strlen($json) > 32768 || ! DB::selectOne('SELECT `seo_validate_policy`(CAST(? AS JSON)) AS `valid`', [$json])->valid) {
            throw new InvalidArgumentException('Invalid bounded SEO planning policy.');
        }

        return DB::transaction(function () use ($json, $policy) {
            // Also serializes first activation when the singleton row is absent.
            DB::statement('SELECT app_transaction_lock(190021) AS `value`');
            DB::table('seo_content_planning_policy_state')->where('id', true)->lockForUpdate()->first();
            $fingerprint = DB::selectOne('SELECT SHA2(app_json_text(CAST(? AS JSON)), 256) AS `hash`', [$json])->hash;
            $record = SeoContentPlanningPolicy::where('fingerprint', $fingerprint)->first()
                ?? SeoContentPlanningPolicy::create(['payload' => $policy])->fresh();
            DB::table('seo_content_planning_policy_state')->updateOrInsert(['id' => true], ['policy_id' => $record->id]);

            return $record;
        }, 3);
    }
}
