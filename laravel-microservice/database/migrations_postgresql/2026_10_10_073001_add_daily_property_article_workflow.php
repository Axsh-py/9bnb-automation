<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        // Preserve the guide's freshness, closure, geography and distance checks.
        $catalogue = DB::selectOne("SELECT pg_get_functiondef('local_guide_catalogue(bigint,timestamptz)'::regprocedure) AS definition")->definition;
        $partition = "CASE WHEN category IN ('medical','grocery','pharmacy') THEN 'essentials'\n   WHEN category IN ('attraction','museum','park','landmark','shopping','activity','experience') THEN 'attractions' ELSE category END";
        if (substr_count($catalogue, $partition) !== 1 || substr_count($catalogue, "'evidence_hash',evidence_hash") !== 1) {
            throw new RuntimeException('Unexpected verified catalogue contract.');
        }
        DB::unprepared(str_replace(['local_guide_catalogue(', $partition, "'evidence_hash',evidence_hash"],
            ['property_article_catalogue(', 'category', "'evidence_hash',evidence_hash,'identity_key',identity_key"], $catalogue));

        DB::unprepared(<<<'SQL'
CREATE TABLE content_article_days (
 id bigserial PRIMARY KEY,
 property_snapshot_id bigint NOT NULL REFERENCES property_snapshots(id),
 source_system varchar(100) NOT NULL, source_property_id varchar(255) NOT NULL,
 scheduled_date date NOT NULL, timezone varchar(64) NOT NULL,
 status varchar(24) NOT NULL CHECK(status IN ('waiting_evidence','waiting_topic','waiting_generation','requested')),
 reason varchar(64) NOT NULL, checked_at timestamptz NOT NULL, next_check_at timestamptz,
 request_id bigint UNIQUE REFERENCES content_generation_requests(id), created_at timestamptz NOT NULL,
 UNIQUE(source_system,source_property_id,scheduled_date),
 CHECK ((status='requested')=(request_id IS NOT NULL)),
 CHECK ((status='requested')=(next_check_at IS NULL))
);
CREATE TABLE content_article_topics (
 request_id bigint PRIMARY KEY REFERENCES content_generation_requests(id),
 day_id bigint NOT NULL UNIQUE REFERENCES content_article_days(id),
 property_snapshot_id bigint NOT NULL REFERENCES property_snapshots(id),
 destination_id bigint NOT NULL REFERENCES destinations(id),
 source_system varchar(100) NOT NULL, source_property_id varchar(255) NOT NULL,
 topic_key char(64) NOT NULL, theme varchar(40) NOT NULL,
 brief jsonb NOT NULL CHECK(jsonb_typeof(brief)='object'),
 local_items jsonb NOT NULL CHECK(jsonb_typeof(local_items)='array' AND jsonb_array_length(local_items) BETWEEN 0 AND 12),
 claims jsonb NOT NULL CHECK(jsonb_typeof(claims)='array' AND jsonb_array_length(claims) BETWEEN 0 AND 12),
 entity_keys jsonb NOT NULL CHECK(jsonb_typeof(entity_keys)='array'),
 created_at timestamptz NOT NULL,
 UNIQUE(source_system,source_property_id,topic_key),
 CHECK(jsonb_array_length(local_items)+jsonb_array_length(claims)>0)
);
CREATE INDEX article_topics_destination ON content_article_topics(destination_id,created_at DESC);
CREATE TRIGGER article_topics_immutable BEFORE UPDATE OR DELETE ON content_article_topics FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();

ALTER TABLE content_generation_requests DROP CONSTRAINT content_generation_requests_request_kind_check;
ALTER TABLE content_generation_requests ADD CONSTRAINT content_generation_requests_request_kind_check CHECK(request_kind IN ('property','opportunity','property_topic'));
ALTER TABLE content_generation_requests DROP CONSTRAINT content_generation_requests_check;
ALTER TABLE content_generation_requests ADD CONSTRAINT content_generation_requests_check CHECK((request_kind IN ('property','property_topic'))=(property_snapshot_id IS NOT NULL));
ALTER TABLE content_generation_requests ADD CONSTRAINT property_topic_request_shape CHECK(request_kind<>'property_topic' OR
 (property_source_system IS NULL AND property_source_id IS NULL AND opportunity_id IS NULL AND editorial_revision_id IS NULL
 AND property_review_event_id IS NULL AND content_type='article' AND action='create' AND target_content_id IS NULL AND generation_mode='full_draft'));

CREATE FUNCTION property_article_claims(snapshot_id bigint,as_of timestamptz) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.evidence_claim_id),'[]') FROM (
  SELECT DISTINCT c.id evidence_claim_id,c.statement,c.category,c.event_date,a.classification
  FROM destination_evidence_claims c JOIN destination_evidence_assessment_claims a ON a.evidence_claim_id=c.id
  JOIN destination_research_finalizations f ON f.assessment_id=a.assessment_id
  JOIN destination_source_evidence s ON s.id=c.source_evidence_id
  WHERE c.destination_id=(SELECT destination_id FROM property_snapshots WHERE id=snapshot_id)
   AND a.classification='new_meaningful' AND f.meaningful_change_detected AND f.completed_at<=as_of
   AND c.verified_at BETWEEN as_of-interval '7 days' AND as_of
   AND s.verification_status='verified' AND s.fetch_status='fetched'
   AND NOT EXISTS(SELECT 1 FROM destination_source_evidence newer JOIN destination_evidence_verifications nv ON nv.id=newer.verification_id
    WHERE newer.destination_id=c.destination_id AND newer.canonical_url=s.canonical_url AND newer.id>s.id
     AND nv.status='completed' AND newer.fetch_status IN ('unavailable','unsupported','invalid'))
   AND c.event_date BETWEEN (as_of AT TIME ZONE 'UTC')::date-3 AND (as_of AT TIME ZONE 'UTC')::date+30
  ORDER BY c.id DESC LIMIT 12
 ) x
$$;

CREATE FUNCTION property_article_entity_keys(items jsonb,claims jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
 SELECT coalesce(jsonb_agg(key ORDER BY key COLLATE "C"),'[]') FROM (
  SELECT DISTINCT 'place:'||(e->>'identity_key') key FROM jsonb_array_elements(items) e
  UNION
  SELECT 'claim:'||encode(sha256(convert_to(lower(btrim(e->>'statement'))||'|'||coalesce(e->>'event_date',''),'UTF8')),'hex') FROM jsonb_array_elements(claims) e
 ) keys
$$;

CREATE FUNCTION property_article_sources_current(rid bigint,as_of timestamptz) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT coalesce(bool_and(
   NOT EXISTS(SELECT 1 FROM jsonb_array_elements(t.local_items) selected WHERE NOT EXISTS(
     SELECT 1 FROM jsonb_array_elements(property_article_catalogue(t.property_snapshot_id,as_of)) fresh WHERE fresh=selected))
   AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(t.claims) selected WHERE NOT EXISTS(
     SELECT 1 FROM jsonb_array_elements(property_article_claims(t.property_snapshot_id,as_of)) fresh WHERE fresh=selected))
 ),false) FROM content_article_topics t WHERE t.request_id=rid
$$;

CREATE FUNCTION guard_property_article_topic() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE r content_generation_requests; p property_snapshots; day content_article_days;
BEGIN
 SELECT * INTO STRICT r FROM content_generation_requests WHERE id=NEW.request_id;
 SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id;
 SELECT * INTO STRICT day FROM content_article_days WHERE id=NEW.day_id FOR UPDATE;
 IF r.request_kind<>'property_topic' OR r.property_snapshot_id<>p.id OR r.destination_id<>NEW.destination_id
  OR p.destination_id<>NEW.destination_id OR p.source_system<>NEW.source_system OR p.source_property_id<>NEW.source_property_id
  OR day.source_system<>p.source_system OR day.source_property_id<>p.source_property_id
  OR day.request_id IS NOT NULL OR NOT p.is_current OR p.property_status<>'listed'
  OR NOT EXISTS(SELECT 1 FROM destinations WHERE id=p.destination_id AND status='active')
  OR (NEW.created_at AT TIME ZONE day.timezone)::date<>day.scheduled_date
  OR NEW.brief->>'version' IS DISTINCT FROM 'property-article-v1'
  OR NEW.brief->>'theme' IS DISTINCT FROM NEW.theme OR NEW.brief->>'topic_key' IS DISTINCT FROM NEW.topic_key::text
  OR NEW.entity_keys IS DISTINCT FROM property_article_entity_keys(NEW.local_items,NEW.claims)
  OR NEW.topic_key::text IS DISTINCT FROM encode(sha256(convert_to(NEW.destination_id::text||'|'||NEW.theme||'|'||
    (SELECT string_agg(key,'|' ORDER BY key COLLATE "C") FROM jsonb_array_elements_text(NEW.entity_keys) key),'UTF8')),'hex')
  OR NEW.created_at IS DISTINCT FROM r.created_at
 THEN RAISE EXCEPTION 'article topic must bind the exact current property and daily reservation'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(NEW.local_items) item WHERE NOT EXISTS(
    SELECT 1 FROM jsonb_array_elements(property_article_catalogue(p.id,NEW.created_at)) fresh WHERE fresh=item))
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(NEW.claims) item WHERE NOT EXISTS(
    SELECT 1 FROM jsonb_array_elements(property_article_claims(p.id,NEW.created_at)) fresh WHERE fresh=item))
 THEN RAISE EXCEPTION 'article topic evidence must be fresh finalized exact destination evidence'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER property_article_topic_guard BEFORE INSERT ON content_article_topics FOR EACH ROW EXECUTE FUNCTION guard_property_article_topic();

CREATE FUNCTION guard_property_article_day() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'daily article history cannot be deleted'; END IF;
 IF TG_OP='UPDATE' AND (OLD.request_id IS NOT NULL OR NEW.source_system<>OLD.source_system
  OR NEW.source_property_id<>OLD.source_property_id OR NEW.scheduled_date<>OLD.scheduled_date OR NEW.timezone<>OLD.timezone OR NEW.created_at<>OLD.created_at)
 THEN RAISE EXCEPTION 'daily article identity and dispatched reservations are immutable'; END IF;
 IF NOT EXISTS(SELECT 1 FROM property_snapshots p WHERE p.id=NEW.property_snapshot_id
   AND p.source_system=NEW.source_system AND p.source_property_id=NEW.source_property_id)
  OR NOT EXISTS(SELECT 1 FROM pg_timezone_names WHERE name=NEW.timezone)
 THEN RAISE EXCEPTION 'invalid daily article property or timezone'; END IF;
 IF NEW.request_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM content_article_topics t WHERE t.request_id=NEW.request_id AND t.day_id=NEW.id)
 THEN RAISE EXCEPTION 'daily article request requires its exact topic'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER property_article_day_guard BEFORE INSERT OR UPDATE OR DELETE ON content_article_days FOR EACH ROW EXECUTE FUNCTION guard_property_article_day();

CREATE FUNCTION require_property_article_context() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.request_kind='property_topic' AND NOT EXISTS(SELECT 1 FROM content_article_topics t JOIN content_article_days day ON day.id=t.day_id AND day.request_id=t.request_id WHERE t.request_id=NEW.id)
 THEN RAISE EXCEPTION 'daily article request requires an atomic topic and daily reservation'; END IF;
 RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER property_article_context_required AFTER INSERT ON content_generation_requests
 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_property_article_context();

CREATE FUNCTION guard_property_article_input() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE t content_article_topics; r content_generation_requests;
BEGIN
 SELECT * INTO STRICT r FROM content_generation_requests WHERE id=NEW.request_id;
 IF r.request_kind<>'property_topic' THEN
  IF NEW.payload ? 'article_topic' THEN RAISE EXCEPTION 'article topic requires its own request kind'; END IF;
  RETURN NEW;
 END IF;
 SELECT * INTO STRICT t FROM content_article_topics WHERE request_id=r.id;
 IF NEW.payload->'article_topic' IS DISTINCT FROM t.brief
  OR NEW.payload->'property' IS DISTINCT FROM generation_property_payload(t.property_snapshot_id)
  OR NEW.payload->'claims' IS DISTINCT FROM t.claims
  OR NEW.payload->>'request_kind' IS DISTINCT FROM 'property_topic'
  OR (NEW.payload->>'request_id')::bigint IS DISTINCT FROM r.id
  OR NEW.payload->>'locale' IS DISTINCT FROM r.locale
  OR (NEW.payload->'destination'->>'id')::bigint IS DISTINCT FROM t.destination_id
  OR NOT (NEW.payload->'policy' ? 'local_guide')
  OR NOT property_article_sources_current(r.id,NEW.frozen_at)
 THEN RAISE EXCEPTION 'daily article input must preserve exact topic, property, fresh sources and policy'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER property_article_input_guard BEFORE INSERT ON content_generation_inputs FOR EACH ROW EXECUTE FUNCTION guard_property_article_input();

CREATE FUNCTION guard_property_article_draft() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF EXISTS(SELECT 1 FROM content_article_topics WHERE request_id=NEW.request_id) AND (
  NOT EXISTS(SELECT 1 FROM property_snapshots p JOIN destinations d ON d.id=p.destination_id WHERE p.id=NEW.property_snapshot_id AND p.is_current AND p.property_status='listed' AND d.status='active')
  OR NOT property_article_sources_current(NEW.request_id,NEW.created_at))
 THEN RAISE EXCEPTION 'daily article requires current property and still-fresh exact sources'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER property_article_draft_guard BEFORE INSERT ON content_drafts FOR EACH ROW EXECUTE FUNCTION guard_property_article_draft();
SQL);

        $this->replaceFunction('guard_content_generation_request()', '    ELSE', <<<'SQL'
    ELSIF NEW.request_kind='property_topic' THEN
        SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id;
        IF p.destination_id IS DISTINCT FROM NEW.destination_id OR NOT p.is_current OR p.property_status<>'listed'
         OR NOT EXISTS(SELECT 1 FROM destinations WHERE id=p.destination_id AND status='active')
        THEN RAISE EXCEPTION 'daily article requires a current listed property'; END IF;
    ELSE
SQL);
        foreach (['guard_content_generation_input_insert()', 'guard_content_draft_insert()'] as $function) {
            $this->replaceFunction($function, "r.request_kind='property' AND NOT EXISTS", "r.request_kind IN ('property','property_topic') AND NOT EXISTS");
        }
        $this->replaceFunction('guard_content_draft_grounding()', "r.request_kind<>'property' AND NOT EXISTS", "r.request_kind NOT IN ('property','property_topic') AND NOT EXISTS");
        $this->replaceFunction('guard_content_draft_link_intent()', "r.request_kind<>'property'", "r.request_kind NOT IN ('property','property_topic')");
        $this->replaceFunction('guard_local_guide_input()', 'expected:=local_guide_input(snapshot_id,NEW.frozen_at);', <<<'SQL'
  IF NEW.payload->>'request_kind'='property_topic' THEN
   SELECT jsonb_build_object('version','verified-local-evidence-v1','items',t.local_items,'status','completed') INTO STRICT expected
    FROM content_article_topics t WHERE t.request_id=NEW.request_id;
  ELSE
   expected:=local_guide_input(snapshot_id,NEW.frozen_at);
  END IF;
SQL);
    }

    private function replaceFunction(string $name, string $needle, string $replacement): void
    {
        $definition = DB::selectOne('SELECT pg_get_functiondef(?::regprocedure) AS definition', [$name])->definition;
        if (substr_count($definition, $needle) !== 1) {
            throw new RuntimeException('Unexpected existing contract: '.$name);
        }
        DB::unprepared(str_replace($needle, $replacement, $definition));
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: retain daily topics, article history and provenance.');
    }
};
