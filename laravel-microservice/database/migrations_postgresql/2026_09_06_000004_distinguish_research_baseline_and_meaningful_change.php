<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        // Existing runs really requested bounded windows; preserve those historical facts.
        DB::statement("ALTER TABLE destination_research_runs ADD COLUMN research_scope varchar(20) NOT NULL DEFAULT 'recent_changes'");
        // Every new claim must explicitly choose its scope.
        DB::statement('ALTER TABLE destination_research_runs ALTER COLUMN research_scope DROP DEFAULT');
        DB::statement('ALTER TABLE destination_research_runs ALTER COLUMN window_started_at DROP NOT NULL');
        DB::statement("ALTER TABLE destination_research_runs ADD CONSTRAINT destination_research_run_scope CHECK (
            (research_scope = 'baseline' AND window_started_at IS NULL AND fallback_started_at IS NULL)
            OR (research_scope = 'recent_changes' AND window_started_at IS NOT NULL AND window_started_at < window_ended_at))");
        DB::statement('ALTER TABLE destination_research_runs DROP CONSTRAINT destination_research_run_result');
        DB::statement("ALTER TABLE destination_research_runs ADD CONSTRAINT destination_research_run_result CHECK (
            (primary_usable_evidence_count IS NULL OR primary_usable_evidence_count >= 0)
            AND (usable_evidence_count IS NULL OR usable_evidence_count >= 0)
            AND (meaningful_change_detected IS NOT TRUE OR (usable_evidence_count IS NOT NULL AND usable_evidence_count > 0))
            AND ((status = 'running' AND completed_at IS NULL) OR (status <> 'running' AND completed_at IS NOT NULL))
            AND (status NOT IN ('succeeded_changed', 'succeeded_no_change') OR
                (usable_evidence_count IS NOT NULL AND meaningful_change_detected IS NOT NULL AND primary_usable_evidence_count IS NOT NULL))
            AND (status <> 'succeeded_changed' OR (usable_evidence_count > 0 AND meaningful_change_detected))
            AND (status <> 'succeeded_no_change' OR NOT meaningful_change_detected)
            AND (status NOT IN ('failed', 'deferred', 'expired') OR (usable_evidence_count IS NULL AND meaningful_change_detected IS NULL))
            AND ((fallback_started_at IS NULL AND fallback_window_started_at IS NULL AND fallback_window_ended_at IS NULL)
                OR (fallback_started_at IS NOT NULL AND fallback_window_started_at IS NOT NULL AND fallback_window_ended_at IS NOT NULL
                    AND primary_usable_evidence_count IS NOT NULL AND primary_usable_evidence_count = 0 AND primary_provider IS NOT NULL
                    AND fallback_window_started_at < window_started_at AND fallback_window_ended_at = window_ended_at))
            AND (completed_at IS NULL OR completed_at >= started_at))");
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_destination_research_run_history() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Research run history cannot be deleted';
    END IF;
    IF OLD.status <> 'running' THEN
        RAISE EXCEPTION 'Completed research run history is immutable';
    END IF;
    IF ROW(NEW.destination_id, NEW.run_token, NEW.research_mode, NEW.research_scope, NEW.window_started_at, NEW.window_ended_at, NEW.started_at, NEW.created_at)
        IS DISTINCT FROM ROW(OLD.destination_id, OLD.run_token, OLD.research_mode, OLD.research_scope, OLD.window_started_at, OLD.window_ended_at, OLD.started_at, OLD.created_at) THEN
        RAISE EXCEPTION 'Research claim identity, scope and requested window are immutable';
    END IF;
    IF OLD.executing_at IS NOT NULL AND NEW.executing_at IS DISTINCT FROM OLD.executing_at THEN
        RAISE EXCEPTION 'Execution start is immutable';
    END IF;
    IF OLD.fallback_started_at IS NOT NULL AND ROW(NEW.fallback_started_at, NEW.fallback_window_started_at, NEW.fallback_window_ended_at, NEW.primary_usable_evidence_count, NEW.primary_provider)
        IS DISTINCT FROM ROW(OLD.fallback_started_at, OLD.fallback_window_started_at, OLD.fallback_window_ended_at, OLD.primary_usable_evidence_count, OLD.primary_provider) THEN
        RAISE EXCEPTION 'Fallback request and primary result are immutable';
    END IF;
    RETURN NEW;
END;
$$;
SQL);
    }

    public function down(): void
    {
        throw new LogicException('Forward-only migration: preserve research audit history.');
    }
};
