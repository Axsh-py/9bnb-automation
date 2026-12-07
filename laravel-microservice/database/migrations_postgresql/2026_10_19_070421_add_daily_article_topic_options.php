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
CREATE TABLE content_article_options (
 id bigserial PRIMARY KEY,
 day_id bigint NOT NULL REFERENCES content_article_days(id),
 position smallint NOT NULL CHECK (position BETWEEN 1 AND 4),
 topic_key char(64) NOT NULL CHECK (topic_key ~ '^[0-9a-f]{64}$'),
 theme varchar(40) NOT NULL,
 title_hint text NOT NULL CHECK (length(title_hint) BETWEEN 3 AND 300),
 explanation jsonb NOT NULL CHECK (jsonb_typeof(explanation) = 'object'),
 status varchar(20) NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','unavailable','chosen','not_chosen')),
 request_id bigint UNIQUE REFERENCES content_generation_requests(id),
 chosen_by uuid,
 chosen_at timestamptz,
 created_at timestamptz NOT NULL,
 updated_at timestamptz NOT NULL,
 UNIQUE(day_id, topic_key),
 CHECK ((status = 'chosen') = (request_id IS NOT NULL AND chosen_by IS NOT NULL AND chosen_at IS NOT NULL))
);
CREATE INDEX content_article_options_day_status ON content_article_options(day_id, status);
CREATE FUNCTION guard_content_article_option() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'article option history cannot be deleted'; END IF;
 IF TG_OP = 'UPDATE' AND (OLD.status IN ('chosen','not_chosen') OR NEW.day_id <> OLD.day_id OR NEW.topic_key <> OLD.topic_key
   OR NEW.theme <> OLD.theme OR NEW.created_at <> OLD.created_at)
 THEN RAISE EXCEPTION 'decided article options and option identity are immutable'; END IF;
 IF NEW.status = 'chosen' AND NOT EXISTS(SELECT 1 FROM content_article_days d JOIN content_article_topics t ON t.request_id = d.request_id AND t.day_id = d.id
   WHERE d.id = NEW.day_id AND d.request_id = NEW.request_id AND t.topic_key::text = NEW.topic_key::text)
 THEN RAISE EXCEPTION 'a chosen option must bind its exact daily reservation and topic'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER content_article_option_guard BEFORE INSERT OR UPDATE OR DELETE ON content_article_options
FOR EACH ROW EXECUTE FUNCTION guard_content_article_option();

-- Daily topic articles have their own append-only editorial decisions; property-guide reviews are unchanged.
CREATE TABLE content_article_reviews (
 id bigserial PRIMARY KEY,
 draft_id bigint NOT NULL REFERENCES content_drafts(id),
 grant_id uuid NOT NULL,
 action varchar(20) NOT NULL CHECK (action IN ('approved','changes_requested')),
 notes text NOT NULL DEFAULT '' CHECK (length(notes) <= 2000),
 idempotency_key uuid NOT NULL UNIQUE,
 created_at timestamptz NOT NULL
);
CREATE INDEX content_article_reviews_draft ON content_article_reviews(draft_id, id);
CREATE FUNCTION guard_content_article_review() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE account bigint;
BEGIN
 IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'article review history is immutable'; END IF;
 IF NOT EXISTS(SELECT 1 FROM content_drafts d JOIN content_article_topics t ON t.request_id = d.request_id
   WHERE d.id = NEW.draft_id AND d.publication_status = 'not_published')
 THEN RAISE EXCEPTION 'article review requires an unpublished daily topic draft'; END IF;
 PERFORM 1 FROM content_studio_access_grants WHERE id = NEW.grant_id AND can_review AND revoked_at IS NULL
   AND created_at <= NEW.created_at AND expires_at > NEW.created_at AND expires_at > clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'article review requires a current authorized access grant'; END IF;
 SELECT account_id INTO account FROM content_studio_account_grants WHERE grant_id = NEW.grant_id;
 IF account IS NOT NULL THEN
  PERFORM 1 FROM content_studio_accounts WHERE id = account AND can_review AND revoked_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'studio account review access is unavailable'; END IF;
 END IF;
 IF NEW.action = 'changes_requested' AND length(trim(NEW.notes)) < 3 THEN RAISE EXCEPTION 'editorial feedback is required'; END IF;
 IF NEW.action = 'approved' AND NOT EXISTS(SELECT 1 FROM content_drafts d JOIN content_semantic_candidates c ON c.attempt_id = d.attempt_id AND c.purpose = 'generation'
   JOIN content_semantic_decisions s ON s.candidate_id = c.id WHERE d.id = NEW.draft_id AND s.verdict = 'passed')
 THEN RAISE EXCEPTION 'approval requires a draft generated with semantic grounding'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER content_article_review_guard BEFORE INSERT OR UPDATE OR DELETE ON content_article_reviews
FOR EACH ROW EXECUTE FUNCTION guard_content_article_review();
SQL);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        DB::unprepared('DROP TABLE content_article_reviews; DROP FUNCTION guard_content_article_review(); DROP TABLE content_article_options; DROP FUNCTION guard_content_article_option();');
    }
};
