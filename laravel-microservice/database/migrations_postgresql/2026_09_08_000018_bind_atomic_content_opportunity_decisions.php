<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
-- Canonical bounded input is generated from DB truth, shared by input creation and
-- final revalidation. No caller can substitute facts, targets, hashes or priorities.
-- PL/pgSQL resolves the read at execution, matching existing migration routines.
-- This preserves legacy correction replay that adds research_scope after installing
-- later routines; an actual evaluation still fails closed unless that column exists.
CREATE FUNCTION build_content_opportunity_input(eid bigint, sid bigint, frozen timestamptz) RETURNS jsonb LANGUAGE plpgsql STABLE AS $$
BEGIN RETURN (
WITH identity AS (
    SELECT e.*,r.research_scope,d.name,d.canonical_key,d.status AS destination_status
    FROM content_opportunity_evaluations e JOIN destination_research_finalizations f ON f.id=e.finalization_id
    JOIN destination_research_runs r ON r.id=f.research_run_id JOIN destinations d ON d.id=e.destination_id WHERE e.id=eid
), inventory AS (
    SELECT s.*,c.locale,c.source_system FROM content_inventory_snapshots s
    JOIN content_inventory_scopes c ON c.id=s.scope_id JOIN identity e ON e.destination_id=c.destination_id WHERE s.id=sid
), claims AS (
    SELECT a.id AS assessment_decision_id,c.id AS evidence_claim_id,a.classification,c.category,c.statement,c.event_date,c.claim_hash
    FROM identity e JOIN destination_evidence_assessment_claims a ON a.assessment_id=e.assessment_id
    JOIN destination_evidence_claims c ON c.id=a.evidence_claim_id
    WHERE (e.research_scope='baseline' AND a.classification='baseline_fact')
        OR (e.research_scope='recent_changes' AND a.classification IN ('new_meaningful','new_nonmeaningful'))
    ORDER BY c.id LIMIT 101
), candidates AS (
    SELECT x.* FROM inventory s CROSS JOIN (VALUES ('destination_guide'),('destination_page'),('article'),('faq')) AS t(content_type)
    CROSS JOIN LATERAL (
        SELECT i.id,i.content_type,i.title,i.locale,i.publication_status,i.metadata_fingerprint
        FROM content_inventory_items i WHERE i.snapshot_id=s.id AND i.content_type=t.content_type
            AND i.publication_status IN ('published','draft','scheduled')
        ORDER BY (i.publication_status='published') DESC,i.id LIMIT 8
    ) x
), blocked AS (
    SELECT DISTINCT i.content_type FROM inventory s JOIN content_inventory_items i ON i.snapshot_id=s.id
    WHERE i.content_type IN ('destination_guide','destination_page','faq') AND i.publication_status IN ('published','draft','scheduled')
    UNION
    SELECT DISTINCT o.content_type FROM identity e JOIN content_opportunities o ON o.destination_id=e.destination_id
    WHERE o.evaluation_id<>e.id AND o.action='create' AND o.content_type IN ('destination_guide','destination_page','faq')
)
SELECT jsonb_build_object(
    'finalization',jsonb_build_object('id',e.finalization_id,'assessment_id',e.assessment_id,'research_scope',e.research_scope),
    'destination',jsonb_build_object('id',e.destination_id,'canonical_key',e.canonical_key,'name',e.name,'status',e.destination_status),
    'inventory',(SELECT jsonb_build_object('snapshot_id',id,'fingerprint',fingerprint,'locale',locale,'coverage','all_locales','source_system',source_system) FROM inventory),
    'claims',COALESCE((SELECT jsonb_agg(to_jsonb(c) ORDER BY evidence_claim_id) FROM claims c),'[]'::jsonb),
    'candidates',COALESCE((SELECT jsonb_agg(to_jsonb(c) ORDER BY content_type,id) FROM candidates c),'[]'::jsonb),
    'policy',jsonb_build_object('version','content-opportunity-v1','maximum_opportunities',4,'frozen_date',(frozen AT TIME ZONE 'UTC')::date,
        'actions',jsonb_build_array('create','update'),'content_types',jsonb_build_array('destination_guide','destination_page','article','faq'),
        'create_blocked_types',COALESCE((SELECT jsonb_agg(content_type ORDER BY content_type) FROM blocked),'[]'::jsonb))
) FROM identity e);
END
$$;
CREATE FUNCTION content_opportunity_fingerprint(did bigint, loc text, typ text, act text, target bigint, ids jsonb) RETURNS text LANGUAGE sql STABLE AS $$
    SELECT encode(sha256(convert_to(jsonb_build_array(did,lower(loc),typ,act,
        (SELECT jsonb_build_array(s.source_system,i.external_content_id) FROM content_inventory_items i
            JOIN content_inventory_snapshots v ON v.id=i.snapshot_id JOIN content_inventory_scopes s ON s.id=v.scope_id WHERE i.id=target),
        (SELECT jsonb_agg(DISTINCT claim_hash ORDER BY claim_hash) FROM destination_evidence_claims
            WHERE id IN (SELECT value::bigint FROM jsonb_array_elements_text(ids))))::text,'UTF8')),'hex')
$$;
CREATE FUNCTION content_opportunity_reason(eid bigint, act text, ids jsonb) RETURNS text LANGUAGE plpgsql STABLE AS $$
BEGIN RETURN (
    SELECT CASE WHEN r.research_scope='baseline' THEN
        CASE WHEN act='create' THEN 'baseline_initial_surface_missing' ELSE 'baseline_existing_maintenance' END
    WHEN EXISTS (SELECT 1 FROM destination_evidence_assessment_claims a WHERE a.assessment_id=e.assessment_id
        AND a.classification='new_meaningful' AND a.evidence_claim_id IN (SELECT value::bigint FROM jsonb_array_elements_text(ids))) THEN
        CASE WHEN act='create' THEN 'meaningful_new_surface' ELSE 'meaningful_existing_surface_update' END
    ELSE 'nonmeaningful_existing_maintenance' END
    FROM content_opportunity_evaluations e JOIN destination_research_finalizations f ON f.id=e.finalization_id
    JOIN destination_research_runs r ON r.id=f.research_run_id WHERE e.id=eid);
END
$$;
CREATE FUNCTION guard_content_opportunity_input() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e content_opportunity_evaluations%ROWTYPE; a content_opportunity_attempts%ROWTYPE; expected jsonb;
BEGIN
    SELECT * INTO STRICT e FROM content_opportunity_evaluations WHERE id=NEW.evaluation_id FOR UPDATE;
    SELECT * INTO STRICT a FROM content_opportunity_attempts WHERE id=NEW.attempt_id;
    IF e.status<>'running' OR a.status<>'running' OR a.ownership_token<>e.ownership_token OR a.attempt_number<>e.attempt_count
        OR a.input_token IS DISTINCT FROM NEW.input_token OR a.executing_at IS NULL OR a.executing_at<>NEW.frozen_at
        OR e.executing_at<>NEW.frozen_at OR e.lease_expires_at<=clock_timestamp() OR NOT content_finalization_processable(e.finalization_id)
    THEN RAISE EXCEPTION 'input requires exact live execution'; END IF;
    expected := build_content_opportunity_input(e.id,NEW.inventory_snapshot_id,NEW.frozen_at);
    NEW.input_hash := encode(sha256(convert_to(NEW.payload::text,'UTF8')),'hex');
    IF NEW.payload IS DISTINCT FROM expected OR jsonb_array_length(expected->'claims')>100 THEN RAISE EXCEPTION 'input must match bounded persisted truth'; END IF;
    IF jsonb_array_length(expected->'claims')>0 AND NOT EXISTS (
        SELECT 1 FROM content_inventory_scopes c JOIN content_inventory_snapshots s ON s.id=c.current_snapshot_id
        WHERE c.destination_id=e.destination_id AND s.id=NEW.inventory_snapshot_id AND s.status='complete'
            AND s.synchronized_at<=NEW.frozen_at AND s.valid_until>NEW.frozen_at AND s.valid_until>clock_timestamp())
    THEN RAISE EXCEPTION 'eligible evidence requires current authoritative inventory'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER opportunity_input_guard BEFORE INSERT ON content_opportunity_inputs FOR EACH ROW EXECUTE FUNCTION guard_content_opportunity_input();

CREATE FUNCTION guard_content_opportunity_row() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e content_opportunity_evaluations%ROWTYPE; a content_opportunity_attempts%ROWTYPE; m content_opportunity_inputs%ROWTYPE;
    c jsonb; n integer; meaningful boolean := false; baseline boolean; urgent_allowed boolean := false;
BEGIN
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    PERFORM 1 FROM content_inventory_scopes WHERE destination_id=NEW.destination_id FOR UPDATE;
    SELECT * INTO STRICT e FROM content_opportunity_evaluations WHERE id=NEW.evaluation_id FOR UPDATE;
    SELECT * INTO STRICT a FROM content_opportunity_attempts WHERE id=NEW.attempt_id;
    SELECT * INTO STRICT m FROM content_opportunity_inputs WHERE attempt_id=NEW.attempt_id;
    IF e.status<>'running' OR a.status<>'running' OR a.ownership_token<>e.ownership_token OR a.attempt_number<>e.attempt_count
        OR a.input_token<>m.input_token OR a.executing_at IS NULL OR e.lease_expires_at<=clock_timestamp()
        OR NEW.created_at>=e.lease_expires_at OR NEW.created_at<a.executing_at OR NOT content_finalization_processable(e.finalization_id)
        OR m.inventory_snapshot_id IS DISTINCT FROM NEW.inventory_snapshot_id
        OR NEW.locale IS DISTINCT FROM (CASE WHEN NEW.action='update' THEN
            (SELECT x->>'locale' FROM jsonb_array_elements(m.payload->'candidates') x WHERE (x->>'id')::bigint=NEW.target_existing_content_id)
            ELSE NULL END)
        OR m.payload IS DISTINCT FROM build_content_opportunity_input(e.id,m.inventory_snapshot_id,m.frozen_at)
        OR NOT EXISTS (SELECT 1 FROM content_inventory_scopes s JOIN content_inventory_snapshots v ON v.id=s.current_snapshot_id
            WHERE s.destination_id=e.destination_id AND v.id=m.inventory_snapshot_id AND v.valid_until>clock_timestamp()
                AND v.valid_until>NEW.created_at AND v.status='complete')
    THEN RAISE EXCEPTION 'stale or mismatched opportunity input'; END IF;
    SELECT count(DISTINCT value) INTO n FROM jsonb_array_elements(NEW.evidence_claim_ids);
    IF n<>jsonb_array_length(NEW.evidence_claim_ids) THEN RAISE EXCEPTION 'duplicate evidence'; END IF;
    baseline := (m.payload->'finalization'->>'research_scope')='baseline';
    FOR c IN SELECT value FROM jsonb_array_elements(NEW.evidence_claim_ids) LOOP
        IF jsonb_typeof(c)<>'number' OR c::text !~ '^[1-9][0-9]*$' OR NOT EXISTS (
            SELECT 1 FROM jsonb_array_elements(m.payload->'claims') x WHERE (x->>'evidence_claim_id')::bigint=c::text::bigint)
        THEN RAISE EXCEPTION 'evidence outside exact eligible manifest'; END IF;
    END LOOP;
    SELECT EXISTS (SELECT 1 FROM jsonb_array_elements(m.payload->'claims') x
        WHERE NEW.evidence_claim_ids @> jsonb_build_array((x->>'evidence_claim_id')::bigint) AND x->>'classification'='new_meaningful'),
        EXISTS (SELECT 1 FROM jsonb_array_elements(m.payload->'claims') x
        WHERE NEW.evidence_claim_ids @> jsonb_build_array((x->>'evidence_claim_id')::bigint) AND x->>'classification'='new_meaningful'
            AND x->>'category' IN ('access_update','operating_change')
            AND (x->>'event_date')::date BETWEEN (m.frozen_at AT TIME ZONE 'UTC')::date-1 AND (m.frozen_at AT TIME ZONE 'UTC')::date+3)
        INTO meaningful,urgent_allowed;
    IF NEW.priority='urgent' AND NOT urgent_allowed OR NEW.priority='high' AND NOT meaningful
        OR (NOT baseline AND NOT meaningful AND NEW.priority<>'low') THEN RAISE EXCEPTION 'unsupported content priority'; END IF;
    IF NEW.action='update' THEN
        IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(m.payload->'candidates') x
            WHERE (x->>'id')::bigint=NEW.target_existing_content_id AND x->>'content_type'=NEW.content_type)
        THEN RAISE EXCEPTION 'update target outside exact type candidates'; END IF;
        IF NOT meaningful AND NEW.content_type='article' THEN RAISE EXCEPTION 'article requires meaningful evidence'; END IF;
    ELSE
        IF m.payload->'policy'->'create_blocked_types' ? NEW.content_type
            OR (baseline AND NEW.content_type NOT IN ('destination_guide','destination_page'))
            OR (NOT baseline AND NOT meaningful)
        THEN RAISE EXCEPTION 'create conflicts with inventory or evidence policy'; END IF;
    END IF;
    IF NEW.reason_code<>content_opportunity_reason(e.id,NEW.action,NEW.evidence_claim_ids)
        OR NEW.subject_fingerprint<>content_opportunity_fingerprint(NEW.destination_id,NEW.locale,NEW.content_type,NEW.action,NEW.target_existing_content_id,NEW.evidence_claim_ids)
        OR EXISTS (SELECT 1 FROM content_opportunities o WHERE o.evaluation_id=e.id AND o.content_type=NEW.content_type
            AND (NEW.content_type IN ('destination_guide','destination_page','faq')
                OR (NEW.action='update' AND o.action='update' AND o.target_existing_content_id=NEW.target_existing_content_id)))
        OR (SELECT count(*) FROM content_opportunities WHERE evaluation_id=e.id)>=4
    THEN RAISE EXCEPTION 'invalid reason, fingerprint, duplicate or excessive opportunity'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER opportunity_row_guard BEFORE INSERT ON content_opportunities FOR EACH ROW EXECUTE FUNCTION guard_content_opportunity_row();
CREATE FUNCTION guard_content_opportunity_evidence() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE o content_opportunities%ROWTYPE;
BEGIN
    SELECT * INTO STRICT o FROM content_opportunities WHERE id=NEW.opportunity_id;
    IF NOT o.evidence_claim_ids @> jsonb_build_array(NEW.evidence_claim_id) OR NOT EXISTS (
        SELECT 1 FROM destination_evidence_assessment_claims a JOIN content_opportunity_evaluations e ON e.assessment_id=a.assessment_id
        JOIN content_opportunity_attempts t ON t.id=o.attempt_id
        WHERE e.id=o.evaluation_id AND e.status='running' AND t.status='running' AND t.ownership_token=e.ownership_token
            AND e.lease_expires_at>clock_timestamp() AND a.id=NEW.assessment_decision_id AND a.evidence_claim_id=NEW.evidence_claim_id
            AND a.destination_id=o.destination_id)
    THEN RAISE EXCEPTION 'unbound opportunity evidence'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER opportunity_evidence_guard BEFORE INSERT ON content_opportunity_evidence FOR EACH ROW EXECUTE FUNCTION guard_content_opportunity_evidence();

CREATE FUNCTION require_atomic_content_evaluation() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE eid bigint; e content_opportunity_evaluations%ROWTYPE; a content_opportunity_attempts%ROWTYPE;
    m content_opportunity_inputs%ROWTYPE; n integer; failures integer; running integer; opps integer; eligible integer;
BEGIN
    IF TG_TABLE_NAME='content_opportunity_evaluations' THEN eid:=NEW.id;
    ELSIF TG_TABLE_NAME='content_opportunity_evidence' THEN SELECT evaluation_id INTO eid FROM content_opportunities WHERE id=NEW.opportunity_id;
    ELSE eid:=NEW.evaluation_id; END IF;
    SELECT * INTO STRICT e FROM content_opportunity_evaluations WHERE id=eid;
    SELECT count(*),count(*) FILTER (WHERE status IN ('failed','expired')),count(*) FILTER (WHERE status='running') INTO n,failures,running
        FROM content_opportunity_attempts WHERE evaluation_id=eid;
    SELECT * INTO a FROM content_opportunity_attempts WHERE evaluation_id=eid AND attempt_number=e.attempt_count;
    SELECT count(*) INTO opps FROM content_opportunities WHERE evaluation_id=eid;
    IF e.attempt_count<>n OR e.failure_count<>failures OR
        (e.status='running' AND (running<>1 OR a.status<>'running' OR a.ownership_token IS DISTINCT FROM e.ownership_token
            OR a.executing_at IS DISTINCT FROM e.executing_at OR a.claimed_at<>e.claimed_at OR a.lease_expires_at<>e.lease_expires_at))
        OR (e.status<>'running' AND running<>0) THEN RAISE EXCEPTION 'opportunity attempt accounting mismatch'; END IF;
    IF a.executing_at IS NOT NULL AND NOT EXISTS (SELECT 1 FROM content_opportunity_inputs WHERE attempt_id=a.id AND input_token=a.input_token)
    THEN RAISE EXCEPTION 'execution requires immutable input at commit'; END IF;
    IF e.status<>'completed' AND opps<>0 THEN RAISE EXCEPTION 'partial opportunity commit forbidden'; END IF;
    IF e.status='completed' THEN
        SELECT * INTO STRICT m FROM content_opportunity_inputs WHERE attempt_id=a.id;
        eligible:=jsonb_array_length(m.payload->'claims');
        IF a.status<>'completed' OR a.completed_at<>e.completed_at OR e.opportunity_count<>opps OR NOT content_finalization_processable(e.finalization_id)
            OR m.payload IS DISTINCT FROM build_content_opportunity_input(e.id,m.inventory_snapshot_id,m.frozen_at)
        THEN RAISE EXCEPTION 'invalid atomic opportunity completion'; END IF;
        IF eligible=0 THEN
            IF opps<>0 OR e.provider IS NOT NULL OR e.reason_code<>(CASE WHEN m.payload->'finalization'->>'research_scope'='baseline'
                THEN 'baseline_zero_evidence' ELSE 'repeat_only' END) THEN RAISE EXCEPTION 'zero evidence is deterministic no action'; END IF;
        ELSE
            IF NOT EXISTS (SELECT 1 FROM content_inventory_scopes c JOIN content_inventory_snapshots s ON s.id=c.current_snapshot_id
                WHERE c.destination_id=e.destination_id AND s.id=m.inventory_snapshot_id AND s.valid_until>clock_timestamp() AND s.valid_until>e.completed_at)
                OR (opps>0 AND (e.provider IS NULL OR e.reason_code<>'opportunities_identified'))
                OR (opps=0 AND e.reason_code NOT IN ('insufficient_content_value','duplicate_pending_opportunity'))
            THEN RAISE EXCEPTION 'completion requires current inventory and controlled result'; END IF;
        END IF;
        IF EXISTS (SELECT 1 FROM content_opportunities o WHERE o.evaluation_id=eid AND
            (o.attempt_id<>a.id OR o.created_at<>e.completed_at OR jsonb_array_length(o.evidence_claim_ids)<>
                (SELECT count(*) FROM content_opportunity_evidence b WHERE b.opportunity_id=o.id)))
        THEN RAISE EXCEPTION 'opportunity must commit with exact successful attempt and complete evidence'; END IF;
    ELSIF e.status IN ('retry_wait','inventory_wait','exhausted') AND e.attempt_count>0 THEN
        IF a.status NOT IN ('failed','expired','deferred','discarded') OR a.reason_code IS DISTINCT FROM e.reason_code
            OR (e.status='inventory_wait' AND a.status<>'deferred')
            OR (e.status='exhausted' AND a.status NOT IN ('failed','expired'))
            OR (e.status IN ('retry_wait','inventory_wait') AND e.retry_at<a.completed_at+interval '5 minutes')
        THEN RAISE EXCEPTION 'release must match exact terminal attempt'; END IF;
    END IF;
    RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER opportunity_evaluation_atomic AFTER INSERT OR UPDATE ON content_opportunity_evaluations DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_content_evaluation();
CREATE CONSTRAINT TRIGGER opportunity_attempt_atomic AFTER INSERT OR UPDATE ON content_opportunity_attempts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_content_evaluation();
CREATE CONSTRAINT TRIGGER opportunity_input_atomic AFTER INSERT ON content_opportunity_inputs DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_content_evaluation();
CREATE CONSTRAINT TRIGGER opportunity_row_atomic AFTER INSERT ON content_opportunities DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_content_evaluation();
CREATE CONSTRAINT TRIGGER opportunity_evidence_atomic AFTER INSERT ON content_opportunity_evidence DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_content_evaluation();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: do not disable provenance or atomic completion guards on populated tables.');
    }
};
