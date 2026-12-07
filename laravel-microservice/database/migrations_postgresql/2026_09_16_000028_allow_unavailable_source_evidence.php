<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement('ALTER TABLE destination_source_evidence DROP CONSTRAINT IF EXISTS destination_source_evidence_fetch_status_check');
        DB::statement('ALTER TABLE destination_source_evidence DROP CONSTRAINT IF EXISTS destination_source_evidence_rejection_reason_check');

        DB::statement("
            ALTER TABLE destination_source_evidence
            ADD CONSTRAINT destination_source_evidence_fetch_status_check
            CHECK (fetch_status IN ('fetched','unsupported','invalid','unavailable'))
        ");

        DB::statement("
            ALTER TABLE destination_source_evidence
            ADD CONSTRAINT destination_source_evidence_rejection_reason_check
            CHECK (rejection_reason IN (
                'empty_content','unsupported_source','fetch_url_too_long',
                'geography_mismatch','geography_unconfirmed',
                'outside_research_window','insufficient_event_timing',
                'no_supported_atomic_claim','invalid_candidate',
                'duplicate_source','duplicate_content','source_unavailable'
            ))
        ");
    }

    public function down(): void
    {
        if (DB::table('destination_source_evidence')
            ->where('fetch_status', 'unavailable')->exists()) {
            throw new \RuntimeException(
                'Cannot remove unavailable evidence support while unavailable source records exist.'
            );
        }

        DB::statement('ALTER TABLE destination_source_evidence DROP CONSTRAINT IF EXISTS destination_source_evidence_fetch_status_check');
        DB::statement('ALTER TABLE destination_source_evidence DROP CONSTRAINT IF EXISTS destination_source_evidence_rejection_reason_check');

        DB::statement("
            ALTER TABLE destination_source_evidence
            ADD CONSTRAINT destination_source_evidence_fetch_status_check
            CHECK (fetch_status IN ('fetched','unsupported','invalid'))
        ");

        DB::statement("
            ALTER TABLE destination_source_evidence
            ADD CONSTRAINT destination_source_evidence_rejection_reason_check
            CHECK (rejection_reason IN (
                'empty_content','unsupported_source','fetch_url_too_long',
                'geography_mismatch','geography_unconfirmed',
                'outside_research_window','insufficient_event_timing',
                'no_supported_atomic_claim','invalid_candidate',
                'duplicate_source','duplicate_content'
            ))
        ");
    }
};