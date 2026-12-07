<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE FUNCTION automation_property_facts_hash(snapshot_id bigint) RETURNS text LANGUAGE sql STABLE AS $$
    SELECT encode(sha256(convert_to((generation_property_payload(snapshot_id)->'facts')::text,'UTF8')),'hex')
$$;

-- Property SEO is derived from the exact listing, not invented by another model.
CREATE FUNCTION automation_property_seo(snapshot_id bigint) RETURNS jsonb LANGUAGE sql STABLE AS $$
    SELECT jsonb_build_object(
        'locale','en', 'h1',p.title,
        'seo_title',left(p.title || ' in ' || p.city || ' | 9bnb',70),
        'meta_description',left('Explore ' || p.title || ' in ' || p.city || '. Read property details and amenities before planning your stay.',160),
        'slug',trim(both '-' from left(regexp_replace(translate(lower(p.title || '-' || p.city),'áéíóúüñ','aeiouun'),'[^a-z0-9]+','-','g'),80))
            || '-' || substr(md5(p.source_system || '/' || p.source_property_id),1,10),
        'method','property-facts-v1') FROM property_snapshots p WHERE p.id=snapshot_id
$$;

CREATE TABLE content_property_draft_contexts (
    request_id bigint PRIMARY KEY REFERENCES content_generation_requests(id) ON DELETE RESTRICT,
    research_finalization_id bigint NOT NULL REFERENCES destination_research_finalizations(id) ON DELETE RESTRICT,
    parent_draft_id bigint REFERENCES content_drafts(id) ON DELETE RESTRICT,
    facts_hash char(64) NOT NULL CHECK (facts_hash ~ '^[0-9a-f]{64}$'),
    seo jsonb NOT NULL CHECK (jsonb_typeof(seo)='object'),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TRIGGER automatic_property_context_immutable BEFORE UPDATE OR DELETE ON content_property_draft_contexts
FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();

CREATE FUNCTION guard_automatic_property_context() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE r content_generation_requests%ROWTYPE; p property_snapshots%ROWTYPE; previous_request content_generation_requests%ROWTYPE; expected_parent bigint;
BEGIN
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=NEW.request_id FOR UPDATE;
    SELECT * INTO STRICT p FROM property_snapshots WHERE id=r.property_snapshot_id FOR SHARE;
    IF r.request_kind<>'property' OR r.locale<>'en' OR NOT p.is_current OR p.property_status IS DISTINCT FROM 'listed'
        OR NEW.facts_hash IS DISTINCT FROM automation_property_facts_hash(p.id)
        OR NEW.seo IS DISTINCT FROM automation_property_seo(p.id)
        OR EXISTS (SELECT 1 FROM content_generation_evaluations WHERE request_id=r.id)
        OR NOT EXISTS (SELECT 1 FROM destinations WHERE id=r.destination_id AND status='active')
        OR NOT EXISTS (SELECT 1 FROM destination_research_finalizations WHERE id=NEW.research_finalization_id AND destination_id=r.destination_id)
    THEN RAISE EXCEPTION 'automatic property context requires current listed facts, completed research and exact SEO'; END IF;
    SELECT max(d.id) INTO expected_parent FROM content_drafts d JOIN content_generation_requests prior ON prior.id=d.request_id
        WHERE prior.property_source_system=r.property_source_system AND prior.property_source_id=r.property_source_id;
    IF NEW.parent_draft_id IS DISTINCT FROM expected_parent
    THEN RAISE EXCEPTION 'automatic property context must preserve the latest prior draft'; END IF;
    IF NEW.parent_draft_id IS NOT NULL THEN
        SELECT prior_request.* INTO STRICT previous_request FROM content_drafts d
            JOIN content_generation_requests prior_request ON prior_request.id=d.request_id WHERE d.id=NEW.parent_draft_id;
        IF previous_request.request_kind<>'property' OR previous_request.property_source_system<>r.property_source_system
            OR previous_request.property_source_id<>r.property_source_id
            OR previous_request.id>=r.id
            OR automation_property_facts_hash(previous_request.property_snapshot_id)=NEW.facts_hash
        THEN RAISE EXCEPTION 'automatic property revision must preserve its exact source and change supported facts'; END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER automatic_property_context_guard BEFORE INSERT ON content_property_draft_contexts
FOR EACH ROW EXECUTE FUNCTION guard_automatic_property_context();

CREATE FUNCTION guard_automatic_property_input() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE c content_property_draft_contexts%ROWTYPE; r content_generation_requests%ROWTYPE;
BEGIN
    SELECT * INTO c FROM content_property_draft_contexts WHERE request_id=NEW.request_id;
    IF NOT FOUND THEN RETURN NEW; END IF;
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=NEW.request_id;
    IF NEW.payload->'property' IS DISTINCT FROM generation_property_payload(r.property_snapshot_id)
        OR NEW.payload->'property_editorial' IS DISTINCT FROM jsonb_build_object('seo',c.seo,'parent_draft_id',c.parent_draft_id,'facts_hash',c.facts_hash)
        OR (NEW.payload->>'request_id')::bigint IS DISTINCT FROM r.id
        OR NEW.payload->>'request_kind' IS DISTINCT FROM 'property'
        OR NEW.payload->>'locale' IS DISTINCT FROM r.locale
        OR (NEW.payload->'destination'->>'id')::bigint IS DISTINCT FROM r.destination_id
    THEN RAISE EXCEPTION 'automatic property input must preserve frozen facts and editorial context'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER automatic_property_input_guard BEFORE INSERT ON content_generation_inputs
FOR EACH ROW EXECUTE FUNCTION guard_automatic_property_input();

CREATE FUNCTION guard_automatic_property_draft() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM content_property_draft_contexts WHERE request_id=NEW.request_id)
        AND NOT EXISTS (SELECT 1 FROM property_snapshots p JOIN destinations d ON d.id=p.destination_id
            WHERE p.id=NEW.property_snapshot_id AND p.is_current AND p.property_status='listed' AND d.status='active')
    THEN RAISE EXCEPTION 'automatic property draft requires a current listed property and active destination'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER automatic_property_draft_guard BEFORE INSERT ON content_drafts
FOR EACH ROW EXECUTE FUNCTION guard_automatic_property_draft();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve automatic property revision lineage.');
    }
};
