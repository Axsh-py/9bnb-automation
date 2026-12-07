<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
CREATE TABLE content_local_guide_upgrades (
 id bigserial PRIMARY KEY,
 property_snapshot_id bigint NOT NULL REFERENCES property_snapshots(id),
 destination_id bigint NOT NULL REFERENCES destinations(id),
 parent_draft_id bigint NOT NULL REFERENCES content_drafts(id),
 policy_id bigint NOT NULL REFERENCES content_generation_policies(id),
 idempotency_key uuid NOT NULL UNIQUE,
 requested_by varchar(100) NOT NULL CHECK (length(trim(requested_by)) BETWEEN 1 AND 100),
 requested_at timestamptz NOT NULL,
 fallback_after timestamptz NOT NULL CHECK (fallback_after=requested_at+interval '45 minutes'),
 UNIQUE(property_snapshot_id,policy_id)
);
CREATE INDEX local_guide_upgrades_destination ON content_local_guide_upgrades(destination_id,requested_at);
CREATE TABLE content_local_guide_upgrade_results (
 upgrade_id bigint PRIMARY KEY REFERENCES content_local_guide_upgrades(id),
 status varchar(24) NOT NULL CHECK (status IN ('requested','superseded','already_enriched')),
 request_id bigint UNIQUE REFERENCES content_generation_requests(id),
 completed_at timestamptz NOT NULL,
 CHECK ((status='requested')=(request_id IS NOT NULL))
);
CREATE TRIGGER local_guide_upgrades_immutable BEFORE UPDATE OR DELETE ON content_local_guide_upgrades FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER local_guide_upgrade_results_immutable BEFORE UPDATE OR DELETE ON content_local_guide_upgrade_results FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE FUNCTION guard_local_guide_upgrade() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE p property_snapshots; d content_drafts;
BEGIN
 SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id FOR SHARE;
 SELECT * INTO STRICT d FROM content_drafts WHERE id=NEW.parent_draft_id;
 IF NOT p.is_current OR p.property_status<>'listed' OR NEW.destination_id<>p.destination_id
  OR NOT EXISTS(SELECT 1 FROM destinations WHERE id=p.destination_id AND status='active')
  OR d.publication_status<>'not_published'
  OR automation_property_facts_hash(d.property_snapshot_id) IS DISTINCT FROM automation_property_facts_hash(p.id)
  OR NOT EXISTS(SELECT 1 FROM content_generation_policy_state s JOIN content_generation_policies pol ON pol.id=s.policy_id
   WHERE s.policy_id=NEW.policy_id AND pol.version='content-generation-v3-local-guide')
  OR NOT EXISTS(SELECT 1 FROM content_generation_requests r JOIN content_property_draft_contexts c ON c.request_id=r.id
   WHERE r.id=d.request_id AND r.property_source_system=p.source_system AND r.property_source_id=p.source_property_id)
  OR d.id IS DISTINCT FROM (SELECT max(cd.id) FROM content_drafts cd JOIN content_generation_requests r ON r.id=cd.request_id
   WHERE r.property_source_system=p.source_system AND r.property_source_id=p.source_property_id)
 THEN RAISE EXCEPTION 'local guide upgrade requires latest unpublished current property and active V3 policy'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER local_guide_upgrade_guard BEFORE INSERT ON content_local_guide_upgrades FOR EACH ROW EXECUTE FUNCTION guard_local_guide_upgrade();
CREATE FUNCTION guard_local_guide_upgrade_result() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE u content_local_guide_upgrades;
BEGIN
 SELECT * INTO STRICT u FROM content_local_guide_upgrades WHERE id=NEW.upgrade_id FOR UPDATE;
 IF NEW.completed_at<u.requested_at THEN RAISE EXCEPTION 'invalid upgrade completion time'; END IF;
 IF NEW.status='requested' AND NOT EXISTS(SELECT 1 FROM content_generation_requests r
  JOIN content_draft_review_events e ON e.id=r.property_review_event_id
  JOIN content_property_draft_contexts c ON c.request_id=r.id
  WHERE r.id=NEW.request_id AND r.property_snapshot_id=u.property_snapshot_id
   AND e.idempotency_key=u.idempotency_key AND e.action='regenerate' AND c.parent_draft_id=e.draft_id)
 THEN RAISE EXCEPTION 'upgrade must bind its exact authorized regeneration request'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER local_guide_upgrade_result_guard BEFORE INSERT ON content_local_guide_upgrade_results FOR EACH ROW EXECUTE FUNCTION guard_local_guide_upgrade_result();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve local guide upgrade authorizations and outcomes.');
    }
};
