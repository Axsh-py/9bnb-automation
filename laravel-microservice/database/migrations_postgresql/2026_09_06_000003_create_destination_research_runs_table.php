<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        Schema::table('destination_research_states', function (Blueprint $table) {
            $table->unsignedInteger('consecutive_unsuccessful_cycles')->default(0);
            $table->index(['status', 'lease_expires_at'], 'destination_research_lease_idx');
        });
        DB::statement('ALTER TABLE destination_research_states ADD CONSTRAINT destination_research_attempts_nonnegative CHECK (consecutive_unsuccessful_cycles >= 0)');
        DB::statement('CREATE UNIQUE INDEX destination_research_active_token_idx ON destination_research_states (run_token) WHERE run_token IS NOT NULL');
        Schema::create('destination_research_runs', function (Blueprint $table) {
            $table->id();
            $table->foreignId('destination_id')->constrained()->restrictOnDelete();
            $table->uuid('run_token')->unique();
            $table->string('status', 30)->default('running');
            $table->string('research_mode', 20);
            $table->timestampTz('window_started_at');
            $table->timestampTz('window_ended_at');
            $table->timestampTz('started_at');
            $table->timestampTz('executing_at')->nullable();
            $table->timestampTz('completed_at')->nullable();
            $table->integer('primary_usable_evidence_count')->nullable();
            $table->string('primary_provider', 100)->nullable();
            $table->timestampTz('fallback_started_at')->nullable();
            $table->timestampTz('fallback_window_started_at')->nullable();
            $table->timestampTz('fallback_window_ended_at')->nullable();
            $table->string('fallback_provider', 100)->nullable();
            $table->integer('usable_evidence_count')->nullable();
            $table->boolean('meaningful_change_detected')->nullable();
            $table->jsonb('evidence_references')->nullable();
            $table->string('failure_code', 64)->nullable();
            $table->string('failure_message', 255)->nullable();
            $table->timestampsTz();
            $table->index(['destination_id', 'started_at']);
            $table->index(['status', 'started_at']);
        });
        DB::statement("CREATE UNIQUE INDEX destination_research_one_running_idx ON destination_research_runs (destination_id) WHERE status = 'running'");
        DB::statement("ALTER TABLE destination_research_runs ADD CONSTRAINT destination_research_run_status CHECK (status IN ('running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred', 'expired'))");
        DB::statement("ALTER TABLE destination_research_runs ADD CONSTRAINT destination_research_run_mode CHECK (research_mode IN ('initial', 'recurring', 'retry', 'recovery'))");
        DB::statement("ALTER TABLE destination_research_runs ADD CONSTRAINT destination_research_run_result CHECK (
            (primary_usable_evidence_count IS NULL OR primary_usable_evidence_count >= 0)
            AND (usable_evidence_count IS NULL OR usable_evidence_count >= 0)
            AND ((status = 'running' AND completed_at IS NULL) OR (status <> 'running' AND completed_at IS NOT NULL))
            AND (status NOT IN ('succeeded_changed', 'succeeded_no_change') OR
                (usable_evidence_count IS NOT NULL AND meaningful_change_detected IS NOT NULL AND primary_usable_evidence_count IS NOT NULL))
            AND (status <> 'succeeded_changed' OR (usable_evidence_count > 0 AND meaningful_change_detected))
            AND (status <> 'succeeded_no_change' OR (usable_evidence_count = 0 AND NOT meaningful_change_detected))
            AND (status NOT IN ('failed', 'deferred', 'expired') OR (usable_evidence_count IS NULL AND meaningful_change_detected IS NULL))
            AND ((fallback_started_at IS NULL AND fallback_window_started_at IS NULL AND fallback_window_ended_at IS NULL)
                OR (fallback_started_at IS NOT NULL AND fallback_window_started_at IS NOT NULL AND fallback_window_ended_at IS NOT NULL
                    AND primary_usable_evidence_count IS NOT NULL AND primary_usable_evidence_count = 0 AND primary_provider IS NOT NULL
                    AND fallback_window_started_at < window_started_at AND fallback_window_ended_at = window_ended_at))
            AND window_started_at < window_ended_at
            AND (completed_at IS NULL OR completed_at >= started_at))");
        DB::unprepared(<<<'SQL'
CREATE FUNCTION guard_destination_research_run_history() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Research run history cannot be deleted';
    END IF;
    IF OLD.status <> 'running' THEN
        RAISE EXCEPTION 'Completed research run history is immutable';
    END IF;
    IF ROW(NEW.destination_id, NEW.run_token, NEW.research_mode, NEW.window_started_at, NEW.window_ended_at, NEW.started_at, NEW.created_at)
        IS DISTINCT FROM ROW(OLD.destination_id, OLD.run_token, OLD.research_mode, OLD.window_started_at, OLD.window_ended_at, OLD.started_at, OLD.created_at) THEN
        RAISE EXCEPTION 'Research claim identity and requested window are immutable';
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
CREATE TRIGGER protect_destination_research_run_history BEFORE UPDATE OR DELETE ON destination_research_runs
FOR EACH ROW EXECUTE FUNCTION guard_destination_research_run_history();
SQL);
    }

    public function down(): void
    {
        throw new LogicException('Forward-only migration: preserve research audit history.');
    }
};
