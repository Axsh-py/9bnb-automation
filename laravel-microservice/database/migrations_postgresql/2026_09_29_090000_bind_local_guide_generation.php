<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE FUNCTION local_guide_input(snapshot_id bigint, as_of timestamptz) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('version','verified-local-evidence-v1','items',local_guide_catalogue(snapshot_id,as_of),
  'status',CASE WHEN EXISTS(SELECT 1 FROM destination_local_evidence_checks c JOIN destination_source_evidence s ON s.id=c.source_evidence_id
   JOIN destination_evidence_verifications v ON v.id=s.verification_id
   WHERE s.destination_id=(SELECT destination_id FROM property_snapshots WHERE id=snapshot_id)
    AND c.status='completed' AND v.status='completed' AND s.fetched_at BETWEEN as_of-interval '7 days' AND as_of
    AND EXISTS(SELECT 1 FROM destination_research_finalizations f WHERE f.research_run_id=s.research_run_id))
  THEN 'completed' ELSE 'unavailable' END)
$$;
CREATE FUNCTION guard_local_guide_input() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE expected jsonb; snapshot_id bigint;
BEGIN
 IF NEW.payload->'policy' ? 'local_guide' THEN
  IF NEW.payload->'policy'->>'version' IS DISTINCT FROM 'content-generation-v3-local-guide'
   OR NEW.payload->'policy'->'local_guide'->>'version' IS DISTINCT FROM 'verified-local-evidence-v1'
   OR NEW.payload->'policy'->'semantic_grounding'->>'version' IS DISTINCT FROM 'closed-world-local-guide-v1'
  THEN RAISE EXCEPTION 'local guide requires its exact immutable generation and semantic policy'; END IF;
  snapshot_id:=CASE WHEN NEW.payload->>'request_kind'='property' THEN NEW.property_snapshot_id ELSE NULL END;
  expected:=local_guide_input(snapshot_id,NEW.frozen_at);
  IF NEW.payload->'local_guide' IS DISTINCT FROM expected THEN RAISE EXCEPTION 'local guide must match fresh finalized evidence and exact property distance'; END IF;
 ELSIF NEW.payload ? 'local_guide' THEN RAISE EXCEPTION 'local evidence requires a versioned guide policy';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER local_guide_input_guard BEFORE INSERT ON content_generation_inputs FOR EACH ROW EXECUTE FUNCTION guard_local_guide_input();

CREATE TABLE content_draft_local_groundings (
 draft_id bigint NOT NULL REFERENCES content_drafts(id),
 section_position integer NOT NULL,
 paragraph_position integer NOT NULL CHECK (paragraph_position BETWEEN 0 AND 3),
 local_evidence_id bigint NOT NULL REFERENCES destination_local_evidence(id),
 PRIMARY KEY(draft_id,section_position,paragraph_position,local_evidence_id),
 FOREIGN KEY(draft_id,section_position) REFERENCES content_draft_sections(draft_id,position)
);
CREATE TRIGGER draft_local_groundings_immutable BEFORE UPDATE OR DELETE ON content_draft_local_groundings FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER draft_local_groundings_closed BEFORE INSERT ON content_draft_local_groundings FOR EACH ROW EXECUTE FUNCTION guard_terminal_draft_children();
CREATE FUNCTION guard_local_draft_grounding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM content_drafts d JOIN content_generation_inputs i ON i.attempt_id=d.attempt_id
  CROSS JOIN LATERAL jsonb_array_elements(i.payload->'local_guide'->'items') e
  WHERE d.id=NEW.draft_id AND (e->>'local_evidence_id')::bigint=NEW.local_evidence_id
   AND (e->>'destination_id')::bigint=d.destination_id)
 THEN RAISE EXCEPTION 'local citation is outside the frozen property evidence'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER draft_local_grounding_guard BEFORE INSERT ON content_draft_local_groundings FOR EACH ROW EXECUTE FUNCTION guard_local_draft_grounding();

ALTER FUNCTION semantic_canonical_response(jsonb) RENAME TO semantic_canonical_response_v2;
CREATE FUNCTION semantic_canonical_response(r jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE result jsonb:=semantic_canonical_response_v2(r); si integer:=0; pi integer; s jsonb; p jsonb; ids jsonb;
BEGIN
 IF NOT (r->'sections'->0->'paragraphs'->0 ? 'local_evidence_ids') THEN RETURN result; END IF;
 FOR s IN SELECT value FROM jsonb_array_elements(r->'sections') LOOP
  pi:=0;
  FOR p IN SELECT value FROM jsonb_array_elements(s->'paragraphs') LOOP
   SELECT coalesce(jsonb_agg(v ORDER BY v),'[]') INTO ids FROM (SELECT DISTINCT value v FROM jsonb_array_elements(p->'local_evidence_ids')) x;
   result:=jsonb_set(result,ARRAY['sections',si::text,'paragraphs',pi::text,'local_evidence_ids'],ids);
   pi:=pi+1;
  END LOOP;
  si:=si+1;
 END LOOP;
 RETURN result;
END $$;

ALTER FUNCTION semantic_draft_response(bigint) RENAME TO semantic_draft_response_v2;
CREATE FUNCTION semantic_draft_response(draft bigint) RETURNS jsonb LANGUAGE plpgsql STABLE AS $$
DECLARE result jsonb:=semantic_draft_response_v2(draft); si integer:=0; pi integer; s jsonb; p jsonb; ids jsonb;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM content_drafts d JOIN content_generation_inputs i ON i.attempt_id=d.attempt_id WHERE d.id=draft AND i.payload->'policy' ? 'local_guide') THEN RETURN result; END IF;
 FOR s IN SELECT value FROM jsonb_array_elements(result->'sections') LOOP
  pi:=0;
  FOR p IN SELECT value FROM jsonb_array_elements(s->'paragraphs') LOOP
   SELECT coalesce(jsonb_agg(local_evidence_id ORDER BY local_evidence_id),'[]') INTO ids FROM content_draft_local_groundings
     WHERE draft_id=draft AND section_position=si AND paragraph_position=pi;
   result:=jsonb_set(result,ARRAY['sections',si::text,'paragraphs',pi::text,'local_evidence_ids'],ids);
   pi:=pi+1;
  END LOOP;
  si:=si+1;
 END LOOP;
 RETURN result;
END $$;

CREATE FUNCTION local_guide_scoped_sources(payload jsonb, ids jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
 SELECT coalesce(jsonb_agg(jsonb_build_object('kind','local_evidence','reference',e->'local_evidence_id',
  'value',e-ARRAY['local_evidence_id','destination_id','evidence_hash']) ORDER BY (e->>'local_evidence_id')::bigint),'[]')
 FROM jsonb_array_elements(coalesce(payload->'local_guide'->'items','[]')) e WHERE ids @> jsonb_build_array(e->'local_evidence_id')
$$;
ALTER FUNCTION semantic_scoped_units(jsonb,jsonb) RENAME TO semantic_scoped_units_v2;
CREATE FUNCTION semantic_scoped_units(payload jsonb,response jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE units jsonb:=semantic_scoped_units_v2(payload,response); s jsonb; p jsonb; u jsonb; si integer:=0; pi integer; ui integer; ids jsonb; section_ids jsonb; all_ids jsonb:='[]';
BEGIN
 IF NOT (payload->'policy' ? 'local_guide') THEN RETURN units; END IF;
 ui:=0;
 FOR s IN SELECT value FROM jsonb_array_elements(response->'sections') LOOP
  section_ids:='[]'; pi:=0;
  FOR p IN SELECT value FROM jsonb_array_elements(s->'paragraphs') LOOP
   ids:=coalesce(p->'local_evidence_ids','[]');
   units:=jsonb_set(units,ARRAY[ui::text,'cited_sources'],(units->ui->'cited_sources')||local_guide_scoped_sources(payload,ids));
   section_ids:=section_ids||ids; pi:=pi+1; ui:=ui+1;
  END LOOP;
  units:=jsonb_set(units,ARRAY[ui::text,'cited_sources'],(units->ui->'cited_sources')||local_guide_scoped_sources(payload,section_ids));
  all_ids:=all_ids||section_ids; ui:=ui+1; si:=si+1;
 END LOOP;
 units:=jsonb_set(units,ARRAY[ui::text,'cited_sources'],(units->ui->'cited_sources')||local_guide_scoped_sources(payload,all_ids));
 ui:=ui+1;
 units:=jsonb_set(units,ARRAY[ui::text,'cited_sources'],(units->ui->'cited_sources')||local_guide_scoped_sources(payload,all_ids));
 RETURN units;
END $$;

CREATE FUNCTION render_grounded_content_body(response jsonb,payload jsonb) RETURNS text LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE parts text[]:=ARRAY[]::text[]; s jsonb; p jsonb; links text;
BEGIN
 FOR s IN SELECT value FROM jsonb_array_elements(response->'sections') LOOP
  parts:=array_append(parts,'## '||btrim(s->>'heading'));
  FOR p IN SELECT value FROM jsonb_array_elements(s->'paragraphs') LOOP
   parts:=array_append(parts,btrim(p->>'text'));
   SELECT string_agg('[Verified source]('||replace(replace(replace(replace(e->>'source_url','(','%28'),')','%29'),'[','%5B'),']','%5D')||')',' · ' ORDER BY (e->>'local_evidence_id')::bigint)
    INTO links FROM jsonb_array_elements(coalesce(payload->'local_guide'->'items','[]')) e
    WHERE coalesce(p->'local_evidence_ids','[]') @> jsonb_build_array(e->'local_evidence_id');
   IF links IS NOT NULL THEN parts:=array_append(parts,'Sources: '||links); END IF;
  END LOOP;
 END LOOP;
 RETURN array_to_string(parts,E'\n\n');
END $$;

CREATE OR REPLACE FUNCTION bind_semantic_draft() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE approved jsonb; payload jsonb;
BEGIN
 SELECT response INTO STRICT approved FROM content_semantic_candidates WHERE attempt_id=NEW.attempt_id AND purpose='generation';
 IF approved IS DISTINCT FROM semantic_canonical_response(semantic_draft_response(NEW.id))
 THEN RAISE EXCEPTION 'draft text or paragraph citations differ from the semantic candidate'; END IF;
 SELECT i.payload INTO STRICT payload FROM content_generation_inputs i WHERE attempt_id=NEW.attempt_id;
 IF render_grounded_content_body(approved,payload) IS DISTINCT FROM NEW.body_markdown THEN RAISE EXCEPTION 'draft body or links differ from the semantic candidate'; END IF;
 RETURN NULL;
END $$;

CREATE OR REPLACE FUNCTION require_atomic_content_draft() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE d content_drafts; missing integer;
BEGIN
 IF NEW.status='completed' THEN
  SELECT * INTO STRICT d FROM content_drafts WHERE evaluation_id=NEW.id;
  IF NOT EXISTS(SELECT 1 FROM content_draft_sections WHERE draft_id=d.id) THEN RAISE EXCEPTION 'completed generation requires sections'; END IF;
  SELECT count(*) INTO missing FROM content_draft_sections s CROSS JOIN LATERAL generate_series(0,jsonb_array_length(s.paragraphs)-1) n(pos)
   WHERE s.draft_id=d.id AND NOT EXISTS(SELECT 1 FROM content_draft_groundings g WHERE g.draft_id=d.id AND g.section_position=s.position AND g.paragraph_position=n.pos)
    AND NOT EXISTS(SELECT 1 FROM content_draft_local_groundings g WHERE g.draft_id=d.id AND g.section_position=s.position AND g.paragraph_position=n.pos);
  IF missing<>0 THEN RAISE EXCEPTION 'every generated paragraph requires persisted provenance'; END IF;
 END IF;
 RETURN NULL;
END $$;
SQL);
        // Preserve the original candidate ownership/policy/hash checks; expand only the accepted version pair.
        $definition = DB::selectOne("SELECT pg_get_functiondef('guard_semantic_candidate()'::regprocedure) AS definition")->definition;
        $definition = str_replace("NEW.verifier_policy->>'version' IS DISTINCT FROM 'closed-world-entailment-v1'", "coalesce(NEW.verifier_policy->>'version','') NOT IN ('closed-world-entailment-v1','closed-world-local-guide-v1')", $definition);
        DB::unprepared($definition);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: retain guide citations and exact semantic bindings.');
    }
};
