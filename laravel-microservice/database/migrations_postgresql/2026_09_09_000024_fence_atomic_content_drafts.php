<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE FUNCTION guard_content_generation_attempt() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE e content_generation_evaluations%ROWTYPE;
BEGIN
    IF TG_OP='DELETE' THEN RAISE EXCEPTION 'content generation attempt audit cannot be deleted'; END IF;
    SELECT * INTO STRICT e FROM content_generation_evaluations WHERE id=NEW.evaluation_id;
    IF TG_OP='INSERT' THEN
        IF NEW.status<>'running' OR NEW.completed_at IS NOT NULL OR NEW.executing_at IS NOT NULL OR NEW.input_token IS NOT NULL
           OR e.status<>'running' OR e.ownership_token IS DISTINCT FROM NEW.ownership_token OR e.attempt_count<>NEW.attempt_number
           OR e.claimed_at IS DISTINCT FROM NEW.claimed_at OR e.lease_expires_at IS DISTINCT FROM NEW.lease_expires_at THEN
            RAISE EXCEPTION 'generation attempt must bind the exact owned evaluation';
        END IF;
        RETURN NEW;
    END IF;
    IF OLD.status<>'running' THEN RAISE EXCEPTION 'terminal generation attempt is immutable'; END IF;
    IF ROW(NEW.evaluation_id,NEW.ownership_token,NEW.attempt_number,NEW.claimed_at,NEW.lease_expires_at)
       IS DISTINCT FROM ROW(OLD.evaluation_id,OLD.ownership_token,OLD.attempt_number,OLD.claimed_at,OLD.lease_expires_at) THEN
        RAISE EXCEPTION 'generation attempt identity is immutable';
    END IF;
    IF NEW.status='running' THEN
        IF OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL OR NEW.input_token IS NULL THEN
            RAISE EXCEPTION 'generation attempt can begin execution once';
        END IF;
    ELSE
        IF NEW.completed_at IS NULL OR NEW.completed_at<COALESCE(OLD.executing_at,OLD.claimed_at) THEN
            RAISE EXCEPTION 'terminal generation attempt requires completion time';
        END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_generation_attempt_guard BEFORE INSERT OR UPDATE OR DELETE ON content_generation_attempts
FOR EACH ROW EXECUTE FUNCTION guard_content_generation_attempt();

CREATE FUNCTION guard_content_generation_input_insert() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE a content_generation_attempts%ROWTYPE; e content_generation_evaluations%ROWTYPE; r content_generation_requests%ROWTYPE;
BEGIN
    SELECT * INTO STRICT a FROM content_generation_attempts WHERE id=NEW.attempt_id;
    SELECT * INTO STRICT e FROM content_generation_evaluations WHERE id=NEW.evaluation_id;
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=NEW.request_id;
    IF a.evaluation_id<>e.id OR e.request_id<>r.id OR a.status<>'running' OR a.executing_at IS NULL
       OR a.input_token IS DISTINCT FROM NEW.input_token OR a.ownership_token IS DISTINCT FROM e.ownership_token
       OR NEW.property_snapshot_id IS DISTINCT FROM r.property_snapshot_id OR NEW.opportunity_id IS DISTINCT FROM r.opportunity_id THEN
        RAISE EXCEPTION 'generation input must freeze exact owned source identities';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM content_generation_policy_state s WHERE s.singleton AND s.policy_id=NEW.policy_id) THEN
        RAISE EXCEPTION 'generation input requires active immutable policy';
    END IF;
    IF r.request_kind='property' AND NOT EXISTS (SELECT 1 FROM property_snapshots p WHERE p.id=r.property_snapshot_id AND p.is_current) THEN
        RAISE EXCEPTION 'generation input cannot freeze a stale property snapshot';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_generation_input_insert_guard BEFORE INSERT ON content_generation_inputs
FOR EACH ROW EXECUTE FUNCTION guard_content_generation_input_insert();

CREATE FUNCTION guard_content_draft_insert() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE r content_generation_requests%ROWTYPE; e content_generation_evaluations%ROWTYPE; i content_generation_inputs%ROWTYPE;
BEGIN
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=NEW.request_id;
    SELECT * INTO STRICT e FROM content_generation_evaluations WHERE id=NEW.evaluation_id;
    SELECT * INTO STRICT i FROM content_generation_inputs WHERE attempt_id=NEW.attempt_id;
    IF e.status<>'running' OR e.request_id<>r.id OR i.evaluation_id<>e.id OR i.request_id<>r.id
       OR NEW.destination_id<>r.destination_id OR NEW.property_snapshot_id IS DISTINCT FROM r.property_snapshot_id
       OR NEW.opportunity_id IS DISTINCT FROM r.opportunity_id OR NEW.target_content_id IS DISTINCT FROM r.target_content_id OR NEW.locale<>r.locale OR NEW.action<>r.action
       OR NEW.content_type<>r.content_type OR NEW.generation_mode<>r.generation_mode
       OR NEW.review_status<>'needs_review' OR NEW.publication_status<>'not_published' THEN
        RAISE EXCEPTION 'draft must preserve exact generation request and remain unpublished';
    END IF;
    IF r.request_kind='property' AND NOT EXISTS (SELECT 1 FROM property_snapshots p WHERE p.id=r.property_snapshot_id AND p.is_current) THEN
        RAISE EXCEPTION 'stale property output cannot become a draft';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_draft_insert_guard BEFORE INSERT ON content_drafts FOR EACH ROW EXECUTE FUNCTION guard_content_draft_insert();

CREATE FUNCTION guard_content_generation_policy_state() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP='DELETE' THEN RAISE EXCEPTION 'active content generation policy cannot be deleted'; END IF;
    IF NEW.singleton IS DISTINCT FROM true OR NOT EXISTS (SELECT 1 FROM content_generation_policies WHERE id=NEW.policy_id) THEN
        RAISE EXCEPTION 'invalid content generation policy activation';
    END IF;
    IF TG_OP='UPDATE' AND NEW.policy_id=OLD.policy_id THEN
        RAISE EXCEPTION 'policy activation must advance to a distinct immutable policy';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER content_generation_policy_state_guard BEFORE INSERT OR UPDATE OR DELETE ON content_generation_policy_state
FOR EACH ROW EXECUTE FUNCTION guard_content_generation_policy_state();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: ownership fencing and draft audit are production history.');
    }
};
