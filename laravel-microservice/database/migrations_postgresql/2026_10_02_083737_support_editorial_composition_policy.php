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
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
ALTER FUNCTION editorial_writing_policy_valid(jsonb) RENAME TO editorial_writing_policy_valid_v41;
CREATE FUNCTION editorial_writing_policy_valid(policy jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 SELECT CASE WHEN policy->>'version'='content-generation-v4.2-editorial-composition' THEN
  coalesce(policy->'editorial_writing'='{"version":"hospitality-editorial-v1.2","prompt_sha256":"9974c4480eb2e8d0469a34a6efa69fc6bc9b1092ca6975df312c3379230a393a"}'::jsonb
   AND ((policy->'editorial_composition') - 'max_rewrites')='{"version":"editorial-composition-v1","writer_timeout_seconds":60,"plan_version":"fact-allocation-v1","quality_version":"explicit-findings-v1","prompt_sha256":"fff388b858db2ec5099a72d9f960b97da92201576fb8b1f6aee0d6ab4f6d6d26"}'::jsonb
   AND policy->'editorial_composition'->'max_rewrites' IN ('0'::jsonb,'1'::jsonb)
   AND policy->'local_guide'->>'version'='verified-local-evidence-v1'
   AND policy->'semantic_grounding'->>'version'='closed-world-local-guide-v1',false)
 ELSE NOT (policy ? 'editorial_composition') AND editorial_writing_policy_valid_v41(policy) END
$$;
SQL);
        $before = "'content-generation-v3-local-guide','content-generation-v4-editorial-experience','content-generation-v4.1-editorial-experience'";
        foreach (['guard_local_guide_input()', 'guard_local_guide_upgrade()'] as $function) {
            $definition = DB::selectOne('SELECT pg_get_functiondef(?::regprocedure) AS definition', [$function])->definition;
            if (substr_count($definition, $before) !== 1) {
                throw new RuntimeException('Unexpected local-guide guard; no composition policy support applied.');
            }
            DB::unprepared(str_replace($before, $before.",'content-generation-v4.2-editorial-composition'", $definition));
        }
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        throw new RuntimeException('Forward-only: retain immutable editorial policy and draft history.');
    }
};
