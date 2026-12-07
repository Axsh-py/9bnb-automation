<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
ALTER TABLE destination_evidence_assessment_attempts ADD COLUMN input_token uuid UNIQUE;
CREATE FUNCTION guard_assessment_input_identity() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.input_token IS NOT NULL THEN RAISE EXCEPTION 'Input identity binds at execution start'; END IF;
    ELSIF OLD.input_token IS DISTINCT FROM NEW.input_token THEN
        IF OLD.input_token IS NOT NULL OR OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL
            OR NEW.status <> 'running' OR NEW.input_token IS NULL THEN
            RAISE EXCEPTION 'Assessment input identity is immutable';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_assessment_input_identity BEFORE INSERT OR UPDATE ON destination_evidence_assessment_attempts
FOR EACH ROW EXECUTE FUNCTION guard_assessment_input_identity();

CREATE TABLE destination_evidence_assessment_inputs (
    attempt_id bigint PRIMARY KEY REFERENCES destination_evidence_assessment_attempts(id) ON DELETE RESTRICT,
    input_token uuid NOT NULL UNIQUE REFERENCES destination_evidence_assessment_attempts(input_token) ON DELETE RESTRICT,
    input_hash char(64) NOT NULL CHECK (input_hash ~ '^[a-f0-9]{64}$'),
    allowed_prior_ids jsonb NOT NULL CHECK (jsonb_typeof(allowed_prior_ids) = 'object' AND octet_length(allowed_prior_ids::text) <= 65536),
    assessor_version varchar(100) NOT NULL CHECK (assessor_version ~ '^[a-zA-Z0-9_.:-]{1,100}$')
);
CREATE FUNCTION guard_assessment_input_manifest() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE current_id text; prior_ids jsonb; prior_id jsonb; a destination_evidence_assessments; v destination_evidence_verifications;
BEGIN
    IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Assessment input manifest is immutable'; END IF;
    IF NOT EXISTS (SELECT 1 FROM destination_evidence_assessment_attempts t
        JOIN destination_evidence_assessments active ON active.id = t.assessment_id
        JOIN destination_research_states s ON s.destination_id = active.destination_id
        WHERE t.id = NEW.attempt_id AND t.input_token = NEW.input_token AND t.status = 'running'
            AND active.status = 'running' AND active.ownership_token = t.ownership_token AND active.executing_at IS NOT NULL
            AND t.executing_at IS NOT NULL AND active.lease_expires_at > clock_timestamp()
            AND s.status = 'awaiting_assessment' AND s.assessment_verification_id = active.verification_id) THEN
        RAISE EXCEPTION 'Assessment manifest requires exact current execution';
    END IF;
    SELECT parent.* INTO a FROM destination_evidence_assessments parent
        JOIN destination_evidence_assessment_attempts t ON t.assessment_id = parent.id WHERE t.id = NEW.attempt_id;
    SELECT * INTO v FROM destination_evidence_verifications WHERE id = a.verification_id;
    IF (SELECT count(*) FROM jsonb_object_keys(NEW.allowed_prior_ids)) > 100 THEN
        RAISE EXCEPTION 'Assessment current inputs must remain bounded';
    END IF;
    FOR current_id, prior_ids IN SELECT * FROM jsonb_each(NEW.allowed_prior_ids) LOOP
        IF current_id !~ '^[1-9][0-9]{0,17}$' OR jsonb_typeof(prior_ids) <> 'array' THEN
            RAISE EXCEPTION 'Invalid assessment input identifiers';
        END IF;
        IF jsonb_array_length(prior_ids) > 12 OR NOT EXISTS (SELECT 1 FROM destination_evidence_claims c
            WHERE c.id = current_id::bigint AND c.verification_id = a.verification_id AND c.destination_id = a.destination_id) THEN
            RAISE EXCEPTION 'Assessment input must be bounded exact verified current evidence';
        END IF;
        FOR prior_id IN SELECT * FROM jsonb_array_elements(prior_ids) LOOP
            IF jsonb_typeof(prior_id) <> 'number' OR prior_id::text !~ '^[1-9][0-9]{0,17}$' OR NOT EXISTS (
                SELECT 1 FROM destination_evidence_claims p JOIN destination_evidence_verifications pv ON pv.id = p.verification_id
                WHERE p.id = prior_id::text::bigint AND p.destination_id = a.destination_id AND pv.status = 'completed'
                    AND (pv.completed_at,pv.id) < (v.completed_at,v.id)
                    AND p.claim_hash <> (SELECT claim_hash FROM destination_evidence_claims WHERE id = current_id::bigint)) THEN
                RAISE EXCEPTION 'Assessment prior input must be exact earlier verified same-destination different-hash evidence';
            END IF;
        END LOOP;
    END LOOP;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_assessment_input_manifest BEFORE INSERT OR UPDATE OR DELETE ON destination_evidence_assessment_inputs
FOR EACH ROW EXECUTE FUNCTION guard_assessment_input_manifest();

CREATE FUNCTION guard_assessment_decision_input() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE allowed jsonb;
BEGIN
    SELECT allowed_prior_ids INTO allowed FROM destination_evidence_assessment_inputs WHERE attempt_id = NEW.attempt_id;
    IF allowed IS NULL THEN RAISE EXCEPTION 'Assessment decision requires bound input manifest'; END IF;
    IF NEW.reason_code IS DISTINCT FROM (CASE NEW.classification
        WHEN 'baseline_fact' THEN 'baseline_scope' WHEN 'exact_repeat' THEN 'exact_prior_hash'
        WHEN 'semantic_repeat' THEN 'semantic_prior_match' WHEN 'new_nonmeaningful' THEN 'new_low_materiality'
        WHEN 'new_meaningful' THEN 'new_material_change' END) THEN
        RAISE EXCEPTION 'Assessment reason must follow controlled classification';
    END IF;
    IF NEW.decision_method = 'model_assisted' AND (NOT (allowed ? NEW.evidence_claim_id::text)
        OR (NEW.classification = 'semantic_repeat' AND NOT COALESCE(
            (allowed -> NEW.evidence_claim_id::text) @> jsonb_build_array(NEW.matched_prior_claim_id), false))) THEN
        RAISE EXCEPTION 'Model decision must use its exact supplied current and prior IDs';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_assessment_decision_input BEFORE INSERT ON destination_evidence_assessment_claims
FOR EACH ROW EXECUTE FUNCTION guard_assessment_decision_input();

CREATE FUNCTION ensure_atomic_assessment_decisions() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE parent_id bigint; expected_attempt bigint;
BEGIN
    IF TG_TABLE_NAME = 'destination_evidence_assessment_claims' THEN
        parent_id := NEW.assessment_id; expected_attempt := NEW.attempt_id;
    ELSE
        expected_attempt := NEW.attempt_id;
        SELECT assessment_id INTO parent_id FROM destination_evidence_assessment_attempts WHERE id = expected_attempt;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM destination_evidence_assessments a
        JOIN destination_evidence_assessment_attempts t ON t.assessment_id = a.id
        WHERE a.id = parent_id AND a.status = 'completed' AND t.id = expected_attempt AND t.status = 'completed'
            AND t.attempt_number = a.attempt_count) THEN
        RAISE EXCEPTION 'All assessment decisions must commit with their completed exact attempt and assessment';
    END IF;
    RETURN NULL;
END;
$$;
CREATE CONSTRAINT TRIGGER require_atomic_assessment_decisions AFTER INSERT ON destination_evidence_assessment_claims
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ensure_atomic_assessment_decisions();
CREATE CONSTRAINT TRIGGER require_atomic_assessment_input AFTER INSERT ON destination_evidence_assessment_inputs
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ensure_atomic_assessment_decisions();

CREATE FUNCTION guard_assessment_completion_input() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE expected_references jsonb;
BEGIN
    IF NEW.status = 'completed' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_evidence_assessment_attempts t
            JOIN destination_evidence_assessment_inputs i ON i.attempt_id = t.id AND i.input_token = t.input_token
            WHERE t.assessment_id = NEW.id AND t.ownership_token = OLD.ownership_token AND t.attempt_number = NEW.attempt_count
                AND t.status = 'completed' AND i.assessor_version = NEW.assessor_version) THEN
            RAISE EXCEPTION 'Assessment completion requires immutable exact input and completed attempt';
        END IF;
        SELECT COALESCE(jsonb_agg(canonical_url ORDER BY canonical_url),'[]'::jsonb) INTO expected_references FROM (
            SELECT DISTINCT s.canonical_url FROM destination_source_evidence s JOIN destination_evidence_claims c ON c.source_evidence_id = s.id
            WHERE c.verification_id = NEW.verification_id AND s.verification_status = 'verified' ORDER BY s.canonical_url LIMIT 100
        ) refs;
        IF NEW.evidence_references IS DISTINCT FROM expected_references THEN
            RAISE EXCEPTION 'Assessment references must derive from exact verified source evidence';
        END IF;
        IF NOT EXISTS (SELECT 1 FROM destination_evidence_assessment_claims WHERE assessment_id = NEW.id AND decision_method = 'model_assisted')
            AND (NEW.model_provider IS NOT NULL OR NEW.model_name IS NOT NULL) THEN
            RAISE EXCEPTION 'Deterministic assessment cannot claim model provenance';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_assessment_completion_input BEFORE UPDATE ON destination_evidence_assessments
FOR EACH ROW EXECUTE FUNCTION guard_assessment_completion_input();

CREATE INDEX evidence_history_category_recency_idx ON destination_evidence_claims(destination_id, category, verified_at DESC, id DESC);
CREATE INDEX evidence_history_recency_idx ON destination_evidence_claims(destination_id, verified_at DESC, id DESC);
CREATE INDEX evidence_history_event_idx ON destination_evidence_claims(destination_id, event_date, verified_at DESC, id DESC);
CREATE INDEX evidence_history_completion_idx ON destination_evidence_verifications(destination_id, completed_at DESC, id DESC) WHERE status = 'completed';
CREATE INDEX evidence_destination_hash_idx ON destination_evidence_claims(destination_id,claim_hash,verification_id,id);
SQL);
    }

    public function down(): void
    {
        throw new LogicException('Forward-only migration: preserve immutable assessment inputs and decisions.');
    }
};
