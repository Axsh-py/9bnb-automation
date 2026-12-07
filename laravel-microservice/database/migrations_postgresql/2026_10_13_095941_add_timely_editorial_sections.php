<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE destination_timely_editorials (
 id bigserial PRIMARY KEY, run_id bigint NOT NULL UNIQUE REFERENCES destination_timely_runs(id),
 property_snapshot_id bigint NOT NULL REFERENCES property_snapshots(id),
 evidence jsonb NOT NULL CHECK(jsonb_typeof(evidence)='array' AND jsonb_array_length(evidence) BETWEEN 1 AND 3),
 policy_hash char(64) NOT NULL, model_name varchar(100) NOT NULL,
 status varchar(12) NOT NULL CHECK(status IN ('pending','running','ready','failed')),
 attempts smallint NOT NULL DEFAULT 0 CHECK(attempts BETWEEN 0 AND 2),
 ownership_token uuid, lease_expires_at timestamptz, execution_started_at timestamptz, retry_at timestamptz,
 reason varchar(64), section jsonb, verification jsonb, body_hash char(64),
 created_at timestamptz NOT NULL, finished_at timestamptz,
 CHECK((status='running')=(ownership_token IS NOT NULL AND lease_expires_at IS NOT NULL)),
 CHECK((status='ready' AND section IS NOT NULL AND verification IS NOT NULL AND body_hash IS NOT NULL)
  OR (status<>'ready' AND section IS NULL AND verification IS NULL AND body_hash IS NULL)),
 CHECK(octet_length(section::text)<=16000)
);
CREATE INDEX timely_editorials_due ON destination_timely_editorials(status,retry_at,lease_expires_at);
CREATE FUNCTION guard_timely_editorial() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE facts jsonb; item jsonb; destination bigint;
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'editorial history cannot be deleted'; END IF;
 IF TG_OP='UPDATE' THEN
  IF (to_jsonb(NEW)-ARRAY['status','attempts','ownership_token','lease_expires_at','execution_started_at','retry_at','reason','section','verification','body_hash','finished_at'])
   IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['status','attempts','ownership_token','lease_expires_at','execution_started_at','retry_at','reason','section','verification','body_hash','finished_at'])
   OR OLD.status IN ('ready','failed') OR NEW.attempts<OLD.attempts OR NEW.attempts>OLD.attempts+1
  THEN RAISE EXCEPTION 'editorial inputs, terminal results and attempt budgets are immutable'; END IF;
 END IF;
 IF TG_OP='INSERT' OR NEW.status='ready' THEN
  IF TG_OP='INSERT' AND (NEW.status<>'pending' OR NEW.attempts<>0) THEN RAISE EXCEPTION 'editorials start pending'; END IF;
  SELECT r.destination_id INTO destination FROM destination_timely_runs r WHERE r.id=NEW.run_id
   AND r.scheduled_date=(NEW.created_at AT TIME ZONE 'Asia/Dubai')::date
   AND NOT EXISTS(SELECT 1 FROM destination_timely_tasks t WHERE t.run_id=r.id AND t.status IN ('pending','running'));
  IF destination IS NULL OR NOT EXISTS(SELECT 1 FROM property_snapshots p WHERE p.id=NEW.property_snapshot_id AND p.destination_id=destination)
  THEN RAISE EXCEPTION 'editorial requires completed research for its property destination'; END IF;
  facts:=timely_article_catalogue(NEW.property_snapshot_id,coalesce(NEW.finished_at,NEW.created_at));
  FOR item IN SELECT value FROM jsonb_array_elements(NEW.evidence) LOOP
   IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(facts) f WHERE f=item)
   THEN RAISE EXCEPTION 'editorial evidence must be current verified destination facts'; END IF;
  END LOOP;
 END IF;
 IF NEW.status='ready' THEN
  IF OLD.status<>'running' OR OLD.lease_expires_at<=clock_timestamp() OR OLD.execution_started_at IS NULL
   OR NEW.verification->>'supported' IS DISTINCT FROM 'true'
   OR NEW.verification->>'narrative' IS DISTINCT FROM 'true'
   OR jsonb_typeof(NEW.section->'paragraphs') IS DISTINCT FROM 'array'
   OR jsonb_array_length(NEW.section->'paragraphs') NOT BETWEEN 1 AND 4
  THEN RAISE EXCEPTION 'editorial needs an owned execution and passing factual and narrative verification'; END IF;
  NEW.body_hash:=encode(sha256(convert_to(NEW.section::text,'UTF8')),'hex');
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER timely_editorial_guard BEFORE INSERT OR UPDATE OR DELETE ON destination_timely_editorials
 FOR EACH ROW EXECUTE FUNCTION guard_timely_editorial();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve editorial versions and their source evidence.');
    }
};
