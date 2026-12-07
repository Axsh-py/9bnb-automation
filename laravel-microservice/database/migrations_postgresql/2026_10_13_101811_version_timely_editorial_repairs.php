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
ALTER TABLE destination_timely_editorials DROP CONSTRAINT destination_timely_editorials_run_id_key;
ALTER TABLE destination_timely_editorials ADD CONSTRAINT timely_editorial_policy_version UNIQUE(run_id,policy_hash);
CREATE FUNCTION guard_timely_editorial_budget() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 PERFORM pg_advisory_xact_lock(hashtext('9bnb-timely-editorial-daily-budget'));
 IF TG_OP='INSERT' THEN
  IF (SELECT count(*) FROM destination_timely_editorials WHERE run_id=NEW.run_id)>=2
   OR (SELECT coalesce(sum(attempts),0) FROM destination_timely_editorials WHERE run_id=NEW.run_id)>=2
  THEN RAISE EXCEPTION 'editorial repairs share the original daily attempt budget'; END IF;
 END IF;
 IF NEW.attempts+(SELECT coalesce(sum(attempts),0) FROM destination_timely_editorials WHERE run_id=NEW.run_id AND id<>NEW.id)>2
 THEN RAISE EXCEPTION 'editorial paid attempt budget cannot be exceeded by a policy repair'; END IF;
 IF NEW.status='ready' AND NEW.verification->'unsupported_claims' IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'editorial verification must report no unsupported claims'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER timely_editorial_budget BEFORE INSERT OR UPDATE ON destination_timely_editorials
 FOR EACH ROW EXECUTE FUNCTION guard_timely_editorial_budget();
SQL);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve the original and repaired editorial history.');
    }
};
