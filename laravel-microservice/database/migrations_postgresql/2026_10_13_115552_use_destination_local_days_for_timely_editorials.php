<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_timely_editorial() RETURNS trigger LANGUAGE plpgsql AS $$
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
   AND r.scheduled_date=(NEW.created_at AT TIME ZONE (r.scope->>'timezone'))::date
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
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve local calendar history.');
    }
};
