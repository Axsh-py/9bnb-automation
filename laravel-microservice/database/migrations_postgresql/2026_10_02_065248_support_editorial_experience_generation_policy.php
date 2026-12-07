<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::statement('ALTER TABLE content_generation_policies ALTER COLUMN version TYPE varchar(80)');
        DB::unprepared(<<<'SQL'
CREATE FUNCTION editorial_writing_policy_valid(policy jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 SELECT CASE WHEN policy->>'version'='content-generation-v4-editorial-experience' THEN
  coalesce(policy->'editorial_writing'='{"version":"hospitality-editorial-v1","prompt_sha256":"22d28c7dde8163a8f2a97445b9ffeee988c9ee57514f2573c8fb0762f175148a"}'::jsonb
   AND policy->'local_guide'->>'version'='verified-local-evidence-v1'
   AND policy->'semantic_grounding'->>'version'='closed-world-local-guide-v1',false)
 ELSE NOT (policy ? 'editorial_writing') END
$$;
CREATE FUNCTION guard_editorial_writing_policy() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.version IS DISTINCT FROM NEW.policy->>'version' OR NOT editorial_writing_policy_valid(NEW.policy)
 THEN RAISE EXCEPTION 'editorial writing requires its exact versioned prompt and existing grounding policy'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER editorial_writing_policy_guard BEFORE INSERT ON content_generation_policies
 FOR EACH ROW EXECUTE FUNCTION guard_editorial_writing_policy();
SQL);

        // Extend the version allowlist only; retain the exact frozen-catalogue and upgrade ownership checks.
        $replacements = [
            'guard_local_guide_input()' => [
                "NEW.payload->'policy'->>'version' IS DISTINCT FROM 'content-generation-v3-local-guide'",
                "coalesce(NEW.payload->'policy'->>'version','') NOT IN ('content-generation-v3-local-guide','content-generation-v4-editorial-experience') OR NOT editorial_writing_policy_valid(NEW.payload->'policy')",
            ],
            'guard_local_guide_upgrade()' => [
                "pol.version='content-generation-v3-local-guide'",
                "pol.version IN ('content-generation-v3-local-guide','content-generation-v4-editorial-experience')",
            ],
        ];
        foreach ($replacements as $function => [$before, $after]) {
            $definition = DB::selectOne('SELECT pg_get_functiondef(?::regprocedure) AS definition', [$function])->definition;
            if (substr_count($definition, $before) !== 1) {
                throw new RuntimeException('Unexpected local-guide guard definition; no policy changes applied.');
            }
            DB::unprepared(str_replace($before, $after, $definition));
        }
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve versioned editorial inputs and existing draft history.');
    }
};
