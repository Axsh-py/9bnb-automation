<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::statement('LOCK TABLE destination_research_states, destination_research_runs, destination_research_discoveries IN EXCLUSIVE MODE');
        // Preserve the installed guards verbatim after these exact authorization branches.
        $this->prepend('guard_destination_research_wait', <<<'SQL'
    IF TG_OP = 'UPDATE' AND OLD.status = 'awaiting_assessment' AND NEW.status = 'awaiting_fallback' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_research_fallbacks f
            JOIN destination_evidence_assessments a ON a.id = f.primary_assessment_id
            WHERE f.id = NEW.fallback_execution_id AND f.destination_id = OLD.destination_id
                AND f.status = 'pending' AND a.verification_id = OLD.assessment_verification_id)
            OR OLD.fallback_execution_id IS NOT NULL OR NEW.assessment_verification_id IS NOT NULL
            OR NEW.fallback_status <> 'eligible'
            OR (to_jsonb(NEW) - ARRAY['status','assessment_verification_id','fallback_execution_id','fallback_status','updated_at'])
                IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['status','assessment_verification_id','fallback_execution_id','fallback_status','updated_at']) THEN
            RAISE EXCEPTION 'Fallback waiting requires the exact newly authorized primary assessment';
        END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' AND OLD.status = 'awaiting_assessment' AND NEW.status IN ('succeeded_changed','succeeded_no_change') THEN
        IF NOT EXISTS (SELECT 1 FROM destination_research_finalizations f
            WHERE f.destination_id = OLD.destination_id AND f.verification_id = OLD.assessment_verification_id
                AND f.fallback_execution_id IS NOT DISTINCT FROM OLD.fallback_execution_id
                AND f.status = NEW.status AND f.completed_at = NEW.last_researched_at
                AND f.initial_researched_at = NEW.initial_researched_at AND f.next_research_at = NEW.next_research_at
                AND f.last_meaningful_change_at IS NOT DISTINCT FROM NEW.last_meaningful_change_at)
            OR NEW.assessment_verification_id IS NOT NULL OR NEW.fallback_execution_id IS NOT NULL
            OR NEW.failure_count <> 0 OR NEW.consecutive_unsuccessful_cycles <> 0 OR NEW.failed_at IS NOT NULL
            OR NEW.failure_code IS NOT NULL OR NEW.retry_at IS NOT NULL OR NEW.run_token IS NOT NULL OR NEW.lease_expires_at IS NOT NULL
            OR NEW.fallback_status IS DISTINCT FROM (CASE WHEN OLD.fallback_execution_id IS NULL THEN 'not_eligible' ELSE 'executed' END)
            OR (to_jsonb(NEW) - ARRAY['status','assessment_verification_id','fallback_execution_id','initial_researched_at','last_researched_at',
                'next_research_at','last_meaningful_change_at','failure_count','consecutive_unsuccessful_cycles','failed_at','failure_code','retry_at','fallback_status','updated_at'])
                IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['status','assessment_verification_id','fallback_execution_id','initial_researched_at','last_researched_at',
                'next_research_at','last_meaningful_change_at','failure_count','consecutive_unsuccessful_cycles','failed_at','failure_code','retry_at','fallback_status','updated_at']) THEN
            RAISE EXCEPTION 'Successful state requires exact atomic assessment finalization';
        END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' AND OLD.status = 'awaiting_fallback' AND NEW.status = 'awaiting_verification' THEN
        IF NEW.fallback_execution_id IS DISTINCT FROM OLD.fallback_execution_id OR NEW.fallback_status <> 'executed'
            OR NOT EXISTS (SELECT 1 FROM destination_research_fallbacks f
                JOIN destination_research_discoveries d ON d.fallback_execution_id = f.id
                WHERE f.id = NEW.fallback_execution_id AND f.destination_id = NEW.destination_id
                    AND f.status = 'completed' AND d.verification_pending)
            OR (to_jsonb(NEW) - ARRAY['status','fallback_status','updated_at']) IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['status','fallback_status','updated_at']) THEN
            RAISE EXCEPTION 'Fallback handoff requires exact completed authorized discovery';
        END IF;
        RETURN NEW;
    END IF;
    IF NEW.status = 'awaiting_fallback' OR (TG_OP = 'UPDATE' AND OLD.status = 'awaiting_fallback') THEN
        RAISE EXCEPTION 'Fallback waiting cannot be bypassed or fabricated';
    END IF;
    IF TG_OP = 'INSERT' AND NEW.fallback_execution_id IS NOT NULL THEN
        RAISE EXCEPTION 'Fallback identity requires authorized transition';
    END IF;
    IF TG_OP = 'UPDATE' THEN
        IF NEW.fallback_execution_id IS DISTINCT FROM OLD.fallback_execution_id THEN
            RAISE EXCEPTION 'Current fallback identity cannot be replaced';
        END IF;
        IF OLD.status = 'awaiting_assessment' AND NEW.status <> 'awaiting_assessment' THEN
            RAISE EXCEPTION 'Assessment waiting requires authorized fallback or finalization';
        END IF;
    END IF;
    IF NEW.status = 'awaiting_assessment' AND NOT EXISTS (
        SELECT 1 FROM destination_evidence_verifications v JOIN destination_research_discoveries d ON d.id = v.discovery_id
        WHERE v.id = NEW.assessment_verification_id AND d.fallback_execution_id IS NOT DISTINCT FROM NEW.fallback_execution_id) THEN
        RAISE EXCEPTION 'Primary and fallback assessment handoffs cannot be interchanged';
    END IF;
SQL);

        $this->prepend('guard_destination_research_discovery', <<<'SQL'
    IF TG_OP = 'INSERT' AND NEW.fallback_execution_id IS NOT NULL THEN
        IF NEW.phase <> 'fallback' OR NOT NEW.verification_pending OR NOT EXISTS (
            SELECT 1 FROM destination_research_fallbacks f
            JOIN destination_research_fallback_attempts t ON t.fallback_id = f.id AND t.ownership_token = f.ownership_token
            JOIN destination_research_states s ON s.destination_id = f.destination_id
            JOIN destination_research_runs r ON r.id = f.research_run_id
            WHERE f.id = NEW.fallback_execution_id AND f.destination_id = NEW.destination_id AND f.research_run_id = NEW.research_run_id
                AND s.status = 'awaiting_fallback' AND s.fallback_execution_id = f.id AND s.started_at = r.started_at
                AND f.status = 'running' AND f.executing_at IS NOT NULL AND f.lease_expires_at > clock_timestamp()
                AND NEW.fallback_ownership_token = f.ownership_token AND t.status = 'running' AND t.executing_at = f.executing_at
                AND t.attempt_number = f.attempt_count AND NEW.discovered_at >= f.executing_at
                AND r.status = 'awaiting_verification') THEN
            RAISE EXCEPTION 'Fallback discovery requires exact live independent authorization';
        END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' AND ROW(NEW.fallback_execution_id,NEW.fallback_ownership_token)
        IS DISTINCT FROM ROW(OLD.fallback_execution_id,OLD.fallback_ownership_token) THEN
        RAISE EXCEPTION 'Fallback discovery provenance is immutable';
    END IF;
SQL);
        $this->prepend('guard_destination_research_claim_during_verification', <<<'SQL'
    PERFORM id FROM destination_research_states WHERE destination_id = NEW.destination_id FOR UPDATE;
    IF EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id AND fallback_execution_id IS NOT NULL) THEN
        RAISE EXCEPTION 'Unresolved fallback prevents a new research cycle';
    END IF;
SQL);
        // Window policy comes from the immutable authorization for the new bridge.
        // Legacy inline fallback audit continues using its original stored run window.
        $definition = $this->definition('guard_evidence_claim');
        $definition = str_replace('THEN r.fallback_window_started_at',
            'THEN COALESCE((SELECT window_started_at FROM destination_research_fallbacks WHERE id = d.fallback_execution_id), r.fallback_window_started_at)', $definition, $startCount);
        $definition = str_replace('THEN r.fallback_window_ended_at',
            'THEN COALESCE((SELECT window_ended_at FROM destination_research_fallbacks WHERE id = d.fallback_execution_id), r.fallback_window_ended_at)', $definition, $endCount);
        if ($startCount !== 1 || $endCount !== 1) {
            throw new LogicException('Unexpected installed evidence window guard; migration aborted.');
        }
        DB::unprepared($definition);
    }

    private function definition(string $function): string
    {
        return DB::selectOne('SELECT pg_get_functiondef(CAST(? AS regprocedure)) AS definition', [$function.'()'])->definition;
    }

    private function prepend(string $function, string $guard): void
    {
        $definition = $this->definition($function);
        $position = strpos($definition, 'BEGIN');
        if ($position === false) {
            throw new LogicException('Unexpected installed transition guard; migration aborted.');
        }
        DB::unprepared(substr_replace($definition, "BEGIN\n".$guard."\n", $position, 5));
    }

    public function down(): void
    {
        throw new LogicException('Forward-only migration: preserve exact assessment and fallback transition authorization.');
    }
};
