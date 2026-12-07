<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::statement('LOCK TABLE destination_research_states, destination_research_runs, destination_research_discoveries IN EXCLUSIVE MODE');
        DB::statement('ALTER TABLE destination_research_runs
            ADD COLUMN superseded_by_discovery_id bigint REFERENCES destination_research_discoveries(id) ON DELETE RESTRICT,
            ADD COLUMN superseded_from_status varchar(30),
            ADD COLUMN superseded_at timestamptz');
        DB::statement('ALTER TABLE destination_research_runs DROP CONSTRAINT destination_research_run_status');
        DB::statement("ALTER TABLE destination_research_runs ADD CONSTRAINT destination_research_run_status CHECK (status IN
            ('running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred', 'expired', 'awaiting_verification', 'superseded'))");
        DB::statement("ALTER TABLE destination_research_runs ADD CONSTRAINT destination_research_run_supersession CHECK (
            (status = 'superseded' AND superseded_by_discovery_id IS NOT NULL AND superseded_from_status IS NOT NULL
                AND superseded_from_status IN ('running', 'awaiting_verification') AND superseded_at IS NOT NULL
                AND completed_at IS NOT NULL AND superseded_at >= completed_at
                AND usable_evidence_count IS NULL AND meaningful_change_detected IS NULL AND evidence_references IS NULL
                AND failure_code IS NULL AND failure_message IS NULL)
            OR (status <> 'superseded' AND superseded_by_discovery_id IS NULL AND superseded_from_status IS NULL AND superseded_at IS NULL))");

        // Only the discovery's exact owner can finish source execution as waiting.
        // Deferred/failed/other terminal source rows retain their historical outcome.
        DB::statement("UPDATE destination_research_runs r SET status = 'awaiting_verification',
            completed_at = GREATEST(CURRENT_TIMESTAMP, r.started_at), updated_at = CURRENT_TIMESTAMP
            FROM destination_research_discoveries d
            WHERE d.research_run_id = r.id AND d.destination_id = r.destination_id
                AND d.verification_pending AND r.status = 'running'");

        DB::unprepared(<<<'SQL'
DO $reconciliation$
DECLARE original_history_guard text;
BEGIN
    SELECT pg_get_functiondef('guard_destination_research_run_history()'::regprocedure) INTO original_history_guard;
    -- 000006 may already have made the false waiting label terminal. Permit only
    -- this fully described correction while all three tables are write-locked.
    -- Preserve claim/provenance fields and any pre-existing completion timestamp.
    EXECUTE $replacement$
CREATE OR REPLACE FUNCTION guard_destination_research_run_history() RETURNS trigger LANGUAGE plpgsql AS $repair$
BEGIN
    IF TG_OP <> 'UPDATE' THEN
        RAISE EXCEPTION 'Only the explicit legacy origin correction is permitted';
    END IF;
    IF OLD.status NOT IN ('running', 'awaiting_verification') OR NEW.status <> 'superseded'
        OR NEW.superseded_from_status IS DISTINCT FROM OLD.status
        OR OLD.superseded_by_discovery_id IS NOT NULL OR OLD.superseded_from_status IS NOT NULL OR OLD.superseded_at IS NOT NULL
        OR NEW.superseded_by_discovery_id IS NULL OR NEW.superseded_at IS NULL
        OR (OLD.completed_at IS NOT NULL AND NEW.completed_at IS DISTINCT FROM OLD.completed_at)
        OR (to_jsonb(NEW) - ARRAY['status', 'completed_at', 'updated_at', 'superseded_by_discovery_id', 'superseded_from_status', 'superseded_at'])
            IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['status', 'completed_at', 'updated_at', 'superseded_by_discovery_id', 'superseded_from_status', 'superseded_at'])
        OR NOT EXISTS (SELECT 1 FROM destination_research_discoveries d
            WHERE d.id = NEW.superseded_by_discovery_id AND d.destination_id = OLD.destination_id
                AND d.research_run_id <> OLD.id AND d.verification_pending)
        OR (OLD.status = 'awaiting_verification' AND EXISTS (
            SELECT 1 FROM destination_research_discoveries WHERE research_run_id = OLD.id)) THEN
        RAISE EXCEPTION 'Legacy origin correction must preserve audit and reference the actual pending discovery';
    END IF;
    RETURN NEW;
END;
$repair$;
$replacement$;

    UPDATE destination_research_runs r SET status = 'superseded',
        superseded_by_discovery_id = d.id, superseded_from_status = r.status,
        superseded_at = GREATEST(CURRENT_TIMESTAMP, COALESCE(r.completed_at, r.started_at)),
        completed_at = COALESCE(r.completed_at, GREATEST(CURRENT_TIMESTAMP, r.started_at)),
        updated_at = CURRENT_TIMESTAMP
    FROM destination_research_discoveries d
    WHERE d.destination_id = r.destination_id AND d.verification_pending AND d.research_run_id <> r.id
        AND (r.status = 'running' OR (r.status = 'awaiting_verification'
            AND NOT EXISTS (SELECT 1 FROM destination_research_discoveries own WHERE own.research_run_id = r.id)));

    -- Restore the exact original guard before releasing the migration transaction.
    -- No permanent exception to terminal audit immutability is installed.
    EXECUTE original_history_guard;
END;
$reconciliation$;
SQL);

        DB::statement("UPDATE destination_research_states s SET status = 'awaiting_verification',
            run_token = NULL, lease_expires_at = NULL, retry_at = NULL,
            failure_code = CASE WHEN failure_code = 'verification_pending' THEN NULL ELSE failure_code END,
            updated_at = CURRENT_TIMESTAMP
            WHERE EXISTS (SELECT 1 FROM destination_research_discoveries d
                WHERE d.destination_id = s.destination_id AND d.verification_pending)");

        DB::unprepared(<<<'SQL'
CREATE FUNCTION guard_destination_research_run_origin() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.status = 'awaiting_verification' AND NOT EXISTS (
        SELECT 1 FROM destination_research_discoveries d
        WHERE d.research_run_id = NEW.id AND d.destination_id = NEW.destination_id AND d.verification_pending) THEN
        RAISE EXCEPTION 'Awaiting verification requires a pending discovery owned by that exact research run';
    END IF;
    IF NEW.status = 'superseded' THEN
        IF TG_OP <> 'UPDATE' THEN
            RAISE EXCEPTION 'Supersession must reconcile an existing active run';
        END IF;
        IF OLD.status <> 'running' OR NEW.superseded_from_status IS DISTINCT FROM OLD.status
            OR NOT EXISTS (SELECT 1 FROM destination_research_discoveries d
                WHERE d.id = NEW.superseded_by_discovery_id AND d.destination_id = NEW.destination_id
                    AND d.research_run_id <> NEW.id AND d.verification_pending) THEN
            RAISE EXCEPTION 'Supersession requires another originating run pending for the same destination';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_destination_research_run_origin BEFORE INSERT OR UPDATE ON destination_research_runs
FOR EACH ROW EXECUTE FUNCTION guard_destination_research_run_origin();

DO $$
BEGIN
    -- A legitimate terminal handoff can retain an acknowledged batch. It must
    -- always own that immutable batch; another run's batch is never sufficient.
    IF EXISTS (SELECT 1 FROM destination_research_runs r WHERE r.status = 'awaiting_verification'
        AND NOT EXISTS (SELECT 1 FROM destination_research_discoveries d
            WHERE d.research_run_id = r.id AND d.destination_id = r.destination_id)) THEN
        RAISE EXCEPTION 'Cannot reconcile an awaiting run without an authoritative originating discovery';
    END IF;
END;
$$;
SQL);
    }

    public function down(): void
    {
        throw new LogicException('Forward-only migration: preserve exact discovery origins and reconciliation history.');
    }
};
