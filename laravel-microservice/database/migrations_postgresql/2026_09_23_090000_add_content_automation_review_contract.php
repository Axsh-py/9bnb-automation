<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE content_studio_access_grants (
    id uuid PRIMARY KEY, reviewer varchar(100) NOT NULL CHECK (length(trim(reviewer)) BETWEEN 1 AND 100),
    can_review boolean NOT NULL DEFAULT false, created_at timestamptz NOT NULL,
    expires_at timestamptz NOT NULL CHECK (expires_at>created_at AND expires_at<=created_at+interval '7 days'),
    revoked_at timestamptz
);
CREATE FUNCTION guard_content_studio_grant() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP='DELETE' THEN RAISE EXCEPTION 'access grant audit cannot be deleted'; END IF;
    IF (to_jsonb(NEW)-'revoked_at') IS DISTINCT FROM (to_jsonb(OLD)-'revoked_at') OR OLD.revoked_at IS NOT NULL OR NEW.revoked_at IS NULL
    THEN RAISE EXCEPTION 'access grant identity is immutable; only revocation is allowed'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_studio_grant_guard BEFORE UPDATE OR DELETE ON content_studio_access_grants
FOR EACH ROW EXECUTE FUNCTION guard_content_studio_grant();

CREATE TABLE content_draft_review_events (
    id bigserial PRIMARY KEY, draft_id bigint NOT NULL REFERENCES content_drafts(id),
    property_snapshot_id bigint NOT NULL REFERENCES property_snapshots(id),
    grant_id uuid NOT NULL REFERENCES content_studio_access_grants(id),
    action varchar(24) NOT NULL CHECK (action IN ('reviewed','approved','changes_requested','regenerate')),
    notes text NOT NULL DEFAULT '' CHECK (length(notes)<=2000),
    idempotency_key uuid NOT NULL UNIQUE, created_at timestamptz NOT NULL
);
CREATE INDEX content_review_draft_latest ON content_draft_review_events(draft_id,id DESC);
CREATE TRIGGER content_review_immutable BEFORE UPDATE OR DELETE ON content_draft_review_events
FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
ALTER TABLE content_generation_requests ADD COLUMN property_review_event_id bigint UNIQUE REFERENCES content_draft_review_events(id);
DROP INDEX content_generation_one_property_snapshot;
CREATE UNIQUE INDEX content_generation_one_property_snapshot ON content_generation_requests(property_snapshot_id)
WHERE request_kind='property' AND property_review_event_id IS NULL;

CREATE FUNCTION guard_content_review_event() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE d content_drafts%ROWTYPE; p property_snapshots%ROWTYPE; latest bigint;
BEGIN
    SELECT * INTO STRICT d FROM content_drafts WHERE id=NEW.draft_id;
    PERFORM 1 FROM destinations WHERE id=d.destination_id AND status='active' FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'review requires an active destination'; END IF;
    SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id FOR SHARE;
    PERFORM 1 FROM content_studio_access_grants WHERE id=NEW.grant_id AND can_review AND revoked_at IS NULL
        AND created_at<=NEW.created_at AND expires_at>NEW.created_at AND expires_at>clock_timestamp() FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'review requires a current authorized access grant'; END IF;
    SELECT max(cd.id) INTO latest FROM content_drafts cd JOIN content_generation_requests r ON r.id=cd.request_id
        WHERE r.property_source_system=p.source_system AND r.property_source_id=p.source_property_id;
    IF NOT p.is_current OR p.property_status IS DISTINCT FROM 'listed' OR latest IS DISTINCT FROM d.id
        OR d.publication_status<>'not_published' OR d.property_snapshot_id IS NULL
        OR NOT EXISTS (SELECT 1 FROM content_property_draft_contexts WHERE request_id=d.request_id)
        OR automation_property_facts_hash(d.property_snapshot_id) IS DISTINCT FROM automation_property_facts_hash(p.id)
        OR NEW.created_at<d.created_at
    THEN RAISE EXCEPTION 'review requires the latest unpublished draft with current property facts'; END IF;
    IF NEW.action IN ('changes_requested','regenerate') AND length(trim(NEW.notes))<3
    THEN RAISE EXCEPTION 'editorial feedback is required'; END IF;
    IF NEW.action IN ('approved','regenerate') AND EXISTS (
        SELECT 1 FROM content_generation_requests r LEFT JOIN content_generation_evaluations e ON e.request_id=r.id
        WHERE r.property_source_system=p.source_system AND r.property_source_id=p.source_property_id
        AND r.id>d.request_id AND (e.id IS NULL OR e.status IN ('pending','running','retry_wait')))
    THEN RAISE EXCEPTION 'a newer generation is already processing'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_review_event_guard BEFORE INSERT ON content_draft_review_events
FOR EACH ROW EXECUTE FUNCTION guard_content_review_event();

CREATE FUNCTION guard_property_review_request() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e content_draft_review_events%ROWTYPE; parent content_drafts%ROWTYPE;
BEGIN
    IF NEW.property_review_event_id IS NULL THEN RETURN NEW; END IF;
    SELECT * INTO STRICT e FROM content_draft_review_events WHERE id=NEW.property_review_event_id;
    SELECT * INTO STRICT parent FROM content_drafts WHERE id=e.draft_id;
    IF e.action<>'regenerate' OR NEW.request_kind<>'property' OR NEW.property_snapshot_id<>e.property_snapshot_id
        OR NEW.locale<>parent.locale OR NEW.editorial_revision_id IS NOT NULL OR NEW.created_at<e.created_at
    THEN RAISE EXCEPTION 'editorial generation must preserve its exact authorized review event'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER property_review_request_guard BEFORE INSERT ON content_generation_requests
FOR EACH ROW EXECUTE FUNCTION guard_property_review_request();

-- Only a separately authorized editorial request may regenerate unchanged facts.
-- All original current-property, finalization, SEO and parent checks remain active.
DO $$
DECLARE definition text; needle text := 'OR automation_property_facts_hash(previous_request.property_snapshot_id)=NEW.facts_hash';
BEGIN
    SELECT pg_get_functiondef('guard_automatic_property_context()'::regprocedure) INTO definition;
    IF strpos(definition,needle)=0 THEN RAISE EXCEPTION 'unexpected property context guard'; END IF;
    EXECUTE replace(definition,needle,'OR (automation_property_facts_hash(previous_request.property_snapshot_id)=NEW.facts_hash AND r.property_review_event_id IS NULL)');
END $$;
CREATE FUNCTION guard_property_review_binding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.action='regenerate' AND NOT EXISTS (
        SELECT 1 FROM content_generation_requests r JOIN content_property_draft_contexts c ON c.request_id=r.id
        WHERE r.property_review_event_id=NEW.id AND c.parent_draft_id=NEW.draft_id)
    THEN RAISE EXCEPTION 'regeneration event and exact request/context must commit atomically'; END IF;
    RETURN NEW;
END $$;
CREATE CONSTRAINT TRIGGER property_review_binding AFTER INSERT ON content_draft_review_events
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION guard_property_review_binding();
CREATE FUNCTION guard_property_review_feedback() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE feedback text;
BEGIN
    SELECT e.notes INTO feedback FROM content_generation_requests r JOIN content_draft_review_events e ON e.id=r.property_review_event_id WHERE r.id=NEW.request_id;
    IF (NEW.payload->>'editorial_feedback') IS DISTINCT FROM feedback
    THEN RAISE EXCEPTION 'generation feedback must match the immutable authorized review'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER property_review_feedback_guard BEFORE INSERT ON content_generation_inputs
FOR EACH ROW EXECUTE FUNCTION guard_property_review_feedback();

CREATE TABLE content_property_freshness_events (
    id bigserial PRIMARY KEY, property_snapshot_id bigint NOT NULL REFERENCES property_snapshots(id),
    freshness_status varchar(24) NOT NULL CHECK (freshness_status IN ('up_to_date','updating','awaiting_content','overdue','needs_attention')),
    observed_at timestamptz NOT NULL
);
CREATE INDEX content_freshness_latest ON content_property_freshness_events(property_snapshot_id,id DESC);
CREATE TRIGGER content_freshness_immutable BEFORE UPDATE OR DELETE ON content_property_freshness_events
FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve review, access and freshness history.');
    }
};
