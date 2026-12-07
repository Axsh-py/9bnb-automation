<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
ALTER FUNCTION editorial_writing_policy_valid(jsonb) RENAME TO editorial_writing_policy_valid_v4;
CREATE FUNCTION editorial_writing_policy_valid(policy jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 SELECT CASE WHEN policy->>'version'='content-generation-v4.1-editorial-experience' THEN
  coalesce(policy->'editorial_writing'='{"version":"hospitality-editorial-v1.1","prompt_sha256":"feb9e71177e72ae035459db9a4215c3a14b8a9ea1f05b3bd8e278f81dc68f012"}'::jsonb
   AND policy->'local_guide'->>'version'='verified-local-evidence-v1'
   AND policy->'semantic_grounding'->>'version'='closed-world-local-guide-v1',false)
 ELSE editorial_writing_policy_valid_v4(policy) END
$$;
SQL);
        $before = "'content-generation-v3-local-guide','content-generation-v4-editorial-experience'";
        $after = $before.",'content-generation-v4.1-editorial-experience'";
        foreach (['guard_local_guide_input()', 'guard_local_guide_upgrade()'] as $function) {
            $definition = DB::selectOne('SELECT pg_get_functiondef(?::regprocedure) AS definition', [$function])->definition;
            if (substr_count($definition, $before) !== 1) {
                throw new RuntimeException('Unexpected local-guide guard definition; no refinement applied.');
            }
            DB::unprepared(str_replace($before, $after, $definition));
        }
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: retain both immutable editorial policy revisions and draft history.');
    }
};
