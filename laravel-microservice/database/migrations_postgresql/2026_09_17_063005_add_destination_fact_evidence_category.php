<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement('
            ALTER TABLE destination_evidence_claims
            DROP CONSTRAINT destination_evidence_claims_category_check
        ');

        DB::statement("
            ALTER TABLE destination_evidence_claims
            ADD CONSTRAINT destination_evidence_claims_category_check
            CHECK (
                category IN (
                    'opening',
                    'event',
                    'operating_change',
                    'access_update',
                    'destination_update',
                    'destination_fact'
                )
            )
        ");

        DB::statement('
            ALTER TABLE destination_evidence_assessment_claims
            DROP CONSTRAINT destination_evidence_assessment_claims_category_check
        ');

        DB::statement("
            ALTER TABLE destination_evidence_assessment_claims
            ADD CONSTRAINT destination_evidence_assessment_claims_category_check
            CHECK (
                category IN (
                    'opening',
                    'event',
                    'operating_change',
                    'access_update',
                    'destination_update',
                    'destination_fact'
                )
            )
        ");
    }

    public function down(): void
    {
        if (
            DB::table('destination_evidence_claims')->where('category', 'destination_fact')->exists()
            || DB::table('destination_evidence_assessment_claims')->where('category', 'destination_fact')->exists()
        ) {
            throw new RuntimeException(
                'Cannot remove destination_fact category while audited destination facts exist.'
            );
        }

        DB::statement('
            ALTER TABLE destination_evidence_claims
            DROP CONSTRAINT destination_evidence_claims_category_check
        ');

        DB::statement("
            ALTER TABLE destination_evidence_claims
            ADD CONSTRAINT destination_evidence_claims_category_check
            CHECK (
                category IN (
                    'opening',
                    'event',
                    'operating_change',
                    'access_update',
                    'destination_update'
                )
            )
        ");

        DB::statement('
            ALTER TABLE destination_evidence_assessment_claims
            DROP CONSTRAINT destination_evidence_assessment_claims_category_check
        ');

        DB::statement("
            ALTER TABLE destination_evidence_assessment_claims
            ADD CONSTRAINT destination_evidence_assessment_claims_category_check
            CHECK (
                category IN (
                    'opening',
                    'event',
                    'operating_change',
                    'access_update',
                    'destination_update'
                )
            )
        ");
    }
};
