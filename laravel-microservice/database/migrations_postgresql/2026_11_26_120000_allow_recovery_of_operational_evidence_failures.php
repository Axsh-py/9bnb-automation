<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    /**
     * Recovery only starts a fresh research cycle; it never accepts a source. Operational failures
     * (maintenance, configuration, credentials, worker loss) and an unprovable fetch of an unreachable
     * page say nothing against the destination. Suspicious replies (unsafe, malformed, oversized) stay excluded.
     */
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION evidence_failure_recoverable(reason text) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
    SELECT COALESCE(reason IN ('provider_timeout','provider_upstream_unavailable','provider_rate_limited','source_fetch_unavailable',
        'provider_invalid_response','lease_expired','provider_unavailable','provider_configuration','provider_request_unavailable',
        'worker_failed','dispatch_failed','provider_missing_provenance'),false)
$$;
SQL);
    }

    public function down(): void
    {
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION evidence_failure_recoverable(reason text) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
    SELECT COALESCE(reason IN ('provider_timeout','provider_upstream_unavailable','provider_rate_limited','source_fetch_unavailable',
        'provider_invalid_response','lease_expired'),false)
$$;
SQL);
    }
};
