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
         * assessment_verification_id is the exact immutable handoff identity
         * from completed evidence verification into future assessment.
         */
        DB::statement('
            ALTER TABLE destination_evidence_verifications
            ADD CONSTRAINT evidence_verification_id_destination_unique
            UNIQUE (id, destination_id)
        ');

        DB::statement('
            ALTER TABLE destination_research_states
            ADD COLUMN assessment_verification_id bigint NULL
        ');

        /*
         * Historical safety:
         *
         * Before this migration the destination state did not persist the
         * exact verification that caused awaiting_assessment.
         *
         * Therefore an existing waiting row cannot be attributed with
         * certainty from destination, timestamps, ordering, or historical
         * completed verifications alone.
         *
         * Never guess provenance. If such historical rows exist, abort the
         * migration atomically and require explicit investigation/backfill.
         */
        DB::unprepared(<<<'SQL'
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM destination_research_states
        WHERE status = 'awaiting_assessment'
    ) THEN
        RAISE EXCEPTION
            'Cannot automatically migrate existing awaiting_assessment rows: exact evidence verification identity was not persisted before migration 000009';
    END IF;
END;
$$;
SQL);

        /*
         * Same-destination FK.
         *
         * This prevents Destination A from ever pointing at a verification
         * belonging to Destination B.
         */
        DB::statement('
            ALTER TABLE destination_research_states
            ADD CONSTRAINT destination_research_assessment_verification_fk
            FOREIGN KEY (assessment_verification_id, destination_id)
            REFERENCES destination_evidence_verifications (id, destination_id)
            ON DELETE RESTRICT
        ');

        DB::statement('
            CREATE INDEX destination_research_assessment_verification_idx
            ON destination_research_states (assessment_verification_id)
        ');

        /*
         * Until the actual Assessment Engine exists, the handoff reference
         * exists if and only if the state is awaiting_assessment.
         *
         * A later forward migration can evolve this invariant when assessment
         * execution receives its own ownership/state-machine contract.
         */
        DB::statement("
            ALTER TABLE destination_research_states
            ADD CONSTRAINT destination_research_assessment_identity CHECK (
                (status = 'awaiting_assessment')
                =
                (assessment_verification_id IS NOT NULL)
            )
        ");

        /*
         * Discovery acknowledgement now requires the exact completed
         * verification belonging to that exact discovery/run/destination.
         *
         * An older completed verification for the same destination can never
         * acknowledge a newer discovery.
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
            WHERE v.discovery_id = NEW.id
              AND v.destination_id = NEW.destination_id
              AND v.research_run_id = NEW.research_run_id
              AND v.status = 'completed'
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
         * Verification completion and assessment handoff must represent one
         * coherent transaction.
         *
         * A completed verification cannot commit unless:
         * - its exact discovery has been acknowledged,
         * - its destination is awaiting_assessment,
         * - that state references this exact verification,
         * - and no verification attempt remains running.
         */
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION ensure_evidence_completion_handoff()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status = 'completed' AND (
        EXISTS (
            SELECT 1
            FROM destination_research_discoveries d
            WHERE d.id = NEW.discovery_id
              AND d.verification_pending
        )
        OR NOT EXISTS (
            SELECT 1
            FROM destination_research_states s
            WHERE s.destination_id = NEW.destination_id
              AND s.status = 'awaiting_assessment'
              AND s.assessment_verification_id = NEW.id
        )
        OR EXISTS (
            SELECT 1
            FROM destination_evidence_verification_attempts a
            WHERE a.verification_id = NEW.id
              AND a.status = 'running'
        )
    ) THEN
        RAISE EXCEPTION
            'Evidence completion must atomically acknowledge its exact discovery and bind its exact assessment verification';
    END IF;

    RETURN NULL;
END;
$$;
SQL);

        /*
         * Strengthen the destination workflow state.
         *
         * awaiting_assessment is now linked to one exact completed
         * verification and cannot be unlocked by an old cycle.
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

        IF NEW.assessment_verification_id IS NULL THEN
            RAISE EXCEPTION
                'Assessment waiting requires an exact evidence verification';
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

        IF TG_OP = 'UPDATE' THEN

            IF OLD.status NOT IN (
                'awaiting_verification',
                'awaiting_assessment'
            ) THEN
                RAISE EXCEPTION
                    'Assessment waiting can only follow verification waiting';
            END IF;

            IF OLD.status = 'awaiting_assessment'
               AND NEW.assessment_verification_id
                   IS DISTINCT FROM OLD.assessment_verification_id THEN
                RAISE EXCEPTION
                    'Assessment verification identity is immutable while waiting';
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
            'Forward-only migration: preserve exact evidence-to-assessment handoff identity.'
        );
    }
};