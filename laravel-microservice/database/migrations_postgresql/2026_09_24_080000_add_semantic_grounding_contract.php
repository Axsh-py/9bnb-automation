<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
-- Forward-only contract. Original property payloads/facts hashes and historical rows stay intact.
CREATE FUNCTION semantic_normalized_property_facts(snapshot_id bigint) RETURNS jsonb LANGUAGE sql STABLE AS $$
    SELECT coalesce((SELECT jsonb_build_array(jsonb_build_object('path','listing_type',
        'raw_value',p.listing_type,'contract','9bnb-rental-mode-v1','normalized_meaning',
        CASE p.listing_type WHEN 'dual' THEN 'Guests can book individual rooms or the entire property.'
            WHEN 'entire' THEN 'Guests book the entire property.'
            WHEN 'rooms' THEN 'Guests can book individual rooms only; the entire property is not offered as a booking option.' END))
        FROM property_snapshots p WHERE p.id=snapshot_id AND p.source_system='9bnb_main_website' AND p.listing_type IN ('dual','entire','rooms')), '[]'::jsonb)
$$;

CREATE FUNCTION guard_semantic_generation_input() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE expected jsonb;
BEGIN
    IF NEW.payload->'policy' ? 'semantic_grounding' THEN
        expected := semantic_normalized_property_facts((NEW.payload->'property'->>'snapshot_id')::bigint);
        IF NEW.payload->'normalized_property_facts' IS DISTINCT FROM expected
        THEN RAISE EXCEPTION 'normalized source facts must match the authoritative contract'; END IF;
    ELSIF NEW.payload ? 'normalized_property_facts' THEN
        RAISE EXCEPTION 'normalized source facts require a versioned semantic policy';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER semantic_generation_input_guard BEFORE INSERT ON content_generation_inputs
FOR EACH ROW EXECUTE FUNCTION guard_semantic_generation_input();

CREATE FUNCTION semantic_canonical_response(r jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
 SELECT jsonb_build_object('title',r->'title','excerpt',r->'excerpt','sections',coalesce((SELECT jsonb_agg(
   jsonb_build_object('heading',s->'heading','paragraphs',(SELECT jsonb_agg(jsonb_build_object(
     'text',p->'text','property_fact_paths',(SELECT coalesce(jsonb_agg(v ORDER BY v),'[]') FROM (SELECT DISTINCT v FROM jsonb_array_elements(p->'property_fact_paths') v) x),
     'evidence_claim_ids',(SELECT coalesce(jsonb_agg(v ORDER BY v),'[]') FROM (SELECT DISTINCT v FROM jsonb_array_elements(p->'evidence_claim_ids') v) x)) ORDER BY pi)
      FROM jsonb_array_elements(s->'paragraphs') WITH ORDINALITY ps(p,pi))) ORDER BY si)
   FROM jsonb_array_elements(r->'sections') WITH ORDINALITY ss(s,si)),'[]'))
$$;

CREATE FUNCTION semantic_draft_response(draft bigint) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('title',d.title,'excerpt',d.excerpt,'sections',coalesce((SELECT jsonb_agg(
   jsonb_build_object('heading',s.heading,'paragraphs',(SELECT jsonb_agg(jsonb_build_object('text',p,
    'property_fact_paths',(SELECT coalesce(jsonb_agg(g.property_fact_path ORDER BY g.property_fact_path),'[]') FROM content_draft_groundings g WHERE g.draft_id=d.id AND g.section_position=s.position AND g.paragraph_position=pi-1 AND g.source_kind='property_fact'),
    'evidence_claim_ids',(SELECT coalesce(jsonb_agg(g.evidence_claim_id ORDER BY g.evidence_claim_id),'[]') FROM content_draft_groundings g WHERE g.draft_id=d.id AND g.section_position=s.position AND g.paragraph_position=pi-1 AND g.source_kind='evidence_claim')) ORDER BY pi)
    FROM jsonb_array_elements(s.paragraphs) WITH ORDINALITY ps(p,pi))) ORDER BY s.position)
    FROM content_draft_sections s WHERE s.draft_id=d.id),'[]')) FROM content_drafts d WHERE d.id=draft
$$;

CREATE FUNCTION semantic_scoped_sources(payload jsonb, paths jsonb, claims jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
 SELECT coalesce((SELECT jsonb_agg(source ORDER BY source->>'kind',source->>'reference') FROM (
   SELECT jsonb_build_object('kind','property_fact','reference',f->'path','value',f->'value') ||
     coalesce((SELECT jsonb_build_object('normalized_meaning',n->'normalized_meaning','source_contract',n->'contract')
      FROM jsonb_array_elements(coalesce(payload->'normalized_property_facts','[]')) n WHERE n->'path'=f->'path' AND n->'raw_value'=f->'value'),'{}'::jsonb) source
    FROM jsonb_array_elements(coalesce(payload->'property'->'facts','[]')) f WHERE paths @> jsonb_build_array(f->'path')
   UNION ALL SELECT jsonb_build_object('kind','evidence_claim','reference',c->'evidence_claim_id','value',c->'statement')
    FROM jsonb_array_elements(coalesce(payload->'claims','[]')) c WHERE claims @> jsonb_build_array(c->'evidence_claim_id')
 ) x),'[]')
$$;

CREATE FUNCTION semantic_scoped_units(payload jsonb, response jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE units jsonb := '[]'; s jsonb; p jsonb; si integer:=0; pi integer;
 sp jsonb; sc jsonb; ap jsonb:='[]'; ac jsonb:='[]';
BEGIN
 FOR s IN SELECT value FROM jsonb_array_elements(response->'sections') LOOP
  sp:='[]'; sc:='[]'; pi:=0;
  FOR p IN SELECT value FROM jsonb_array_elements(s->'paragraphs') LOOP
   units:=units||jsonb_build_array(jsonb_build_object('path',format('sections.%s.paragraphs.%s',si,pi),'text',p->'text',
     'cited_sources',semantic_scoped_sources(payload,p->'property_fact_paths',p->'evidence_claim_ids')));
   sp:=sp||p->'property_fact_paths'; sc:=sc||p->'evidence_claim_ids'; pi:=pi+1;
  END LOOP;
  units:=units||jsonb_build_array(jsonb_build_object('path',format('sections.%s.heading',si),'text',s->'heading','cited_sources',semantic_scoped_sources(payload,sp,sc)));
  ap:=ap||sp; ac:=ac||sc; si:=si+1;
 END LOOP;
 units:=units||jsonb_build_array(jsonb_build_object('path','title','text',response->'title','cited_sources',semantic_scoped_sources(payload,ap,ac)),
   jsonb_build_object('path','excerpt','text',response->'excerpt','cited_sources',semantic_scoped_sources(payload,ap,ac)));
 RETURN units;
END $$;

CREATE TABLE content_semantic_candidates (
 id bigserial PRIMARY KEY,
 attempt_id bigint NOT NULL REFERENCES content_generation_attempts(id),
 historical_draft_id bigint REFERENCES content_drafts(id),
 purpose varchar(16) NOT NULL CHECK (purpose IN ('generation','historical')),
 check_number integer NOT NULL DEFAULT 1 CHECK (check_number>0 AND (purpose='historical' OR check_number=1)),
 input_hash char(64) NOT NULL,
 response jsonb NOT NULL CHECK (jsonb_typeof(response)='object' AND octet_length(response::text)<=131072),
 response_hash char(64) NOT NULL,
 verifier_policy jsonb NOT NULL,
 scoped_units jsonb NOT NULL CHECK (jsonb_typeof(scoped_units)='array' AND jsonb_array_length(scoped_units) BETWEEN 1 AND 52 AND octet_length(scoped_units::text)<=1048576),
 scoped_input_hash char(64) NOT NULL,
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK ((purpose='historical')=(historical_draft_id IS NOT NULL)),
 UNIQUE(attempt_id,purpose,check_number)
);
CREATE TABLE content_semantic_decisions (
 candidate_id bigint PRIMARY KEY REFERENCES content_semantic_candidates(id),
 verdict varchar(16) NOT NULL CHECK (verdict IN ('passed','rejected','unavailable')),
 category varchar(40),
 unit_decisions jsonb NOT NULL CHECK (jsonb_typeof(unit_decisions)='array' AND octet_length(unit_decisions::text)<=131072),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK ((verdict='passed')=(category IS NULL)),
 CHECK (category IS NULL OR category IN ('opaque_enum','unsupported_suitability','unsupported_booking','unsupported_price','unsupported_location','unsupported_description','contradiction','insufficient_evidence','semantic_unavailable','semantic_malformed'))
);
CREATE TRIGGER semantic_candidate_immutable BEFORE UPDATE OR DELETE ON content_semantic_candidates FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER semantic_decision_immutable BEFORE UPDATE OR DELETE ON content_semantic_decisions FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();

CREATE FUNCTION guard_semantic_candidate() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE manifest content_generation_inputs; a content_generation_attempts; e content_generation_evaluations;
BEGIN
 SELECT * INTO STRICT manifest FROM content_generation_inputs WHERE attempt_id=NEW.attempt_id;
 IF NEW.input_hash IS DISTINCT FROM manifest.input_hash THEN RAISE EXCEPTION 'semantic audit input mismatch'; END IF;
 NEW.response:=semantic_canonical_response(NEW.response);
 NEW.response_hash:=encode(sha256(convert_to(NEW.response::text,'UTF8')),'hex');
 NEW.scoped_units:=semantic_scoped_units(manifest.payload,NEW.response);
 NEW.scoped_input_hash:=encode(sha256(convert_to(NEW.scoped_units::text,'UTF8')),'hex');
 IF NEW.purpose='generation' THEN
   SELECT * INTO STRICT a FROM content_generation_attempts WHERE id=NEW.attempt_id;
   SELECT * INTO STRICT e FROM content_generation_evaluations WHERE id=a.evaluation_id;
   IF a.status<>'running' OR e.status<>'running' OR e.lease_expires_at<=clock_timestamp() OR a.ownership_token IS DISTINCT FROM e.ownership_token
     OR NEW.verifier_policy IS DISTINCT FROM manifest.payload->'policy'->'semantic_grounding'
     OR NEW.verifier_policy IS NULL
   THEN RAISE EXCEPTION 'semantic candidate requires owned attempt and frozen verifier policy'; END IF;
 ELSE
   IF NOT EXISTS(SELECT 1 FROM content_drafts WHERE id=NEW.historical_draft_id AND attempt_id=NEW.attempt_id)
    OR NEW.response IS DISTINCT FROM semantic_canonical_response(semantic_draft_response(NEW.historical_draft_id))
   THEN RAISE EXCEPTION 'historical audit must match the original draft exactly'; END IF;
 END IF;
 IF NEW.verifier_policy->>'version' IS DISTINCT FROM 'closed-world-entailment-v1'
   OR NEW.verifier_policy->>'provider' IS DISTINCT FROM 'anthropic'
   OR coalesce(NEW.verifier_policy->>'model','') !~ '^claude-[a-zA-Z0-9_.-]{1,80}$'
   OR coalesce(NEW.verifier_policy->>'prompt_hash','') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'invalid semantic verifier policy'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER semantic_candidate_guard BEFORE INSERT ON content_semantic_candidates FOR EACH ROW EXECUTE FUNCTION guard_semantic_candidate();

CREATE FUNCTION guard_semantic_decision() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE c content_semantic_candidates; u jsonb; span jsonb; idx integer:=0; overall text:='passed'; reason text:=NULL;
BEGIN
 SELECT * INTO STRICT c FROM content_semantic_candidates WHERE id=NEW.candidate_id;
 IF jsonb_array_length(NEW.unit_decisions)<>jsonb_array_length(c.scoped_units) THEN RAISE EXCEPTION 'semantic units incomplete'; END IF;
 FOR u IN SELECT value FROM jsonb_array_elements(NEW.unit_decisions) LOOP
  IF jsonb_typeof(u) IS DISTINCT FROM 'object' OR NOT (u ?& ARRAY['verdict','category','spans']) OR (u - ARRAY['verdict','category','spans'])<>'{}'::jsonb
    OR coalesce(u->>'verdict','') NOT IN ('passed','rejected','unavailable') OR jsonb_typeof(u->'spans') IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'invalid semantic verdict'; END IF;
  IF u->>'verdict'='passed' THEN
    IF u->'category'<>'null'::jsonb OR u->'spans'<>'[]'::jsonb THEN RAISE EXCEPTION 'inconsistent semantic pass'; END IF;
  ELSE
    IF coalesce(u->>'category','') NOT IN ('opaque_enum','unsupported_suitability','unsupported_booking','unsupported_price','unsupported_location','unsupported_description','contradiction','insufficient_evidence','semantic_unavailable','semantic_malformed')
      OR (u->>'verdict'='rejected' AND jsonb_array_length(u->'spans')=0)
    THEN RAISE EXCEPTION 'invalid semantic failure'; END IF;
    IF overall='passed' OR u->>'verdict'='unavailable' THEN overall:=u->>'verdict'; reason:=u->>'category'; END IF;
  END IF;
  FOR span IN SELECT value FROM jsonb_array_elements(u->'spans') LOOP
    IF NOT (span ?& ARRAY['start','length','category']) OR (span - ARRAY['start','length','category'])<>'{}'::jsonb
      OR (span->>'start')::integer<0 OR (span->>'length')::integer<=0
      OR (span->>'start')::integer+(span->>'length')::integer>octet_length(c.scoped_units->idx->>'text')
      OR coalesce(span->>'category','') NOT IN ('opaque_enum','unsupported_suitability','unsupported_booking','unsupported_price','unsupported_location','unsupported_description','contradiction','insufficient_evidence')
    THEN RAISE EXCEPTION 'invalid semantic span'; END IF;
  END LOOP;
  idx:=idx+1;
 END LOOP;
 IF NEW.verdict IS DISTINCT FROM overall OR NEW.category IS DISTINCT FROM reason THEN RAISE EXCEPTION 'semantic aggregate mismatch'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER semantic_decision_guard BEFORE INSERT ON content_semantic_decisions FOR EACH ROW EXECUTE FUNCTION guard_semantic_decision();

CREATE FUNCTION require_semantic_draft() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE approved jsonb;
BEGIN
 SELECT c.response INTO approved FROM content_semantic_candidates c JOIN content_semantic_decisions d ON d.candidate_id=c.id
 WHERE c.attempt_id=NEW.attempt_id AND c.purpose='generation' AND d.verdict='passed';
 IF approved IS NULL OR approved->>'title' IS DISTINCT FROM NEW.title OR approved->>'excerpt' IS DISTINCT FROM NEW.excerpt
 THEN RAISE EXCEPTION 'draft requires independent semantic approval for the exact candidate'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER semantic_draft_required BEFORE INSERT ON content_drafts FOR EACH ROW EXECUTE FUNCTION require_semantic_draft();

CREATE FUNCTION bind_semantic_draft() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE approved jsonb; body text;
BEGIN
 SELECT response INTO STRICT approved FROM content_semantic_candidates WHERE attempt_id=NEW.attempt_id AND purpose='generation';
 IF approved IS DISTINCT FROM semantic_canonical_response(semantic_draft_response(NEW.id))
 THEN RAISE EXCEPTION 'draft text or paragraph citations differ from the semantic candidate'; END IF;
 SELECT string_agg(part,E'\n\n' ORDER BY si,pi) INTO body FROM (
   SELECT si,0::bigint pi,'## '||btrim(s->>'heading') part FROM jsonb_array_elements(approved->'sections') WITH ORDINALITY ss(s,si)
   UNION ALL SELECT si,pi,btrim(p->>'text') FROM jsonb_array_elements(approved->'sections') WITH ORDINALITY ss(s,si)
     CROSS JOIN LATERAL jsonb_array_elements(s->'paragraphs') WITH ORDINALITY ps(p,pi)
 ) parts;
 IF body IS DISTINCT FROM NEW.body_markdown THEN RAISE EXCEPTION 'draft body differs from semantic candidate'; END IF;
 RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER semantic_draft_binding AFTER INSERT ON content_drafts DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION bind_semantic_draft();

CREATE FUNCTION guard_terminal_draft_children() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM content_drafts d JOIN content_generation_evaluations e ON e.id=d.evaluation_id
    WHERE d.id=NEW.draft_id AND e.status='running' AND e.lease_expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'terminal draft content and citations cannot be extended'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER semantic_sections_closed BEFORE INSERT ON content_draft_sections FOR EACH ROW EXECUTE FUNCTION guard_terminal_draft_children();
CREATE TRIGGER semantic_groundings_closed BEFORE INSERT ON content_draft_groundings FOR EACH ROW EXECUTE FUNCTION guard_terminal_draft_children();
CREATE TRIGGER semantic_links_closed BEFORE INSERT ON content_draft_link_intents FOR EACH ROW EXECUTE FUNCTION guard_terminal_draft_children();

CREATE FUNCTION require_semantic_review_approval() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.action='approved' AND NOT EXISTS (SELECT 1 FROM content_drafts d JOIN content_semantic_candidates c ON c.attempt_id=d.attempt_id AND c.purpose='generation'
    JOIN content_semantic_decisions s ON s.candidate_id=c.id WHERE d.id=NEW.draft_id AND s.verdict='passed')
 THEN RAISE EXCEPTION 'approval requires a draft generated with semantic grounding'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER semantic_review_approval BEFORE INSERT ON content_draft_review_events FOR EACH ROW EXECUTE FUNCTION require_semantic_review_approval();

CREATE TABLE content_semantic_remediations (
 id bigserial PRIMARY KEY,
 draft_id bigint NOT NULL REFERENCES content_drafts(id),
 candidate_id bigint NOT NULL REFERENCES content_semantic_candidates(id),
 verifier_version varchar(64) NOT NULL,
 review_event_id bigint NOT NULL UNIQUE REFERENCES content_draft_review_events(id),
 request_id bigint NOT NULL UNIQUE REFERENCES content_generation_requests(id),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(draft_id,verifier_version)
);
CREATE TRIGGER semantic_remediation_immutable BEFORE UPDATE OR DELETE ON content_semantic_remediations FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE FUNCTION guard_semantic_remediation() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM content_semantic_candidates c JOIN content_semantic_decisions s ON s.candidate_id=c.id
    JOIN content_draft_review_events r ON r.id=NEW.review_event_id JOIN content_studio_access_grants g ON g.id=r.grant_id
    JOIN content_generation_requests req ON req.id=NEW.request_id
    WHERE c.id=NEW.candidate_id AND c.purpose='historical' AND c.historical_draft_id=NEW.draft_id AND s.verdict<>'unavailable'
     AND c.verifier_policy->>'version'=NEW.verifier_version AND r.draft_id=NEW.draft_id AND r.action='regenerate'
     AND g.reviewer='operator:semantic-grounding' AND req.property_review_event_id=r.id)
 THEN RAISE EXCEPTION 'semantic remediation requires an exact audited operator regeneration'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER semantic_remediation_guard BEFORE INSERT ON content_semantic_remediations FOR EACH ROW EXECUTE FUNCTION guard_semantic_remediation();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve semantic and generation audit history.');
    }
};
