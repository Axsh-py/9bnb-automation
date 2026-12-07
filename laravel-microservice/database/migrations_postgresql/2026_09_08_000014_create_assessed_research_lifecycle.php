<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE destination_research_fallbacks (
    id bigserial PRIMARY KEY,
    destination_id bigint NOT NULL REFERENCES destinations(id) ON DELETE RESTRICT,
    research_run_id bigint NOT NULL UNIQUE REFERENCES destination_research_runs(id) ON DELETE RESTRICT,
    primary_assessment_id bigint NOT NULL UNIQUE REFERENCES destination_evidence_assessments(id) ON DELETE RESTRICT,
    authorized_at timestamptz NOT NULL,
    window_started_at timestamptz NOT NULL,
    window_ended_at timestamptz NOT NULL CHECK (window_started_at < window_ended_at),
    status varchar(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','running','retry_wait','completed','exhausted')),
    ownership_token uuid UNIQUE, claimed_at timestamptz, lease_expires_at timestamptz, executing_at timestamptz,
    attempt_count integer NOT NULL DEFAULT 0 CHECK (attempt_count >= 0),
    failure_count integer NOT NULL DEFAULT 0 CHECK (failure_count BETWEEN 0 AND 3),
    retry_at timestamptz, completed_at timestamptz,
    UNIQUE(id,destination_id,research_run_id),
    CHECK ((status = 'running' AND ownership_token IS NOT NULL AND claimed_at IS NOT NULL AND lease_expires_at IS NOT NULL AND lease_expires_at > claimed_at)
        OR (status <> 'running' AND ownership_token IS NULL AND claimed_at IS NULL AND lease_expires_at IS NULL AND executing_at IS NULL)),
    CHECK ((status = 'retry_wait') = (retry_at IS NOT NULL)),
    CHECK ((status IN ('completed','exhausted')) = (completed_at IS NOT NULL)),
    CHECK ((status = 'exhausted') = (failure_count = 3)),
    CHECK (claimed_at IS NULL OR claimed_at >= authorized_at),
    CHECK (executing_at IS NULL OR (executing_at >= claimed_at AND executing_at < lease_expires_at)),
    CHECK (completed_at IS NULL OR completed_at >= authorized_at)
);
CREATE INDEX research_fallback_dispatch_idx ON destination_research_fallbacks(status,retry_at,id);
CREATE TABLE destination_research_fallback_attempts (
    id bigserial PRIMARY KEY,
    fallback_id bigint NOT NULL REFERENCES destination_research_fallbacks(id) ON DELETE RESTRICT,
    ownership_token uuid NOT NULL UNIQUE,
    attempt_number integer NOT NULL CHECK (attempt_number > 0),
    status varchar(20) NOT NULL CHECK (status IN ('running','completed','failed','expired')),
    claimed_at timestamptz NOT NULL, lease_expires_at timestamptz NOT NULL CHECK (lease_expires_at > claimed_at),
    executing_at timestamptz, completed_at timestamptz, failure_code varchar(64),
    UNIQUE(fallback_id,attempt_number), UNIQUE(fallback_id,ownership_token),
    CHECK ((status = 'running' AND completed_at IS NULL AND failure_code IS NULL)
        OR (status = 'completed' AND completed_at IS NOT NULL AND executing_at IS NOT NULL AND failure_code IS NULL)
        OR (status IN ('failed','expired') AND completed_at IS NOT NULL AND failure_code IS NOT NULL AND failure_code ~ '^[a-z0-9_.-]{1,64}$'))
);
ALTER TABLE destination_research_states ADD COLUMN fallback_execution_id bigint REFERENCES destination_research_fallbacks(id) ON DELETE RESTRICT;
ALTER TABLE destination_research_states DROP CONSTRAINT destination_research_status;
ALTER TABLE destination_research_states ADD CONSTRAINT destination_research_status CHECK (status IN
    ('pending','running','succeeded_changed','succeeded_no_change','failed','deferred','awaiting_verification','awaiting_assessment','awaiting_fallback'));
ALTER TABLE destination_research_states ADD CONSTRAINT fallback_state_shape CHECK (
    (status <> 'awaiting_fallback' OR (fallback_execution_id IS NOT NULL AND run_token IS NULL AND lease_expires_at IS NULL AND retry_at IS NULL))
    AND (fallback_execution_id IS NULL OR status IN ('awaiting_fallback','awaiting_verification','awaiting_assessment')));
ALTER TABLE destination_research_discoveries ADD COLUMN fallback_execution_id bigint;
ALTER TABLE destination_research_discoveries ADD COLUMN fallback_ownership_token uuid;
ALTER TABLE destination_research_discoveries ADD CONSTRAINT discovery_fallback_origin_fk
    FOREIGN KEY(fallback_execution_id,destination_id,research_run_id) REFERENCES destination_research_fallbacks(id,destination_id,research_run_id) ON DELETE RESTRICT;
ALTER TABLE destination_research_discoveries ADD CONSTRAINT discovery_fallback_attempt_fk
    FOREIGN KEY(fallback_execution_id,fallback_ownership_token) REFERENCES destination_research_fallback_attempts(fallback_id,ownership_token) ON DELETE RESTRICT;
ALTER TABLE destination_research_discoveries ADD CONSTRAINT discovery_fallback_identity CHECK (
    (fallback_execution_id IS NULL AND fallback_ownership_token IS NULL)
    OR (phase = 'fallback' AND fallback_execution_id IS NOT NULL AND fallback_ownership_token IS NOT NULL));
CREATE UNIQUE INDEX discovery_fallback_execution_unique ON destination_research_discoveries(fallback_execution_id) WHERE fallback_execution_id IS NOT NULL;

CREATE TABLE destination_research_finalizations (
    id bigserial PRIMARY KEY,
    destination_id bigint NOT NULL REFERENCES destinations(id) ON DELETE RESTRICT,
    research_run_id bigint NOT NULL UNIQUE REFERENCES destination_research_runs(id) ON DELETE RESTRICT,
    assessment_id bigint NOT NULL UNIQUE REFERENCES destination_evidence_assessments(id) ON DELETE RESTRICT,
    verification_id bigint NOT NULL REFERENCES destination_evidence_verifications(id) ON DELETE RESTRICT,
    fallback_execution_id bigint REFERENCES destination_research_fallbacks(id) ON DELETE RESTRICT,
    status varchar(30) NOT NULL CHECK (status IN ('succeeded_changed','succeeded_no_change')),
    usable_evidence_count integer NOT NULL CHECK (usable_evidence_count >= 0),
    meaningful_change_detected boolean NOT NULL,
    evidence_references jsonb NOT NULL CHECK (jsonb_typeof(evidence_references) = 'array'),
    completed_at timestamptz NOT NULL,
    initial_researched_at timestamptz NOT NULL,
    next_research_at timestamptz NOT NULL,
    last_meaningful_change_at timestamptz,
    CHECK (next_research_at = completed_at + interval '3 days'),
    CHECK (meaningful_change_detected = (status = 'succeeded_changed'))
);

CREATE FUNCTION guard_research_fallback() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'Fallback authorization audit is immutable'; END IF;
    IF TG_OP = 'INSERT' THEN
        PERFORM id FROM destination_research_states WHERE destination_id = NEW.destination_id FOR UPDATE;
        IF NEW.status <> 'pending' OR NEW.attempt_count <> 0 OR NEW.failure_count <> 0 OR NOT EXISTS (
            SELECT 1 FROM destination_evidence_assessments a
            JOIN destination_research_states s ON s.destination_id = a.destination_id
            JOIN destination_research_runs r ON r.id = a.research_run_id AND r.destination_id = a.destination_id
            WHERE a.id = NEW.primary_assessment_id AND a.destination_id = NEW.destination_id AND r.id = NEW.research_run_id
                AND a.phase = 'primary' AND a.status = 'completed' AND a.usable_evidence_count = 0
                AND a.outcome = 'no_usable_evidence' AND r.research_scope = 'recent_changes'
                AND r.status = 'awaiting_verification' AND r.fallback_started_at IS NULL
                AND s.status = 'awaiting_assessment' AND s.assessment_verification_id = a.verification_id
                AND s.fallback_execution_id IS NULL AND s.started_at = r.started_at
                AND s.initial_researched_at <= r.started_at - interval '7 days'
                AND NEW.authorized_at >= a.completed_at
                AND NEW.window_started_at = r.started_at - interval '7 days' AND NEW.window_ended_at = r.started_at
                AND NOT EXISTS (SELECT 1 FROM destination_research_finalizations f WHERE f.research_run_id = r.id)
        ) THEN RAISE EXCEPTION 'Fallback requires exact current completed zero-new primary assessment and age policy'; END IF;
        RETURN NEW;
    END IF;
    IF OLD.status IN ('completed','exhausted') THEN RAISE EXCEPTION 'Terminal fallback audit is immutable'; END IF;
    IF ROW(NEW.destination_id,NEW.research_run_id,NEW.primary_assessment_id,NEW.authorized_at,NEW.window_started_at,NEW.window_ended_at)
        IS DISTINCT FROM ROW(OLD.destination_id,OLD.research_run_id,OLD.primary_assessment_id,OLD.authorized_at,OLD.window_started_at,OLD.window_ended_at)
        OR NOT EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id
            AND status = 'awaiting_fallback' AND fallback_execution_id = NEW.id) THEN
        RAISE EXCEPTION 'Fallback must retain exact current authorization';
    END IF;
    IF NEW.status = 'running' AND OLD.status IN ('pending','retry_wait') THEN
        IF NEW.attempt_count <> OLD.attempt_count + 1 OR NEW.failure_count <> OLD.failure_count
            OR NEW.executing_at IS NOT NULL OR (OLD.retry_at IS NOT NULL AND NEW.claimed_at < OLD.retry_at)
            OR NEW.ownership_token = (SELECT run_token FROM destination_research_runs WHERE id = NEW.research_run_id) THEN
            RAISE EXCEPTION 'Invalid new fallback ownership';
        END IF;
    ELSIF NEW.status = 'running' AND OLD.status = 'running' THEN
        IF OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL OR OLD.lease_expires_at <= clock_timestamp()
            OR (to_jsonb(NEW) - 'executing_at') IS DISTINCT FROM (to_jsonb(OLD) - 'executing_at') THEN
            RAISE EXCEPTION 'Fallback execution is one shot';
        END IF;
    ELSIF OLD.status = 'running' AND NEW.status IN ('retry_wait','exhausted') THEN
        IF NEW.failure_count <> OLD.failure_count + 1 OR NEW.attempt_count <> OLD.attempt_count THEN
            RAISE EXCEPTION 'Fallback retry accounting must be exact';
        END IF;
    ELSIF OLD.status = 'running' AND NEW.status = 'completed' THEN
        IF OLD.executing_at IS NULL OR OLD.lease_expires_at <= clock_timestamp()
            OR NEW.failure_count <> OLD.failure_count OR NEW.attempt_count <> OLD.attempt_count
            OR NOT EXISTS (SELECT 1 FROM destination_research_discoveries d WHERE d.fallback_execution_id = NEW.id
                AND d.fallback_ownership_token = OLD.ownership_token AND d.verification_pending) THEN
            RAISE EXCEPTION 'Fallback completion requires exact live discovery handoff';
        END IF;
    ELSE RAISE EXCEPTION 'Invalid fallback transition'; END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_research_fallback BEFORE INSERT OR UPDATE OR DELETE ON destination_research_fallbacks
FOR EACH ROW EXECUTE FUNCTION guard_research_fallback();

CREATE FUNCTION guard_research_fallback_attempt() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'Fallback attempt audit cannot be deleted'; END IF;
    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'running' OR NEW.executing_at IS NOT NULL OR NOT EXISTS (
            SELECT 1 FROM destination_research_fallbacks f WHERE f.id = NEW.fallback_id AND f.status = 'running'
                AND f.ownership_token = NEW.ownership_token AND f.attempt_count = NEW.attempt_number
                AND f.claimed_at = NEW.claimed_at AND f.lease_expires_at = NEW.lease_expires_at) THEN
            RAISE EXCEPTION 'Fallback attempt must match exact owner';
        END IF;
    ELSE
        IF OLD.status <> 'running' OR ROW(NEW.fallback_id,NEW.ownership_token,NEW.attempt_number,NEW.claimed_at,NEW.lease_expires_at)
            IS DISTINCT FROM ROW(OLD.fallback_id,OLD.ownership_token,OLD.attempt_number,OLD.claimed_at,OLD.lease_expires_at)
            OR (OLD.executing_at IS NOT NULL AND NEW.executing_at IS DISTINCT FROM OLD.executing_at)
            OR (OLD.executing_at IS NULL AND NEW.status <> 'running' AND NEW.executing_at IS NOT NULL)
            OR (NEW.status = 'running' AND (OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL)) THEN
            RAISE EXCEPTION 'Fallback attempt provenance and execution are immutable';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_research_fallback_attempt BEFORE INSERT OR UPDATE OR DELETE ON destination_research_fallback_attempts
FOR EACH ROW EXECUTE FUNCTION guard_research_fallback_attempt();

CREATE FUNCTION ensure_research_fallback_ownership() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE root_id bigint; f destination_research_fallbacks;
BEGIN
    IF TG_TABLE_NAME = 'destination_research_fallbacks' THEN root_id := NEW.id; ELSE root_id := NEW.fallback_id; END IF;
    SELECT * INTO f FROM destination_research_fallbacks WHERE id = root_id;
    IF f.attempt_count <> (SELECT count(*) FROM destination_research_fallback_attempts WHERE fallback_id = f.id)
        OR f.failure_count <> (SELECT count(*) FROM destination_research_fallback_attempts WHERE fallback_id = f.id AND status IN ('failed','expired')) THEN
        RAISE EXCEPTION 'Fallback counts must match persisted attempt audit';
    END IF;
    IF f.status = 'running' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_research_fallback_attempts t WHERE t.fallback_id = f.id
            AND t.status = 'running' AND t.ownership_token = f.ownership_token AND t.attempt_number = f.attempt_count
            AND t.executing_at IS NOT DISTINCT FROM f.executing_at AND t.claimed_at = f.claimed_at AND t.lease_expires_at = f.lease_expires_at) THEN
            RAISE EXCEPTION 'Fallback requires matching exact attempt';
        END IF;
    ELSIF EXISTS (SELECT 1 FROM destination_research_fallback_attempts WHERE fallback_id = f.id AND status = 'running') THEN
        RAISE EXCEPTION 'Unowned fallback cannot retain running attempt';
    END IF;
    IF f.status IN ('pending','running','retry_wait','exhausted') AND NOT EXISTS (
        SELECT 1 FROM destination_research_states WHERE destination_id = f.destination_id AND status = 'awaiting_fallback' AND fallback_execution_id = f.id) THEN
        RAISE EXCEPTION 'Fallback authorization must atomically retain its exact lifecycle';
    END IF;
    IF f.status = 'completed' AND NOT EXISTS (SELECT 1 FROM destination_research_states s
        JOIN destination_research_discoveries d ON d.destination_id = s.destination_id
        JOIN destination_research_fallback_attempts t ON t.fallback_id = f.id AND t.ownership_token = d.fallback_ownership_token
        WHERE s.destination_id = f.destination_id AND s.status = 'awaiting_verification'
            AND s.fallback_execution_id = f.id AND d.fallback_execution_id = f.id AND d.verification_pending
            AND t.status = 'completed' AND t.attempt_number = f.attempt_count) THEN
        RAISE EXCEPTION 'Fallback must atomically hand off to verification';
    END IF;
    RETURN NULL;
END;
$$;
CREATE CONSTRAINT TRIGGER require_research_fallback_ownership AFTER INSERT OR UPDATE ON destination_research_fallbacks
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ensure_research_fallback_ownership();
CREATE CONSTRAINT TRIGGER require_research_fallback_attempt_parent AFTER INSERT OR UPDATE ON destination_research_fallback_attempts
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ensure_research_fallback_ownership();

CREATE FUNCTION guard_assessed_research_finalization() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE a destination_evidence_assessments; s destination_research_states; r destination_research_runs;
BEGIN
    IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Research finalization audit is immutable'; END IF;
    SELECT * INTO s FROM destination_research_states WHERE destination_id = NEW.destination_id FOR UPDATE;
    SELECT * INTO a FROM destination_evidence_assessments WHERE id = NEW.assessment_id;
    SELECT * INTO r FROM destination_research_runs WHERE id = NEW.research_run_id;
    IF a.id IS NULL OR r.id IS NULL OR a.status <> 'completed' OR a.destination_id <> NEW.destination_id
        OR a.research_run_id <> r.id OR a.verification_id <> NEW.verification_id
        OR s.status <> 'awaiting_assessment' OR s.assessment_verification_id <> a.verification_id OR s.started_at <> r.started_at
        OR NEW.fallback_execution_id IS DISTINCT FROM s.fallback_execution_id
        OR NEW.usable_evidence_count <> a.usable_evidence_count OR NEW.meaningful_change_detected <> a.meaningful_change_detected
        OR NEW.evidence_references IS DISTINCT FROM a.evidence_references OR NEW.completed_at < a.completed_at
        OR NEW.initial_researched_at IS DISTINCT FROM COALESCE(s.initial_researched_at,NEW.completed_at)
        OR NEW.last_meaningful_change_at IS DISTINCT FROM (CASE WHEN a.meaningful_change_detected THEN NEW.completed_at ELSE s.last_meaningful_change_at END) THEN
        RAISE EXCEPTION 'Finalization requires exact current completed assessment-derived result';
    END IF;
    IF a.phase = 'primary' THEN
        IF NEW.fallback_execution_id IS NOT NULL OR EXISTS (SELECT 1 FROM destination_research_fallbacks WHERE research_run_id = r.id)
            OR (r.research_scope = 'recent_changes' AND a.usable_evidence_count = 0 AND s.initial_researched_at <= r.started_at - interval '7 days') THEN
            RAISE EXCEPTION 'Eligible primary assessment must complete controlled fallback before finalization';
        END IF;
    ELSIF NOT EXISTS (SELECT 1 FROM destination_research_fallbacks f JOIN destination_research_discoveries d ON d.fallback_execution_id = f.id
        WHERE f.id = NEW.fallback_execution_id AND f.status = 'completed' AND f.research_run_id = r.id AND d.id = a.discovery_id) THEN
        RAISE EXCEPTION 'Fallback finalization requires its exact assessed fallback discovery';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_assessed_research_finalization BEFORE INSERT OR UPDATE OR DELETE ON destination_research_finalizations
FOR EACH ROW EXECUTE FUNCTION guard_assessed_research_finalization();
CREATE FUNCTION ensure_assessed_research_finalization() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id
        AND status = NEW.status AND assessment_verification_id IS NULL AND fallback_execution_id IS NULL
        AND last_researched_at = NEW.completed_at AND initial_researched_at = NEW.initial_researched_at
        AND next_research_at = NEW.next_research_at AND last_meaningful_change_at IS NOT DISTINCT FROM NEW.last_meaningful_change_at) THEN
        RAISE EXCEPTION 'Finalization and exact destination cadence must commit atomically';
    END IF;
    RETURN NULL;
END;
$$;
CREATE CONSTRAINT TRIGGER require_assessed_research_finalization AFTER INSERT ON destination_research_finalizations
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ensure_assessed_research_finalization();
SQL);
    }

    public function down(): void
    {
        throw new LogicException('Forward-only migration: preserve assessed research and fallback authorization audits.');
    }
};
