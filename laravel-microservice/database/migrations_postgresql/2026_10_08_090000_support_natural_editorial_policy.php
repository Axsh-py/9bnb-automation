<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
ALTER FUNCTION editorial_writing_policy_valid(jsonb) RENAME TO editorial_writing_policy_valid_v44;
CREATE FUNCTION editorial_writing_policy_valid(policy jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 SELECT CASE WHEN policy->>'version'='content-generation-v4.5-natural-editorial' THEN
   coalesce(policy->'editorial_writing'='{"version":"hospitality-editorial-v1.4","prompt_sha256":"b40262f21ed5d2c626858236cafccb174e0f5d8cf75cd1bd1a850fd7d32adc1e"}'::jsonb
   AND policy->'editorial_composition'->>'quality_version'='explicit-findings-v3'
   AND editorial_writing_policy_valid_v44(
     jsonb_set(jsonb_set(jsonb_set(policy,'{version}','"content-generation-v4.4-editorial-composition"'::jsonb),
       '{editorial_writing}','{"version":"hospitality-editorial-v1.3","prompt_sha256":"95571d3636bf7f1297959f3a6750a573e822c8d74278cfbc6342e8aae8ade08a"}'::jsonb),
       '{editorial_composition,quality_version}','"explicit-findings-v2"'::jsonb)),false)
 ELSE editorial_writing_policy_valid_v44(policy) END
$$;

-- Delegate V4.5 to the exact V4.4 evidence scope. No source or claim is added.
ALTER FUNCTION semantic_scoped_units(jsonb,jsonb) RENAME TO semantic_scoped_units_v44;
CREATE FUNCTION semantic_scoped_units(payload jsonb,response jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
 SELECT semantic_scoped_units_v44(
   CASE WHEN payload->'policy'->>'version'='content-generation-v4.5-natural-editorial'
    THEN jsonb_set(payload,'{policy,version}','"content-generation-v4.4-editorial-composition"'::jsonb)
    ELSE payload END,response)
$$;
SQL);
        foreach (['guard_local_guide_input()', 'guard_local_guide_upgrade()'] as $signature) {
            $row = DB::selectOne('SELECT pg_get_functiondef(to_regprocedure(format(\'%I.\' || ?,current_schema()))) AS definition', [$signature]);
            $definition = $row?->definition;
            $needle = "'content-generation-v4.4-editorial-composition'";
            if (! is_string($definition) || substr_count($definition, $needle) !== 1) {
                throw new RuntimeException('Unexpected local-guide guard; natural editorial upgrade refused.');
            }
            DB::unprepared(str_replace($needle, $needle.",'content-generation-v4.5-natural-editorial'", $definition));
        }
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve historical policy and draft contracts.');
    }
};
