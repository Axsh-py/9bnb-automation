<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE seo_content_planning_policies (
    id bigserial PRIMARY KEY,
    fingerprint char(64) NOT NULL UNIQUE,
    payload jsonb NOT NULL CHECK (jsonb_typeof(payload)='object' AND octet_length(payload::text)<=32768),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CHECK (fingerprint=encode(sha256(convert_to(payload::text,'UTF8')),'hex'))
);
CREATE TABLE seo_content_planning_policy_state (
    id boolean PRIMARY KEY DEFAULT true CHECK (id),
    policy_id bigint NOT NULL REFERENCES seo_content_planning_policies(id) ON DELETE RESTRICT
);
CREATE TABLE seo_content_plan_evaluations (
    id bigserial PRIMARY KEY,
    opportunity_id bigint NOT NULL UNIQUE REFERENCES content_opportunities(id) ON DELETE RESTRICT,
    destination_id bigint NOT NULL REFERENCES destinations(id) ON DELETE RESTRICT,
    status varchar(28) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','running','retry_wait','inventory_wait','policy_wait','reconciliation_required','completed','exhausted')),
    ownership_token uuid UNIQUE, claimed_at timestamptz, lease_expires_at timestamptz, executing_at timestamptz,
    attempt_count integer NOT NULL DEFAULT 0 CHECK (attempt_count>=0),
    failure_count integer NOT NULL DEFAULT 0 CHECK (failure_count>=0),
    max_failures integer NOT NULL CHECK (max_failures BETWEEN 1 AND 5 AND failure_count<=max_failures),
    retry_at timestamptz, completed_at timestamptz,
    reason_code varchar(48) CHECK (reason_code IN ('plan_created','feature_disabled','policy_unavailable','locale_policy_unavailable','target_locale_unavailable',
        'content_type_disabled','inventory_unavailable','inventory_changed','policy_changed','destination_unavailable','target_unavailable','target_identity_changed',
        'singleton_conflict','slug_collision','unsafe_source_data','lease_expired','worker_failed','dispatch_failed','planner_unavailable','planner_configuration',
        'planner_rate_limited','planner_timeout','planner_invalid_response','planner_upstream_unavailable','planner_response_too_large')),
    waiting_policy_id bigint REFERENCES seo_content_planning_policies(id) ON DELETE RESTRICT,
    waiting_snapshot_id bigint REFERENCES content_inventory_snapshots(id) ON DELETE RESTRICT,
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    UNIQUE(id,opportunity_id,destination_id),
    CHECK ((status='running' AND ownership_token IS NOT NULL AND claimed_at IS NOT NULL AND lease_expires_at IS NOT NULL AND lease_expires_at>claimed_at)
        OR (status<>'running' AND ownership_token IS NULL AND claimed_at IS NULL AND lease_expires_at IS NULL AND executing_at IS NULL)),
    CHECK ((status IN ('retry_wait','inventory_wait','policy_wait','reconciliation_required'))=(retry_at IS NOT NULL)),
    CHECK ((status IN ('completed','exhausted'))=(completed_at IS NOT NULL)),
    CHECK ((status='exhausted')=(failure_count=max_failures)),
    CHECK ((status='completed')=(reason_code IS NOT DISTINCT FROM 'plan_created')),
    CHECK (executing_at IS NULL OR (executing_at>=claimed_at AND executing_at<lease_expires_at))
);
CREATE INDEX seo_plan_dispatch_idx ON seo_content_plan_evaluations(status,retry_at,destination_id,opportunity_id);
CREATE TABLE seo_content_plan_attempts (
    id bigserial PRIMARY KEY,
    evaluation_id bigint NOT NULL REFERENCES seo_content_plan_evaluations(id) ON DELETE RESTRICT,
    policy_id bigint NOT NULL REFERENCES seo_content_planning_policies(id) ON DELETE RESTRICT,
    ownership_token uuid NOT NULL UNIQUE, attempt_number integer NOT NULL CHECK (attempt_number>0),
    status varchar(16) NOT NULL CHECK (status IN ('running','completed','failed','expired','deferred','discarded')),
    claimed_at timestamptz NOT NULL, lease_expires_at timestamptz NOT NULL,
    executing_at timestamptz, input_token uuid UNIQUE, completed_at timestamptz, reason_code varchar(48),
    UNIQUE(evaluation_id,attempt_number), UNIQUE(id,evaluation_id),
    CHECK (lease_expires_at>claimed_at AND lease_expires_at<=claimed_at+interval '5 minutes'),
    CHECK ((status='running')=(completed_at IS NULL)),
    CHECK ((status IN ('running','completed'))=(reason_code IS NULL)),
    CHECK ((executing_at IS NULL)=(input_token IS NULL)),
    CHECK (executing_at IS NULL OR (executing_at>=claimed_at AND executing_at<lease_expires_at)),
    CHECK (completed_at IS NULL OR completed_at>=COALESCE(executing_at,claimed_at))
);
CREATE UNIQUE INDEX seo_plan_one_running_attempt ON seo_content_plan_attempts(evaluation_id) WHERE status='running';
CREATE TABLE seo_content_plan_inputs (
    attempt_id bigint PRIMARY KEY,
    evaluation_id bigint NOT NULL,
    input_token uuid NOT NULL UNIQUE REFERENCES seo_content_plan_attempts(input_token) ON DELETE RESTRICT,
    policy_id bigint NOT NULL REFERENCES seo_content_planning_policies(id) ON DELETE RESTRICT,
    inventory_snapshot_id bigint NOT NULL REFERENCES content_inventory_snapshots(id) ON DELETE RESTRICT,
    frozen_at timestamptz NOT NULL,
    payload jsonb NOT NULL CHECK (jsonb_typeof(payload)='object' AND octet_length(payload::text)<=262144),
    input_hash char(64) NOT NULL CHECK (input_hash=encode(sha256(convert_to(payload::text,'UTF8')),'hex')),
    FOREIGN KEY(attempt_id,evaluation_id) REFERENCES seo_content_plan_attempts(id,evaluation_id) ON DELETE RESTRICT
);
CREATE TABLE seo_content_plans (
    id bigserial PRIMARY KEY,
    evaluation_id bigint NOT NULL UNIQUE,
    opportunity_id bigint NOT NULL UNIQUE,
    destination_id bigint NOT NULL,
    attempt_id bigint NOT NULL UNIQUE REFERENCES seo_content_plan_inputs(attempt_id) ON DELETE RESTRICT,
    inventory_snapshot_id bigint NOT NULL REFERENCES content_inventory_snapshots(id) ON DELETE RESTRICT,
    policy_id bigint NOT NULL REFERENCES seo_content_planning_policies(id) ON DELETE RESTRICT,
    locale varchar(35) NOT NULL CHECK (locale ~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$'),
    action varchar(8) NOT NULL CHECK (action IN ('create','update')),
    content_type varchar(24) NOT NULL CHECK (content_type IN ('destination_guide','destination_page','article','faq')),
    target_content_id bigint,
    preserve_existing_slug boolean NOT NULL,
    slug_candidate varchar(100) CHECK (slug_candidate ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
    provider varchar(30) NOT NULL CHECK (provider IN ('anthropic','deterministic')),
    model_name varchar(100),
    response jsonb NOT NULL CHECK (jsonb_typeof(response)='object' AND octet_length(response::text)<=65536),
    response_hash char(64) NOT NULL CHECK (response_hash=encode(sha256(convert_to(response::text,'UTF8')),'hex')),
    created_at timestamptz NOT NULL,
    created_txid bigint NOT NULL DEFAULT txid_current(),
    UNIQUE(id,opportunity_id),
    FOREIGN KEY(evaluation_id,opportunity_id,destination_id) REFERENCES seo_content_plan_evaluations(id,opportunity_id,destination_id) ON DELETE RESTRICT,
    FOREIGN KEY(target_content_id,inventory_snapshot_id) REFERENCES content_inventory_items(id,snapshot_id) ON DELETE RESTRICT,
    CHECK ((action='update' AND target_content_id IS NOT NULL AND preserve_existing_slug AND slug_candidate IS NULL)
        OR (action='create' AND target_content_id IS NULL AND NOT preserve_existing_slug AND slug_candidate IS NOT NULL)),
    CHECK ((provider='deterministic' AND model_name IS NULL) OR (provider='anthropic' AND model_name IS NOT NULL AND model_name ~ '^claude-[a-zA-Z0-9_.-]{1,80}$'))
);
CREATE INDEX seo_plan_destination_order ON seo_content_plans(destination_id,opportunity_id);
CREATE TABLE seo_content_plan_topics (
    plan_id bigint NOT NULL REFERENCES seo_content_plans(id) ON DELETE RESTRICT,
    position integer NOT NULL CHECK (position BETWEEN 0 AND 8),
    text varchar(120) NOT NULL CHECK (length(text)>0),
    normalized_text text GENERATED ALWAYS AS (lower(regexp_replace(btrim(text),'[[:space:]]+',' ','g'))) STORED,
    evidence_claim_ids jsonb NOT NULL CHECK (jsonb_typeof(evidence_claim_ids)='array'),
    PRIMARY KEY(plan_id,position), UNIQUE(plan_id,normalized_text)
);
CREATE TABLE seo_content_plan_sections (
    plan_id bigint NOT NULL REFERENCES seo_content_plans(id) ON DELETE RESTRICT,
    position integer NOT NULL CHECK (position BETWEEN 0 AND 59),
    parent_position integer,
    level integer NOT NULL CHECK (level IN (2,3)),
    text varchar(160) NOT NULL CHECK (length(text)>0),
    evidence_claim_ids jsonb NOT NULL CHECK (jsonb_typeof(evidence_claim_ids)='array'),
    PRIMARY KEY(plan_id,position),
    FOREIGN KEY(plan_id,parent_position) REFERENCES seo_content_plan_sections(plan_id,position) ON DELETE RESTRICT,
    CHECK ((level=2 AND parent_position IS NULL) OR (level=3 AND parent_position IS NOT NULL AND parent_position<position))
);
CREATE TABLE seo_content_plan_faq_questions (
    plan_id bigint NOT NULL REFERENCES seo_content_plans(id) ON DELETE RESTRICT,
    position integer NOT NULL CHECK (position BETWEEN 0 AND 7),
    text varchar(160) NOT NULL CHECK (length(text)>0),
    normalized_text text GENERATED ALWAYS AS (lower(regexp_replace(btrim(text),'[[:space:]]+',' ','g'))) STORED,
    evidence_claim_ids jsonb NOT NULL CHECK (jsonb_typeof(evidence_claim_ids)='array'),
    PRIMARY KEY(plan_id,position), UNIQUE(plan_id,normalized_text)
);
CREATE TABLE seo_content_plan_evidence (
    plan_id bigint NOT NULL,
    opportunity_id bigint NOT NULL,
    field_path varchar(100) NOT NULL,
    evidence_claim_id bigint NOT NULL,
    assessment_decision_id bigint NOT NULL REFERENCES destination_evidence_assessment_claims(id) ON DELETE RESTRICT,
    PRIMARY KEY(plan_id,field_path,evidence_claim_id),
    FOREIGN KEY(plan_id,opportunity_id) REFERENCES seo_content_plans(id,opportunity_id) ON DELETE RESTRICT,
    FOREIGN KEY(opportunity_id,evidence_claim_id) REFERENCES content_opportunity_evidence(opportunity_id,evidence_claim_id) ON DELETE RESTRICT
);
SQL);
        foreach (['seo_content_planning_policies', 'seo_content_plan_inputs', 'seo_content_plans', 'seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence'] as $table) {
            DB::unprepared("CREATE TRIGGER {$table}_immutable BEFORE UPDATE OR DELETE ON {$table} FOR EACH ROW EXECUTE FUNCTION content_audit_immutable()");
        }
        foreach (['seo_content_planning_policy_state', 'seo_content_plan_evaluations', 'seo_content_plan_attempts'] as $table) {
            DB::unprepared("CREATE TRIGGER {$table}_no_delete BEFORE DELETE ON {$table} FOR EACH ROW EXECUTE FUNCTION content_audit_immutable()");
        }
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: retain immutable planning policy, inputs and plan audit.');
    }
};
