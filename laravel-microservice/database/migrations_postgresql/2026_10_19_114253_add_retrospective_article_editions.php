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
-- Dated editions written later from evidence that was verified on the edition's own local day.
-- edition_date is the day the evidence describes; created_at is the real time it was written. Neither can change.
CREATE TABLE content_retrospective_articles (
 id bigserial PRIMARY KEY,
 property_snapshot_id bigint NOT NULL REFERENCES property_snapshots(id),
 source_system varchar(100) NOT NULL,
 source_property_id varchar(255) NOT NULL,
 edition_date date NOT NULL,
 timezone varchar(64) NOT NULL,
 evidence_as_of timestamptz NOT NULL,
 theme varchar(40) NOT NULL,
 topic_key char(64) NOT NULL CHECK (topic_key ~ '^[0-9a-f]{64}$'),
 entity_keys jsonb NOT NULL CHECK (jsonb_typeof(entity_keys) = 'array'),
 evidence jsonb NOT NULL CHECK (jsonb_typeof(evidence) = 'array' AND jsonb_array_length(evidence) BETWEEN 1 AND 12),
 status varchar(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','ready','failed')),
 reason varchar(64),
 title text,
 excerpt text,
 sections jsonb CHECK (sections IS NULL OR jsonb_typeof(sections) = 'array'),
 word_count integer,
 semantic_decisions jsonb,
 model_name varchar(100) NOT NULL,
 created_at timestamptz NOT NULL,
 finished_at timestamptz,
 UNIQUE(source_system, source_property_id, edition_date),
 CHECK (edition_date < (created_at AT TIME ZONE timezone)::date),
 CHECK ((evidence_as_of AT TIME ZONE timezone)::date = edition_date),
 CHECK ((status = 'ready') = (title IS NOT NULL AND sections IS NOT NULL AND word_count IS NOT NULL AND semantic_decisions IS NOT NULL))
);
CREATE FUNCTION guard_retrospective_article() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'retrospective editions cannot be deleted'; END IF;
 IF TG_OP = 'UPDATE' AND (OLD.status <> 'pending' OR NEW.edition_date <> OLD.edition_date OR NEW.created_at <> OLD.created_at
   OR NEW.evidence_as_of <> OLD.evidence_as_of OR NEW.evidence <> OLD.evidence OR NEW.topic_key <> OLD.topic_key
   OR NEW.property_snapshot_id <> OLD.property_snapshot_id)
 THEN RAISE EXCEPTION 'finished editions and their dates and evidence are immutable'; END IF;
 IF TG_OP = 'INSERT' AND NOT EXISTS(SELECT 1 FROM property_snapshots p WHERE p.id = NEW.property_snapshot_id
   AND p.source_system = NEW.source_system AND p.source_property_id = NEW.source_property_id)
 THEN RAISE EXCEPTION 'retrospective edition must bind its property'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER retrospective_article_guard BEFORE INSERT OR UPDATE OR DELETE ON content_retrospective_articles
FOR EACH ROW EXECUTE FUNCTION guard_retrospective_article();
SQL);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        DB::unprepared('DROP TABLE content_retrospective_articles; DROP FUNCTION guard_retrospective_article();');
    }
};
