<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    /**
     * Three consecutive failures about the current source still exhaust a verification (the verifier records
     * such a source as unavailable after two). Provider, configuration and infrastructure failures no longer do:
     * they defer with a capped backoff, bounded by twelve consecutive attempts of any kind.
     * The whole guard is defined here in full; nothing is spliced from an earlier definition.
     */
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_evidence_verification() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    d destination_research_discoveries;
    expected_context jsonb;
    consecutive_failures integer;
    source_failures integer;
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Evidence verification audit cannot be deleted';
    END IF;

    SELECT * INTO d
    FROM destination_research_discoveries
    WHERE id = NEW.discovery_id;

    IF TG_OP = 'INSERT' THEN
        SELECT jsonb_build_object(
            'name', name,
            'city', city,
            'region', region,
            'country', country,
            'country_code', country_code
        )
        INTO expected_context
        FROM destinations
        WHERE id = NEW.destination_id;

        IF NEW.status <> 'pending'
            OR NEW.claim_count <> 0
            OR NEW.failure_count <> 0
            OR NEW.geography_context IS DISTINCT FROM expected_context
            OR NOT d.verification_pending
            OR NOT EXISTS (
                SELECT 1
                FROM destination_research_states
                WHERE destination_id = NEW.destination_id
                  AND status = 'awaiting_verification'
            )
        THEN
            RAISE EXCEPTION 'Evidence verification requires the exact pending discovery context';
        END IF;

        RETURN NEW;
    END IF;

    IF OLD.status IN ('completed', 'exhausted') THEN
        RAISE EXCEPTION 'Terminal evidence verification is immutable';
    END IF;

    IF ROW(
        NEW.discovery_id,
        NEW.destination_id,
        NEW.research_run_id,
        NEW.geography_context,
        NEW.created_at
    ) IS DISTINCT FROM ROW(
        OLD.discovery_id,
        OLD.destination_id,
        OLD.research_run_id,
        OLD.geography_context,
        OLD.created_at
    ) THEN
        RAISE EXCEPTION 'Evidence verification origin is immutable';
    END IF;

    IF NEW.failure_count < OLD.failure_count
        OR NEW.failure_count > OLD.failure_count + 1
        OR NEW.claim_count < OLD.claim_count
        OR NEW.claim_count > OLD.claim_count + 1
    THEN
        RAISE EXCEPTION 'Evidence verification accounting must be monotonic';
    END IF;

    IF NEW.status = 'running' AND OLD.status <> 'running' THEN
        /*
         * Each candidate may survive at most two consecutive source failures, or eleven consecutive failures
         * of any kind, before the next one exhausts the cycle. The bounded lifetime claim ceiling is therefore
         * twelve claims per candidate.
         */
        IF OLD.status NOT IN ('pending', 'retry_wait')
            OR NOT d.verification_pending
            OR NEW.claim_count <> OLD.claim_count + 1
            OR NEW.claim_count > GREATEST(1, d.candidate_count) * 12
            OR NEW.executing_at IS NOT NULL
        THEN
            RAISE EXCEPTION 'Invalid evidence verification claim';
        END IF;

    ELSIF OLD.status = 'running' AND NEW.status = 'running' THEN
        IF ROW(
            NEW.ownership_token,
            NEW.claimed_at,
            NEW.lease_expires_at,
            NEW.claim_count
        ) IS DISTINCT FROM ROW(
            OLD.ownership_token,
            OLD.claimed_at,
            OLD.lease_expires_at,
            OLD.claim_count
        )
            OR OLD.executing_at IS NOT NULL
            OR NEW.executing_at IS NULL
            OR OLD.lease_expires_at <= clock_timestamp()
        THEN
            RAISE EXCEPTION 'Evidence verifier ownership cannot be replaced or restarted';
        END IF;

    ELSIF NEW.status = 'completed' THEN
        IF OLD.status <> 'running'
            OR OLD.executing_at IS NULL
            OR OLD.lease_expires_at <= clock_timestamp()
            OR NEW.verified_source_count <> (
                SELECT count(*)
                FROM destination_source_evidence
                WHERE verification_id = NEW.id
                  AND verification_status = 'verified'
            )
            OR NEW.rejected_source_count <> (
                SELECT count(*)
                FROM destination_source_evidence
                WHERE verification_id = NEW.id
                  AND verification_status = 'rejected'
            )
            OR NEW.verified_source_count + NEW.rejected_source_count <> d.candidate_count
            OR NEW.verified_claim_count <> (
                SELECT count(*)
                FROM destination_evidence_claims
                WHERE verification_id = NEW.id
            )
        THEN
            RAISE EXCEPTION 'Evidence completion requires owned complete candidate results';
        END IF;

    ELSIF OLD.status = 'running' AND NEW.status IN ('pending', 'retry_wait', 'exhausted') THEN
        -- Only failures about the current source count towards its exhaustion. Provider, configuration and
        -- infrastructure failures defer the work, bounded by twelve consecutive attempts of any kind.
        SELECT count(*), count(*) FILTER (WHERE a.error_code IN ('source_fetch_unavailable', 'provider_missing_provenance',
            'provider_malformed_response', 'provider_unsafe_response', 'provider_response_too_large', 'provider_invalid_response'))
        INTO consecutive_failures, source_failures
        FROM destination_evidence_verification_attempts a
        WHERE a.verification_id = NEW.id
          AND a.id > COALESCE((
              SELECT max(a2.id)
              FROM destination_evidence_verification_attempts a2
              WHERE a2.verification_id = NEW.id
                AND a2.status = 'completed'
          ), 0)
          AND a.status <> 'completed';

        IF NEW.status = 'pending' THEN
            IF NOT EXISTS (
                SELECT 1
                FROM destination_evidence_verification_attempts a
                WHERE a.verification_id = NEW.id
                  AND a.ownership_token = OLD.ownership_token
                  AND a.status = 'completed'
            ) THEN
                RAISE EXCEPTION 'Pending evidence verification requires a completed checkpoint';
            END IF;

        ELSIF NEW.status = 'retry_wait' THEN
            IF source_failures >= 3 OR consecutive_failures >= 12 THEN
                RAISE EXCEPTION 'Three consecutive source failures or twelve consecutive failures must exhaust verification';
            END IF;

        ELSIF NEW.status = 'exhausted' THEN
            IF source_failures < 3 AND consecutive_failures < 12 THEN
                RAISE EXCEPTION 'Evidence verification exhaustion requires three consecutive source failures or twelve consecutive failures';
            END IF;
        END IF;

    ELSE
        RAISE EXCEPTION 'Invalid evidence verification transition';
    END IF;

    RETURN NEW;
END;
$$;
SQL);
    }

    public function down(): void
    {
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_evidence_verification() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    d destination_research_discoveries;
    expected_context jsonb;
    consecutive_failures integer;
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Evidence verification audit cannot be deleted';
    END IF;

    SELECT * INTO d
    FROM destination_research_discoveries
    WHERE id = NEW.discovery_id;

    IF TG_OP = 'INSERT' THEN
        SELECT jsonb_build_object(
            'name', name,
            'city', city,
            'region', region,
            'country', country,
            'country_code', country_code
        )
        INTO expected_context
        FROM destinations
        WHERE id = NEW.destination_id;

        IF NEW.status <> 'pending'
            OR NEW.claim_count <> 0
            OR NEW.failure_count <> 0
            OR NEW.geography_context IS DISTINCT FROM expected_context
            OR NOT d.verification_pending
            OR NOT EXISTS (
                SELECT 1
                FROM destination_research_states
                WHERE destination_id = NEW.destination_id
                  AND status = 'awaiting_verification'
            )
        THEN
            RAISE EXCEPTION 'Evidence verification requires the exact pending discovery context';
        END IF;

        RETURN NEW;
    END IF;

    IF OLD.status IN ('completed', 'exhausted') THEN
        RAISE EXCEPTION 'Terminal evidence verification is immutable';
    END IF;

    IF ROW(
        NEW.discovery_id,
        NEW.destination_id,
        NEW.research_run_id,
        NEW.geography_context,
        NEW.created_at
    ) IS DISTINCT FROM ROW(
        OLD.discovery_id,
        OLD.destination_id,
        OLD.research_run_id,
        OLD.geography_context,
        OLD.created_at
    ) THEN
        RAISE EXCEPTION 'Evidence verification origin is immutable';
    END IF;

    IF NEW.failure_count < OLD.failure_count
        OR NEW.failure_count > OLD.failure_count + 1
        OR NEW.claim_count < OLD.claim_count
        OR NEW.claim_count > OLD.claim_count + 1
    THEN
        RAISE EXCEPTION 'Evidence verification accounting must be monotonic';
    END IF;

    IF NEW.status = 'running' AND OLD.status <> 'running' THEN
        /*
         * Each candidate may survive at most two consecutive temporary
         * failures before the third consecutive failure exhausts the cycle.
         * Therefore the bounded lifetime claim ceiling is 3 claims per
         * candidate rather than candidate_count + 3 total.
         */
        IF OLD.status NOT IN ('pending', 'retry_wait')
            OR NOT d.verification_pending
            OR NEW.claim_count <> OLD.claim_count + 1
            OR NEW.claim_count > GREATEST(1, d.candidate_count) * 3
            OR NEW.executing_at IS NOT NULL
        THEN
            RAISE EXCEPTION 'Invalid evidence verification claim';
        END IF;

    ELSIF OLD.status = 'running' AND NEW.status = 'running' THEN
        IF ROW(
            NEW.ownership_token,
            NEW.claimed_at,
            NEW.lease_expires_at,
            NEW.claim_count
        ) IS DISTINCT FROM ROW(
            OLD.ownership_token,
            OLD.claimed_at,
            OLD.lease_expires_at,
            OLD.claim_count
        )
            OR OLD.executing_at IS NOT NULL
            OR NEW.executing_at IS NULL
            OR OLD.lease_expires_at <= clock_timestamp()
        THEN
            RAISE EXCEPTION 'Evidence verifier ownership cannot be replaced or restarted';
        END IF;

    ELSIF NEW.status = 'completed' THEN
        IF OLD.status <> 'running'
            OR OLD.executing_at IS NULL
            OR OLD.lease_expires_at <= clock_timestamp()
            OR NEW.verified_source_count <> (
                SELECT count(*)
                FROM destination_source_evidence
                WHERE verification_id = NEW.id
                  AND verification_status = 'verified'
            )
            OR NEW.rejected_source_count <> (
                SELECT count(*)
                FROM destination_source_evidence
                WHERE verification_id = NEW.id
                  AND verification_status = 'rejected'
            )
            OR NEW.verified_source_count + NEW.rejected_source_count <> d.candidate_count
            OR NEW.verified_claim_count <> (
                SELECT count(*)
                FROM destination_evidence_claims
                WHERE verification_id = NEW.id
            )
        THEN
            RAISE EXCEPTION 'Evidence completion requires owned complete candidate results';
        END IF;

    ELSIF OLD.status = 'running' AND NEW.status IN ('pending', 'retry_wait', 'exhausted') THEN
        SELECT count(*)
        INTO consecutive_failures
        FROM destination_evidence_verification_attempts a
        WHERE a.verification_id = NEW.id
          AND a.id > COALESCE((
              SELECT max(a2.id)
              FROM destination_evidence_verification_attempts a2
              WHERE a2.verification_id = NEW.id
                AND a2.status = 'completed'
          ), 0)
          AND a.status <> 'completed';

        IF NEW.status = 'pending' THEN
            IF NOT EXISTS (
                SELECT 1
                FROM destination_evidence_verification_attempts a
                WHERE a.verification_id = NEW.id
                  AND a.ownership_token = OLD.ownership_token
                  AND a.status = 'completed'
            ) THEN
                RAISE EXCEPTION 'Pending evidence verification requires a completed checkpoint';
            END IF;

        ELSIF NEW.status = 'retry_wait' THEN
            IF consecutive_failures >= 3 THEN
                RAISE EXCEPTION 'Three consecutive evidence failures must exhaust verification';
            END IF;

        ELSIF NEW.status = 'exhausted' THEN
            IF consecutive_failures < 3 THEN
                RAISE EXCEPTION 'Evidence verification exhaustion requires three consecutive failures';
            END IF;
        END IF;

    ELSE
        RAISE EXCEPTION 'Invalid evidence verification transition';
    END IF;

    RETURN NEW;
END;
$$;
SQL);
    }
};
