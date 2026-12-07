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
ALTER TABLE content_drafts DROP CONSTRAINT content_drafts_body_markdown_check;
ALTER TABLE content_drafts ADD CONSTRAINT content_drafts_body_markdown_check CHECK (length(body_markdown) BETWEEN 200 AND 20000);
CREATE FUNCTION guard_short_timely_article() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF length(NEW.body_markdown) < 500 AND NOT EXISTS (
   SELECT 1 FROM content_article_topics t WHERE t.request_id=NEW.request_id
   AND t.theme IN ('upcoming_events','visitor_news') AND jsonb_array_length(t.local_items)>0
   AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(t.local_items) item
     WHERE NOT (item ? 'timely') OR item->>'source_authority' NOT IN ('government','official_tourism','official_business'))
 ) THEN RAISE EXCEPTION 'Short articles require verified timely topic evidence'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER short_timely_article_guard BEFORE INSERT OR UPDATE ON content_drafts
FOR EACH ROW EXECUTE FUNCTION guard_short_timely_article();
SQL);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        // PostgreSQL refuses this rollback if valid short articles have since been saved.
        DB::unprepared(<<<'SQL'
ALTER TABLE content_drafts DROP CONSTRAINT content_drafts_body_markdown_check;
ALTER TABLE content_drafts ADD CONSTRAINT content_drafts_body_markdown_check CHECK (length(body_markdown) BETWEEN 500 AND 20000);
DROP TRIGGER short_timely_article_guard ON content_drafts;
DROP FUNCTION guard_short_timely_article();
SQL);
    }
};
