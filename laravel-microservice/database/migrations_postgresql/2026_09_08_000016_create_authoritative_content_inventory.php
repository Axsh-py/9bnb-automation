<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
-- One designated website inventory per destination, covering ALL locales.
-- Scope NULL means all locales, never a locale-filtered or unknown coverage read.
-- A connector must attest COMPLETE coverage, including drafts and pagination.
CREATE TABLE content_inventory_scopes (
    id bigserial PRIMARY KEY,
    destination_id bigint NOT NULL UNIQUE REFERENCES destinations(id) ON DELETE RESTRICT,
    source_system varchar(80) NOT NULL CHECK (source_system ~ '^[a-z0-9][a-z0-9_.-]{0,79}$'),
    locale varchar(35) CONSTRAINT inventory_scope_all_locales CHECK (locale IS NULL),
    current_snapshot_id bigint,
    UNIQUE(id,destination_id)
);
CREATE TABLE content_inventory_snapshots (
    id bigserial PRIMARY KEY,
    scope_id bigint NOT NULL REFERENCES content_inventory_scopes(id) ON DELETE RESTRICT,
    source_version varchar(200) NOT NULL CHECK (length(source_version) > 0),
    status varchar(16) NOT NULL DEFAULT 'building' CHECK (status IN ('building','complete')),
    synchronized_at timestamptz NOT NULL,
    valid_until timestamptz NOT NULL CHECK (valid_until > synchronized_at AND valid_until <= synchronized_at + interval '24 hours'),
    item_count integer CHECK (item_count >= 0), fingerprint char(64),
    UNIQUE(scope_id,source_version), UNIQUE(id,scope_id),
    CHECK ((status = 'complete') = (item_count IS NOT NULL AND fingerprint IS NOT NULL))
);
ALTER TABLE content_inventory_scopes ADD CONSTRAINT inventory_current_snapshot_fk
    FOREIGN KEY(current_snapshot_id,id) REFERENCES content_inventory_snapshots(id,scope_id) ON DELETE RESTRICT;
CREATE TABLE content_inventory_items (
    id bigserial PRIMARY KEY,
    snapshot_id bigint NOT NULL REFERENCES content_inventory_snapshots(id) ON DELETE RESTRICT,
    external_content_id varchar(200) NOT NULL CHECK (length(external_content_id) > 0),
    content_type varchar(24) NOT NULL CHECK (content_type IN ('destination_guide','destination_page','article','faq')),
    canonical_url varchar(2048) CHECK (canonical_url ~ '^https?://[^[:space:]]+$'),
    title varchar(300), locale varchar(35) CHECK (locale ~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$'),
    publication_status varchar(16) NOT NULL CHECK (publication_status IN ('published','draft','scheduled','archived','deleted')),
    source_updated_at timestamptz,
    metadata_fingerprint char(64) NOT NULL,
    UNIQUE(snapshot_id,external_content_id), UNIQUE(id,snapshot_id)
);
CREATE INDEX inventory_candidates_idx ON content_inventory_items(snapshot_id,content_type,publication_status,id);
CREATE FUNCTION content_audit_immutable() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'immutable content audit'; END $$;
-- Shared normalization for persisted items and replay comparisons. PostgreSQL JSONB
-- encoding and timestamptz epoch conversion keep field ordering/timezones identical.
CREATE FUNCTION content_inventory_item_fingerprint(external_id text, typ text, url text, heading text, loc text, pub text, source_at timestamptz)
RETURNS text LANGUAGE sql STABLE AS $$
    SELECT encode(sha256(convert_to(jsonb_build_array(external_id,typ,url,heading,loc,pub,extract(epoch FROM source_at))::text,'UTF8')),'hex')
$$;
CREATE FUNCTION content_inventory_batch_fingerprint(items jsonb) RETURNS text LANGUAGE sql STABLE AS $$
    SELECT encode(sha256(convert_to(COALESCE(jsonb_agg(jsonb_build_array(external_content_id,
        content_inventory_item_fingerprint(external_content_id,content_type,canonical_url,title,locale,publication_status,source_updated_at))
        ORDER BY external_content_id),'[]'::jsonb)::text,'UTF8')),'hex')
    FROM jsonb_to_recordset(items) AS i(external_content_id text,content_type text,canonical_url text,title text,
        locale text,publication_status text,source_updated_at timestamptz)
$$;
CREATE FUNCTION guard_content_inventory_item() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE s content_inventory_snapshots%ROWTYPE;
BEGIN
    SELECT * INTO STRICT s FROM content_inventory_snapshots WHERE id=NEW.snapshot_id FOR UPDATE;
    IF s.status <> 'building' OR NEW.source_updated_at > s.synchronized_at THEN
        RAISE EXCEPTION 'inventory snapshot is sealed or item time invalid';
    END IF;
    NEW.metadata_fingerprint := content_inventory_item_fingerprint(
        NEW.external_content_id,NEW.content_type,NEW.canonical_url,NEW.title,NEW.locale,
        NEW.publication_status,NEW.source_updated_at);
    RETURN NEW;
END $$;
CREATE TRIGGER inventory_item_insert BEFORE INSERT ON content_inventory_items FOR EACH ROW EXECUTE FUNCTION guard_content_inventory_item();
CREATE TRIGGER inventory_item_immutable BEFORE UPDATE OR DELETE ON content_inventory_items FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE FUNCTION guard_content_inventory_snapshot() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE n integer; h text;
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'building' OR NEW.item_count IS NOT NULL OR NEW.fingerprint IS NOT NULL THEN RAISE EXCEPTION 'snapshot must be built atomically'; END IF;
        PERFORM 1 FROM content_inventory_scopes WHERE id=NEW.scope_id FOR UPDATE;
    ELSE
        IF OLD.status <> 'building' OR NEW.status <> 'complete'
            OR (to_jsonb(NEW)-ARRAY['status','item_count','fingerprint']) IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['status','item_count','fingerprint'])
        THEN RAISE EXCEPTION 'immutable inventory snapshot'; END IF;
        SELECT count(*),encode(sha256(convert_to(COALESCE(jsonb_agg(jsonb_build_array(external_content_id,metadata_fingerprint) ORDER BY external_content_id),'[]'::jsonb)::text,'UTF8')),'hex')
            INTO n,h FROM content_inventory_items WHERE snapshot_id=NEW.id;
        NEW.item_count := n; NEW.fingerprint := h;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER inventory_snapshot_write BEFORE INSERT OR UPDATE ON content_inventory_snapshots FOR EACH ROW EXECUTE FUNCTION guard_content_inventory_snapshot();
CREATE TRIGGER inventory_snapshot_delete BEFORE DELETE ON content_inventory_snapshots FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE FUNCTION guard_content_inventory_scope() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE s content_inventory_snapshots%ROWTYPE;
BEGIN
    -- Synchronization and opportunity persistence use this same destination lock.
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    IF TG_OP='INSERT' THEN
        IF NEW.current_snapshot_id IS NOT NULL THEN RAISE EXCEPTION 'new inventory scope must be unknown'; END IF;
    ELSE
        IF (to_jsonb(NEW)-'current_snapshot_id') IS DISTINCT FROM (to_jsonb(OLD)-'current_snapshot_id')
            OR NEW.current_snapshot_id IS NULL OR NEW.current_snapshot_id <= COALESCE(OLD.current_snapshot_id,0)
        THEN RAISE EXCEPTION 'inventory scope identity or version regression'; END IF;
        SELECT * INTO STRICT s FROM content_inventory_snapshots WHERE id=NEW.current_snapshot_id AND scope_id=NEW.id;
        IF s.status <> 'complete' OR EXISTS (SELECT 1 FROM content_inventory_snapshots p
            WHERE p.id=OLD.current_snapshot_id AND p.synchronized_at >= s.synchronized_at)
        THEN RAISE EXCEPTION 'inventory pointer requires newer complete snapshot'; END IF;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER inventory_scope_write BEFORE INSERT OR UPDATE ON content_inventory_scopes FOR EACH ROW EXECUTE FUNCTION guard_content_inventory_scope();
CREATE TRIGGER inventory_scope_delete BEFORE DELETE ON content_inventory_scopes FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE FUNCTION require_complete_content_snapshot() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM content_inventory_snapshots s JOIN content_inventory_scopes c ON c.current_snapshot_id=s.id
        WHERE s.id=NEW.id AND s.status='complete') THEN RAISE EXCEPTION 'inventory batch must seal and advance pointer atomically'; END IF;
    RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER inventory_snapshot_atomic AFTER INSERT OR UPDATE ON content_inventory_snapshots
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_complete_content_snapshot();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: retain authoritative inventory and decision audit; restore a reviewed backup for pre-rollout rollback.');
    }
};
