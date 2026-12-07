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
CREATE TABLE destination_timely_candidates (
 id bigserial PRIMARY KEY,
 run_id bigint NOT NULL REFERENCES destination_timely_runs(id),
 observed_task_id bigint NOT NULL REFERENCES destination_timely_tasks(id),
 ownership_token uuid NOT NULL,
 url text NOT NULL CHECK (length(url) BETWEEN 12 AND 2048),
 observed_at timestamptz NOT NULL,
 UNIQUE(run_id,url)
);
CREATE FUNCTION guard_timely_candidate() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE task destination_timely_tasks%ROWTYPE; scope jsonb;
BEGIN
 IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Timely discovery provenance is immutable'; END IF;
 SELECT * INTO task FROM destination_timely_tasks WHERE id=NEW.observed_task_id FOR SHARE;
 SELECT r.scope INTO scope FROM destination_timely_runs r WHERE r.id=NEW.run_id FOR UPDATE;
 IF task.id IS NULL OR task.run_id <> NEW.run_id OR task.status <> 'running'
 OR task.ownership_token IS DISTINCT FROM NEW.ownership_token OR task.lease_expires_at <= clock_timestamp()
 OR NOT timely_primary_page(NEW.url,scope)
 OR task.execution_started_at IS NULL OR NEW.observed_at < task.execution_started_at OR NEW.observed_at > task.lease_expires_at
 OR (SELECT count(*) FROM destination_timely_candidates WHERE run_id=NEW.run_id) >= 20
 THEN RAISE EXCEPTION 'Unowned, unapproved or over-budget timely candidate'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER timely_candidate_guard BEFORE INSERT OR UPDATE OR DELETE ON destination_timely_candidates
FOR EACH ROW EXECUTE FUNCTION guard_timely_candidate();
SQL);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        DB::unprepared('DROP TABLE destination_timely_candidates; DROP FUNCTION guard_timely_candidate();');
    }
};
