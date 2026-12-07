<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        /*
         * Assessment is a separate execution domain.
         *
         * Research ownership has already been released.
         * Evidence-verification ownership has also been released.
         *
         * Never revive either of those tokens here.
         */
        DB::statement("SET LOCAL lock_timeout = '5s'");

        DB::unprepared(<<<'SQL'
CREATE TABLE destination_evidence_assessments (
    id bigserial PRIMARY KEY,

    verification_id bigint NOT NULL UNIQUE,
    destination_id bigint NOT NULL,
    discovery_id bigint NOT NULL UNIQUE,
    research_run_id bigint NOT NULL,

    phase varchar(20) NOT NULL
        CHECK (phase IN ('primary', 'fallback')),

    status varchar(20) NOT NULL DEFAULT 'pending'
        CHECK (
            status IN (
                'pending',
                'running',
                'retry_wait',
                'completed',
                'exhausted'
            )
        ),

    ownership_token uuid,
    claimed_at timestamptz,
    lease_expires_at timestamptz,
    executing_at timestamptz,
    retry_at timestamptz,

    failure_count integer NOT NULL DEFAULT 0
        CHECK (failure_count BETWEEN 0 AND 3),

    attempt_count integer NOT NULL DEFAULT 0
        CHECK (attempt_count >= 0),

    /*
     * Result fields remain NULL until assessment really completes.
     *
     * This prevents "unknown" from silently becoming a truthful zero.
     */
    verified_claim_count integer,
    distinct_claim_count integer,

    exact_repeat_claim_count integer,
    semantic_repeat_claim_count integer,
    baseline_claim_count integer,

    new_nonmeaningful_claim_count integer,
    new_meaningful_claim_count integer,

    usable_evidence_count integer,

    meaningful_change_detected boolean,

    outcome varchar(40)
        CHECK (
            outcome IS NULL
            OR outcome IN (
                'baseline_complete',
                'meaningful_change',
                'no_meaningful_change',
                'no_usable_evidence'
            )
        ),

    evidence_references jsonb,

    /*
     * The assessment algorithm/version is always auditable.
     *
     * model_provider/model_name remain optional because a baseline-only or
     * exact-repeat-only assessment may finish deterministically without
     * requiring an external model call.
     */
    assessor_version varchar(100),
    model_provider varchar(50),
    model_name varchar(100),

    completed_at timestamptz,

    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT destination_evidence_assessment_verification_destination_fk
        FOREIGN KEY (verification_id, destination_id)
        REFERENCES destination_evidence_verifications(id, destination_id)
        ON DELETE RESTRICT,

    CONSTRAINT destination_evidence_assessment_destination_fk
        FOREIGN KEY (destination_id)
        REFERENCES destinations(id)
        ON DELETE RESTRICT,

    CONSTRAINT destination_evidence_assessment_discovery_fk
        FOREIGN KEY (discovery_id)
        REFERENCES destination_research_discoveries(id)
        ON DELETE RESTRICT,

    CONSTRAINT destination_evidence_assessment_run_fk
        FOREIGN KEY (research_run_id)
        REFERENCES destination_research_runs(id)
        ON DELETE RESTRICT,

    CONSTRAINT destination_evidence_assessment_counts_nonnegative
        CHECK (
            (verified_claim_count IS NULL OR verified_claim_count >= 0)
            AND
            (distinct_claim_count IS NULL OR distinct_claim_count >= 0)
            AND
            (
                exact_repeat_claim_count IS NULL
                OR exact_repeat_claim_count >= 0
            )
            AND
            (
                semantic_repeat_claim_count IS NULL
                OR semantic_repeat_claim_count >= 0
            )
            AND
            (
                baseline_claim_count IS NULL
                OR baseline_claim_count >= 0
            )
            AND
            (
                new_nonmeaningful_claim_count IS NULL
                OR new_nonmeaningful_claim_count >= 0
            )
            AND
            (
                new_meaningful_claim_count IS NULL
                OR new_meaningful_claim_count >= 0
            )
            AND
            (
                usable_evidence_count IS NULL
                OR usable_evidence_count >= 0
            )
        ),

    CONSTRAINT destination_evidence_assessment_model_pair
        CHECK (
            (
                model_provider IS NULL
                AND model_name IS NULL
            )
            OR
            (
                model_provider IS NOT NULL
                AND model_name IS NOT NULL
                AND model_provider ~ '^[a-zA-Z0-9_.-]{1,50}$'
                AND model_name ~ '^[a-zA-Z0-9_.:/-]{1,100}$'
            )
        ),

    /*
     * Ownership shape is state-specific.
     *
     * A waiting/terminal assessment can never retain execution authority.
     */
    CONSTRAINT destination_evidence_assessment_ownership
        CHECK (
            (
                status = 'pending'
                AND ownership_token IS NULL
                AND claimed_at IS NULL
                AND lease_expires_at IS NULL
                AND executing_at IS NULL
                AND retry_at IS NULL
                AND completed_at IS NULL
            )
            OR
            (
                status = 'running'
                AND ownership_token IS NOT NULL
                AND claimed_at IS NOT NULL
                AND lease_expires_at IS NOT NULL
                AND lease_expires_at > claimed_at
                AND retry_at IS NULL
                AND completed_at IS NULL
            )
            OR
            (
                status = 'retry_wait'
                AND ownership_token IS NULL
                AND claimed_at IS NULL
                AND lease_expires_at IS NULL
                AND executing_at IS NULL
                AND retry_at IS NOT NULL
                AND completed_at IS NULL
            )
            OR
            (
                status = 'completed'
                AND ownership_token IS NULL
                AND claimed_at IS NULL
                AND lease_expires_at IS NULL
                AND executing_at IS NULL
                AND retry_at IS NULL
                AND completed_at IS NOT NULL
            )
            OR
            (
                status = 'exhausted'
                AND ownership_token IS NULL
                AND claimed_at IS NULL
                AND lease_expires_at IS NULL
                AND executing_at IS NULL
                AND retry_at IS NULL
                AND completed_at IS NOT NULL
                AND failure_count = 3
            )
        ),

    /*
     * No provisional assessment result is allowed.
     *
     * Until completion every result column remains genuinely unknown.
     */
    CONSTRAINT destination_evidence_assessment_result_shape
        CHECK (
            (
                status = 'completed'
                AND verified_claim_count IS NOT NULL
                AND distinct_claim_count IS NOT NULL
                AND exact_repeat_claim_count IS NOT NULL
                AND semantic_repeat_claim_count IS NOT NULL
                AND baseline_claim_count IS NOT NULL
                AND new_nonmeaningful_claim_count IS NOT NULL
                AND new_meaningful_claim_count IS NOT NULL
                AND usable_evidence_count IS NOT NULL
                AND meaningful_change_detected IS NOT NULL
                AND outcome IS NOT NULL
                AND evidence_references IS NOT NULL
                AND jsonb_typeof(evidence_references) = 'array'
                AND jsonb_array_length(evidence_references) <= 100
                AND assessor_version IS NOT NULL
                AND assessor_version ~ '^[a-zA-Z0-9_.:-]{1,100}$'
            )
            OR
            (
                status <> 'completed'
                AND verified_claim_count IS NULL
                AND distinct_claim_count IS NULL
                AND exact_repeat_claim_count IS NULL
                AND semantic_repeat_claim_count IS NULL
                AND baseline_claim_count IS NULL
                AND new_nonmeaningful_claim_count IS NULL
                AND new_meaningful_claim_count IS NULL
                AND usable_evidence_count IS NULL
                AND meaningful_change_detected IS NULL
                AND outcome IS NULL
                AND evidence_references IS NULL
                AND assessor_version IS NULL
                AND model_provider IS NULL
                AND model_name IS NULL
            )
        ),

    /*
     * Every distinct assessed fact lands in exactly one classification.
     */
    CONSTRAINT destination_evidence_assessment_result_accounting
        CHECK (
            status <> 'completed'
            OR (
                verified_claim_count >= distinct_claim_count

                AND distinct_claim_count =
                    exact_repeat_claim_count
                    + semantic_repeat_claim_count
                    + baseline_claim_count
                    + new_nonmeaningful_claim_count
                    + new_meaningful_claim_count

                AND usable_evidence_count =
                    baseline_claim_count
                    + new_nonmeaningful_claim_count
                    + new_meaningful_claim_count

                AND (
                    meaningful_change_detected
                    =
                    (new_meaningful_claim_count > 0)
                )

                AND (
                    (
                        outcome = 'baseline_complete'
                        AND phase = 'primary'
                        AND NOT meaningful_change_detected
                        AND exact_repeat_claim_count = 0
                        AND semantic_repeat_claim_count = 0
                        AND new_nonmeaningful_claim_count = 0
                        AND new_meaningful_claim_count = 0
                        AND baseline_claim_count = distinct_claim_count
                    )
                    OR
                    (
                        outcome = 'meaningful_change'
                        AND meaningful_change_detected
                        AND new_meaningful_claim_count > 0
                    )
                    OR
                    (
                        outcome = 'no_meaningful_change'
                        AND NOT meaningful_change_detected
                        AND usable_evidence_count > 0
                        AND baseline_claim_count = 0
                    )
                    OR
                    (
                        outcome = 'no_usable_evidence'
                        AND NOT meaningful_change_detected
                        AND usable_evidence_count = 0
                        AND baseline_claim_count = 0
                    )
                )
            )
        )
);

CREATE INDEX destination_evidence_assessment_dispatch_idx
    ON destination_evidence_assessments(status, retry_at, created_at);

CREATE INDEX destination_evidence_assessment_destination_idx
    ON destination_evidence_assessments(destination_id, created_at);

CREATE UNIQUE INDEX destination_evidence_one_running_assessment_idx
    ON destination_evidence_assessments(destination_id)
    WHERE status = 'running';


CREATE TABLE destination_evidence_assessment_attempts (
    id bigserial PRIMARY KEY,

    assessment_id bigint NOT NULL
        REFERENCES destination_evidence_assessments(id)
        ON DELETE RESTRICT,

    ownership_token uuid NOT NULL,

    attempt_number integer NOT NULL
        CHECK (attempt_number > 0),

    status varchar(20) NOT NULL
        CHECK (
            status IN (
                'running',
                'completed',
                'failed',
                'expired'
            )
        ),

    claimed_at timestamptz NOT NULL,
    lease_expires_at timestamptz NOT NULL,
    executing_at timestamptz,
    completed_at timestamptz,

    failure_code varchar(64),

    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT destination_evidence_assessment_attempt_lease
        CHECK (lease_expires_at > claimed_at),

    CONSTRAINT destination_evidence_assessment_attempt_terminal
        CHECK (
            (
                status = 'running'
                AND completed_at IS NULL
                AND failure_code IS NULL
            )
            OR
            (
                status = 'completed'
                AND completed_at IS NOT NULL
                AND failure_code IS NULL
            )
            OR
            (
                status IN ('failed', 'expired')
                AND completed_at IS NOT NULL
                AND failure_code IS NOT NULL
                AND failure_code ~ '^[a-z0-9_.-]{1,64}$'
            )
        ),

    UNIQUE (assessment_id, attempt_number),
    UNIQUE (ownership_token)
);

CREATE INDEX destination_evidence_assessment_attempt_idx
    ON destination_evidence_assessment_attempts(
        assessment_id,
        status
    );


/*
 * One row represents one DISTINCT current claim hash.
 *
 * If several verified sources support the same exact statement, the
 * representative claim is deterministic and supporting_claim_count records
 * how many current verified claims support that exact hash.
 */
CREATE TABLE destination_evidence_assessment_claims (
    id bigserial PRIMARY KEY,

    assessment_id bigint NOT NULL
        REFERENCES destination_evidence_assessments(id)
        ON DELETE RESTRICT,

    verification_id bigint NOT NULL,
    destination_id bigint NOT NULL,

    evidence_claim_id bigint NOT NULL
        REFERENCES destination_evidence_claims(id)
        ON DELETE RESTRICT,

    claim_hash char(64) NOT NULL
        CHECK (
            claim_hash ~ '^[a-f0-9]{64}$'
        ),

    category varchar(30) NOT NULL
        CHECK (
            category IN (
                'opening',
                'event',
                'operating_change',
                'access_update',
                'destination_update'
            )
        ),

    classification varchar(30) NOT NULL
        CHECK (
            classification IN (
                'exact_repeat',
                'semantic_repeat',
                'baseline_fact',
                'new_nonmeaningful',
                'new_meaningful'
            )
        ),

    /*
     * Only repeat classifications point at historical evidence.
     *
     * New facts do not need a fabricated historical match.
     */
    matched_prior_claim_id bigint
        REFERENCES destination_evidence_claims(id)
        ON DELETE RESTRICT,

    supporting_claim_count integer NOT NULL
        CHECK (supporting_claim_count > 0),

    decision_method varchar(30) NOT NULL
        CHECK (
            decision_method IN (
                'exact_hash',
                'baseline_policy',
                'model_assisted'
            )
        ),

    reason_code varchar(64) NOT NULL
        CHECK (
            reason_code ~ '^[a-z0-9_.-]{1,64}$'
        ),

    attempt_id bigint NOT NULL
        REFERENCES destination_evidence_assessment_attempts(id)
        ON DELETE RESTRICT,

    ownership_token uuid NOT NULL,

    assessed_at timestamptz NOT NULL,

    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT destination_evidence_assessment_claim_origin_fk
        FOREIGN KEY (verification_id, destination_id)
        REFERENCES destination_evidence_verifications(id, destination_id)
        ON DELETE RESTRICT,

    UNIQUE (assessment_id, claim_hash),

    CONSTRAINT destination_evidence_assessment_claim_method
        CHECK (
            (
                classification = 'exact_repeat'
                AND decision_method = 'exact_hash'
                AND matched_prior_claim_id IS NOT NULL
            )
            OR
            (
                classification = 'semantic_repeat'
                AND decision_method = 'model_assisted'
                AND matched_prior_claim_id IS NOT NULL
            )
            OR
            (
                classification = 'baseline_fact'
                AND decision_method = 'baseline_policy'
                AND matched_prior_claim_id IS NULL
            )
            OR
            (
                classification IN (
                    'new_nonmeaningful',
                    'new_meaningful'
                )
                AND decision_method = 'model_assisted'
                AND matched_prior_claim_id IS NULL
            )
        )
);

CREATE INDEX destination_evidence_assessment_claim_verification_idx
    ON destination_evidence_assessment_claims(
        verification_id,
        claim_hash
    );

CREATE INDEX destination_evidence_assessment_claim_classification_idx
    ON destination_evidence_assessment_claims(
        assessment_id,
        classification
    );


/*
 * ASSESSMENT ROOT GUARD
 *
 * Enforces:
 * - exact verification -> discovery -> run -> destination provenance
 * - completed verification only
 * - acknowledged discovery only
 * - exact awaiting_assessment state binding
 * - separate assessment ownership
 * - monotonic retry/attempt accounting
 * - immutable terminal assessment audit
 * - result counts derived from persisted claim decisions
 */
CREATE FUNCTION guard_destination_evidence_assessment()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    research_scope varchar(30);
    stored_phase varchar(20);
    expected_verified_claims integer;
    expected_distinct_claims integer;
    assessed_distinct_claims integer;
    assessed_supporting_claims integer;
    exact_count integer;
    semantic_count integer;
    baseline_count integer;
    new_nonmeaningful_count integer;
    new_meaningful_count integer;
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION
            'Evidence assessment audit cannot be deleted';
    END IF;

    /*
     * The root assessment can only be created from the exact verification
     * currently bound into destination awaiting_assessment state.
     */
    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'pending'
           OR NEW.failure_count <> 0
           OR NEW.attempt_count <> 0
           OR NOT EXISTS (
                SELECT 1
                FROM destination_evidence_verifications v
                JOIN destination_research_discoveries d
                  ON d.id = v.discovery_id
                 AND d.destination_id = v.destination_id
                 AND d.research_run_id = v.research_run_id
                JOIN destination_research_runs r
                  ON r.id = v.research_run_id
                 AND r.destination_id = v.destination_id
                JOIN destination_research_states s
                  ON s.destination_id = v.destination_id
                WHERE v.id = NEW.verification_id
                  AND v.destination_id = NEW.destination_id
                  AND v.status = 'completed'
                  AND d.id = NEW.discovery_id
                  AND d.verification_pending = false
                  AND d.phase = NEW.phase
                  AND r.id = NEW.research_run_id
                  AND r.status = 'awaiting_verification'
                  AND s.status = 'awaiting_assessment'
                  AND s.assessment_verification_id = v.id
           ) THEN
            RAISE EXCEPTION
                'Evidence assessment requires the exact completed assessment handoff';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Completed/exhausted rows are permanent audit history.
     */
    IF OLD.status IN ('completed', 'exhausted') THEN
        RAISE EXCEPTION
            'Terminal evidence assessment is immutable';
    END IF;

    /*
     * Provenance can never move to another verification, destination,
     * discovery, run or phase.
     */
    IF ROW(
        NEW.verification_id,
        NEW.destination_id,
        NEW.discovery_id,
        NEW.research_run_id,
        NEW.phase,
        NEW.created_at
    )
    IS DISTINCT FROM
    ROW(
        OLD.verification_id,
        OLD.destination_id,
        OLD.discovery_id,
        OLD.research_run_id,
        OLD.phase,
        OLD.created_at
    ) THEN
        RAISE EXCEPTION
            'Evidence assessment origin is immutable';
    END IF;

    IF NEW.failure_count < OLD.failure_count
       OR NEW.failure_count > OLD.failure_count + 1
       OR NEW.attempt_count < OLD.attempt_count
       OR NEW.attempt_count > OLD.attempt_count + 1 THEN
        RAISE EXCEPTION
            'Evidence assessment accounting must be monotonic';
    END IF;

    /*
     * Every new execution claim requires the exact destination handoff to
     * still be waiting for this verification.
     */
    IF NEW.status = 'running'
       AND OLD.status <> 'running' THEN

        IF OLD.status NOT IN ('pending', 'retry_wait')
           OR NEW.attempt_count <> OLD.attempt_count + 1
           OR NEW.failure_count <> OLD.failure_count
           OR NEW.ownership_token IS NULL
           OR NEW.claimed_at IS NULL
           OR NEW.lease_expires_at IS NULL
           OR NEW.lease_expires_at <= NEW.claimed_at
           OR NEW.executing_at IS NOT NULL
           OR NEW.retry_at IS NOT NULL
           OR NEW.completed_at IS NOT NULL
           OR NOT EXISTS (
                SELECT 1
                FROM destination_research_states s
                JOIN destination_evidence_verifications v
                  ON v.id = s.assessment_verification_id
                 AND v.destination_id = s.destination_id
                JOIN destination_research_discoveries d
                  ON d.id = v.discovery_id
                 AND d.destination_id = v.destination_id
                 AND d.research_run_id = v.research_run_id
                WHERE s.destination_id = NEW.destination_id
                  AND s.status = 'awaiting_assessment'
                  AND v.id = NEW.verification_id
                  AND v.status = 'completed'
                  AND d.id = NEW.discovery_id
                  AND d.verification_pending = false
                  AND v.research_run_id = NEW.research_run_id
           ) THEN
            RAISE EXCEPTION
                'Invalid evidence assessment claim';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Running -> running is only the one-shot execution-start marker.
     */
    IF OLD.status = 'running'
       AND NEW.status = 'running' THEN

        IF NEW.ownership_token IS DISTINCT FROM OLD.ownership_token
           OR NEW.claimed_at IS DISTINCT FROM OLD.claimed_at
           OR NEW.lease_expires_at IS DISTINCT FROM OLD.lease_expires_at
           OR NEW.failure_count <> OLD.failure_count
           OR NEW.attempt_count <> OLD.attempt_count
           OR NEW.retry_at IS DISTINCT FROM OLD.retry_at
           OR NEW.completed_at IS DISTINCT FROM OLD.completed_at
           OR OLD.executing_at IS NOT NULL
           OR NEW.executing_at IS NULL
           OR OLD.lease_expires_at <= clock_timestamp() THEN
            RAISE EXCEPTION
                'Evidence assessment ownership cannot be replaced or restarted';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Retry/exhaustion consumes exactly one assessment failure.
     */
    IF OLD.status = 'running'
       AND NEW.status IN ('retry_wait', 'exhausted') THEN

        IF NEW.failure_count <> OLD.failure_count + 1
           OR NEW.attempt_count <> OLD.attempt_count
           OR NEW.ownership_token IS NOT NULL
           OR NEW.claimed_at IS NOT NULL
           OR NEW.lease_expires_at IS NOT NULL
           OR NEW.executing_at IS NOT NULL
           OR (
                NEW.status = 'retry_wait'
                AND (
                    NEW.retry_at IS NULL
                    OR NEW.completed_at IS NOT NULL
                    OR NEW.failure_count >= 3
                )
           )
           OR (
                NEW.status = 'exhausted'
                AND (
                    NEW.retry_at IS NOT NULL
                    OR NEW.completed_at IS NULL
                    OR NEW.failure_count <> 3
                )
           ) THEN
            RAISE EXCEPTION
                'Invalid evidence assessment failure transition';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Successful completion is derived from persisted assessment decisions.
     */
    IF OLD.status = 'running'
       AND NEW.status = 'completed' THEN

        IF OLD.executing_at IS NULL
           OR OLD.lease_expires_at <= clock_timestamp()
           OR NEW.failure_count <> OLD.failure_count
           OR NEW.attempt_count <> OLD.attempt_count
           OR NEW.ownership_token IS NOT NULL
           OR NEW.claimed_at IS NOT NULL
           OR NEW.lease_expires_at IS NOT NULL
           OR NEW.executing_at IS NOT NULL
           OR NEW.retry_at IS NOT NULL
           OR NEW.completed_at IS NULL THEN
            RAISE EXCEPTION
                'Evidence assessment completion requires live exact ownership';
        END IF;

        SELECT
            r.research_scope,
            d.phase,
            v.verified_claim_count
        INTO
            research_scope,
            stored_phase,
            expected_verified_claims
        FROM destination_evidence_verifications v
        JOIN destination_research_discoveries d
          ON d.id = v.discovery_id
         AND d.destination_id = v.destination_id
         AND d.research_run_id = v.research_run_id
        JOIN destination_research_runs r
          ON r.id = v.research_run_id
         AND r.destination_id = v.destination_id
        JOIN destination_research_states s
          ON s.destination_id = v.destination_id
        WHERE v.id = NEW.verification_id
          AND v.destination_id = NEW.destination_id
          AND v.status = 'completed'
          AND d.id = NEW.discovery_id
          AND d.verification_pending = false
          AND r.id = NEW.research_run_id
          AND r.status = 'awaiting_verification'
          AND s.status = 'awaiting_assessment'
          AND s.assessment_verification_id = v.id;

        IF research_scope IS NULL
           OR stored_phase IS DISTINCT FROM NEW.phase THEN
            RAISE EXCEPTION
                'Evidence assessment completion lost its exact handoff';
        END IF;

        SELECT count(DISTINCT claim_hash)
        INTO expected_distinct_claims
        FROM destination_evidence_claims
        WHERE verification_id = NEW.verification_id;

        SELECT
            count(*),
            COALESCE(sum(supporting_claim_count), 0),
            count(*) FILTER (
                WHERE classification = 'exact_repeat'
            ),
            count(*) FILTER (
                WHERE classification = 'semantic_repeat'
            ),
            count(*) FILTER (
                WHERE classification = 'baseline_fact'
            ),
            count(*) FILTER (
                WHERE classification = 'new_nonmeaningful'
            ),
            count(*) FILTER (
                WHERE classification = 'new_meaningful'
            )
        INTO
            assessed_distinct_claims,
            assessed_supporting_claims,
            exact_count,
            semantic_count,
            baseline_count,
            new_nonmeaningful_count,
            new_meaningful_count
        FROM destination_evidence_assessment_claims
        WHERE assessment_id = NEW.id;

        IF NEW.verified_claim_count
                IS DISTINCT FROM expected_verified_claims
           OR NEW.distinct_claim_count
                IS DISTINCT FROM expected_distinct_claims
           OR assessed_distinct_claims
                IS DISTINCT FROM expected_distinct_claims
           OR assessed_supporting_claims
                IS DISTINCT FROM expected_verified_claims
           OR NEW.exact_repeat_claim_count
                IS DISTINCT FROM exact_count
           OR NEW.semantic_repeat_claim_count
                IS DISTINCT FROM semantic_count
           OR NEW.baseline_claim_count
                IS DISTINCT FROM baseline_count
           OR NEW.new_nonmeaningful_claim_count
                IS DISTINCT FROM new_nonmeaningful_count
           OR NEW.new_meaningful_claim_count
                IS DISTINCT FROM new_meaningful_count THEN
            RAISE EXCEPTION
                'Evidence assessment completion requires complete exact claim accounting';
        END IF;

        /*
         * Baseline establishes destination knowledge.
         *
         * It is not itself interpreted as a new destination change.
         */
        IF research_scope = 'baseline' THEN
            IF NEW.phase <> 'primary'
               OR NEW.outcome <> 'baseline_complete'
               OR NEW.meaningful_change_detected
               OR exact_count <> 0
               OR semantic_count <> 0
               OR new_nonmeaningful_count <> 0
               OR new_meaningful_count <> 0
               OR baseline_count <> expected_distinct_claims THEN
                RAISE EXCEPTION
                    'Baseline assessment must remain baseline evidence';
            END IF;

        ELSIF research_scope = 'recent_changes' THEN
            IF baseline_count <> 0 THEN
                RAISE EXCEPTION
                    'Recent assessment cannot classify baseline facts';
            END IF;

            IF new_meaningful_count > 0 THEN
                IF NEW.outcome <> 'meaningful_change'
                   OR NOT NEW.meaningful_change_detected THEN
                    RAISE EXCEPTION
                        'Meaningful assessment outcome must be evidence derived';
                END IF;

            ELSIF (
                new_nonmeaningful_count > 0
            ) THEN
                IF NEW.outcome <> 'no_meaningful_change'
                   OR NEW.meaningful_change_detected THEN
                    RAISE EXCEPTION
                        'Nonmeaningful new evidence cannot claim a meaningful change';
                END IF;

            ELSE
                IF NEW.outcome <> 'no_usable_evidence'
                   OR NEW.meaningful_change_detected THEN
                    RAISE EXCEPTION
                        'Repeat-only evidence must remain no usable evidence';
                END IF;
            END IF;

        ELSE
            RAISE EXCEPTION
                'Unknown assessment research scope';
        END IF;

        /*
         * Any model-assisted decision must leave bounded model provenance.
         */
        IF EXISTS (
            SELECT 1
            FROM destination_evidence_assessment_claims
            WHERE assessment_id = NEW.id
              AND decision_method = 'model_assisted'
        )
        AND (
            NEW.model_provider IS NULL
            OR NEW.model_name IS NULL
        ) THEN
            RAISE EXCEPTION
                'Model-assisted assessment requires model provenance';
        END IF;

        RETURN NEW;
    END IF;

    RAISE EXCEPTION
        'Invalid evidence assessment transition';
END;
$$;

CREATE TRIGGER protect_destination_evidence_assessment
BEFORE INSERT OR UPDATE OR DELETE
ON destination_evidence_assessments
FOR EACH ROW
EXECUTE FUNCTION guard_destination_evidence_assessment();


/*
 * ATTEMPT AUDIT
 */
CREATE FUNCTION guard_destination_evidence_assessment_attempt()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION
            'Evidence assessment attempt audit cannot be deleted';
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'running'
           OR NEW.executing_at IS NOT NULL
           OR NOT EXISTS (
                SELECT 1
                FROM destination_evidence_assessments a
                WHERE a.id = NEW.assessment_id
                  AND a.status = 'running'
                  AND a.ownership_token = NEW.ownership_token
                  AND a.attempt_count = NEW.attempt_number
                  AND a.claimed_at = NEW.claimed_at
                  AND a.lease_expires_at = NEW.lease_expires_at
           ) THEN
            RAISE EXCEPTION
                'Evidence assessment attempt requires exact ownership';
        END IF;

        RETURN NEW;
    END IF;

    IF OLD.status <> 'running' THEN
        RAISE EXCEPTION
            'Terminal evidence assessment attempt is immutable';
    END IF;

    IF ROW(
        NEW.assessment_id,
        NEW.ownership_token,
        NEW.attempt_number,
        NEW.claimed_at,
        NEW.lease_expires_at,
        NEW.created_at
    )
    IS DISTINCT FROM
    ROW(
        OLD.assessment_id,
        OLD.ownership_token,
        OLD.attempt_number,
        OLD.claimed_at,
        OLD.lease_expires_at,
        OLD.created_at
    ) THEN
        RAISE EXCEPTION
            'Evidence assessment attempt provenance is immutable';
    END IF;

    IF NEW.status = 'running' THEN
        IF OLD.executing_at IS NOT NULL
           OR NEW.executing_at IS NULL
           OR NEW.completed_at IS NOT NULL
           OR NEW.failure_code IS NOT NULL THEN
            RAISE EXCEPTION
                'Evidence assessment attempt cannot restart execution';
        END IF;

        RETURN NEW;
    END IF;

    IF NEW.status NOT IN (
        'completed',
        'failed',
        'expired'
    )
       OR NEW.completed_at IS NULL THEN
        RAISE EXCEPTION
            'Invalid evidence assessment attempt transition';
    END IF;

    IF OLD.executing_at IS NOT NULL
       AND NEW.executing_at IS DISTINCT FROM OLD.executing_at THEN
        RAISE EXCEPTION
            'Evidence assessment attempt execution start is immutable';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER protect_destination_evidence_assessment_attempt
BEFORE INSERT OR UPDATE OR DELETE
ON destination_evidence_assessment_attempts
FOR EACH ROW
EXECUTE FUNCTION guard_destination_evidence_assessment_attempt();


/*
 * Parent and attempt ownership must always agree at transaction commit.
 */
CREATE FUNCTION ensure_destination_evidence_assessment_attempt_ownership()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    assessment_key bigint;
    a destination_evidence_assessments;
BEGIN
    IF TG_TABLE_NAME = 'destination_evidence_assessments' THEN
        assessment_key := NEW.id;
    ELSE
        assessment_key := NEW.assessment_id;
    END IF;

    SELECT *
    INTO a
    FROM destination_evidence_assessments
    WHERE id = assessment_key;

    IF a.status = 'running' THEN
        IF NOT EXISTS (
            SELECT 1
            FROM destination_evidence_assessment_attempts t
            WHERE t.assessment_id = a.id
              AND t.status = 'running'
              AND t.ownership_token = a.ownership_token
              AND t.attempt_number = a.attempt_count
              AND t.claimed_at = a.claimed_at
              AND t.lease_expires_at = a.lease_expires_at
              AND t.executing_at IS NOT DISTINCT FROM a.executing_at
        ) THEN
            RAISE EXCEPTION
                'Assessment and attempt ownership must commit together';
        END IF;

    ELSIF EXISTS (
        SELECT 1
        FROM destination_evidence_assessment_attempts
        WHERE assessment_id = a.id
          AND status = 'running'
    ) THEN
        RAISE EXCEPTION
            'Inactive assessment cannot retain an active attempt';
    END IF;

    RETURN NULL;
END;
$$;

CREATE CONSTRAINT TRIGGER require_destination_evidence_assessment_attempt
AFTER INSERT OR UPDATE
ON destination_evidence_assessments
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION ensure_destination_evidence_assessment_attempt_ownership();

CREATE CONSTRAINT TRIGGER require_destination_evidence_assessment_parent
AFTER INSERT OR UPDATE
ON destination_evidence_assessment_attempts
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION ensure_destination_evidence_assessment_attempt_ownership();


/*
 * DISTINCT CLAIM DECISION GUARD
 *
 * Guarantees that the model/policy can classify only facts that really
 * exist in the exact completed verification.
 */
CREATE FUNCTION guard_destination_evidence_assessment_claim()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    current_claim destination_evidence_claims;
    current_verification destination_evidence_verifications;
    research_scope varchar(30);
    representative_id bigint;
    exact_support_count integer;
BEGIN
    IF TG_OP <> 'INSERT' THEN
        RAISE EXCEPTION
            'Persisted evidence assessment decisions are immutable';
    END IF;

    /*
     * Only the currently executing assessment owner can persist decisions.
     */
    IF NOT EXISTS (
        SELECT 1
        FROM destination_evidence_assessments a
        JOIN destination_evidence_assessment_attempts t
          ON t.assessment_id = a.id
         AND t.ownership_token = a.ownership_token
         AND t.attempt_number = a.attempt_count
        WHERE a.id = NEW.assessment_id
          AND a.verification_id = NEW.verification_id
          AND a.destination_id = NEW.destination_id
          AND a.status = 'running'
          AND a.ownership_token = NEW.ownership_token
          AND a.executing_at IS NOT NULL
          AND a.lease_expires_at > clock_timestamp()
          AND t.id = NEW.attempt_id
          AND t.status = 'running'
          AND t.executing_at IS NOT NULL
    ) THEN
        RAISE EXCEPTION
            'Assessment decision requires active exact ownership';
    END IF;

    SELECT *
    INTO current_claim
    FROM destination_evidence_claims
    WHERE id = NEW.evidence_claim_id
      AND verification_id = NEW.verification_id
      AND destination_id = NEW.destination_id;

    IF current_claim.id IS NULL
       OR current_claim.claim_hash IS DISTINCT FROM NEW.claim_hash
       OR current_claim.category IS DISTINCT FROM NEW.category THEN
        RAISE EXCEPTION
            'Assessment decision must reference its exact verified claim';
    END IF;

    /*
     * One deterministic representative row per distinct current hash.
     */
    SELECT
        min(id),
        count(*)
    INTO
        representative_id,
        exact_support_count
    FROM destination_evidence_claims
    WHERE verification_id = NEW.verification_id
      AND destination_id = NEW.destination_id
      AND claim_hash = NEW.claim_hash;

    IF NEW.evidence_claim_id <> representative_id
       OR NEW.supporting_claim_count <> exact_support_count THEN
        RAISE EXCEPTION
            'Assessment claim representative and support count must be deterministic';
    END IF;

    SELECT *
    INTO current_verification
    FROM destination_evidence_verifications
    WHERE id = NEW.verification_id
      AND destination_id = NEW.destination_id
      AND status = 'completed';

    IF current_verification.id IS NULL THEN
        RAISE EXCEPTION
            'Assessment requires finalized verified evidence';
    END IF;

    SELECT r.research_scope
    INTO research_scope
    FROM destination_research_runs r
    JOIN destination_evidence_assessments a
      ON a.research_run_id = r.id
     AND a.destination_id = r.destination_id
    WHERE a.id = NEW.assessment_id;

    /*
     * Baseline evidence establishes knowledge.
     * It is never rewritten as a destination change.
     */
    IF research_scope = 'baseline' THEN
        IF NEW.classification <> 'baseline_fact'
           OR NEW.decision_method <> 'baseline_policy'
           OR NEW.matched_prior_claim_id IS NOT NULL THEN
            RAISE EXCEPTION
                'Baseline evidence must remain baseline evidence';
        END IF;

        RETURN NEW;
    END IF;

    IF research_scope <> 'recent_changes' THEN
        RAISE EXCEPTION
            'Unknown assessment research scope';
    END IF;

    IF NEW.classification = 'baseline_fact' THEN
        RAISE EXCEPTION
            'Recent evidence cannot be classified as baseline';
    END IF;

    /*
     * Exact repeats are deterministic and cannot be delegated to a model.
     */
    IF NEW.classification = 'exact_repeat' THEN
        IF NEW.matched_prior_claim_id IS NULL
           OR NEW.decision_method <> 'exact_hash'
           OR NOT EXISTS (
                SELECT 1
                FROM destination_evidence_claims previous_claim
                JOIN destination_evidence_verifications previous_verification
                  ON previous_verification.id =
                     previous_claim.verification_id
                WHERE previous_claim.id =
                      NEW.matched_prior_claim_id
                  AND previous_claim.destination_id =
                      NEW.destination_id
                  AND previous_claim.claim_hash =
                      NEW.claim_hash
                  AND previous_verification.status =
                      'completed'
                  AND previous_verification.id <>
                      NEW.verification_id
                  AND (
                        previous_verification.completed_at
                            < current_verification.completed_at
                        OR (
                            previous_verification.completed_at
                                = current_verification.completed_at
                            AND previous_verification.id
                                < current_verification.id
                        )
                  )
           ) THEN
            RAISE EXCEPTION
                'Exact repeat requires exact prior finalized evidence';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * A current claim with an exact historical hash can never be promoted
     * to semantic/new evidence by model output.
     */
    IF EXISTS (
        SELECT 1
        FROM destination_evidence_claims previous_claim
        JOIN destination_evidence_verifications previous_verification
          ON previous_verification.id =
             previous_claim.verification_id
        WHERE previous_claim.destination_id =
              NEW.destination_id
          AND previous_claim.claim_hash =
              NEW.claim_hash
          AND previous_verification.status =
              'completed'
          AND previous_verification.id <>
              NEW.verification_id
          AND (
                previous_verification.completed_at
                    < current_verification.completed_at
                OR (
                    previous_verification.completed_at
                        = current_verification.completed_at
                    AND previous_verification.id
                        < current_verification.id
                )
          )
    ) THEN
        RAISE EXCEPTION
            'Exact historical evidence cannot be classified as new';
    END IF;

    /*
     * Semantic repeat must reference real earlier finalized evidence for
     * the same destination, but DB intentionally does not pretend to prove
     * semantic equivalence itself.
     *
     * The model-assisted assessment layer must supply that classification.
     */
    IF NEW.classification = 'semantic_repeat' THEN
        IF NEW.matched_prior_claim_id IS NULL
           OR NEW.decision_method <> 'model_assisted'
           OR NOT EXISTS (
                SELECT 1
                FROM destination_evidence_claims previous_claim
                JOIN destination_evidence_verifications previous_verification
                  ON previous_verification.id =
                     previous_claim.verification_id
                WHERE previous_claim.id =
                      NEW.matched_prior_claim_id
                  AND previous_claim.destination_id =
                      NEW.destination_id
                  AND previous_claim.claim_hash <>
                      NEW.claim_hash
                  AND previous_verification.status =
                      'completed'
                  AND previous_verification.id <>
                      NEW.verification_id
                  AND (
                        previous_verification.completed_at
                            < current_verification.completed_at
                        OR (
                            previous_verification.completed_at
                                = current_verification.completed_at
                            AND previous_verification.id
                                < current_verification.id
                        )
                  )
           ) THEN
            RAISE EXCEPTION
                'Semantic repeat requires bounded prior finalized evidence';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Genuinely new evidence must be model-assessed and cannot fabricate
     * a historical match.
     */
    IF NEW.classification IN (
        'new_nonmeaningful',
        'new_meaningful'
    ) THEN
        IF NEW.decision_method <> 'model_assisted'
           OR NEW.matched_prior_claim_id IS NOT NULL THEN
            RAISE EXCEPTION
                'New evidence classification requires model-assisted current evidence';
        END IF;

        RETURN NEW;
    END IF;

    RAISE EXCEPTION
        'Invalid evidence assessment classification';
END;
$$;

CREATE TRIGGER protect_destination_evidence_assessment_claim
BEFORE INSERT OR UPDATE OR DELETE
ON destination_evidence_assessment_claims
FOR EACH ROW
EXECUTE FUNCTION guard_destination_evidence_assessment_claim();
SQL);
    }

    public function down(): void
    {
        /*
         * Forward-only by design.
         *
         * Assessment audit/provenance must not silently disappear from a
         * production research history.
         */
        throw new \LogicException(
            'Forward-only migration: preserve research evidence assessment ownership and audit history.'
        );
    }
};