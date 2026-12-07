<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        // Same order as ownership transitions. Keep legacy reconciliation and new
        // guards atomic with respect to existing source-discovery workers.
        DB::statement('LOCK TABLE destination_research_states, destination_research_runs, destination_research_discoveries IN SHARE ROW EXCLUSIVE MODE');
        DB::statement('ALTER TABLE destination_research_states DROP CONSTRAINT destination_research_status');
        DB::statement("ALTER TABLE destination_research_states ADD CONSTRAINT destination_research_status CHECK (status IN
            ('pending', 'running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred', 'awaiting_verification'))");
        DB::statement('ALTER TABLE destination_research_runs DROP CONSTRAINT destination_research_run_status');
        DB::statement("ALTER TABLE destination_research_runs ADD CONSTRAINT destination_research_run_status CHECK (status IN
            ('running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred', 'expired', 'awaiting_verification'))");
        DB::statement("ALTER TABLE destination_research_runs ADD CONSTRAINT destination_research_run_handoff CHECK (
            status <> 'awaiting_verification' OR (usable_evidence_count IS NULL AND meaningful_change_detected IS NULL
                AND evidence_references IS NULL AND failure_code IS NULL AND failure_message IS NULL))");

        // Preserve every discovery byte and all terminal audit records. An active
        // worker waiting on retained output can finish without being marked crashed.
        DB::statement("UPDATE destination_research_runs r SET status = 'awaiting_verification',
            completed_at = GREATEST(CURRENT_TIMESTAMP, r.started_at), updated_at = CURRENT_TIMESTAMP
            WHERE r.status = 'running' AND EXISTS (SELECT 1 FROM destination_research_discoveries d
                WHERE d.destination_id = r.destination_id AND d.verification_pending)");
        DB::statement("UPDATE destination_research_states s SET status = 'awaiting_verification',
            run_token = NULL, lease_expires_at = NULL, retry_at = NULL,
            failure_code = CASE WHEN failure_code = 'verification_pending' THEN NULL ELSE failure_code END,
            updated_at = CURRENT_TIMESTAMP
            WHERE EXISTS (SELECT 1 FROM destination_research_discoveries d
                WHERE d.destination_id = s.destination_id AND d.verification_pending)");
        DB::statement("ALTER TABLE destination_research_states ADD CONSTRAINT destination_research_wait_releases_ownership CHECK (
            status <> 'awaiting_verification' OR (run_token IS NULL AND lease_expires_at IS NULL AND retry_at IS NULL))");

        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_destination_research_discovery() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_research_runs WHERE id = NEW.research_run_id AND destination_id = NEW.destination_id) THEN
            RAISE EXCEPTION 'Research discovery must match its run destination';
        END IF;
        IF NOT NEW.verification_pending OR NOT EXISTS (
            SELECT 1 FROM destination_research_states s JOIN destination_research_runs r ON r.run_token = s.run_token
            WHERE s.destination_id = NEW.destination_id AND r.id = NEW.research_run_id
                AND s.status = 'running' AND r.status = 'running' AND r.executing_at IS NOT NULL
                AND s.lease_expires_at > clock_timestamp()
                AND ((NEW.phase = 'primary' AND r.fallback_started_at IS NULL)
                    OR (NEW.phase = 'fallback' AND r.fallback_started_at IS NOT NULL))) THEN
            RAISE EXCEPTION 'Research discovery requires active execution ownership';
        END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Research discovery provenance cannot be deleted';
    END IF;
    IF ROW(NEW.research_run_id, NEW.destination_id, NEW.provider, NEW.phase, NEW.discovered_at, NEW.candidate_count, NEW.candidates, NEW.provider_metadata, NEW.created_at)
        IS DISTINCT FROM ROW(OLD.research_run_id, OLD.destination_id, OLD.provider, OLD.phase, OLD.discovered_at, OLD.candidate_count, OLD.candidates, OLD.provider_metadata, OLD.created_at) THEN
        RAISE EXCEPTION 'Research discovery provenance is immutable';
    END IF;
    IF NOT OLD.verification_pending THEN
        RAISE EXCEPTION 'Research discovery acknowledgement is final';
    END IF;
    IF NOT NEW.verification_pending AND (NOT EXISTS (
        SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id AND status = 'awaiting_verification')
        OR EXISTS (SELECT 1 FROM destination_research_runs WHERE id = NEW.research_run_id AND status = 'running')) THEN
        RAISE EXCEPTION 'Research discovery must be handed off before acknowledgement';
    END IF;
    RETURN NEW;
END;
$$;

CREATE FUNCTION ensure_destination_discovery_handoff() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM destination_research_runs WHERE id = NEW.research_run_id AND status = 'awaiting_verification')
        OR NOT EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id AND status = 'awaiting_verification') THEN
        RAISE EXCEPTION 'Research discovery must atomically release execution into verification waiting';
    END IF;
    RETURN NULL;
END;
$$;
CREATE CONSTRAINT TRIGGER require_destination_discovery_handoff AFTER INSERT ON destination_research_discoveries
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ensure_destination_discovery_handoff();

CREATE FUNCTION guard_destination_research_wait() RETURNS trigger LANGUAGE plpgsql AS $$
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
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_destination_research_wait BEFORE INSERT OR UPDATE ON destination_research_states
FOR EACH ROW EXECUTE FUNCTION guard_destination_research_wait();

CREATE FUNCTION guard_destination_research_claim_during_verification() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    PERFORM id FROM destination_research_states WHERE destination_id = NEW.destination_id FOR UPDATE;
    IF EXISTS (SELECT 1 FROM destination_research_discoveries WHERE destination_id = NEW.destination_id AND verification_pending)
        OR EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id AND status = 'awaiting_verification') THEN
        RAISE EXCEPTION 'Verification waiting prevents a new source-discovery run';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_destination_research_claim_during_verification BEFORE INSERT ON destination_research_runs
FOR EACH ROW EXECUTE FUNCTION guard_destination_research_claim_during_verification();
SQL);
    }

    public function down(): void
    {
        throw new LogicException('Forward-only migration: preserve research handoff and audit history.');
    }
};
