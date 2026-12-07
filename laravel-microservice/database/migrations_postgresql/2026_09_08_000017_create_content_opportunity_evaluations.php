<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE content_opportunity_evaluations (
    id bigserial PRIMARY KEY,
    finalization_id bigint NOT NULL UNIQUE REFERENCES destination_research_finalizations(id) ON DELETE RESTRICT,
    assessment_id bigint NOT NULL REFERENCES destination_evidence_assessments(id) ON DELETE RESTRICT,
    destination_id bigint NOT NULL REFERENCES destinations(id) ON DELETE RESTRICT,
    status varchar(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','running','retry_wait','inventory_wait','completed','exhausted')),
    ownership_token uuid UNIQUE, claimed_at timestamptz, lease_expires_at timestamptz, executing_at timestamptz,
    attempt_count integer NOT NULL DEFAULT 0 CHECK (attempt_count >= 0),
    failure_count integer NOT NULL DEFAULT 0 CHECK (failure_count BETWEEN 0 AND 3),
    retry_at timestamptz, completed_at timestamptz,
    reason_code varchar(48) CHECK (reason_code IN ('baseline_zero_evidence','repeat_only','insufficient_content_value','duplicate_pending_opportunity',
        'opportunities_identified','inventory_unavailable','inventory_changed','destination_unavailable','lease_expired','worker_failed','dispatch_failed',
        'classifier_unavailable','classifier_configuration','classifier_rate_limited','classifier_timeout','classifier_invalid_response','classifier_upstream_unavailable','classifier_response_too_large')),
    outcome varchar(24) CHECK (outcome IN ('no_content_action','opportunities')),
    opportunity_count integer CHECK (opportunity_count BETWEEN 0 AND 4),
    policy_version varchar(40), provider varchar(30), model_name varchar(100),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    UNIQUE(id,finalization_id,destination_id),
    CHECK ((status='running' AND ownership_token IS NOT NULL AND claimed_at IS NOT NULL AND lease_expires_at IS NOT NULL AND lease_expires_at > claimed_at)
        OR (status<>'running' AND ownership_token IS NULL AND claimed_at IS NULL AND lease_expires_at IS NULL AND executing_at IS NULL)),
    CHECK ((status IN ('retry_wait','inventory_wait')) = (retry_at IS NOT NULL)),
    CHECK ((status IN ('completed','exhausted')) = (completed_at IS NOT NULL)),
    CHECK ((status='exhausted') = (failure_count=3)),
    CHECK ((status='completed' AND outcome IS NOT NULL AND opportunity_count IS NOT NULL AND policy_version='content-opportunity-v1'
        AND reason_code IS NOT NULL AND policy_version IS NOT NULL AND ((provider IS NULL AND model_name IS NULL)
            OR (provider IS NOT NULL AND model_name IS NOT NULL AND provider='anthropic' AND model_name ~ '^claude-[a-zA-Z0-9_.-]{1,80}$')))
        OR (status<>'completed' AND outcome IS NULL AND opportunity_count IS NULL AND policy_version IS NULL AND provider IS NULL AND model_name IS NULL)),
    CHECK (status<>'completed' OR (outcome='no_content_action')=(opportunity_count=0)),
    CHECK (executing_at IS NULL OR (executing_at >= claimed_at AND executing_at < lease_expires_at))
);
CREATE INDEX opportunity_dispatch_idx ON content_opportunity_evaluations(status,retry_at,id);
-- Retains destination serialization while the classifier runs outside transactions.
CREATE UNIQUE INDEX opportunity_one_running_destination ON content_opportunity_evaluations(destination_id) WHERE status='running';
CREATE INDEX opportunity_finalization_order ON destination_research_finalizations(destination_id,completed_at,id);
CREATE TABLE content_opportunity_attempts (
    id bigserial PRIMARY KEY,
    evaluation_id bigint NOT NULL REFERENCES content_opportunity_evaluations(id) ON DELETE RESTRICT,
    ownership_token uuid NOT NULL UNIQUE,
    attempt_number integer NOT NULL CHECK (attempt_number > 0),
    status varchar(16) NOT NULL CHECK (status IN ('running','completed','failed','expired','deferred','discarded')),
    claimed_at timestamptz NOT NULL, lease_expires_at timestamptz NOT NULL CHECK (lease_expires_at > claimed_at AND lease_expires_at <= claimed_at + interval '5 minutes'),
    executing_at timestamptz, input_token uuid UNIQUE, completed_at timestamptz,
    reason_code varchar(48) CHECK (reason_code IN ('inventory_unavailable','inventory_changed','destination_unavailable','lease_expired','worker_failed','dispatch_failed',
        'classifier_unavailable','classifier_configuration','classifier_rate_limited','classifier_timeout','classifier_invalid_response','classifier_upstream_unavailable','classifier_response_too_large')),
    UNIQUE(evaluation_id,attempt_number), UNIQUE(id,evaluation_id),
    CHECK ((status='running')=(completed_at IS NULL)),
    CHECK ((status IN ('running','completed'))=(reason_code IS NULL)),
    CHECK ((executing_at IS NULL)=(input_token IS NULL)),
    CHECK (executing_at IS NULL OR (executing_at >= claimed_at AND executing_at < lease_expires_at)),
    CHECK (completed_at IS NULL OR completed_at >= COALESCE(executing_at,claimed_at))
);
CREATE UNIQUE INDEX opportunity_one_running_attempt ON content_opportunity_attempts(evaluation_id) WHERE status='running';
CREATE TABLE content_opportunity_inputs (
    attempt_id bigint PRIMARY KEY,
    evaluation_id bigint NOT NULL,
    input_token uuid NOT NULL UNIQUE REFERENCES content_opportunity_attempts(input_token) ON DELETE RESTRICT,
    inventory_snapshot_id bigint REFERENCES content_inventory_snapshots(id) ON DELETE RESTRICT,
    frozen_at timestamptz NOT NULL,
    payload jsonb NOT NULL CHECK (jsonb_typeof(payload)='object' AND octet_length(payload::text)<=262144),
    input_hash char(64) NOT NULL CHECK (input_hash=encode(sha256(convert_to(payload::text,'UTF8')),'hex')),
    FOREIGN KEY(attempt_id,evaluation_id) REFERENCES content_opportunity_attempts(id,evaluation_id) ON DELETE RESTRICT
);
CREATE TABLE content_opportunities (
    id bigserial PRIMARY KEY,
    evaluation_id bigint NOT NULL,
    finalization_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    attempt_id bigint NOT NULL REFERENCES content_opportunity_inputs(attempt_id) ON DELETE RESTRICT,
    inventory_snapshot_id bigint NOT NULL REFERENCES content_inventory_snapshots(id) ON DELETE RESTRICT,
    locale varchar(35),
    action varchar(8) NOT NULL CHECK (action IN ('create','update')),
    content_type varchar(24) NOT NULL CHECK (content_type IN ('destination_guide','destination_page','article','faq')),
    target_existing_content_id bigint,
    priority varchar(8) NOT NULL CHECK (priority IN ('low','medium','high','urgent')),
    reason_code varchar(48) NOT NULL CHECK (reason_code IN ('baseline_initial_surface_missing','baseline_existing_maintenance','meaningful_existing_surface_update','meaningful_new_surface','nonmeaningful_existing_maintenance')),
    subject_fingerprint char(64) NOT NULL UNIQUE CHECK (subject_fingerprint ~ '^[0-9a-f]{64}$'),
    evidence_claim_ids jsonb NOT NULL CHECK (jsonb_typeof(evidence_claim_ids)='array' AND jsonb_array_length(evidence_claim_ids) BETWEEN 1 AND 100),
    created_at timestamptz NOT NULL,
    FOREIGN KEY(evaluation_id,finalization_id,destination_id) REFERENCES content_opportunity_evaluations(id,finalization_id,destination_id) ON DELETE RESTRICT,
    FOREIGN KEY(attempt_id,evaluation_id) REFERENCES content_opportunity_attempts(id,evaluation_id) ON DELETE RESTRICT,
    FOREIGN KEY(target_existing_content_id,inventory_snapshot_id) REFERENCES content_inventory_items(id,snapshot_id) ON DELETE RESTRICT,
    CHECK ((action='update')=(target_existing_content_id IS NOT NULL)),
    UNIQUE(evaluation_id,content_type,target_existing_content_id)
);
-- Pending opportunities remain reserved until a separate, future consumption lifecycle
-- explicitly reconciles them. Titles and mutable CMS metadata are never dedupe identity.
CREATE UNIQUE INDEX opportunity_singleton_reservation ON content_opportunities(destination_id,content_type)
    WHERE action='create' AND content_type IN ('destination_guide','destination_page','faq');
CREATE INDEX opportunity_destination_idx ON content_opportunities(destination_id,content_type,id);
CREATE TABLE content_opportunity_evidence (
    opportunity_id bigint NOT NULL REFERENCES content_opportunities(id) ON DELETE RESTRICT,
    assessment_decision_id bigint NOT NULL REFERENCES destination_evidence_assessment_claims(id) ON DELETE RESTRICT,
    evidence_claim_id bigint NOT NULL REFERENCES destination_evidence_claims(id) ON DELETE RESTRICT,
    PRIMARY KEY(opportunity_id,evidence_claim_id), UNIQUE(opportunity_id,assessment_decision_id)
);
CREATE TRIGGER opportunity_input_immutable BEFORE UPDATE OR DELETE ON content_opportunity_inputs FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER opportunity_immutable BEFORE UPDATE OR DELETE ON content_opportunities FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER opportunity_evidence_immutable BEFORE UPDATE OR DELETE ON content_opportunity_evidence FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER opportunity_evaluation_delete BEFORE DELETE ON content_opportunity_evaluations FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER opportunity_attempt_delete BEFORE DELETE ON content_opportunity_attempts FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();

-- Historical legitimacy and FIFO eligibility only. Exact evaluation status/ownership
-- are independently guarded, including terminal immutability. This predicate is also
-- used during deferred completion validation, when the canonical row is completed.
-- Research scheduling pointers and the age of this finalization are irrelevant.
CREATE FUNCTION content_finalization_processable(fid bigint) RETURNS boolean LANGUAGE sql STABLE AS $$
    SELECT EXISTS (SELECT 1 FROM destination_research_finalizations f
        JOIN destination_research_runs r ON r.id=f.research_run_id AND r.destination_id=f.destination_id
        JOIN destination_evidence_assessments a ON a.id=f.assessment_id AND a.destination_id=f.destination_id
            AND a.research_run_id=f.research_run_id AND a.verification_id=f.verification_id
        JOIN destinations d ON d.id=f.destination_id
        WHERE f.id=fid AND a.status='completed' AND a.completed_at<=f.completed_at AND d.status='active'
            AND NOT EXISTS (
                SELECT 1 FROM destination_research_finalizations earlier
                LEFT JOIN content_opportunity_evaluations e ON e.finalization_id=earlier.id
                WHERE earlier.destination_id=f.destination_id AND (earlier.completed_at,earlier.id)<(f.completed_at,f.id)
                    AND (e.id IS NULL OR e.status NOT IN ('completed','exhausted'))))
$$;
CREATE FUNCTION guard_content_opportunity_evaluation() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE f destination_research_finalizations%ROWTYPE;
BEGIN
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    IF TG_OP='INSERT' THEN
        SELECT * INTO STRICT f FROM destination_research_finalizations WHERE id=NEW.finalization_id;
        IF f.assessment_id<>NEW.assessment_id OR f.destination_id<>NEW.destination_id
            OR NOT EXISTS (SELECT 1 FROM destination_evidence_assessments a WHERE a.id=f.assessment_id AND a.status='completed')
            OR NEW.status<>'pending' OR NEW.attempt_count<>0 OR NEW.failure_count<>0 OR NEW.reason_code IS NOT NULL
        THEN RAISE EXCEPTION 'evaluation requires exact completed finalization'; END IF;
        RETURN NEW;
    END IF;
    IF OLD.status IN ('completed','exhausted') OR
        (to_jsonb(NEW)-ARRAY['status','ownership_token','claimed_at','lease_expires_at','executing_at','attempt_count','failure_count','retry_at','completed_at','reason_code','outcome','opportunity_count','policy_version','provider','model_name'])
        IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['status','ownership_token','claimed_at','lease_expires_at','executing_at','attempt_count','failure_count','retry_at','completed_at','reason_code','outcome','opportunity_count','policy_version','provider','model_name'])
    THEN RAISE EXCEPTION 'immutable evaluation identity or terminal audit'; END IF;
    SELECT * INTO STRICT f FROM destination_research_finalizations WHERE id=NEW.finalization_id;
    IF NEW.claimed_at<f.completed_at OR NEW.completed_at<f.completed_at THEN RAISE EXCEPTION 'opportunity predates its finalization'; END IF;
    IF NEW.status='running' THEN
        IF OLD.status='running' THEN
            IF OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL OR OLD.lease_expires_at<=clock_timestamp()
                OR (to_jsonb(NEW)-'executing_at') IS DISTINCT FROM (to_jsonb(OLD)-'executing_at')
            THEN RAISE EXCEPTION 'one-shot exact execution'; END IF;
        ELSIF OLD.status IN ('pending','retry_wait','inventory_wait') THEN
            IF NEW.attempt_count<>OLD.attempt_count+1 OR NEW.failure_count<>OLD.failure_count OR NEW.executing_at IS NOT NULL
                OR NEW.reason_code IS NOT NULL OR NEW.claimed_at<OLD.retry_at OR NEW.lease_expires_at<=clock_timestamp()
                OR NEW.lease_expires_at>NEW.claimed_at+interval '5 minutes' OR NOT content_finalization_processable(NEW.finalization_id)
                OR EXISTS (SELECT 1 FROM destination_research_runs WHERE run_token=NEW.ownership_token)
                OR EXISTS (SELECT 1 FROM destination_evidence_assessment_attempts WHERE ownership_token=NEW.ownership_token)
                OR EXISTS (SELECT 1 FROM destination_evidence_verification_attempts WHERE ownership_token=NEW.ownership_token)
                OR EXISTS (SELECT 1 FROM destination_research_fallback_attempts WHERE ownership_token=NEW.ownership_token)
            THEN RAISE EXCEPTION 'invalid independent opportunity claim'; END IF;
        ELSE RAISE EXCEPTION 'invalid opportunity transition'; END IF;
    ELSIF OLD.status<>'running' OR NEW.status NOT IN ('completed','retry_wait','inventory_wait','exhausted')
        OR NEW.attempt_count<>OLD.attempt_count OR NEW.failure_count NOT BETWEEN OLD.failure_count AND OLD.failure_count+1
    THEN RAISE EXCEPTION 'invalid opportunity release';
    END IF;
    IF NEW.status='completed' THEN
        PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
        PERFORM 1 FROM content_inventory_scopes WHERE destination_id=NEW.destination_id FOR UPDATE;
    END IF;
    IF NEW.status='completed' AND (OLD.lease_expires_at<=clock_timestamp() OR OLD.executing_at IS NULL
        OR NEW.completed_at>=OLD.lease_expires_at OR NEW.completed_at<OLD.executing_at OR NOT content_finalization_processable(NEW.finalization_id))
    THEN RAISE EXCEPTION 'stale opportunity completion'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER opportunity_evaluation_guard BEFORE INSERT OR UPDATE ON content_opportunity_evaluations FOR EACH ROW EXECUTE FUNCTION guard_content_opportunity_evaluation();
CREATE FUNCTION guard_content_opportunity_attempt() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e content_opportunity_evaluations%ROWTYPE;
BEGIN
    IF TG_OP='UPDATE' AND OLD.status<>'running' THEN RAISE EXCEPTION 'immutable terminal attempt'; END IF;
    SELECT * INTO STRICT e FROM content_opportunity_evaluations WHERE id=NEW.evaluation_id FOR UPDATE;
    IF e.status<>'running' OR e.ownership_token<>NEW.ownership_token OR e.attempt_count<>NEW.attempt_number
        OR e.claimed_at<>NEW.claimed_at OR e.lease_expires_at<>NEW.lease_expires_at
    THEN RAISE EXCEPTION 'attempt requires exact owner'; END IF;
    IF TG_OP='INSERT' THEN
        IF NEW.status<>'running' OR NEW.executing_at IS NOT NULL THEN RAISE EXCEPTION 'attempt must start unexecuted'; END IF;
    ELSE
        IF OLD.status<>'running' OR
            (to_jsonb(NEW)-ARRAY['status','executing_at','input_token','completed_at','reason_code']) IS DISTINCT FROM
            (to_jsonb(OLD)-ARRAY['status','executing_at','input_token','completed_at','reason_code'])
        THEN RAISE EXCEPTION 'immutable terminal attempt'; END IF;
        IF NEW.status='running' THEN
            IF OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL OR NEW.executing_at<>e.executing_at
                OR e.lease_expires_at<=clock_timestamp() THEN RAISE EXCEPTION 'one-shot attempt start'; END IF;
        ELSE
            IF NEW.executing_at IS DISTINCT FROM OLD.executing_at OR NEW.input_token IS DISTINCT FROM OLD.input_token
                OR (NEW.status='expired' AND (NEW.completed_at<e.lease_expires_at OR NEW.reason_code<>'lease_expired'))
                OR (NEW.status<>'expired' AND (e.lease_expires_at<=clock_timestamp() OR NEW.completed_at>=e.lease_expires_at))
                OR (NEW.status='completed' AND NEW.executing_at IS NULL)
            THEN RAISE EXCEPTION 'invalid attempt terminal transition'; END IF;
        END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER opportunity_attempt_guard BEFORE INSERT OR UPDATE ON content_opportunity_attempts FOR EACH ROW EXECUTE FUNCTION guard_content_opportunity_attempt();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: opportunity, attempt and evidence audit must be retained.');
    }
};
