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
-- At most two attempts per stay and edition day, and never more than one ready edition for that day.
ALTER TABLE content_retrospective_articles ADD COLUMN attempt smallint NOT NULL DEFAULT 1 CHECK (attempt BETWEEN 1 AND 2);
ALTER TABLE content_retrospective_articles DROP CONSTRAINT content_retrospective_article_source_system_source_property_key;
ALTER TABLE content_retrospective_articles ADD CONSTRAINT content_retrospective_articles_day_attempt UNIQUE (source_system, source_property_id, edition_date, attempt);
CREATE UNIQUE INDEX content_retrospective_articles_one_ready ON content_retrospective_articles(source_system, source_property_id, edition_date) WHERE status = 'ready';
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
 IF TG_OP = 'INSERT' AND NEW.attempt = 2 AND NOT EXISTS(SELECT 1 FROM content_retrospective_articles r
   WHERE r.source_system = NEW.source_system AND r.source_property_id = NEW.source_property_id AND r.edition_date = NEW.edition_date
   AND r.attempt = 1 AND r.status = 'failed')
 THEN RAISE EXCEPTION 'a second attempt requires a failed first attempt'; END IF;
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
DROP INDEX content_retrospective_articles_one_ready;
ALTER TABLE content_retrospective_articles DROP CONSTRAINT content_retrospective_articles_day_attempt;
ALTER TABLE content_retrospective_articles DROP COLUMN attempt;
ALTER TABLE content_retrospective_articles ADD CONSTRAINT content_retrospective_article_source_system_source_property_key UNIQUE (source_system, source_property_id, edition_date);
SQL);
    }
};
