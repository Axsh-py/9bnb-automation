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
ALTER TABLE destination_timely_runs ADD COLUMN revision smallint NOT NULL DEFAULT 1 CHECK(revision BETWEEN 1 AND 2);
ALTER TABLE destination_timely_runs DROP CONSTRAINT destination_timely_runs_destination_id_scheduled_date_key;
CREATE UNIQUE INDEX timely_daily_revision ON destination_timely_runs(destination_id,scheduled_date,revision);
CREATE UNIQUE INDEX timely_daily_scope ON destination_timely_runs(destination_id,scheduled_date,md5(scope::text));
CREATE FUNCTION guard_timely_run_budget() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 PERFORM pg_advisory_xact_lock(hashtext('9bnb-timely-research-daily-budget'));
 IF NEW.revision<>(SELECT count(*)+1 FROM destination_timely_runs WHERE destination_id=NEW.destination_id AND scheduled_date=NEW.scheduled_date)
 THEN RAISE EXCEPTION 'daily research revisions must be consecutive and bounded'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER timely_run_budget BEFORE INSERT ON destination_timely_runs FOR EACH ROW EXECUTE FUNCTION guard_timely_run_budget();
CREATE FUNCTION timely_primary_page(url text,scope jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 SELECT coalesce(scope->>'verification_policy'='weekly-primary-pages-v2'
  AND url LIKE 'https://%' AND position('#' IN url)=0
  AND (scope->'hosts') ? lower(split_part(split_part(url,'://',2),'/',1))
  AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(coalesce(scope->'primary_paths'->lower(split_part(split_part(url,'://',2),'/',1)),'[]')) pattern
    WHERE regexp_replace(url,'^https://[^/]+','') ~ pattern),false)
$$;
CREATE FUNCTION guard_timely_primary_items() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF jsonb_array_length(NEW.items)>0 AND NOT EXISTS(SELECT 1 FROM destination_timely_tasks t JOIN destination_timely_runs r ON r.id=t.run_id
  WHERE t.id=NEW.task_id AND timely_primary_page(NEW.source_url,r.scope))
 THEN RAISE EXCEPTION 'event facts require an approved primary page under the current source policy'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER timely_primary_items BEFORE INSERT ON destination_timely_checks FOR EACH ROW EXECUTE FUNCTION guard_timely_primary_items();
SQL);
        $definition = DB::selectOne("SELECT pg_get_functiondef('timely_article_catalogue(bigint,timestamptz)'::regprocedure) AS definition")->definition;
        $replacements = [
            '::date+30' => '::date+7',
            "AND c.status='verified'" => "AND c.status='verified' AND EXISTS(SELECT 1 FROM destination_timely_tasks pt JOIN destination_timely_runs pr ON pr.id=pt.run_id WHERE pt.id=c.task_id AND timely_primary_page(c.source_url,pr.scope))",
        ];
        foreach ($replacements as $old => $new) {
            if (substr_count($definition, $old) !== 1) {
                throw new RuntimeException('Unexpected timely catalogue definition.');
            }
            $definition = str_replace($old, $new, $definition);
        }
        DB::unprepared($definition);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve source observations and daily research history.');
    }
};
