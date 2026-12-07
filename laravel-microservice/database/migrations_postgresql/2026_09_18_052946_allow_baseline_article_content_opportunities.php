<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_content_opportunity_row()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
DECLARE
    e content_opportunity_evaluations%ROWTYPE;
    a content_opportunity_attempts%ROWTYPE;
    m content_opportunity_inputs%ROWTYPE;
    c jsonb;
    n integer;
    meaningful boolean := false;
    baseline boolean;
    urgent_allowed boolean := false;
BEGIN
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    PERFORM 1 FROM content_inventory_scopes WHERE destination_id=NEW.destination_id FOR UPDATE;

    SELECT * INTO STRICT e
    FROM content_opportunity_evaluations
    WHERE id=NEW.evaluation_id
    FOR UPDATE;

    SELECT * INTO STRICT a
    FROM content_opportunity_attempts
    WHERE id=NEW.attempt_id;

    SELECT * INTO STRICT m
    FROM content_opportunity_inputs
    WHERE attempt_id=NEW.attempt_id;

    IF e.status<>'running'
        OR a.status<>'running'
        OR a.ownership_token<>e.ownership_token
        OR a.attempt_number<>e.attempt_count
        OR a.input_token<>m.input_token
        OR a.executing_at IS NULL
        OR e.lease_expires_at<=clock_timestamp()
        OR NEW.created_at>=e.lease_expires_at
        OR NEW.created_at<a.executing_at
        OR NOT content_finalization_processable(e.finalization_id)
        OR m.inventory_snapshot_id IS DISTINCT FROM NEW.inventory_snapshot_id
        OR NEW.locale IS DISTINCT FROM (
            CASE WHEN NEW.action='update' THEN
                (
                    SELECT x->>'locale'
                    FROM jsonb_array_elements(m.payload->'candidates') x
                    WHERE (x->>'id')::bigint=NEW.target_existing_content_id
                )
            ELSE NULL END
        )
        OR m.payload IS DISTINCT FROM build_content_opportunity_input(
            e.id,
            m.inventory_snapshot_id,
            m.frozen_at
        )
        OR NOT EXISTS (
            SELECT 1
            FROM content_inventory_scopes s
            JOIN content_inventory_snapshots v
                ON v.id=s.current_snapshot_id
            WHERE s.destination_id=e.destination_id
                AND v.id=m.inventory_snapshot_id
                AND v.valid_until>clock_timestamp()
                AND v.valid_until>NEW.created_at
                AND v.status='complete'
        )
    THEN
        RAISE EXCEPTION 'stale or mismatched opportunity input';
    END IF;

    SELECT count(DISTINCT value)
    INTO n
    FROM jsonb_array_elements(NEW.evidence_claim_ids);

    IF n<>jsonb_array_length(NEW.evidence_claim_ids) THEN
        RAISE EXCEPTION 'duplicate evidence';
    END IF;

    baseline := (m.payload->'finalization'->>'research_scope')='baseline';

    FOR c IN
        SELECT value
        FROM jsonb_array_elements(NEW.evidence_claim_ids)
    LOOP
        IF jsonb_typeof(c)<>'number'
            OR c::text !~ '^[1-9][0-9]*$'
            OR NOT EXISTS (
                SELECT 1
                FROM jsonb_array_elements(m.payload->'claims') x
                WHERE (x->>'evidence_claim_id')::bigint=c::text::bigint
            )
        THEN
            RAISE EXCEPTION 'evidence outside exact eligible manifest';
        END IF;
    END LOOP;

    SELECT
        EXISTS (
            SELECT 1
            FROM jsonb_array_elements(m.payload->'claims') x
            WHERE NEW.evidence_claim_ids @> jsonb_build_array(
                (x->>'evidence_claim_id')::bigint
            )
            AND x->>'classification'='new_meaningful'
        ),
        EXISTS (
            SELECT 1
            FROM jsonb_array_elements(m.payload->'claims') x
            WHERE NEW.evidence_claim_ids @> jsonb_build_array(
                (x->>'evidence_claim_id')::bigint
            )
            AND x->>'classification'='new_meaningful'
            AND x->>'category' IN ('access_update','operating_change')
            AND (x->>'event_date')::date
                BETWEEN (m.frozen_at AT TIME ZONE 'UTC')::date-1
                AND (m.frozen_at AT TIME ZONE 'UTC')::date+3
        )
    INTO meaningful, urgent_allowed;

    IF NEW.priority='urgent' AND NOT urgent_allowed
        OR NEW.priority='high' AND NOT meaningful
        OR (NOT baseline AND NOT meaningful AND NEW.priority<>'low')
    THEN
        RAISE EXCEPTION 'unsupported content priority';
    END IF;

    IF NEW.action='update' THEN
        IF NOT EXISTS (
            SELECT 1
            FROM jsonb_array_elements(m.payload->'candidates') x
            WHERE (x->>'id')::bigint=NEW.target_existing_content_id
                AND x->>'content_type'=NEW.content_type
        )
        THEN
            RAISE EXCEPTION 'update target outside exact type candidates';
        END IF;

        IF NOT meaningful AND NEW.content_type='article' THEN
            RAISE EXCEPTION 'article requires meaningful evidence';
        END IF;
    ELSE
        IF m.payload->'policy'->'create_blocked_types' ? NEW.content_type
            OR (
                baseline
                AND NEW.content_type NOT IN (
                    'destination_guide',
                    'destination_page',
                    'article'
                )
            )
            OR (NOT baseline AND NOT meaningful)
        THEN
            RAISE EXCEPTION 'create conflicts with inventory or evidence policy';
        END IF;
    END IF;

    IF NEW.reason_code<>content_opportunity_reason(
            e.id,
            NEW.action,
            NEW.evidence_claim_ids
        )
        OR NEW.subject_fingerprint<>content_opportunity_fingerprint(
            NEW.destination_id,
            NEW.locale,
            NEW.content_type,
            NEW.action,
            NEW.target_existing_content_id,
            NEW.evidence_claim_ids
        )
        OR EXISTS (
            SELECT 1
            FROM content_opportunities o
            WHERE o.evaluation_id=e.id
                AND o.content_type=NEW.content_type
                AND (
                    NEW.content_type IN (
                        'destination_guide',
                        'destination_page',
                        'faq'
                    )
                    OR (
                        NEW.action='update'
                        AND o.action='update'
                        AND o.target_existing_content_id=
                            NEW.target_existing_content_id
                    )
                )
        )
        OR (
            SELECT count(*)
            FROM content_opportunities
            WHERE evaluation_id=e.id
        )>=4
    THEN
        RAISE EXCEPTION 'invalid reason, fingerprint, duplicate or excessive opportunity';
    END IF;

    RETURN NEW;
END
$function$;
SQL);
    }

    public function down(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        // Fence concurrent creates between the history check and policy replacement.
        DB::statement('LOCK TABLE content_opportunities IN SHARE ROW EXCLUSIVE MODE');
        $hasBaselineArticleCreates = DB::table('content_opportunities as o')
            ->join(
                'content_opportunity_evaluations as e',
                'e.id',
                '=',
                'o.evaluation_id'
            )
            ->join(
                'destination_research_finalizations as f',
                'f.id',
                '=',
                'e.finalization_id'
            )
            ->join(
                'destination_research_runs as r',
                'r.id',
                '=',
                'f.research_run_id'
            )
            ->where('o.action', 'create')
            ->where('o.content_type', 'article')
            ->where('r.research_scope', 'baseline')
            ->exists();

        if ($hasBaselineArticleCreates) {
            throw new RuntimeException(
                'Cannot restore the old baseline policy while baseline article opportunities exist.'
            );
        }

        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_content_opportunity_row()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
DECLARE
    e content_opportunity_evaluations%ROWTYPE;
    a content_opportunity_attempts%ROWTYPE;
    m content_opportunity_inputs%ROWTYPE;
    c jsonb;
    n integer;
    meaningful boolean := false;
    baseline boolean;
    urgent_allowed boolean := false;
BEGIN
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    PERFORM 1 FROM content_inventory_scopes WHERE destination_id=NEW.destination_id FOR UPDATE;

    SELECT * INTO STRICT e FROM content_opportunity_evaluations
    WHERE id=NEW.evaluation_id FOR UPDATE;

    SELECT * INTO STRICT a FROM content_opportunity_attempts
    WHERE id=NEW.attempt_id;

    SELECT * INTO STRICT m FROM content_opportunity_inputs
    WHERE attempt_id=NEW.attempt_id;

    IF e.status<>'running'
        OR a.status<>'running'
        OR a.ownership_token<>e.ownership_token
        OR a.attempt_number<>e.attempt_count
        OR a.input_token<>m.input_token
        OR a.executing_at IS NULL
        OR e.lease_expires_at<=clock_timestamp()
        OR NEW.created_at>=e.lease_expires_at
        OR NEW.created_at<a.executing_at
        OR NOT content_finalization_processable(e.finalization_id)
        OR m.inventory_snapshot_id IS DISTINCT FROM NEW.inventory_snapshot_id
        OR NEW.locale IS DISTINCT FROM (
            CASE WHEN NEW.action='update' THEN
                (
                    SELECT x->>'locale'
                    FROM jsonb_array_elements(m.payload->'candidates') x
                    WHERE (x->>'id')::bigint=NEW.target_existing_content_id
                )
            ELSE NULL END
        )
        OR m.payload IS DISTINCT FROM build_content_opportunity_input(
            e.id,
            m.inventory_snapshot_id,
            m.frozen_at
        )
        OR NOT EXISTS (
            SELECT 1
            FROM content_inventory_scopes s
            JOIN content_inventory_snapshots v
                ON v.id=s.current_snapshot_id
            WHERE s.destination_id=e.destination_id
                AND v.id=m.inventory_snapshot_id
                AND v.valid_until>clock_timestamp()
                AND v.valid_until>NEW.created_at
                AND v.status='complete'
        )
    THEN
        RAISE EXCEPTION 'stale or mismatched opportunity input';
    END IF;

    SELECT count(DISTINCT value)
    INTO n
    FROM jsonb_array_elements(NEW.evidence_claim_ids);

    IF n<>jsonb_array_length(NEW.evidence_claim_ids) THEN
        RAISE EXCEPTION 'duplicate evidence';
    END IF;

    baseline := (m.payload->'finalization'->>'research_scope')='baseline';

    FOR c IN
        SELECT value
        FROM jsonb_array_elements(NEW.evidence_claim_ids)
    LOOP
        IF jsonb_typeof(c)<>'number'
            OR c::text !~ '^[1-9][0-9]*$'
            OR NOT EXISTS (
                SELECT 1
                FROM jsonb_array_elements(m.payload->'claims') x
                WHERE (x->>'evidence_claim_id')::bigint=c::text::bigint
            )
        THEN
            RAISE EXCEPTION 'evidence outside exact eligible manifest';
        END IF;
    END LOOP;

    SELECT
        EXISTS (
            SELECT 1
            FROM jsonb_array_elements(m.payload->'claims') x
            WHERE NEW.evidence_claim_ids @> jsonb_build_array(
                (x->>'evidence_claim_id')::bigint
            )
            AND x->>'classification'='new_meaningful'
        ),
        EXISTS (
            SELECT 1
            FROM jsonb_array_elements(m.payload->'claims') x
            WHERE NEW.evidence_claim_ids @> jsonb_build_array(
                (x->>'evidence_claim_id')::bigint
            )
            AND x->>'classification'='new_meaningful'
            AND x->>'category' IN ('access_update','operating_change')
            AND (x->>'event_date')::date
                BETWEEN (m.frozen_at AT TIME ZONE 'UTC')::date-1
                AND (m.frozen_at AT TIME ZONE 'UTC')::date+3
        )
    INTO meaningful, urgent_allowed;

    IF NEW.priority='urgent' AND NOT urgent_allowed
        OR NEW.priority='high' AND NOT meaningful
        OR (NOT baseline AND NOT meaningful AND NEW.priority<>'low')
    THEN
        RAISE EXCEPTION 'unsupported content priority';
    END IF;

    IF NEW.action='update' THEN
        IF NOT EXISTS (
            SELECT 1
            FROM jsonb_array_elements(m.payload->'candidates') x
            WHERE (x->>'id')::bigint=NEW.target_existing_content_id
                AND x->>'content_type'=NEW.content_type
        )
        THEN
            RAISE EXCEPTION 'update target outside exact type candidates';
        END IF;

        IF NOT meaningful AND NEW.content_type='article' THEN
            RAISE EXCEPTION 'article requires meaningful evidence';
        END IF;
    ELSE
        IF m.payload->'policy'->'create_blocked_types' ? NEW.content_type
            OR (
                baseline
                AND NEW.content_type NOT IN (
                    'destination_guide',
                    'destination_page'
                )
            )
            OR (NOT baseline AND NOT meaningful)
        THEN
            RAISE EXCEPTION 'create conflicts with inventory or evidence policy';
        END IF;
    END IF;

    IF NEW.reason_code<>content_opportunity_reason(
            e.id,
            NEW.action,
            NEW.evidence_claim_ids
        )
        OR NEW.subject_fingerprint<>content_opportunity_fingerprint(
            NEW.destination_id,
            NEW.locale,
            NEW.content_type,
            NEW.action,
            NEW.target_existing_content_id,
            NEW.evidence_claim_ids
        )
        OR EXISTS (
            SELECT 1
            FROM content_opportunities o
            WHERE o.evaluation_id=e.id
                AND o.content_type=NEW.content_type
                AND (
                    NEW.content_type IN (
                        'destination_guide',
                        'destination_page',
                        'faq'
                    )
                    OR (
                        NEW.action='update'
                        AND o.action='update'
                        AND o.target_existing_content_id=
                            NEW.target_existing_content_id
                    )
                )
        )
        OR (
            SELECT count(*)
            FROM content_opportunities
            WHERE evaluation_id=e.id
        )>=4
    THEN
        RAISE EXCEPTION 'invalid reason, fingerprint, duplicate or excessive opportunity';
    END IF;

    RETURN NEW;
END
$function$;
SQL);
    }
};
