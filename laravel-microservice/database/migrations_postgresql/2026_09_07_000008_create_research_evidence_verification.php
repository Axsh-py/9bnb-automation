<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::statement('LOCK TABLE destination_research_states, destination_research_runs, destination_research_discoveries IN EXCLUSIVE MODE');
        DB::unprepared(<<<'SQL'
ALTER TABLE destination_research_discoveries ADD CONSTRAINT discovery_exact_evidence_origin UNIQUE (id, destination_id, research_run_id);
CREATE TABLE destination_evidence_verifications (
    id bigserial PRIMARY KEY,
    discovery_id bigint NOT NULL UNIQUE,
    destination_id bigint NOT NULL,
    research_run_id bigint NOT NULL,
    geography_context jsonb NOT NULL CHECK (jsonb_typeof(geography_context) = 'object'),
    status varchar(24) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','running','retry_wait','completed','exhausted')),
    ownership_token uuid UNIQUE,
    claimed_at timestamptz,
    lease_expires_at timestamptz,
    executing_at timestamptz,
    retry_at timestamptz,
    failure_count integer NOT NULL DEFAULT 0 CHECK (failure_count BETWEEN 0 AND 3),
    claim_count integer NOT NULL DEFAULT 0 CHECK (claim_count >= 0),
    error_code varchar(64) CHECK (error_code IN ('lease_expired','worker_failed','dispatch_failed','provider_unavailable',
        'provider_configuration','provider_rate_limited','provider_request_unavailable','provider_upstream_unavailable',
        'provider_unsafe_response','provider_malformed_response','provider_missing_provenance','source_fetch_unavailable',
        'provider_timeout','provider_invalid_response','provider_response_too_large')),
    verified_source_count integer CHECK (verified_source_count >= 0),
    rejected_source_count integer CHECK (rejected_source_count >= 0),
    verified_claim_count integer CHECK (verified_claim_count >= 0),
    completed_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (id, discovery_id, destination_id, research_run_id),
    FOREIGN KEY (discovery_id, destination_id, research_run_id) REFERENCES destination_research_discoveries(id,destination_id,research_run_id) ON DELETE RESTRICT,
    CONSTRAINT evidence_verification_ownership CHECK (
        (status = 'running' AND ownership_token IS NOT NULL AND claimed_at IS NOT NULL
            AND lease_expires_at > claimed_at AND retry_at IS NULL
            AND (executing_at IS NULL OR executing_at >= claimed_at))
        OR (status <> 'running' AND ownership_token IS NULL AND claimed_at IS NULL AND lease_expires_at IS NULL AND executing_at IS NULL)),
    CONSTRAINT evidence_verification_retry CHECK ((status = 'retry_wait') = (retry_at IS NOT NULL)),
    CONSTRAINT evidence_verification_completion CHECK (
        (status = 'completed' AND completed_at IS NOT NULL AND verified_source_count IS NOT NULL
            AND rejected_source_count IS NOT NULL AND verified_claim_count IS NOT NULL)
        OR (status <> 'completed' AND completed_at IS NULL AND verified_source_count IS NULL
            AND rejected_source_count IS NULL AND verified_claim_count IS NULL)),
    CHECK ((status = 'exhausted') = (failure_count = 3))
);
CREATE INDEX evidence_verification_due ON destination_evidence_verifications(status,retry_at,lease_expires_at);
CREATE TABLE destination_evidence_verification_attempts (
    id bigserial PRIMARY KEY,
    verification_id bigint NOT NULL REFERENCES destination_evidence_verifications(id) ON DELETE RESTRICT,
    ownership_token uuid NOT NULL UNIQUE,
    claim_number integer NOT NULL CHECK (claim_number > 0),
    status varchar(20) NOT NULL CHECK (status IN ('running','completed','failed','expired')),
    claimed_at timestamptz NOT NULL,
    lease_expires_at timestamptz NOT NULL CHECK (lease_expires_at > claimed_at),
    executing_at timestamptz,
    completed_at timestamptz,
    error_code varchar(64) CHECK (error_code ~ '^[a-z_]{1,64}$'),
    UNIQUE (verification_id, claim_number),
    UNIQUE (id,verification_id,ownership_token),
    CHECK ((status = 'running') = (completed_at IS NULL)),
    CHECK (completed_at IS NULL OR completed_at >= claimed_at)
);
CREATE UNIQUE INDEX evidence_one_active_attempt ON destination_evidence_verification_attempts(verification_id) WHERE status = 'running';
CREATE TABLE destination_source_evidence (
    id bigserial PRIMARY KEY,
    verification_id bigint NOT NULL,
    discovery_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    research_run_id bigint NOT NULL,
    attempt_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    candidate_index integer NOT NULL CHECK (candidate_index >= 0),
    canonical_url varchar(2048) NOT NULL,
    url_hash char(64) NOT NULL CHECK (url_hash = encode(sha256(convert_to(canonical_url,'UTF8')),'hex')),
    content_fingerprint char(64) CHECK (content_fingerprint ~ '^[0-9a-f]{64}$'),
    site_name varchar(253) NOT NULL,
    source_title varchar(500),
    publisher varchar(255),
    representation varchar(40) NOT NULL CHECK (representation IN ('persisted_web_fetch_extract','anthropic_web_fetch','invalid_candidate')),
    fetch_status varchar(20) NOT NULL CHECK (fetch_status IN ('fetched','unsupported','invalid')),
    fetched_at timestamptz,
    verified_at timestamptz NOT NULL,
    published_at timestamptz,
    source_updated_at timestamptz,
    publication_support varchar(160),
    update_support varchar(160),
    geography_status varchar(20) NOT NULL CHECK (geography_status IN ('confirmed','probable','ambiguous','mismatch','unknown')),
    geography_support varchar(240),
    window_status varchar(24) NOT NULL CHECK (window_status IN ('baseline_current','within_window','outside_window','unknown')),
    verification_status varchar(20) NOT NULL CHECK (verification_status IN ('verified','rejected')),
    rejection_reason varchar(64) CHECK (rejection_reason IN ('empty_content','unsupported_source','fetch_url_too_long',
        'geography_mismatch','geography_unconfirmed','outside_research_window','insufficient_event_timing',
        'no_supported_atomic_claim','invalid_candidate','duplicate_source','duplicate_content')),
    verifier_version varchar(30) NOT NULL CHECK (verifier_version = 'extractive_v1'),
    UNIQUE (verification_id,candidate_index),
    UNIQUE (id,verification_id,destination_id),
    FOREIGN KEY (verification_id,discovery_id,destination_id,research_run_id)
        REFERENCES destination_evidence_verifications(id,discovery_id,destination_id,research_run_id) ON DELETE RESTRICT,
    FOREIGN KEY (attempt_id,verification_id,ownership_token)
        REFERENCES destination_evidence_verification_attempts(id,verification_id,ownership_token) ON DELETE RESTRICT,
    CHECK ((verification_status = 'rejected') = (rejection_reason IS NOT NULL)),
    CHECK (verification_status <> 'verified' OR (fetch_status = 'fetched' AND content_fingerprint IS NOT NULL
        AND geography_status = 'confirmed' AND geography_support IS NOT NULL AND window_status IN ('baseline_current','within_window'))),
    CHECK ((published_at IS NULL) = (publication_support IS NULL)),
    CHECK ((source_updated_at IS NULL) = (update_support IS NULL)),
    CHECK (published_at IS NULL OR published_at <= verified_at),
    CHECK (source_updated_at IS NULL OR source_updated_at <= verified_at),
    CHECK (fetched_at IS NULL OR fetched_at <= verified_at)
);
CREATE INDEX evidence_source_url_hash ON destination_source_evidence(url_hash);
CREATE INDEX evidence_source_fingerprint ON destination_source_evidence(content_fingerprint);
CREATE TABLE destination_evidence_claims (
    id bigserial PRIMARY KEY,
    source_evidence_id bigint NOT NULL,
    verification_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    statement varchar(240) NOT NULL CHECK (length(statement) BETWEEN 15 AND 240),
    category varchar(30) NOT NULL CHECK (category IN ('opening','event','operating_change','access_update','destination_update')),
    claim_hash char(64) NOT NULL CHECK (claim_hash = encode(sha256(convert_to(statement,'UTF8')),'hex')),
    support_extract varchar(240) NOT NULL CHECK (support_extract = statement),
    support_reference varchar(80) NOT NULL CHECK (support_reference = 'sentence:' || encode(sha256(convert_to(statement,'UTF8')),'hex')),
    event_date date,
    verified_at timestamptz NOT NULL,
    verification_status varchar(20) NOT NULL DEFAULT 'verified' CHECK (verification_status = 'verified'),
    UNIQUE (source_evidence_id,claim_hash),
    FOREIGN KEY (source_evidence_id,verification_id,destination_id)
        REFERENCES destination_source_evidence(id,verification_id,destination_id) ON DELETE RESTRICT
);
CREATE INDEX evidence_claim_hash ON destination_evidence_claims(claim_hash);
CREATE VIEW finalized_destination_source_evidence AS
    SELECT e.* FROM destination_source_evidence e JOIN destination_evidence_verifications v ON v.id = e.verification_id
    WHERE v.status = 'completed';
CREATE VIEW finalized_destination_evidence_claims AS
    SELECT c.* FROM destination_evidence_claims c JOIN destination_evidence_verifications v ON v.id = c.verification_id
    WHERE v.status = 'completed';
CREATE TABLE evidence_provider_cooldowns (
    provider varchar(30) PRIMARY KEY CHECK (provider = 'anthropic'),
    paused_until timestamptz NOT NULL
);

CREATE FUNCTION guard_evidence_verification() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE d destination_research_discoveries; expected_context jsonb;
BEGIN
    IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'Evidence verification audit cannot be deleted'; END IF;
    SELECT * INTO d FROM destination_research_discoveries WHERE id = NEW.discovery_id;
    IF TG_OP = 'INSERT' THEN
        SELECT jsonb_build_object('name',name,'city',city,'region',region,'country',country,'country_code',country_code)
            INTO expected_context FROM destinations WHERE id = NEW.destination_id;
        IF NEW.status <> 'pending' OR NEW.claim_count <> 0 OR NEW.failure_count <> 0
            OR NEW.geography_context IS DISTINCT FROM expected_context OR NOT d.verification_pending
            OR NOT EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id AND status = 'awaiting_verification') THEN
            RAISE EXCEPTION 'Evidence verification requires the exact pending discovery context';
        END IF;
        RETURN NEW;
    END IF;
    IF OLD.status IN ('completed','exhausted') THEN
        RAISE EXCEPTION 'Terminal evidence verification is immutable';
    END IF;
    IF ROW(NEW.discovery_id,NEW.destination_id,NEW.research_run_id,NEW.geography_context,NEW.created_at)
        IS DISTINCT FROM ROW(OLD.discovery_id,OLD.destination_id,OLD.research_run_id,OLD.geography_context,OLD.created_at) THEN
        RAISE EXCEPTION 'Evidence verification origin is immutable';
    END IF;
    IF NEW.failure_count < OLD.failure_count OR NEW.failure_count > OLD.failure_count + 1
        OR NEW.claim_count < OLD.claim_count OR NEW.claim_count > OLD.claim_count + 1 THEN
        RAISE EXCEPTION 'Evidence verification accounting must be monotonic';
    END IF;
    IF NEW.status = 'running' AND OLD.status <> 'running' THEN
        IF OLD.status NOT IN ('pending','retry_wait') OR NOT d.verification_pending
            OR NEW.claim_count <> OLD.claim_count + 1 OR NEW.claim_count > GREATEST(1,d.candidate_count) + 3 OR NEW.failure_count >= 3
            OR NEW.executing_at IS NOT NULL THEN
            RAISE EXCEPTION 'Invalid evidence verification claim';
        END IF;
    ELSIF OLD.status = 'running' AND NEW.status = 'running' THEN
        IF ROW(NEW.ownership_token,NEW.claimed_at,NEW.lease_expires_at,NEW.claim_count)
            IS DISTINCT FROM ROW(OLD.ownership_token,OLD.claimed_at,OLD.lease_expires_at,OLD.claim_count)
            OR OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL OR OLD.lease_expires_at <= clock_timestamp() THEN
            RAISE EXCEPTION 'Evidence verifier ownership cannot be replaced or restarted';
        END IF;
    ELSIF NEW.status = 'completed' THEN
        IF OLD.status <> 'running' OR OLD.executing_at IS NULL OR OLD.lease_expires_at <= clock_timestamp()
            OR NEW.verified_source_count <> (SELECT count(*) FROM destination_source_evidence WHERE verification_id = NEW.id AND verification_status = 'verified')
            OR NEW.rejected_source_count <> (SELECT count(*) FROM destination_source_evidence WHERE verification_id = NEW.id AND verification_status = 'rejected')
            OR NEW.verified_source_count + NEW.rejected_source_count <> d.candidate_count
            OR NEW.verified_claim_count <> (SELECT count(*) FROM destination_evidence_claims WHERE verification_id = NEW.id) THEN
            RAISE EXCEPTION 'Evidence completion requires owned complete candidate results';
        END IF;
    ELSIF OLD.status <> 'running' OR NEW.status NOT IN ('pending','retry_wait','exhausted') THEN
        RAISE EXCEPTION 'Invalid evidence verification transition';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_evidence_verification BEFORE INSERT OR UPDATE OR DELETE ON destination_evidence_verifications
FOR EACH ROW EXECUTE FUNCTION guard_evidence_verification();

CREATE FUNCTION guard_evidence_attempt() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'Evidence attempt audit cannot be deleted'; END IF;
    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'running' OR NEW.executing_at IS NOT NULL OR NOT EXISTS (
            SELECT 1 FROM destination_evidence_verifications WHERE id = NEW.verification_id AND status = 'running'
                AND ownership_token = NEW.ownership_token AND claim_count = NEW.claim_number
                AND claimed_at = NEW.claimed_at AND lease_expires_at = NEW.lease_expires_at) THEN
            RAISE EXCEPTION 'Evidence attempt requires exact verification ownership';
        END IF;
    ELSE
        IF OLD.status <> 'running' THEN RAISE EXCEPTION 'Terminal evidence attempt is immutable'; END IF;
        IF ROW(NEW.verification_id,NEW.ownership_token,NEW.claim_number,NEW.claimed_at,NEW.lease_expires_at)
            IS DISTINCT FROM ROW(OLD.verification_id,OLD.ownership_token,OLD.claim_number,OLD.claimed_at,OLD.lease_expires_at)
            OR (OLD.executing_at IS NOT NULL AND NEW.executing_at IS DISTINCT FROM OLD.executing_at) THEN
            RAISE EXCEPTION 'Evidence attempt provenance is immutable';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_evidence_attempt BEFORE INSERT OR UPDATE OR DELETE ON destination_evidence_verification_attempts
FOR EACH ROW EXECUTE FUNCTION guard_evidence_attempt();

CREATE FUNCTION ensure_evidence_attempt_ownership() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v destination_evidence_verifications; verification_key bigint;
BEGIN
    IF TG_TABLE_NAME = 'destination_evidence_verifications' THEN
        verification_key := NEW.id;
    ELSE
        verification_key := NEW.verification_id;
    END IF;
    SELECT * INTO v FROM destination_evidence_verifications WHERE id = verification_key;
    IF v.status = 'running' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_evidence_verification_attempts a WHERE a.verification_id = v.id
            AND a.status = 'running' AND a.ownership_token = v.ownership_token AND a.claim_number = v.claim_count
            AND a.claimed_at = v.claimed_at AND a.lease_expires_at = v.lease_expires_at
            AND a.executing_at IS NOT DISTINCT FROM v.executing_at) THEN
            RAISE EXCEPTION 'Verification and attempt ownership must commit together';
        END IF;
    ELSIF EXISTS (SELECT 1 FROM destination_evidence_verification_attempts WHERE verification_id = v.id AND status = 'running') THEN
        RAISE EXCEPTION 'Inactive evidence verification cannot retain an active attempt';
    END IF;
    RETURN NULL;
END;
$$;
CREATE CONSTRAINT TRIGGER require_evidence_attempt_ownership AFTER INSERT OR UPDATE ON destination_evidence_verifications
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ensure_evidence_attempt_ownership();
CREATE CONSTRAINT TRIGGER require_evidence_attempt_parent AFTER INSERT OR UPDATE ON destination_evidence_verification_attempts
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ensure_evidence_attempt_ownership();

CREATE FUNCTION guard_source_evidence() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE candidate jsonb;
BEGIN
    IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Persisted evidence provenance is immutable'; END IF;
    IF NOT EXISTS (SELECT 1 FROM destination_evidence_verifications v JOIN destination_evidence_verification_attempts a
        ON a.verification_id = v.id AND a.ownership_token = v.ownership_token
        WHERE v.id = NEW.verification_id AND v.status = 'running' AND v.ownership_token = NEW.ownership_token
            AND v.executing_at IS NOT NULL AND v.lease_expires_at > clock_timestamp()
            AND a.id = NEW.attempt_id AND a.status = 'running' AND a.executing_at IS NOT NULL) THEN
        RAISE EXCEPTION 'Evidence persistence requires active exact verifier ownership';
    END IF;
    SELECT candidates -> NEW.candidate_index INTO candidate FROM destination_research_discoveries WHERE id = NEW.discovery_id;
    IF candidate IS NULL OR (NEW.representation <> 'invalid_candidate'
        AND NEW.canonical_url IS DISTINCT FROM split_part(candidate ->> 'source_url','#',1)) THEN
        RAISE EXCEPTION 'Evidence source must match its exact immutable candidate';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_source_evidence BEFORE INSERT OR UPDATE OR DELETE ON destination_source_evidence
FOR EACH ROW EXECUTE FUNCTION guard_source_evidence();

CREATE FUNCTION guard_evidence_claim() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE scope varchar(30); window_start timestamptz; window_end timestamptz;
BEGIN
    IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Persisted evidence claims are immutable'; END IF;
    PERFORM id FROM destination_evidence_verifications WHERE id = NEW.verification_id FOR UPDATE;
    IF NOT EXISTS (SELECT 1 FROM destination_source_evidence e JOIN destination_evidence_verifications v ON v.id = e.verification_id
        WHERE e.id = NEW.source_evidence_id AND e.verification_status = 'verified'
            AND v.status = 'running' AND v.ownership_token = e.ownership_token
            AND v.executing_at IS NOT NULL AND v.lease_expires_at > clock_timestamp()) THEN
        RAISE EXCEPTION 'Evidence claim requires an owned verified source';
    END IF;
    SELECT r.research_scope,
        CASE WHEN d.phase = 'fallback' THEN r.fallback_window_started_at ELSE r.window_started_at END,
        CASE WHEN d.phase = 'fallback' THEN r.fallback_window_ended_at ELSE r.window_ended_at END
        INTO scope,window_start,window_end
        FROM destination_source_evidence e JOIN destination_research_discoveries d ON d.id = e.discovery_id
        JOIN destination_research_runs r ON r.id = d.research_run_id WHERE e.id = NEW.source_evidence_id;
    IF scope = 'recent_changes' AND (NEW.event_date IS NULL OR window_start IS NULL
        OR NEW.event_date::timestamp AT TIME ZONE 'UTC' < window_start
        OR (NEW.event_date::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC' > window_end) THEN
        RAISE EXCEPTION 'Recent evidence claim requires timing inside the exact originating window';
    END IF;
    IF (SELECT count(*) FROM destination_evidence_claims WHERE source_evidence_id = NEW.source_evidence_id) >= 3 THEN
        RAISE EXCEPTION 'Evidence claims must remain bounded';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_evidence_claim BEFORE INSERT OR UPDATE OR DELETE ON destination_evidence_claims
FOR EACH ROW EXECUTE FUNCTION guard_evidence_claim();

CREATE FUNCTION ensure_evidence_source_claims() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.verification_status = 'verified' AND NOT EXISTS (SELECT 1 FROM destination_evidence_claims WHERE source_evidence_id = NEW.id) THEN
        RAISE EXCEPTION 'Verified source must atomically persist supported claims';
    END IF;
    RETURN NULL;
END;
$$;
CREATE CONSTRAINT TRIGGER require_evidence_source_claims AFTER INSERT ON destination_source_evidence
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ensure_evidence_source_claims();

CREATE FUNCTION ensure_evidence_completion_handoff() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.status = 'completed' AND (
        EXISTS (SELECT 1 FROM destination_research_discoveries WHERE id = NEW.discovery_id AND verification_pending)
        OR NOT EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id AND status = 'awaiting_assessment')
        OR EXISTS (SELECT 1 FROM destination_evidence_verification_attempts WHERE verification_id = NEW.id AND status = 'running')) THEN
        RAISE EXCEPTION 'Evidence completion must atomically acknowledge and release into assessment waiting';
    END IF;
    RETURN NULL;
END;
$$;
CREATE CONSTRAINT TRIGGER require_evidence_completion_handoff AFTER UPDATE ON destination_evidence_verifications
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ensure_evidence_completion_handoff();

CREATE FUNCTION guard_owned_discovery_acknowledgement() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF OLD.verification_pending AND NOT NEW.verification_pending
        AND EXISTS (SELECT 1 FROM destination_evidence_verifications WHERE discovery_id = NEW.id)
        AND NOT EXISTS (SELECT 1 FROM destination_evidence_verifications WHERE discovery_id = NEW.id AND status = 'completed') THEN
        RAISE EXCEPTION 'Owned discovery acknowledgement requires completed evidence verification';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_owned_discovery_acknowledgement BEFORE UPDATE ON destination_research_discoveries
FOR EACH ROW EXECUTE FUNCTION guard_owned_discovery_acknowledgement();

ALTER TABLE destination_research_states DROP CONSTRAINT destination_research_status;
ALTER TABLE destination_research_states ADD CONSTRAINT destination_research_status CHECK (status IN
    ('pending','running','succeeded_changed','succeeded_no_change','failed','deferred','awaiting_verification','awaiting_assessment'));
ALTER TABLE destination_research_states ADD CONSTRAINT assessment_wait_releases_ownership CHECK (
    status <> 'awaiting_assessment' OR (run_token IS NULL AND lease_expires_at IS NULL AND retry_at IS NULL));
CREATE OR REPLACE FUNCTION guard_destination_research_wait() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.status = 'awaiting_verification' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_research_discoveries WHERE destination_id = NEW.destination_id) THEN
            RAISE EXCEPTION 'Verification waiting requires a persisted discovery';
        END IF;
        IF TG_OP = 'UPDATE' AND ROW(NEW.initial_researched_at, NEW.last_researched_at, NEW.next_research_at,
            NEW.last_meaningful_change_at, NEW.failure_count, NEW.consecutive_unsuccessful_cycles, NEW.failed_at)
            IS DISTINCT FROM ROW(OLD.initial_researched_at, OLD.last_researched_at, OLD.next_research_at,
            OLD.last_meaningful_change_at, OLD.failure_count, OLD.consecutive_unsuccessful_cycles, OLD.failed_at) THEN
            RAISE EXCEPTION 'Verification waiting cannot change research cadence or retry budgets';
        END IF;
    ELSIF EXISTS (SELECT 1 FROM destination_research_discoveries WHERE destination_id = NEW.destination_id AND verification_pending) THEN
        RAISE EXCEPTION 'Pending verification prevents another research state transition';
    END IF;
    IF NEW.status = 'awaiting_assessment' OR (TG_OP = 'UPDATE' AND OLD.status = 'awaiting_assessment') THEN
        IF NEW.status <> 'awaiting_assessment' OR NOT EXISTS (
            SELECT 1 FROM destination_evidence_verifications WHERE destination_id = NEW.destination_id AND status = 'completed') THEN
            RAISE EXCEPTION 'Assessment waiting requires completed evidence and cannot be bypassed';
        END IF;
        IF TG_OP = 'UPDATE' AND (NEW.status = 'awaiting_assessment' AND OLD.status NOT IN ('awaiting_verification','awaiting_assessment')
            OR ROW(NEW.initial_researched_at,NEW.last_researched_at,NEW.next_research_at,NEW.last_meaningful_change_at,
                NEW.failure_count,NEW.consecutive_unsuccessful_cycles,NEW.failed_at,NEW.failure_code,NEW.fallback_status)
            IS DISTINCT FROM ROW(OLD.initial_researched_at,OLD.last_researched_at,OLD.next_research_at,OLD.last_meaningful_change_at,
                OLD.failure_count,OLD.consecutive_unsuccessful_cycles,OLD.failed_at,OLD.failure_code,OLD.fallback_status)) THEN
            RAISE EXCEPTION 'Assessment waiting cannot change research cadence or retry budgets';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE OR REPLACE FUNCTION guard_destination_research_claim_during_verification() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    PERFORM id FROM destination_research_states WHERE destination_id = NEW.destination_id FOR UPDATE;
    IF EXISTS (SELECT 1 FROM destination_research_discoveries WHERE destination_id = NEW.destination_id AND verification_pending)
        OR EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id AND status IN ('awaiting_verification','awaiting_assessment')) THEN
        RAISE EXCEPTION 'Verification waiting prevents a new source-discovery run';
    END IF;
    RETURN NEW;
END;
$$;
SQL);
    }

    public function down(): void
    {
        throw new LogicException('Forward-only migration: preserve evidence and verification audit history.');
    }
};
