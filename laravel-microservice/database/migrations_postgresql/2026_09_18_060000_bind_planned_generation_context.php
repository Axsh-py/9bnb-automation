<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE content_generation_contexts (
    request_id bigint PRIMARY KEY REFERENCES content_generation_requests(id) ON DELETE RESTRICT,
    seo_plan_id bigint NOT NULL UNIQUE REFERENCES seo_content_plans(id) ON DELETE RESTRICT,
    property_snapshot_id bigint REFERENCES property_snapshots(id) ON DELETE RESTRICT,
    created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TRIGGER content_generation_context_immutable BEFORE UPDATE OR DELETE ON content_generation_contexts
FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();

CREATE FUNCTION guard_content_generation_context() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE r content_generation_requests%ROWTYPE; s seo_content_plans%ROWTYPE;
BEGIN
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=NEW.request_id FOR UPDATE;
    SELECT * INTO STRICT s FROM seo_content_plans WHERE id=NEW.seo_plan_id;
    IF r.request_kind<>'opportunity' OR r.opportunity_id<>s.opportunity_id OR r.destination_id<>s.destination_id
        OR r.locale<>s.locale OR r.action<>s.action OR r.content_type<>s.content_type
        OR r.target_content_id IS DISTINCT FROM s.target_content_id
        OR EXISTS (SELECT 1 FROM content_generation_evaluations WHERE request_id=r.id)
        OR NOT EXISTS (SELECT 1 FROM seo_content_plan_evaluations WHERE id=s.evaluation_id AND status='completed') THEN
        RAISE EXCEPTION 'generation context must bind an exact completed plan before evaluation';
    END IF;
    IF NEW.property_snapshot_id IS NOT NULL THEN
        PERFORM 1 FROM property_snapshots WHERE id=NEW.property_snapshot_id AND destination_id=r.destination_id AND is_current FOR SHARE;
        IF NOT FOUND THEN RAISE EXCEPTION 'generation context property must be current and in the exact destination'; END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_generation_context_guard BEFORE INSERT ON content_generation_contexts
FOR EACH ROW EXECUTE FUNCTION guard_content_generation_context();

CREATE FUNCTION require_planned_generation_request() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.request_kind='opportunity' AND NOT EXISTS (SELECT 1 FROM content_generation_contexts WHERE request_id=NEW.id) THEN
        RAISE EXCEPTION 'new opportunity generation requires an atomic SEO plan context';
    END IF;
    RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER content_generation_request_plan AFTER INSERT ON content_generation_requests
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_planned_generation_request();

-- One canonical bounded projection is used by PHP and independently checked by triggers.
CREATE FUNCTION generation_property_payload(snapshot_id bigint) RETURNS jsonb LANGUAGE sql STABLE AS $$
    SELECT jsonb_build_object('snapshot_id',p.id,'source_system',p.source_system,'source_property_id',p.source_property_id,
        'facts',COALESCE((
            SELECT jsonb_agg(jsonb_build_object('path',f.path,'value',f.value) ORDER BY f.position)
            FROM (
                SELECT k.key AS path, to_jsonb(p)->>k.key AS value, k.position
                FROM unnest(ARRAY['title','description','property_type','listing_type','bedrooms','bathrooms','guest_capacity','city','region','country','nightly_price','currency']) WITH ORDINALITY k(key,position)
                UNION ALL
                SELECT 'amenities.'||(a.position-1), a.value#>>'{}', 20+a.position
                FROM jsonb_array_elements(COALESCE(p.amenities,'[]'::jsonb)) WITH ORDINALITY a(value,position) WHERE jsonb_typeof(a.value)='string'
                UNION ALL
                SELECT 'features.'||(a.position-1), a.value#>>'{}', 100+a.position
                FROM jsonb_array_elements(COALESCE(p.features,'[]'::jsonb)) WITH ORDINALITY a(value,position) WHERE jsonb_typeof(a.value)='string'
            ) f WHERE f.value IS NOT NULL AND f.value<>'' AND f.position<=180
        ),'[]'::jsonb))
    FROM property_snapshots p WHERE p.id=snapshot_id
$$;

CREATE FUNCTION guard_planned_generation_input() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE r content_generation_requests%ROWTYPE; c content_generation_contexts%ROWTYPE; s seo_content_plans%ROWTYPE; e content_generation_evaluations%ROWTYPE; expected jsonb;
BEGIN
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=NEW.request_id;
    SELECT * INTO STRICT e FROM content_generation_evaluations WHERE id=NEW.evaluation_id;
    IF e.status<>'running' OR e.lease_expires_at<=clock_timestamp() THEN RAISE EXCEPTION 'generation input requires live ownership'; END IF;
    IF NEW.payload->'policy' IS DISTINCT FROM (SELECT policy FROM content_generation_policies WHERE id=NEW.policy_id)
        OR (NEW.payload->>'policy_id')::bigint IS DISTINCT FROM NEW.policy_id
        OR NEW.payload->>'policy_fingerprint' IS DISTINCT FROM (SELECT fingerprint::text FROM content_generation_policies WHERE id=NEW.policy_id) THEN
        RAISE EXCEPTION 'generation input changed immutable policy';
    END IF;
    SELECT * INTO c FROM content_generation_contexts WHERE request_id=r.id;
    IF FOUND THEN
        SELECT * INTO STRICT s FROM seo_content_plans WHERE id=c.seo_plan_id;
        expected := jsonb_build_object('id',s.id,'response_hash',s.response_hash,'slug',s.slug_candidate,'response',s.response);
        IF NEW.payload->'seo_plan' IS DISTINCT FROM expected
            OR (NEW.payload->'opportunity'->>'id')::bigint IS DISTINCT FROM r.opportunity_id
            OR NEW.payload->>'locale' IS DISTINCT FROM r.locale
            OR (NEW.payload->'destination'->>'id')::bigint IS DISTINCT FROM r.destination_id THEN
            RAISE EXCEPTION 'generation input changed exact SEO context';
        END IF;
        SELECT jsonb_build_object('id',o.id,'action',o.action,'content_type',o.content_type,'target_existing_content_id',o.target_existing_content_id,
            'priority',o.priority,'reason_code',o.reason_code,'subject_fingerprint',o.subject_fingerprint) INTO expected
            FROM content_opportunities o WHERE o.id=r.opportunity_id;
        IF NEW.payload->'opportunity' IS DISTINCT FROM expected OR NEW.payload->>'action' IS DISTINCT FROM r.action
            OR NEW.payload->>'content_type' IS DISTINCT FROM r.content_type OR NEW.payload->>'generation_mode' IS DISTINCT FROM r.generation_mode
            OR (NEW.payload->>'request_id')::bigint IS DISTINCT FROM r.id OR NEW.payload->>'request_kind' IS DISTINCT FROM r.request_kind THEN
            RAISE EXCEPTION 'generation input changed immutable opportunity intent';
        END IF;
        SELECT jsonb_build_object('id',d.id,'name',d.name,'location_type',d.location_type,'city',d.city,'region',d.region,'country',d.country,'country_code',d.country_code)
            INTO expected FROM destinations d WHERE d.id=r.destination_id;
        IF NEW.payload->'destination' IS DISTINCT FROM expected THEN RAISE EXCEPTION 'generation input changed destination metadata'; END IF;
        IF c.property_snapshot_id IS NOT NULL THEN
            PERFORM 1 FROM property_snapshots WHERE id=c.property_snapshot_id AND destination_id=r.destination_id AND is_current FOR SHARE;
            IF NOT FOUND OR NEW.payload->'property' IS DISTINCT FROM generation_property_payload(c.property_snapshot_id) THEN
                RAISE EXCEPTION 'generation input changed or outlived property facts';
            END IF;
        ELSIF NEW.payload->'property' IS DISTINCT FROM 'null'::jsonb THEN
            RAISE EXCEPTION 'generation input has an unbound property';
        END IF;
        SELECT COALESCE(jsonb_agg(jsonb_build_object('evidence_claim_id',v.id,'statement',v.statement,'category',v.category,
            'event_date',v.event_date,'classification',a.classification) ORDER BY v.id),'[]'::jsonb) INTO expected
        FROM content_opportunity_evidence oe JOIN destination_evidence_claims v ON v.id=oe.evidence_claim_id
        JOIN destination_evidence_assessment_claims a ON a.id=oe.assessment_decision_id WHERE oe.opportunity_id=r.opportunity_id;
        IF NEW.payload->'claims' IS DISTINCT FROM expected THEN RAISE EXCEPTION 'generation input changed exact opportunity claims'; END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER planned_generation_input_guard BEFORE INSERT ON content_generation_inputs
FOR EACH ROW EXECUTE FUNCTION guard_planned_generation_input();

CREATE OR REPLACE FUNCTION guard_content_draft_grounding() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE d content_drafts%ROWTYPE; r content_generation_requests%ROWTYPE; i content_generation_inputs%ROWTYPE;
BEGIN
    SELECT * INTO STRICT d FROM content_drafts WHERE id=NEW.draft_id;
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=d.request_id;
    SELECT * INTO STRICT i FROM content_generation_inputs WHERE attempt_id=d.attempt_id;
    IF NEW.source_kind='evidence_claim' THEN
        IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(i.payload->'claims') v WHERE (v->>'evidence_claim_id')::bigint=NEW.evidence_claim_id) THEN
            RAISE EXCEPTION 'draft evidence is outside frozen generation input';
        END IF;
        IF r.request_kind='opportunity' THEN
            IF NOT EXISTS (SELECT 1 FROM content_opportunity_evidence WHERE opportunity_id=r.opportunity_id AND evidence_claim_id=NEW.evidence_claim_id) THEN
                RAISE EXCEPTION 'draft evidence is outside exact content opportunity';
            END IF;
        ELSIF NOT EXISTS (
            SELECT 1 FROM destination_evidence_claims c JOIN destination_evidence_assessment_claims a ON a.evidence_claim_id=c.id
            JOIN destination_evidence_assessments x ON x.id=a.assessment_id AND x.status='completed'
            WHERE c.id=NEW.evidence_claim_id AND c.destination_id=r.destination_id AND a.classification IN ('baseline_fact','new_nonmeaningful','new_meaningful')
        ) THEN RAISE EXCEPTION 'property article evidence must be verified non-repeat destination evidence';
        END IF;
    ELSE
        IF (r.request_kind<>'property' AND NOT EXISTS (SELECT 1 FROM content_generation_contexts WHERE request_id=r.id AND property_snapshot_id IS NOT NULL))
            OR NEW.property_fact_path !~ '^(title|description|property_type|listing_type|bedrooms|bathrooms|guest_capacity|city|region|country|nightly_price|currency|amenities\.[0-9]+|features\.[0-9]+)$'
            OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(i.payload->'property'->'facts') f WHERE f->>'path'=NEW.property_fact_path) THEN
            RAISE EXCEPTION 'invalid property fact grounding';
        END IF;
    END IF;
    RETURN NEW;
END $$;

CREATE FUNCTION guard_planned_content_draft() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e content_generation_evaluations%ROWTYPE; i content_generation_inputs%ROWTYPE; c content_generation_contexts%ROWTYPE;
BEGIN
    SELECT * INTO STRICT e FROM content_generation_evaluations WHERE id=NEW.evaluation_id;
    SELECT * INTO STRICT i FROM content_generation_inputs WHERE attempt_id=NEW.attempt_id;
    IF e.status<>'running' OR e.lease_expires_at<=clock_timestamp()
        OR NOT EXISTS (SELECT 1 FROM content_generation_attempts a WHERE a.id=NEW.attempt_id AND a.status='running'
            AND a.ownership_token=e.ownership_token AND a.input_token=i.input_token)
        OR NOT EXISTS (SELECT 1 FROM content_generation_policy_state WHERE policy_id=i.policy_id)
        OR NEW.provider IS DISTINCT FROM i.payload->'policy'->>'provider'
        OR NEW.model_name IS DISTINCT FROM i.payload->'policy'->>'model' THEN
        RAISE EXCEPTION 'draft requires the live owned attempt and exact active provider policy';
    END IF;
    SELECT * INTO c FROM content_generation_contexts WHERE request_id=NEW.request_id;
    IF FOUND AND c.property_snapshot_id IS NOT NULL THEN
        PERFORM 1 FROM property_snapshots WHERE id=c.property_snapshot_id AND destination_id=NEW.destination_id AND is_current FOR SHARE;
        IF NOT FOUND THEN RAISE EXCEPTION 'stale context property cannot become a draft'; END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER planned_content_draft_guard BEFORE INSERT ON content_drafts
FOR EACH ROW EXECUTE FUNCTION guard_planned_content_draft();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: planned generation contexts preserve immutable draft provenance.');
    }
};
