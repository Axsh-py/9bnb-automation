<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");

        DB::statement(
            'LOCK TABLE destination_research_states,
                destination_research_discoveries,
                destination_evidence_verifications
             IN EXCLUSIVE MODE'
        );

        /*
         * A discovery may only be acknowledged after the destination workflow
         * has been atomically bound to the exact completed verification for
         * this exact discovery.
         */
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_owned_discovery_acknowledgement()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.verification_pending AND NOT NEW.verification_pending THEN
        IF NOT EXISTS (
            SELECT 1
            FROM destination_evidence_verifications v
            JOIN destination_research_states s
              ON s.destination_id = v.destination_id
            WHERE v.discovery_id = NEW.id
              AND v.destination_id = NEW.destination_id
              AND v.research_run_id = NEW.research_run_id
              AND v.status = 'completed'
              AND s.status = 'awaiting_assessment'
              AND s.assessment_verification_id = v.id
        ) THEN
            RAISE EXCEPTION
                'Discovery acknowledgement requires its exact completed evidence verification';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;
SQL);

        /*
         * Transitioning into awaiting_assessment must reference the completed
         * verification whose exact discovery is CURRENTLY pending.
         *
         * This prevents an older completed verification for the same
         * destination from unlocking a later research cycle.
         *
         * Once already awaiting assessment, the discovery must instead be
         * acknowledged and the exact verification identity is immutable.
         */
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_destination_research_wait()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status = 'awaiting_verification' THEN

        IF NOT EXISTS (
            SELECT 1
            FROM destination_research_discoveries d
            WHERE d.destination_id = NEW.destination_id
        ) THEN
            RAISE EXCEPTION
                'Verification waiting requires a persisted discovery';
        END IF;

        IF TG_OP = 'UPDATE'
           AND ROW(
               NEW.initial_researched_at,
               NEW.last_researched_at,
               NEW.next_research_at,
               NEW.last_meaningful_change_at,
               NEW.failure_count,
               NEW.consecutive_unsuccessful_cycles,
               NEW.failed_at
           )
           IS DISTINCT FROM
           ROW(
               OLD.initial_researched_at,
               OLD.last_researched_at,
               OLD.next_research_at,
               OLD.last_meaningful_change_at,
               OLD.failure_count,
               OLD.consecutive_unsuccessful_cycles,
               OLD.failed_at
           ) THEN
            RAISE EXCEPTION
                'Verification waiting cannot change research cadence or retry budgets';
        END IF;

    ELSIF NEW.status = 'awaiting_assessment' THEN

        IF TG_OP <> 'UPDATE' THEN
            RAISE EXCEPTION
                'Assessment waiting must follow an existing verification workflow';
        END IF;

        IF NEW.assessment_verification_id IS NULL THEN
            RAISE EXCEPTION
                'Assessment waiting requires an exact evidence verification';
        END IF;

        IF OLD.status NOT IN (
            'awaiting_verification',
            'awaiting_assessment'
        ) THEN
            RAISE EXCEPTION
                'Assessment waiting can only follow verification waiting';
        END IF;

        IF OLD.status = 'awaiting_verification' THEN

            IF NOT EXISTS (
                SELECT 1
                FROM destination_evidence_verifications v
                JOIN destination_research_discoveries d
                  ON d.id = v.discovery_id
                 AND d.destination_id = v.destination_id
                 AND d.research_run_id = v.research_run_id
                WHERE v.id = NEW.assessment_verification_id
                  AND v.destination_id = NEW.destination_id
                  AND v.status = 'completed'
                  AND d.verification_pending = true
            ) THEN
                RAISE EXCEPTION
                    'Assessment handoff requires the exact currently pending discovery verification';
            END IF;

        ELSE

            IF NEW.assessment_verification_id
                IS DISTINCT FROM OLD.assessment_verification_id THEN
                RAISE EXCEPTION
                    'Assessment verification identity is immutable while waiting';
            END IF;

            IF NOT EXISTS (
                SELECT 1
                FROM destination_evidence_verifications v
                JOIN destination_research_discoveries d
                  ON d.id = v.discovery_id
                 AND d.destination_id = v.destination_id
                 AND d.research_run_id = v.research_run_id
                WHERE v.id = NEW.assessment_verification_id
                  AND v.destination_id = NEW.destination_id
                  AND v.status = 'completed'
                  AND d.verification_pending = false
            ) THEN
                RAISE EXCEPTION
                    'Assessment waiting requires its exact completed acknowledged verification';
            END IF;

        END IF;

        IF ROW(
            NEW.initial_researched_at,
            NEW.last_researched_at,
            NEW.next_research_at,
            NEW.last_meaningful_change_at,
            NEW.failure_count,
            NEW.consecutive_unsuccessful_cycles,
            NEW.failed_at,
            NEW.failure_code,
            NEW.fallback_status
        )
        IS DISTINCT FROM
        ROW(
            OLD.initial_researched_at,
            OLD.last_researched_at,
            OLD.next_research_at,
            OLD.last_meaningful_change_at,
            OLD.failure_count,
            OLD.consecutive_unsuccessful_cycles,
            OLD.failed_at,
            OLD.failure_code,
            OLD.fallback_status
        ) THEN
            RAISE EXCEPTION
                'Assessment waiting cannot change research cadence or retry budgets';
        END IF;

    ELSE

        IF NEW.assessment_verification_id IS NOT NULL THEN
            RAISE EXCEPTION
                'Assessment verification identity is only valid while awaiting assessment';
        END IF;

        IF TG_OP = 'UPDATE'
           AND OLD.status = 'awaiting_assessment' THEN
            RAISE EXCEPTION
                'Assessment waiting cannot be bypassed before an assessment execution contract exists';
        END IF;

        IF EXISTS (
            SELECT 1
            FROM destination_research_discoveries d
            WHERE d.destination_id = NEW.destination_id
              AND d.verification_pending
        ) THEN
            RAISE EXCEPTION
                'Pending verification prevents another research state transition';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;
SQL);
    }

    public function down(): void
    {
        throw new LogicException(
            'Forward-only migration: preserve current-cycle evidence assessment handoff identity.'
        );
    }
};