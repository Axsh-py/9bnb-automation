<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
-- A completed legacy plan cannot be edited or reopened. Permit one audited
-- v1 -> v2 replacement in the SAME editorial revision before generation binds.
ALTER TABLE seo_content_plan_evaluations ADD COLUMN supersedes_evaluation_id bigint UNIQUE
    REFERENCES seo_content_plan_evaluations(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_evaluations DROP CONSTRAINT seo_content_plan_evaluations_editorial_revision_id_key;
CREATE UNIQUE INDEX seo_one_original_revision_evaluation ON seo_content_plan_evaluations(editorial_revision_id)
    WHERE supersedes_evaluation_id IS NULL;

CREATE FUNCTION guard_seo_editorial_correction() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE previous seo_content_plan_evaluations%ROWTYPE; active_policy jsonb;
BEGIN
    IF NEW.supersedes_evaluation_id IS NULL THEN RETURN NEW; END IF;
    PERFORM 1 FROM seo_content_planning_policy_state WHERE id FOR SHARE;
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    SELECT * INTO STRICT previous FROM seo_content_plan_evaluations WHERE id=NEW.supersedes_evaluation_id;
    SELECT p.payload INTO active_policy FROM seo_content_planning_policy_state s
        JOIN seo_content_planning_policies p ON p.id=s.policy_id WHERE s.id;
    IF NEW.editorial_revision_id IS NULL OR NEW.editorial_revision_id IS DISTINCT FROM previous.editorial_revision_id
        OR NEW.opportunity_id<>previous.opportunity_id OR NEW.destination_id<>previous.destination_id
        OR previous.status<>'completed' OR previous.supersedes_evaluation_id IS NOT NULL
        OR NEW.created_at<previous.completed_at
        OR active_policy->>'version' IS DISTINCT FROM 'seo-planning-v2'
        OR NOT COALESCE((active_policy->>'enabled')::boolean,false)
        OR NOT EXISTS (SELECT 1 FROM seo_content_plans plan JOIN seo_content_planning_policies policy ON policy.id=plan.policy_id
            WHERE plan.evaluation_id=previous.id AND policy.payload->>'version'='seo-planning-v1')
        OR EXISTS (SELECT 1 FROM content_generation_requests WHERE editorial_revision_id=NEW.editorial_revision_id)
    THEN RAISE EXCEPTION 'SEO correction requires an unbound completed legacy revision plan and active locale policy'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER seo_editorial_correction_guard BEFORE INSERT ON seo_content_plan_evaluations
    FOR EACH ROW EXECUTE FUNCTION guard_seo_editorial_correction();

-- Only the newest evaluation can be due. Existing lease, terminal and ownership
-- triggers are retained verbatim, including immutable supersession identity.
CREATE OR REPLACE FUNCTION seo_plan_due(oid bigint,at_time timestamptz,revision_id bigint) RETURNS boolean LANGUAGE sql STABLE AS $$
    SELECT EXISTS (SELECT 1 FROM content_opportunities o JOIN content_opportunity_evaluations upstream ON upstream.id=o.evaluation_id AND upstream.status='completed'
        JOIN destinations d ON d.id=o.destination_id AND d.status='active'
        JOIN seo_content_planning_policy_state ps ON ps.id
        JOIN seo_content_planning_policies p ON p.id=ps.policy_id AND (p.payload->>'enabled')::boolean
        LEFT JOIN LATERAL (SELECT candidate.* FROM seo_content_plan_evaluations candidate
            WHERE candidate.opportunity_id=o.id AND candidate.editorial_revision_id IS NOT DISTINCT FROM revision_id
            ORDER BY candidate.id DESC LIMIT 1) e ON true
        LEFT JOIN content_inventory_scopes s ON s.destination_id=o.destination_id
        WHERE o.id=oid AND (revision_id IS NULL OR EXISTS (SELECT 1 FROM content_editorial_revisions r JOIN content_drafts draft ON draft.id=r.parent_draft_id WHERE r.id=revision_id AND draft.opportunity_id=o.id))
        AND (e.id IS NULL OR e.status='pending'
            OR (e.status='running' AND e.lease_expires_at<=at_time)
            OR (e.status='retry_wait' AND e.retry_at<=at_time)
            OR (e.status='policy_wait' AND e.retry_at<=at_time AND e.waiting_policy_id IS DISTINCT FROM ps.policy_id)
            OR (e.status IN ('inventory_wait','reconciliation_required') AND e.retry_at<=at_time
                AND (e.waiting_snapshot_id IS DISTINCT FROM s.current_snapshot_id OR e.waiting_policy_id IS DISTINCT FROM ps.policy_id))))
$$;

CREATE FUNCTION guard_current_revision_seo_context() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE revision_id bigint; plan seo_content_plans%ROWTYPE; active_version text; plan_version text;
BEGIN
    SELECT editorial_revision_id INTO revision_id FROM content_generation_requests WHERE id=NEW.request_id;
    IF revision_id IS NULL THEN RETURN NEW; END IF;
    SELECT * INTO STRICT plan FROM seo_content_plans WHERE id=NEW.seo_plan_id;
    SELECT payload->>'version' INTO plan_version FROM seo_content_planning_policies WHERE id=plan.policy_id;
    SELECT p.payload->>'version' INTO active_version FROM seo_content_planning_policy_state s
        JOIN seo_content_planning_policies p ON p.id=s.policy_id WHERE s.id;
    IF plan.evaluation_id IS DISTINCT FROM (SELECT id FROM seo_content_plan_evaluations
        WHERE editorial_revision_id=revision_id ORDER BY id DESC LIMIT 1)
        OR (active_version='seo-planning-v2' AND plan_version='seo-planning-v1')
    THEN RAISE EXCEPTION 'generation must use the current locale-safe revision SEO plan'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER revision_seo_quality_context BEFORE INSERT ON content_generation_contexts
    FOR EACH ROW EXECUTE FUNCTION guard_current_revision_seo_context();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve legacy plans and their immutable editorial correction lineage.');
    }
};
