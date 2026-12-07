<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE content_generation_policies (
    id bigserial PRIMARY KEY,
    fingerprint char(64) NOT NULL UNIQUE CHECK (fingerprint ~ '^[0-9a-f]{64}$'),
    version varchar(40) NOT NULL,
    provider varchar(30) NOT NULL CHECK (provider IN ('anthropic')),
    model_name varchar(100) NOT NULL CHECK (model_name ~ '^claude-[a-zA-Z0-9_.-]{1,80}$'),
    create_locale varchar(35) CHECK (create_locale ~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$'),
    policy jsonb NOT NULL CHECK (jsonb_typeof(policy)='object' AND octet_length(policy::text) <= 65536),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE content_generation_policy_state (
    singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
    policy_id bigint NOT NULL REFERENCES content_generation_policies(id) ON DELETE RESTRICT,
    activated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE content_generation_requests (
    id bigserial PRIMARY KEY,
    request_kind varchar(16) NOT NULL CHECK (request_kind IN ('property','opportunity')),
    destination_id bigint NOT NULL REFERENCES destinations(id) ON DELETE RESTRICT,
    property_snapshot_id bigint REFERENCES property_snapshots(id) ON DELETE RESTRICT,
    property_source_system varchar(80),
    property_source_id varchar(200),
    opportunity_id bigint REFERENCES content_opportunities(id) ON DELETE RESTRICT,
    target_content_id bigint REFERENCES content_inventory_items(id) ON DELETE RESTRICT,
    locale varchar(35) NOT NULL CHECK (locale ~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$'),
    action varchar(8) NOT NULL CHECK (action IN ('create','update')),
    content_type varchar(24) NOT NULL CHECK (content_type IN ('destination_guide','destination_page','article','faq')),
    generation_mode varchar(20) NOT NULL CHECK (generation_mode IN ('full_draft','update_patch')),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    UNIQUE(id,destination_id),
    CHECK ((request_kind='property') = (property_snapshot_id IS NOT NULL)),
    CHECK ((request_kind='property') = (property_source_system IS NOT NULL AND property_source_id IS NOT NULL)),
    CHECK ((request_kind='opportunity') = (opportunity_id IS NOT NULL)),
    CHECK (request_kind<>'property' OR (content_type='article' AND action='create' AND target_content_id IS NULL AND generation_mode='full_draft')),
    CHECK ((action='update') = (target_content_id IS NOT NULL)),
    CHECK ((action='update') = (generation_mode='update_patch'))
);
CREATE UNIQUE INDEX content_generation_one_property_snapshot ON content_generation_requests(property_snapshot_id) WHERE request_kind='property';
CREATE UNIQUE INDEX content_generation_one_opportunity ON content_generation_requests(opportunity_id) WHERE request_kind='opportunity';
CREATE INDEX content_generation_property_identity ON content_generation_requests(property_source_system,property_source_id,id) WHERE request_kind='property';

CREATE TABLE content_generation_evaluations (
    id bigserial PRIMARY KEY,
    request_id bigint NOT NULL UNIQUE REFERENCES content_generation_requests(id) ON DELETE RESTRICT,
    destination_id bigint NOT NULL REFERENCES destinations(id) ON DELETE RESTRICT,
    status varchar(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','running','retry_wait','completed','stale','exhausted')),
    ownership_token uuid UNIQUE,
    claimed_at timestamptz,
    lease_expires_at timestamptz,
    executing_at timestamptz,
    attempt_count integer NOT NULL DEFAULT 0 CHECK (attempt_count >= 0),
    failure_count integer NOT NULL DEFAULT 0 CHECK (failure_count BETWEEN 0 AND 3),
    retry_at timestamptz,
    completed_at timestamptz,
    reason_code varchar(48) CHECK (reason_code IN ('draft_created','feature_disabled','policy_unavailable','policy_changed','source_changed','seo_plan_changed','lease_expired','dispatch_failed','generator_unavailable','generator_configuration','generator_rate_limited','generator_timeout','generator_invalid_response','generator_upstream_unavailable','generator_response_too_large','duplicate_draft','thin_content','grounding_failed','worker_failed')),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    UNIQUE(id,request_id),
    UNIQUE(id,request_id,destination_id),
    CHECK ((status='running')=(ownership_token IS NOT NULL AND claimed_at IS NOT NULL AND lease_expires_at IS NOT NULL)),
    CHECK ((status='retry_wait')=(retry_at IS NOT NULL)),
    CHECK ((status IN ('completed','stale','exhausted'))=(completed_at IS NOT NULL)),
    CHECK ((status='exhausted')=(failure_count=3)),
    CHECK (status='running' OR executing_at IS NULL)
);
CREATE INDEX content_generation_dispatch_idx ON content_generation_evaluations(status,retry_at,id);
CREATE UNIQUE INDEX content_generation_one_running_destination ON content_generation_evaluations(destination_id) WHERE status='running';

CREATE TABLE content_generation_attempts (
    id bigserial PRIMARY KEY,
    evaluation_id bigint NOT NULL REFERENCES content_generation_evaluations(id) ON DELETE RESTRICT,
    ownership_token uuid NOT NULL UNIQUE,
    attempt_number integer NOT NULL CHECK (attempt_number > 0),
    status varchar(16) NOT NULL CHECK (status IN ('running','completed','failed','expired','deferred','discarded')),
    claimed_at timestamptz NOT NULL,
    lease_expires_at timestamptz NOT NULL CHECK (lease_expires_at > claimed_at AND lease_expires_at <= claimed_at + interval '5 minutes'),
    executing_at timestamptz,
    input_token uuid UNIQUE,
    completed_at timestamptz,
    reason_code varchar(48),
    UNIQUE(evaluation_id,attempt_number),
    UNIQUE(id,evaluation_id),
    CHECK ((status='running')=(completed_at IS NULL)),
    CHECK ((executing_at IS NULL)=(input_token IS NULL))
);
CREATE UNIQUE INDEX content_generation_one_running_attempt ON content_generation_attempts(evaluation_id) WHERE status='running';

CREATE TABLE content_generation_inputs (
    attempt_id bigint PRIMARY KEY,
    evaluation_id bigint NOT NULL,
    request_id bigint NOT NULL,
    input_token uuid NOT NULL UNIQUE REFERENCES content_generation_attempts(input_token) ON DELETE RESTRICT,
    policy_id bigint NOT NULL REFERENCES content_generation_policies(id) ON DELETE RESTRICT,
    property_snapshot_id bigint REFERENCES property_snapshots(id) ON DELETE RESTRICT,
    opportunity_id bigint REFERENCES content_opportunities(id) ON DELETE RESTRICT,
    frozen_at timestamptz NOT NULL,
    payload jsonb NOT NULL CHECK (jsonb_typeof(payload)='object' AND octet_length(payload::text)<=262144),
    input_hash char(64) NOT NULL CHECK (input_hash ~ '^[0-9a-f]{64}$'),
    FOREIGN KEY(attempt_id,evaluation_id) REFERENCES content_generation_attempts(id,evaluation_id) ON DELETE RESTRICT,
    FOREIGN KEY(evaluation_id,request_id) REFERENCES content_generation_evaluations(id,request_id) ON DELETE RESTRICT
);

CREATE FUNCTION set_content_generation_input_hash() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    NEW.input_hash := encode(sha256(convert_to(NEW.payload::text,'UTF8')),'hex');
    RETURN NEW;
END $$;

CREATE TRIGGER content_generation_input_hash
BEFORE INSERT ON content_generation_inputs
FOR EACH ROW EXECUTE FUNCTION set_content_generation_input_hash();

CREATE TABLE content_drafts (
    id bigserial PRIMARY KEY,
    request_id bigint NOT NULL UNIQUE REFERENCES content_generation_requests(id) ON DELETE RESTRICT,
    evaluation_id bigint NOT NULL UNIQUE,
    attempt_id bigint NOT NULL UNIQUE REFERENCES content_generation_inputs(attempt_id) ON DELETE RESTRICT,
    destination_id bigint NOT NULL REFERENCES destinations(id) ON DELETE RESTRICT,
    property_snapshot_id bigint REFERENCES property_snapshots(id) ON DELETE RESTRICT,
    opportunity_id bigint REFERENCES content_opportunities(id) ON DELETE RESTRICT,
    target_content_id bigint REFERENCES content_inventory_items(id) ON DELETE RESTRICT,
    locale varchar(35) NOT NULL,
    action varchar(8) NOT NULL CHECK (action IN ('create','update')),
    content_type varchar(24) NOT NULL CHECK (content_type IN ('destination_guide','destination_page','article','faq')),
    generation_mode varchar(20) NOT NULL CHECK (generation_mode IN ('full_draft','update_patch')),
    title varchar(140) NOT NULL CHECK (length(title) BETWEEN 3 AND 140),
    excerpt varchar(320) NOT NULL CHECK (length(excerpt) BETWEEN 20 AND 320),
    body_markdown text NOT NULL CHECK (length(body_markdown) BETWEEN 500 AND 20000),
    body_hash char(64) NOT NULL UNIQUE CHECK (body_hash ~ '^[0-9a-f]{64}$'),
    word_count integer NOT NULL CHECK (word_count BETWEEN 50 AND 4000),
    max_prior_similarity numeric(5,4) NOT NULL DEFAULT 0 CHECK (max_prior_similarity BETWEEN 0 AND 1),
    provider varchar(30) NOT NULL CHECK (provider='anthropic'),
    model_name varchar(100) NOT NULL CHECK (model_name ~ '^claude-[a-zA-Z0-9_.-]{1,80}$'),
    review_status varchar(16) NOT NULL DEFAULT 'draft' CHECK (review_status IN ('draft','needs_review','approved','rejected')),
    publication_status varchar(16) NOT NULL DEFAULT 'not_published' CHECK (publication_status='not_published'),
    created_at timestamptz NOT NULL,
    FOREIGN KEY(evaluation_id,request_id,destination_id) REFERENCES content_generation_evaluations(id,request_id,destination_id) ON DELETE RESTRICT
);
CREATE INDEX content_drafts_destination_idx ON content_drafts(destination_id,created_at,id);
CREATE INDEX content_drafts_property_idx ON content_drafts(property_snapshot_id,id) WHERE property_snapshot_id IS NOT NULL;

CREATE TABLE content_draft_sections (
    id bigserial PRIMARY KEY,
    draft_id bigint NOT NULL REFERENCES content_drafts(id) ON DELETE RESTRICT,
    position integer NOT NULL CHECK (position BETWEEN 0 AND 9),
    heading varchar(160) NOT NULL CHECK (length(heading) BETWEEN 2 AND 160),
    paragraphs jsonb NOT NULL CHECK (jsonb_typeof(paragraphs)='array' AND jsonb_array_length(paragraphs) BETWEEN 1 AND 4),
    UNIQUE(draft_id,position)
);
CREATE TABLE content_draft_groundings (
    id bigserial PRIMARY KEY,
    draft_id bigint NOT NULL REFERENCES content_drafts(id) ON DELETE RESTRICT,
    section_position integer NOT NULL,
    paragraph_position integer NOT NULL CHECK (paragraph_position BETWEEN 0 AND 3),
    source_kind varchar(20) NOT NULL CHECK (source_kind IN ('evidence_claim','property_fact')),
    evidence_claim_id bigint REFERENCES destination_evidence_claims(id) ON DELETE RESTRICT,
    property_fact_path varchar(100),
    FOREIGN KEY(draft_id,section_position) REFERENCES content_draft_sections(draft_id,position) ON DELETE RESTRICT,
    CHECK ((source_kind='evidence_claim')=(evidence_claim_id IS NOT NULL)),
    CHECK ((source_kind='property_fact')=(property_fact_path IS NOT NULL))
);
CREATE UNIQUE INDEX content_draft_grounding_claim_uq ON content_draft_groundings(draft_id,section_position,paragraph_position,evidence_claim_id) WHERE evidence_claim_id IS NOT NULL;
CREATE UNIQUE INDEX content_draft_grounding_fact_uq ON content_draft_groundings(draft_id,section_position,paragraph_position,property_fact_path) WHERE property_fact_path IS NOT NULL;
CREATE TABLE content_draft_link_intents (
    draft_id bigint NOT NULL REFERENCES content_drafts(id) ON DELETE RESTRICT,
    position integer NOT NULL CHECK (position BETWEEN 0 AND 15),
    target_kind varchar(24) NOT NULL CHECK (target_kind IN ('origin_property','related_property','destination_content')),
    property_snapshot_id bigint REFERENCES property_snapshots(id) ON DELETE RESTRICT,
    inventory_item_id bigint REFERENCES content_inventory_items(id) ON DELETE RESTRICT,
    relation_reason varchar(48) NOT NULL CHECK (relation_reason IN ('origin_listing','same_destination','same_property_type','destination_relevance')),
    PRIMARY KEY(draft_id,position),
    CHECK ((target_kind IN ('origin_property','related_property'))=(property_snapshot_id IS NOT NULL)),
    CHECK ((target_kind='destination_content')=(inventory_item_id IS NOT NULL))
);
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: generated-content audit and provenance must be retained.');
    }
};
