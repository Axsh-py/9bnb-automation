<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
-- An expired lease means our own worker stopped (seen live: Docker was stopped mid-verification) and proves
-- nothing about the source. Recovery stays operator-requested, audited and once per exhausted verification.
CREATE OR REPLACE FUNCTION evidence_failure_recoverable(reason text) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
    SELECT COALESCE(reason IN ('provider_timeout','provider_upstream_unavailable','provider_rate_limited','source_fetch_unavailable',
        'provider_invalid_response','lease_expired'),false)
$$;
SQL);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION evidence_failure_recoverable(reason text) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
    SELECT COALESCE(reason IN ('provider_timeout','provider_upstream_unavailable','provider_rate_limited','source_fetch_unavailable',
        'provider_invalid_response'),false)
$$;
SQL);
    }
};
