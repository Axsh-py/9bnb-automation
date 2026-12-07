<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION semantic_normalized_property_facts(snapshot_id bigint)
RETURNS jsonb
LANGUAGE sql
STABLE
AS $$
    SELECT '[]'::jsonb
$$;
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException(
            'Forward-only: unsupported listing-type semantics were deliberately removed.'
        );
    }
};
