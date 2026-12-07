<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");

        /*
         * This migration changes only the acknowledgement contract.
         *
         * Discovery creation ownership, provenance immutability and final
         * acknowledgement semantics from the original trigger remain intact.
         */
        DB::statement(
            'LOCK TABLE destination_research_states,
                destination_research_runs,
                destination_research_discoveries,
                destination_evidence_verifications
             IN EXCLUSIVE MODE'
        );

        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_destination_research_discovery()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    /*
     * Discovery creation still requires the exact actively executing
     * destination research run.
     */
    IF TG_OP = 'INSERT' THEN
        IF NOT EXISTS (
            SELECT 1
            FROM destination_research_runs
            WHERE id = NEW.research_run_id
              AND destination_id = NEW.destination_id
        ) THEN
            RAISE EXCEPTION
                'Research discovery must match its run destination';
        END IF;

        IF NOT NEW.verification_pending
           OR NOT EXISTS (
                SELECT 1
                FROM destination_research_states s
                JOIN destination_research_runs r
                  ON r.run_token = s.run_token
                WHERE s.destination_id = NEW.destination_id
                  AND r.id = NEW.research_run_id
                  AND s.status = 'running'
                  AND r.status = 'running'
                  AND r.executing_at IS NOT NULL
                  AND s.lease_expires_at > clock_timestamp()
                  AND (
                        (
                            NEW.phase = 'primary'
                            AND r.fallback_started_at IS NULL
                        )
                        OR
                        (
                            NEW.phase = 'fallback'
                            AND r.fallback_started_at IS NOT NULL
                        )
                  )
           ) THEN
            RAISE EXCEPTION
                'Research discovery requires active execution ownership';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Research discovery is permanent provenance.
     */
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION
            'Research discovery provenance cannot be deleted';
    END IF;

    /*
     * All discovery provenance remains immutable.
     */
    IF ROW(
        NEW.research_run_id,
        NEW.destination_id,
        NEW.provider,
        NEW.phase,
        NEW.discovered_at,
        NEW.candidate_count,
        NEW.candidates,
        NEW.provider_metadata,
        NEW.created_at
    )
    IS DISTINCT FROM
    ROW(
        OLD.research_run_id,
        OLD.destination_id,
        OLD.provider,
        OLD.phase,
        OLD.discovered_at,
        OLD.candidate_count,
        OLD.candidates,
        OLD.provider_metadata,
        OLD.created_at
    ) THEN
        RAISE EXCEPTION
            'Research discovery provenance is immutable';
    END IF;

    /*
     * Once acknowledged, acknowledgement can never be reopened or mutated.
     */
    IF NOT OLD.verification_pending THEN
        RAISE EXCEPTION
            'Research discovery acknowledgement is final';
    END IF;

    /*
     * NEW CONTRACT
     * ------------
     *
     * Before pending -> acknowledged is allowed:
     *
     *   destination state
     *       ↕
     *   exact assessment_verification_id
     *       ↕
     *   completed evidence verification
     *       ↕
     *   THIS exact discovery
     *       ↕
     *   THIS exact research run
     *
     * The discovery must still belong to a research run that has already
     * left active execution.
     *
     * This replaces the obsolete requirement that the destination state
     * still be awaiting_verification at acknowledgement time.
     */
    IF NOT NEW.verification_pending THEN
        IF NOT EXISTS (
            SELECT 1
            FROM destination_research_states s
            JOIN destination_evidence_verifications v
              ON v.id = s.assessment_verification_id
             AND v.destination_id = s.destination_id
            WHERE s.destination_id = NEW.destination_id
              AND s.status = 'awaiting_assessment'
              AND v.discovery_id = NEW.id
              AND v.destination_id = NEW.destination_id
              AND v.research_run_id = NEW.research_run_id
              AND v.status = 'completed'
        )
        OR EXISTS (
            SELECT 1
            FROM destination_research_runs r
            WHERE r.id = NEW.research_run_id
              AND r.destination_id = NEW.destination_id
              AND r.status = 'running'
        ) THEN
            RAISE EXCEPTION
                'Research discovery must be handed off before acknowledgement';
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
            'Forward-only migration: preserve exact evidence-to-assessment acknowledgement contract.'
        );
    }
};