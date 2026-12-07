<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
ALTER FUNCTION editorial_writing_policy_valid(jsonb) RENAME TO editorial_writing_policy_valid_v45;
CREATE FUNCTION editorial_writing_policy_valid(policy jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 SELECT CASE WHEN policy->>'version'='content-generation-v4.6-developed-editorial' THEN
   coalesce(policy->'editorial_writing'='{"version":"hospitality-editorial-v1.5","prompt_sha256":"538d28375f963579c74c93aeb9962263d429bc182fcb96b284373c2c708e469e"}'::jsonb
   AND policy->'editorial_composition'->>'quality_version'='explicit-findings-v4'
   AND policy->'editorial_composition'->>'plan_version'='fact-allocation-v3'
   AND editorial_writing_policy_valid_v45(
     jsonb_set(jsonb_set(jsonb_set(jsonb_set(policy,'{version}','"content-generation-v4.5-natural-editorial"'::jsonb),
       '{editorial_writing}','{"version":"hospitality-editorial-v1.4","prompt_sha256":"b40262f21ed5d2c626858236cafccb174e0f5d8cf75cd1bd1a850fd7d32adc1e"}'::jsonb),
       '{editorial_composition,quality_version}','"explicit-findings-v3"'::jsonb),
       '{editorial_composition,plan_version}','"fact-allocation-v2"'::jsonb)),false)
 ELSE editorial_writing_policy_valid_v45(policy) END
$$;
ALTER FUNCTION semantic_scoped_units(jsonb,jsonb) RENAME TO semantic_scoped_units_v45;
CREATE FUNCTION semantic_scoped_units(payload jsonb,response jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
 SELECT semantic_scoped_units_v45(
   CASE WHEN payload->'policy'->>'version'='content-generation-v4.6-developed-editorial'
    THEN jsonb_set(payload,'{policy,version}','"content-generation-v4.5-natural-editorial"'::jsonb)
    ELSE payload END,response)
$$;
SQL);
        foreach (['guard_local_guide_input()', 'guard_local_guide_upgrade()'] as $signature) {
            $row = DB::selectOne('SELECT pg_get_functiondef(to_regprocedure(format(\'%I.\' || ?,current_schema()))) AS definition', [$signature]);
            $definition = $row?->definition;
            $needle = "'content-generation-v4.5-natural-editorial'";
            if (! is_string($definition) || substr_count($definition, $needle) !== 1) {
                throw new RuntimeException('Unexpected local-guide guard; developed editorial upgrade refused.');
            }
            DB::unprepared(str_replace($needle, $needle.",'content-generation-v4.6-developed-editorial'", $definition));
        }
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve historical writing and evidence contracts.');
    }
};
