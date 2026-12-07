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
-- A third and final attempt, only after the previous attempt for the same stay and day failed.
ALTER TABLE content_retrospective_articles DROP CONSTRAINT content_retrospective_articles_attempt_check;
ALTER TABLE content_retrospective_articles ADD CONSTRAINT content_retrospective_articles_attempt_check CHECK (attempt BETWEEN 1 AND 3);
CREATE OR REPLACE FUNCTION guard_retrospective_article() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'retrospective editions cannot be deleted'; END IF;
 IF TG_OP = 'UPDATE' AND (OLD.status <> 'pending' OR NEW.edition_date <> OLD.edition_date OR NEW.created_at <> OLD.created_at
   OR NEW.evidence_as_of <> OLD.evidence_as_of OR NEW.evidence <> OLD.evidence OR NEW.topic_key <> OLD.topic_key
   OR NEW.property_snapshot_id <> OLD.property_snapshot_id OR NEW.attempt <> OLD.attempt)
 THEN RAISE EXCEPTION 'finished editions and their dates and evidence are immutable'; END IF;
 IF TG_OP = 'INSERT' AND NOT EXISTS(SELECT 1 FROM property_snapshots p WHERE p.id = NEW.property_snapshot_id
   AND p.source_system = NEW.source_system AND p.source_property_id = NEW.source_property_id)
 THEN RAISE EXCEPTION 'retrospective edition must bind its property'; END IF;
 IF TG_OP = 'INSERT' AND NEW.attempt > 1 AND NOT EXISTS(SELECT 1 FROM content_retrospective_articles r
   WHERE r.source_system = NEW.source_system AND r.source_property_id = NEW.source_property_id AND r.edition_date = NEW.edition_date
   AND r.attempt = NEW.attempt - 1 AND r.status = 'failed')
 THEN RAISE EXCEPTION 'a further attempt requires the previous attempt to have failed'; END IF;
 RETURN NEW;
END $$;
SQL);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        DB::unprepared(<<<'SQL'
ALTER TABLE content_retrospective_articles DROP CONSTRAINT content_retrospective_articles_attempt_check;
ALTER TABLE content_retrospective_articles ADD CONSTRAINT content_retrospective_articles_attempt_check CHECK (attempt BETWEEN 1 AND 2);
SQL);
    }
};
