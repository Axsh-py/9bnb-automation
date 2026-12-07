<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE FUNCTION guard_content_generation_request() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE p property_snapshots%ROWTYPE; o content_opportunities%ROWTYPE;
BEGIN
    IF TG_OP='DELETE' OR TG_OP='UPDATE' THEN RAISE EXCEPTION 'content generation request is immutable'; END IF;
    IF NEW.request_kind='property' THEN
        SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id;
        IF p.destination_id IS DISTINCT FROM NEW.destination_id OR p.source_system IS DISTINCT FROM NEW.property_source_system
            OR p.source_property_id IS DISTINCT FROM NEW.property_source_id OR NOT p.is_current THEN
            RAISE EXCEPTION 'property generation request must bind the exact current property snapshot';
        END IF;
        IF NEW.opportunity_id IS NOT NULL THEN
            RAISE EXCEPTION 'property generation does not borrow destination opportunity identity';
        END IF;
    ELSE
        SELECT * INTO STRICT o FROM content_opportunities WHERE id=NEW.opportunity_id;
        IF o.destination_id<>NEW.destination_id OR o.action<>NEW.action OR o.content_type<>NEW.content_type
            OR o.target_existing_content_id IS DISTINCT FROM NEW.target_content_id THEN
            RAISE EXCEPTION 'opportunity generation request changed immutable upstream intent';
        END IF;
        IF NEW.property_snapshot_id IS NOT NULL OR NEW.property_source_system IS NOT NULL OR NEW.property_source_id IS NOT NULL THEN
            RAISE EXCEPTION 'opportunity generation cannot impersonate a property request';
        END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_generation_request_guard BEFORE INSERT OR UPDATE OR DELETE ON content_generation_requests
FOR EACH ROW EXECUTE FUNCTION guard_content_generation_request();

CREATE FUNCTION guard_content_generation_evaluation() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP='DELETE' THEN RAISE EXCEPTION 'content generation evaluation audit cannot be deleted'; END IF;
    IF TG_OP='INSERT' THEN
        IF NEW.status<>'pending' OR NEW.attempt_count<>0 OR NEW.failure_count<>0 THEN RAISE EXCEPTION 'generation evaluation must start pending'; END IF;
        IF NOT EXISTS (SELECT 1 FROM content_generation_requests r WHERE r.id=NEW.request_id AND r.destination_id=NEW.destination_id) THEN
            RAISE EXCEPTION 'generation evaluation request mismatch';
        END IF;
        RETURN NEW;
    END IF;
    IF OLD.status IN ('completed','stale','exhausted') THEN RAISE EXCEPTION 'terminal generation evaluation is immutable'; END IF;
    IF ROW(NEW.request_id,NEW.destination_id,NEW.created_at) IS DISTINCT FROM ROW(OLD.request_id,OLD.destination_id,OLD.created_at) THEN
        RAISE EXCEPTION 'generation evaluation identity is immutable';
    END IF;
    IF NEW.attempt_count<OLD.attempt_count OR NEW.attempt_count>OLD.attempt_count+1 OR NEW.failure_count<OLD.failure_count OR NEW.failure_count>OLD.failure_count+1 THEN
        RAISE EXCEPTION 'generation accounting must be monotonic';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_generation_evaluation_guard BEFORE INSERT OR UPDATE OR DELETE ON content_generation_evaluations
FOR EACH ROW EXECUTE FUNCTION guard_content_generation_evaluation();

CREATE TRIGGER content_generation_policy_immutable BEFORE UPDATE OR DELETE ON content_generation_policies FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER content_generation_input_immutable BEFORE UPDATE OR DELETE ON content_generation_inputs FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER content_draft_immutable BEFORE UPDATE OR DELETE ON content_drafts FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER content_draft_section_immutable BEFORE UPDATE OR DELETE ON content_draft_sections FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER content_draft_grounding_immutable BEFORE UPDATE OR DELETE ON content_draft_groundings FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER content_draft_link_intent_immutable BEFORE UPDATE OR DELETE ON content_draft_link_intents FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();

CREATE FUNCTION guard_content_draft_grounding() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE d content_drafts%ROWTYPE; r content_generation_requests%ROWTYPE;
BEGIN
    SELECT * INTO STRICT d FROM content_drafts WHERE id=NEW.draft_id;
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=d.request_id;
    IF NEW.source_kind='evidence_claim' THEN
        IF r.request_kind='opportunity' THEN
            IF NOT EXISTS (SELECT 1 FROM content_opportunity_evidence e WHERE e.opportunity_id=r.opportunity_id AND e.evidence_claim_id=NEW.evidence_claim_id) THEN
                RAISE EXCEPTION 'draft evidence is outside exact content opportunity';
            END IF;
        ELSE
            IF NOT EXISTS (
                SELECT 1 FROM destination_evidence_claims c
                JOIN destination_evidence_assessment_claims a ON a.evidence_claim_id=c.id
                JOIN destination_evidence_assessments x ON x.id=a.assessment_id AND x.status='completed'
                WHERE c.id=NEW.evidence_claim_id AND c.destination_id=r.destination_id
                  AND a.classification IN ('baseline_fact','new_nonmeaningful','new_meaningful')
            ) THEN RAISE EXCEPTION 'property article evidence must be verified non-repeat destination evidence'; END IF;
        END IF;
    ELSE
        IF r.request_kind<>'property' OR NEW.property_fact_path !~ '^(title|description|property_type|listing_type|bedrooms|bathrooms|guest_capacity|city|region|country|amenities\.[0-9]+|features\.[0-9]+)$' THEN
            RAISE EXCEPTION 'invalid property fact grounding';
        END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_draft_grounding_guard BEFORE INSERT ON content_draft_groundings FOR EACH ROW EXECUTE FUNCTION guard_content_draft_grounding();

CREATE FUNCTION guard_content_draft_link_intent() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE d content_drafts%ROWTYPE; r content_generation_requests%ROWTYPE; p property_snapshots%ROWTYPE;
BEGIN
    SELECT * INTO STRICT d FROM content_drafts WHERE id=NEW.draft_id;
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=d.request_id;
    IF NEW.target_kind='origin_property' THEN
        IF r.request_kind<>'property' OR NEW.property_snapshot_id<>r.property_snapshot_id OR NEW.relation_reason<>'origin_listing' THEN
            RAISE EXCEPTION 'origin property link must bind exact article property';
        END IF;
    ELSIF NEW.target_kind='related_property' THEN
        SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id;
        IF NOT p.is_current OR p.destination_id<>r.destination_id OR p.id=COALESCE(r.property_snapshot_id,-1) THEN
            RAISE EXCEPTION 'related property link must remain inside current destination inventory';
        END IF;
    ELSE
        IF NOT EXISTS (
            SELECT 1 FROM content_inventory_items i
            JOIN content_inventory_snapshots s ON s.id=i.snapshot_id
            JOIN content_inventory_scopes c ON c.current_snapshot_id=s.id
            WHERE i.id=NEW.inventory_item_id AND c.destination_id=r.destination_id AND i.publication_status<>'deleted'
        ) THEN RAISE EXCEPTION 'destination content link must target current authoritative inventory'; END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_draft_link_intent_guard BEFORE INSERT ON content_draft_link_intents FOR EACH ROW EXECUTE FUNCTION guard_content_draft_link_intent();

CREATE FUNCTION require_atomic_content_draft() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE d content_drafts%ROWTYPE; missing integer;
BEGIN
    IF NEW.status='completed' THEN
        SELECT * INTO STRICT d FROM content_drafts WHERE evaluation_id=NEW.id;
        IF NOT EXISTS (SELECT 1 FROM content_draft_sections WHERE draft_id=d.id) THEN RAISE EXCEPTION 'completed generation requires sections'; END IF;
        SELECT count(*) INTO missing
        FROM content_draft_sections s
        CROSS JOIN LATERAL generate_series(0,jsonb_array_length(s.paragraphs)-1) AS n(pos)
        WHERE s.draft_id=d.id AND NOT EXISTS (
            SELECT 1 FROM content_draft_groundings g WHERE g.draft_id=d.id AND g.section_position=s.position AND g.paragraph_position=n.pos
        );
        IF missing<>0 THEN RAISE EXCEPTION 'every generated paragraph requires persisted provenance'; END IF;
    END IF;
    RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER content_generation_atomic_completion AFTER INSERT OR UPDATE ON content_generation_evaluations
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_content_draft();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: generated-content provenance protections are production audit history.');
    }
};
