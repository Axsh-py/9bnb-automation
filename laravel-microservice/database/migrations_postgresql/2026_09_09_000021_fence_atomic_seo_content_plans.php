<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_attempt_reason_semantics CHECK (
    (status IN ('running','completed') AND reason_code IS NULL)
    OR (status='expired' AND reason_code='lease_expired')
    OR (status='failed' AND reason_code IN ('worker_failed','dispatch_failed','planner_unavailable','planner_configuration',
        'planner_rate_limited','planner_timeout','planner_invalid_response','planner_upstream_unavailable','planner_response_too_large'))
    OR (status='deferred' AND reason_code IN ('feature_disabled','policy_unavailable','locale_policy_unavailable','target_locale_unavailable',
        'content_type_disabled','inventory_unavailable','inventory_changed','policy_changed','destination_unavailable','target_unavailable',
        'target_identity_changed','singleton_conflict','slug_collision','unsafe_source_data'))
    OR (status='discarded' AND reason_code IN ('feature_disabled','inventory_changed','policy_changed'))
);
CREATE FUNCTION seo_plan_due(oid bigint, at_time timestamptz) RETURNS boolean LANGUAGE sql STABLE AS $$
    SELECT EXISTS (SELECT 1 FROM content_opportunities o JOIN content_opportunity_evaluations upstream ON upstream.id=o.evaluation_id AND upstream.status='completed'
        JOIN destinations d ON d.id=o.destination_id AND d.status='active'
        JOIN seo_content_planning_policy_state ps ON ps.id
        JOIN seo_content_planning_policies p ON p.id=ps.policy_id AND (p.payload->>'enabled')::boolean
        LEFT JOIN seo_content_plan_evaluations e ON e.opportunity_id=o.id
        LEFT JOIN content_inventory_scopes s ON s.destination_id=o.destination_id
        WHERE o.id=oid AND (e.id IS NULL OR e.status='pending'
            OR (e.status='running' AND e.lease_expires_at<=at_time)
            OR (e.status='retry_wait' AND e.retry_at<=at_time)
            OR (e.status='policy_wait' AND e.retry_at<=at_time AND e.waiting_policy_id IS DISTINCT FROM ps.policy_id)
            OR (e.status IN ('inventory_wait','reconciliation_required') AND e.retry_at<=at_time
                AND (e.waiting_snapshot_id IS DISTINCT FROM s.current_snapshot_id OR e.waiting_policy_id IS DISTINCT FROM ps.policy_id))))
$$;
CREATE FUNCTION seo_release_state(attempt_status text, reason text, failures integer, maximum integer) RETURNS text LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE WHEN failures>=maximum THEN 'exhausted'
        WHEN reason='inventory_unavailable' THEN 'inventory_wait'
        WHEN reason IN ('policy_unavailable','locale_policy_unavailable','target_locale_unavailable','content_type_disabled') THEN 'policy_wait'
        WHEN reason IN ('target_unavailable','target_identity_changed','singleton_conflict','slug_collision') THEN 'reconciliation_required'
        ELSE 'retry_wait' END
$$;
CREATE FUNCTION guard_seo_plan_evaluation() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE o content_opportunities%ROWTYPE; p seo_content_planning_policies%ROWTYPE;
BEGIN
    PERFORM 1 FROM seo_content_planning_policy_state WHERE id FOR SHARE;
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    SELECT * INTO STRICT o FROM content_opportunities WHERE id=NEW.opportunity_id;
    SELECT policy.* INTO p FROM seo_content_planning_policy_state state JOIN seo_content_planning_policies policy ON policy.id=state.policy_id WHERE state.id;
    IF o.destination_id<>NEW.destination_id OR NOT EXISTS (SELECT 1 FROM content_opportunity_evaluations WHERE id=o.evaluation_id AND status='completed')
        THEN RAISE EXCEPTION 'planning requires exact immutable completed opportunity'; END IF;
    IF TG_OP='INSERT' THEN
        IF NEW.status<>'pending' OR NEW.attempt_count<>0 OR NEW.failure_count<>0 OR NEW.reason_code IS NOT NULL
            OR p.id IS NULL OR NEW.max_failures<>(p.payload->>'max_failures')::int
            OR NEW.waiting_policy_id IS NOT NULL OR NEW.waiting_snapshot_id IS NOT NULL
        THEN RAISE EXCEPTION 'new planning evaluation must start pending'; END IF;
        RETURN NEW;
    END IF;
    IF OLD.status IN ('completed','exhausted') OR
        (to_jsonb(NEW)-ARRAY['status','ownership_token','claimed_at','lease_expires_at','executing_at','attempt_count','failure_count','retry_at','completed_at','reason_code','waiting_policy_id','waiting_snapshot_id'])
        IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['status','ownership_token','claimed_at','lease_expires_at','executing_at','attempt_count','failure_count','retry_at','completed_at','reason_code','waiting_policy_id','waiting_snapshot_id'])
    THEN RAISE EXCEPTION 'immutable planning identity or completed audit'; END IF;
    IF NEW.claimed_at<o.created_at OR NEW.completed_at<o.created_at THEN RAISE EXCEPTION 'plan cannot predate opportunity'; END IF;
    IF NEW.status='running' THEN
        IF OLD.status='running' THEN
            IF OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL OR OLD.lease_expires_at<=clock_timestamp()
                OR (to_jsonb(NEW)-'executing_at') IS DISTINCT FROM (to_jsonb(OLD)-'executing_at') THEN RAISE EXCEPTION 'one-shot planning execution'; END IF;
        ELSE
            IF NOT seo_plan_due(NEW.opportunity_id,NEW.claimed_at) OR NEW.attempt_count<>OLD.attempt_count+1 OR NEW.failure_count<>OLD.failure_count
                OR NEW.executing_at IS NOT NULL OR NEW.reason_code IS NOT NULL OR NEW.waiting_policy_id IS NOT NULL OR NEW.waiting_snapshot_id IS NOT NULL
                OR NEW.lease_expires_at<=clock_timestamp() OR NEW.lease_expires_at<>NEW.claimed_at+make_interval(secs=>(p.payload->>'lease_seconds')::int)
                OR EXISTS (SELECT 1 FROM destination_research_runs WHERE run_token=NEW.ownership_token)
                OR EXISTS (SELECT 1 FROM destination_evidence_verification_attempts WHERE ownership_token=NEW.ownership_token)
                OR EXISTS (SELECT 1 FROM destination_evidence_assessment_attempts WHERE ownership_token=NEW.ownership_token)
                OR EXISTS (SELECT 1 FROM destination_research_fallback_attempts WHERE ownership_token=NEW.ownership_token)
                OR EXISTS (SELECT 1 FROM content_opportunity_attempts WHERE ownership_token=NEW.ownership_token)
            THEN RAISE EXCEPTION 'invalid independent planning claim'; END IF;
        END IF;
    ELSIF OLD.status<>'running' OR NEW.status='pending' OR NEW.attempt_count<>OLD.attempt_count
        OR NEW.failure_count NOT BETWEEN OLD.failure_count AND OLD.failure_count+1 THEN RAISE EXCEPTION 'invalid planning release';
    END IF;
    IF NEW.status='completed' AND (OLD.executing_at IS NULL OR OLD.lease_expires_at<=clock_timestamp()
        OR NEW.completed_at>=OLD.lease_expires_at OR NEW.completed_at<OLD.executing_at OR NEW.failure_count<>OLD.failure_count)
    THEN RAISE EXCEPTION 'stale planning completion'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER seo_evaluation_guard BEFORE INSERT OR UPDATE ON seo_content_plan_evaluations FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_evaluation();
CREATE FUNCTION guard_seo_plan_attempt() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e seo_content_plan_evaluations%ROWTYPE; p seo_content_planning_policies%ROWTYPE;
BEGIN
    SELECT * INTO STRICT e FROM seo_content_plan_evaluations WHERE id=NEW.evaluation_id FOR UPDATE;
    SELECT * INTO STRICT p FROM seo_content_planning_policies WHERE id=NEW.policy_id;
    IF e.status<>'running' OR e.ownership_token<>NEW.ownership_token OR e.attempt_count<>NEW.attempt_number
        OR e.claimed_at<>NEW.claimed_at OR e.lease_expires_at<>NEW.lease_expires_at
        OR NEW.lease_expires_at<>NEW.claimed_at+make_interval(secs=>(p.payload->>'lease_seconds')::int)
    THEN RAISE EXCEPTION 'attempt requires exact planning owner and policy'; END IF;
    IF TG_OP='INSERT' THEN
        IF NEW.status<>'running' OR NEW.executing_at IS NOT NULL OR NEW.policy_id IS DISTINCT FROM (SELECT policy_id FROM seo_content_planning_policy_state WHERE id)
            THEN RAISE EXCEPTION 'attempt requires active policy'; END IF;
    ELSE
        IF OLD.status<>'running' OR
            (to_jsonb(NEW)-ARRAY['status','executing_at','input_token','completed_at','reason_code']) IS DISTINCT FROM
            (to_jsonb(OLD)-ARRAY['status','executing_at','input_token','completed_at','reason_code']) THEN RAISE EXCEPTION 'immutable planning attempt'; END IF;
        IF NEW.status='running' THEN
            IF OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL OR NEW.executing_at<>e.executing_at OR e.lease_expires_at<=clock_timestamp()
                THEN RAISE EXCEPTION 'one-shot planning attempt'; END IF;
        ELSIF NEW.executing_at IS DISTINCT FROM OLD.executing_at OR NEW.input_token IS DISTINCT FROM OLD.input_token
            OR (NEW.status='expired' AND (NEW.completed_at<e.lease_expires_at OR NEW.reason_code<>'lease_expired'))
            OR (NEW.status<>'expired' AND (e.lease_expires_at<=clock_timestamp() OR NEW.completed_at>=e.lease_expires_at))
            OR (NEW.status='completed' AND NEW.executing_at IS NULL) THEN RAISE EXCEPTION 'invalid terminal planning attempt';
        END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER seo_attempt_guard BEFORE INSERT OR UPDATE ON seo_content_plan_attempts FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_attempt();
CREATE FUNCTION guard_seo_plan_input() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e seo_content_plan_evaluations%ROWTYPE; a seo_content_plan_attempts%ROWTYPE; expected jsonb;
BEGIN
    PERFORM 1 FROM seo_content_planning_policy_state WHERE id FOR SHARE;
    SELECT * INTO STRICT e FROM seo_content_plan_evaluations WHERE id=NEW.evaluation_id FOR UPDATE;
    SELECT * INTO STRICT a FROM seo_content_plan_attempts WHERE id=NEW.attempt_id;
    PERFORM 1 FROM content_inventory_scopes WHERE destination_id=e.destination_id FOR UPDATE;
    IF e.status<>'running' OR a.status<>'running' OR a.ownership_token<>e.ownership_token OR a.attempt_number<>e.attempt_count
        OR a.input_token IS DISTINCT FROM NEW.input_token OR a.executing_at IS NULL OR a.executing_at<>NEW.frozen_at
        OR e.executing_at<>NEW.frozen_at OR e.lease_expires_at<=clock_timestamp() OR a.policy_id<>NEW.policy_id
        OR NEW.policy_id IS DISTINCT FROM (SELECT policy_id FROM seo_content_planning_policy_state WHERE id)
        OR seo_planning_reason(e.opportunity_id,NEW.policy_id,NEW.inventory_snapshot_id,NEW.frozen_at) IS NOT NULL
    THEN RAISE EXCEPTION 'input requires exact live planning context'; END IF;
    expected:=build_seo_content_plan_input(e.id,NEW.policy_id,NEW.inventory_snapshot_id);
    IF NEW.payload IS DISTINCT FROM expected OR jsonb_array_length(expected->'claims') NOT BETWEEN 1 AND 100
        OR expected->'allowed_search_intents' IS NULL OR expected->'allowed_schema_intents' IS NULL
    THEN RAISE EXCEPTION 'planning input must match exact bounded persisted truth'; END IF;
    NEW.input_hash:=encode(sha256(convert_to(NEW.payload::text,'UTF8')),'hex');
    RETURN NEW;
END $$;
CREATE TRIGGER seo_input_guard BEFORE INSERT ON seo_content_plan_inputs FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_input();
CREATE FUNCTION seo_input_current(m seo_content_plan_inputs, at_time timestamptz) RETURNS boolean LANGUAGE sql STABLE AS $$
    SELECT m.policy_id IS NOT DISTINCT FROM (SELECT policy_id FROM seo_content_planning_policy_state WHERE id)
        AND seo_planning_reason((SELECT opportunity_id FROM seo_content_plan_evaluations WHERE id=m.evaluation_id),m.policy_id,m.inventory_snapshot_id,at_time) IS NULL
        AND m.payload IS NOT DISTINCT FROM build_seo_content_plan_input(m.evaluation_id,m.policy_id,m.inventory_snapshot_id)
$$;
CREATE FUNCTION guard_seo_plan_row() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e seo_content_plan_evaluations%ROWTYPE; a seo_content_plan_attempts%ROWTYPE; m seo_content_plan_inputs%ROWTYPE; o content_opportunities%ROWTYPE;
BEGIN
    PERFORM 1 FROM seo_content_planning_policy_state WHERE id FOR SHARE;
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    PERFORM 1 FROM content_inventory_scopes WHERE destination_id=NEW.destination_id FOR UPDATE;
    SELECT * INTO STRICT e FROM seo_content_plan_evaluations WHERE id=NEW.evaluation_id FOR UPDATE;
    SELECT * INTO STRICT a FROM seo_content_plan_attempts WHERE id=NEW.attempt_id;
    SELECT * INTO STRICT m FROM seo_content_plan_inputs WHERE attempt_id=NEW.attempt_id;
    SELECT * INTO STRICT o FROM content_opportunities WHERE id=e.opportunity_id;
    IF e.status<>'running' OR a.status<>'running' OR a.evaluation_id<>e.id OR a.ownership_token<>e.ownership_token OR a.attempt_number<>e.attempt_count
        OR a.executing_at IS NULL OR a.input_token<>m.input_token OR e.lease_expires_at<=clock_timestamp()
        OR NEW.created_at>=e.lease_expires_at OR NEW.created_at<a.executing_at OR NEW.created_txid<>txid_current()
        OR NOT seo_input_current(m,NEW.created_at) OR NEW.opportunity_id<>o.id OR NEW.destination_id<>o.destination_id
        OR NEW.action<>o.action OR NEW.content_type<>o.content_type OR NEW.locale IS DISTINCT FROM m.payload->>'locale'
        OR NEW.inventory_snapshot_id<>m.inventory_snapshot_id OR NEW.policy_id<>m.policy_id
        OR NEW.target_content_id IS DISTINCT FROM seo_current_target(o.id,m.inventory_snapshot_id)
        OR (NEW.action='create' AND NEW.slug_candidate IS DISTINCT FROM seo_slug_candidate(o.id,m.inventory_snapshot_id,(m.payload->'policy'->'limits'->>'slug')::int))
        OR NEW.provider<>(CASE WHEN m.payload->'policy'->>'mode'='deterministic' THEN 'deterministic' ELSE 'anthropic' END)
        OR NEW.model_name IS DISTINCT FROM (CASE WHEN NEW.provider='anthropic' THEN m.payload->'policy'->>'model' ELSE NULL END)
        OR NOT seo_validate_response(m.payload,NEW.response)
    THEN RAISE EXCEPTION 'invalid, stale or ungrounded SEO plan'; END IF;
    NEW.response_hash:=encode(sha256(convert_to(NEW.response::text,'UTF8')),'hex');
    RETURN NEW;
END $$;
CREATE TRIGGER seo_plan_guard BEFORE INSERT ON seo_content_plans FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_row();
CREATE FUNCTION guard_seo_plan_child() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE p seo_content_plans%ROWTYPE; f record; expected_kind text;
BEGIN
    SELECT * INTO STRICT p FROM seo_content_plans WHERE id=NEW.plan_id;
    IF p.created_txid<>txid_current() OR NOT EXISTS (SELECT 1 FROM seo_content_plan_evaluations e JOIN seo_content_plan_attempts a ON a.evaluation_id=e.id
        WHERE e.id=p.evaluation_id AND a.id=p.attempt_id AND e.status='running' AND a.status='running'
            AND a.ownership_token=e.ownership_token AND e.lease_expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'children require exact live plan transaction'; END IF;
    IF TG_TABLE_NAME='seo_content_plan_evidence' THEN
        IF NEW.opportunity_id<>p.opportunity_id OR NOT EXISTS (SELECT 1 FROM content_opportunity_evidence b WHERE b.opportunity_id=p.opportunity_id
            AND b.evidence_claim_id=NEW.evidence_claim_id AND b.assessment_decision_id=NEW.assessment_decision_id)
            OR (NEW.field_path<>'source' AND NOT EXISTS (SELECT 1 FROM seo_plan_fields(p.response) binding WHERE binding.path=NEW.field_path
                AND binding.node->'evidence_claim_ids' @> jsonb_build_array(NEW.evidence_claim_id)))
        THEN RAISE EXCEPTION 'evidence outside exact opportunity and field'; END IF;
    ELSE
        expected_kind:=CASE TG_TABLE_NAME WHEN 'seo_content_plan_topics' THEN 'topic' WHEN 'seo_content_plan_faq_questions' THEN 'faq' ELSE NULL END;
        SELECT * INTO f FROM seo_plan_fields(p.response) x WHERE x.ordinal=NEW.position
            AND ((expected_kind IS NOT NULL AND x.kind=expected_kind) OR (expected_kind IS NULL AND x.kind IN ('h2','h3')));
        IF f.path IS NULL OR NEW.text IS DISTINCT FROM f.node->>'text' OR NEW.evidence_claim_ids IS DISTINCT FROM f.node->'evidence_claim_ids'
            THEN RAISE EXCEPTION 'child must match exact validated response'; END IF;
        IF TG_TABLE_NAME='seo_content_plan_sections' THEN
            IF NEW.parent_position IS DISTINCT FROM f.parent_position OR NEW.level<>(CASE WHEN f.kind='h2' THEN 2 ELSE 3 END)
                THEN RAISE EXCEPTION 'invalid outline hierarchy'; END IF;
        END IF;
    END IF;
    RETURN NEW;
END $$;

CREATE FUNCTION require_atomic_seo_plan() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE eid bigint; e seo_content_plan_evaluations%ROWTYPE; a seo_content_plan_attempts%ROWTYPE; p seo_content_plans%ROWTYPE;
    m seo_content_plan_inputs%ROWTYPE; n integer; failures integer; running integer; plans integer; expected integer; retry_seconds integer;
BEGIN
    IF TG_TABLE_NAME='seo_content_plan_evaluations' THEN eid:=NEW.id;
    ELSIF TG_TABLE_NAME IN ('seo_content_plan_topics','seo_content_plan_sections','seo_content_plan_faq_questions','seo_content_plan_evidence')
        THEN SELECT evaluation_id INTO eid FROM seo_content_plans WHERE id=NEW.plan_id;
    ELSE eid:=NEW.evaluation_id; END IF;
    SELECT * INTO STRICT e FROM seo_content_plan_evaluations WHERE id=eid;
    SELECT count(*),count(*) FILTER (WHERE status IN ('failed','expired')),count(*) FILTER (WHERE status='running') INTO n,failures,running
        FROM seo_content_plan_attempts WHERE evaluation_id=eid;
    SELECT * INTO a FROM seo_content_plan_attempts WHERE evaluation_id=eid AND attempt_number=e.attempt_count;
    SELECT count(*) INTO plans FROM seo_content_plans WHERE evaluation_id=eid;
    IF e.attempt_count<>n OR e.failure_count<>failures OR
        (e.status='running' AND (running<>1 OR a.status<>'running' OR a.ownership_token IS DISTINCT FROM e.ownership_token
            OR a.executing_at IS DISTINCT FROM e.executing_at OR a.claimed_at<>e.claimed_at OR a.lease_expires_at<>e.lease_expires_at))
        OR (e.status<>'running' AND running<>0) THEN RAISE EXCEPTION 'planning attempt accounting mismatch'; END IF;
    IF a.executing_at IS NOT NULL AND NOT EXISTS (SELECT 1 FROM seo_content_plan_inputs WHERE attempt_id=a.id AND input_token=a.input_token)
        THEN RAISE EXCEPTION 'execution requires immutable input at commit'; END IF;
    IF e.status<>'completed' AND plans<>0 THEN RAISE EXCEPTION 'partial SEO plan commit forbidden'; END IF;
    IF e.status='completed' THEN
        SELECT * INTO STRICT p FROM seo_content_plans WHERE evaluation_id=eid;
        SELECT * INTO STRICT m FROM seo_content_plan_inputs WHERE attempt_id=a.id;
        IF plans<>1 OR a.status<>'completed' OR a.completed_at<>e.completed_at OR p.created_at<>e.completed_at OR p.attempt_id<>a.id
            OR NOT seo_input_current(m,e.completed_at) OR NOT seo_validate_response(m.payload,p.response)
            THEN RAISE EXCEPTION 'invalid atomic SEO completion'; END IF;
        IF (SELECT count(*) FROM seo_content_plan_topics WHERE plan_id=p.id)<>(SELECT count(*) FROM seo_plan_fields(p.response) WHERE kind='topic')
            OR (SELECT count(*) FROM seo_content_plan_sections WHERE plan_id=p.id)<>(SELECT count(*) FROM seo_plan_fields(p.response) WHERE kind IN ('h2','h3'))
            OR (SELECT count(*) FROM seo_content_plan_faq_questions WHERE plan_id=p.id)<>(SELECT count(*) FROM seo_plan_fields(p.response) WHERE kind='faq')
            THEN RAISE EXCEPTION 'incomplete structured SEO plan'; END IF;
        SELECT COALESCE(sum(jsonb_array_length(node->'evidence_claim_ids')),0)+(SELECT count(*) FROM content_opportunity_evidence WHERE opportunity_id=p.opportunity_id)
            INTO expected FROM seo_plan_fields(p.response);
        IF (SELECT count(*) FROM seo_content_plan_evidence WHERE plan_id=p.id)<>expected THEN RAISE EXCEPTION 'incomplete exact planning evidence'; END IF;
    ELSIF e.status NOT IN ('pending','running') THEN
        SELECT (payload->>'retry_seconds')::int INTO retry_seconds FROM seo_content_planning_policies WHERE id=a.policy_id;
        IF a.status NOT IN ('failed','expired','deferred','discarded') OR a.reason_code IS DISTINCT FROM e.reason_code
            OR e.status<>seo_release_state(a.status,a.reason_code,failures,e.max_failures)
            OR (e.status='exhausted' AND a.status NOT IN ('failed','expired'))
            OR (e.status<>'exhausted' AND e.retry_at<a.completed_at+make_interval(secs=>GREATEST(retry_seconds,300*GREATEST(1,failures))))
            THEN RAISE EXCEPTION 'planning release requires exact audit and bounded retry'; END IF;
    END IF;
    RETURN NULL;
END $$;
SQL);
        foreach (['seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence'] as $table) {
            DB::unprepared("CREATE TRIGGER {$table}_insert BEFORE INSERT ON {$table} FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_child()");
        }
        foreach (['seo_content_plan_evaluations', 'seo_content_plan_attempts', 'seo_content_plan_inputs', 'seo_content_plans', 'seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence'] as $table) {
            $event = in_array($table, ['seo_content_plan_evaluations', 'seo_content_plan_attempts'], true) ? 'INSERT OR UPDATE' : 'INSERT';
            DB::unprepared("CREATE CONSTRAINT TRIGGER {$table}_atomic AFTER {$event} ON {$table} DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_seo_plan()");
        }
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: do not disable planning ownership and atomic completion protection.');
    }
};
