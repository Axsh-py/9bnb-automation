<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE FUNCTION seo_json_keys(v jsonb, keys text[]) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
    SELECT jsonb_typeof(v)='object' AND v ?& keys AND (v-keys)='{}'::jsonb
$$;
-- No raw URLs, routing tokens, SEO metrics or instruction strings enter the text catalogue.
-- Unsafe inventory titles are omitted; unsafe destination names block execution.
CREATE FUNCTION seo_public_text(v text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE WHEN v IS NOT NULL AND length(v) BETWEEN 1 AND 500 AND v !~ '[[:cntrl:]]'
        AND v !~* '(://|www\.|[[:alnum:]-]+\.(com|org|net|io|test|example|mx)([/?#[:space:]]|$)|token[ =]|signature[ =]|sk-ant-|```|<[^>]+>|ignore.{0,30}instructions|send.{0,20}secrets|write.{0,20}(article|body)|search.?volume|keyword.?difficulty|\mcpc\M|rank(ing|s)?|traffic|popular|high.volume|low.competition|click.through|projected.visits)'
        THEN btrim(regexp_replace(v,'[[:space:]]+',' ','g')) ELSE NULL END
$$;
CREATE FUNCTION seo_validate_policy(p jsonb) RETURNS boolean LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE l jsonb; k text; loc record; v jsonb;
BEGIN
    FOREACH k IN ARRAY ARRAY['version','provider','model','mode'] LOOP
        IF jsonb_typeof(p->k) IS DISTINCT FROM 'string' THEN RETURN false; END IF;
    END LOOP;
    IF NOT seo_json_keys(p,ARRAY['version','enabled','create_locale','allowed_types','locales','limits','search_intents','schema_intents',
        'provider','model','mode','lease_seconds','retry_seconds','max_failures','dispatch_limit'])
        OR p->>'version'<>'seo-planning-v1' OR jsonb_typeof(p->'enabled')<>'boolean'
        OR p->>'provider'<>'anthropic' OR p->>'model' !~ '^claude-[a-zA-Z0-9_.-]{1,80}$'
        OR p->>'mode' NOT IN ('anthropic','deterministic')
        OR jsonb_typeof(p->'allowed_types')<>'array' OR jsonb_array_length(p->'allowed_types') NOT BETWEEN 1 AND 4
        OR NOT p->'allowed_types' <@ '["destination_guide","destination_page","article","faq"]'::jsonb
        OR jsonb_typeof(p->'search_intents')<>'array' OR jsonb_array_length(p->'search_intents') NOT BETWEEN 1 AND 2
        OR NOT p->'search_intents' <@ '["informational","navigational"]'::jsonb
        OR jsonb_typeof(p->'schema_intents')<>'array' OR jsonb_array_length(p->'schema_intents') NOT BETWEEN 1 AND 5
        OR NOT p->'schema_intents' <@ '["WebPage","Article","BlogPosting","FAQPage","BreadcrumbList"]'::jsonb
        OR jsonb_typeof(p->'locales')<>'object' OR (SELECT count(*) FROM jsonb_object_keys(p->'locales'))>8
    THEN RETURN false; END IF;
    IF p->'create_locale'<>'null'::jsonb AND (jsonb_typeof(p->'create_locale')<>'string'
        OR p->>'create_locale' !~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$') THEN RETURN false; END IF;
    FOREACH k IN ARRAY ARRAY['lease_seconds','retry_seconds','max_failures','dispatch_limit'] LOOP
        IF jsonb_typeof(p->k)<>'number' OR p->>k !~ '^[0-9]+$' THEN RETURN false; END IF;
    END LOOP;
    IF (p->>'lease_seconds')::int NOT BETWEEN 120 AND 300 OR (p->>'retry_seconds')::int NOT BETWEEN 300 AND 86400
        OR (p->>'max_failures')::int NOT BETWEEN 1 AND 5 OR (p->>'dispatch_limit')::int NOT BETWEEN 1 AND 25 THEN RETURN false; END IF;
    l:=p->'limits';
    IF NOT seo_json_keys(l,ARRAY['title','meta','meta_target_min','h1','topic','heading','question','topics','sections','h3','faqs','slug']) THEN RETURN false; END IF;
    FOR k,v IN SELECT * FROM jsonb_each(l) LOOP
        IF jsonb_typeof(v)<>'number' OR v::text !~ '^[0-9]+$' OR v::int<1 THEN RETURN false; END IF;
    END LOOP;
    IF (l->>'title')::int>65 OR (l->>'meta')::int>160 OR (l->>'meta_target_min')::int>(l->>'meta')::int
        OR (l->>'h1')::int>120 OR (l->>'topic')::int>120 OR (l->>'heading')::int>160 OR (l->>'question')::int>160
        OR (l->>'topics')::int>8 OR (l->>'sections')::int>12 OR (l->>'h3')::int>4 OR (l->>'faqs')::int>8
        OR (l->>'slug')::int NOT BETWEEN 40 AND 100 THEN RETURN false; END IF;
    FOR loc IN SELECT * FROM jsonb_each(p->'locales') LOOP
        IF loc.key !~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$'
            OR NOT seo_json_keys(loc.value,ARRAY['topics','headings','questions']) THEN RETURN false; END IF;
        FOREACH k IN ARRAY ARRAY['topics','headings','questions'] LOOP
            IF jsonb_typeof(loc.value->k)<>'array' OR jsonb_array_length(loc.value->k) NOT BETWEEN 1 AND 8 THEN RETURN false; END IF;
            FOR v IN SELECT value FROM jsonb_array_elements(loc.value->k) LOOP
                IF jsonb_typeof(v)<>'string' OR seo_public_text(v#>>'{}') IS NULL OR length(v#>>'{}')>120
                    OR v#>>'{}' ~ '[0-9]' OR v#>>'{}' ~* '\m(best|cheapest|top|ultimate)\M'
                    OR (k='questions' AND v#>>'{}' !~ '\?$') THEN RETURN false; END IF;
            END LOOP;
        END LOOP;
    END LOOP;
    RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;
CREATE FUNCTION guard_seo_planning_policy() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NOT seo_validate_policy(NEW.payload) THEN RAISE EXCEPTION 'invalid bounded SEO policy'; END IF;
    NEW.fingerprint:=encode(sha256(convert_to(NEW.payload::text,'UTF8')),'hex');
    RETURN NEW;
END $$;
CREATE TRIGGER seo_policy_guard BEFORE INSERT ON seo_content_planning_policies FOR EACH ROW EXECUTE FUNCTION guard_seo_planning_policy();

CREATE FUNCTION seo_current_target(oid bigint, sid bigint) RETURNS bigint LANGUAGE sql STABLE AS $$
    SELECT current_item.id FROM content_opportunities o
    JOIN content_inventory_items original ON original.id=o.target_existing_content_id
    JOIN content_inventory_snapshots original_snapshot ON original_snapshot.id=original.snapshot_id
    JOIN content_inventory_scopes original_scope ON original_scope.id=original_snapshot.scope_id
    JOIN content_inventory_snapshots current_snapshot ON current_snapshot.id=sid
    JOIN content_inventory_scopes current_scope ON current_scope.id=current_snapshot.scope_id
        AND current_scope.destination_id=o.destination_id AND current_scope.source_system=original_scope.source_system
    JOIN content_inventory_items current_item ON current_item.snapshot_id=sid AND current_item.external_content_id=original.external_content_id
        AND current_item.content_type=o.content_type AND current_item.locale IS NOT DISTINCT FROM o.locale
        AND current_item.publication_status IN ('published','draft','scheduled')
    WHERE o.id=oid AND o.action='update'
$$;
CREATE FUNCTION seo_slug_candidate(oid bigint, sid bigint, max_length integer) RETURNS text LANGUAGE plpgsql STABLE AS $$
DECLARE base text; candidate text; n integer; suffix text;
BEGIN
    SELECT btrim(regexp_replace(lower(d.canonical_key||'-'||o.content_type),'[^a-z0-9]+','-','g'),'-')
        INTO base FROM content_opportunities o JOIN destinations d ON d.id=o.destination_id WHERE o.id=oid;
    IF base IS NULL OR base='' THEN RETURN NULL; END IF;
    FOR n IN 0..15 LOOP
        suffix:='-p'||oid::text||CASE WHEN n=0 THEN '' ELSE '-'||n::text END;
        candidate:=rtrim(left(base,max_length-length(suffix)),'-')||suffix;
        IF NOT EXISTS (SELECT 1 FROM content_inventory_items WHERE snapshot_id=sid
            AND publication_status IN ('published','draft','scheduled')
            AND regexp_replace(rtrim(split_part(split_part(canonical_url,'?',1),'#',1),'/'),'^.*/','')=candidate)
        THEN RETURN candidate; END IF;
    END LOOP;
    RETURN NULL;
END $$;
CREATE FUNCTION seo_planning_reason(oid bigint, pid bigint, sid bigint, at_time timestamptz) RETURNS text LANGUAGE plpgsql STABLE AS $$
DECLARE o content_opportunities%ROWTYPE; p jsonb; loc text; tid bigint;
BEGIN
    SELECT * INTO o FROM content_opportunities WHERE id=oid;
    IF NOT FOUND OR NOT EXISTS (SELECT 1 FROM content_opportunity_evaluations WHERE id=o.evaluation_id AND status='completed')
        THEN RETURN 'policy_unavailable'; END IF;
    SELECT payload INTO p FROM seo_content_planning_policies WHERE id=pid;
    IF p IS NULL THEN RETURN 'policy_unavailable'; END IF;
    IF NOT (p->>'enabled')::boolean THEN RETURN 'feature_disabled'; END IF;
    IF NOT p->'allowed_types' ? o.content_type THEN RETURN 'content_type_disabled'; END IF;
    IF NOT EXISTS (SELECT 1 FROM destinations WHERE id=o.destination_id AND status='active') THEN RETURN 'destination_unavailable'; END IF;
    IF (SELECT seo_public_text(name) FROM destinations WHERE id=o.destination_id) IS NULL THEN RETURN 'unsafe_source_data'; END IF;
    IF o.action='create' AND p->>'create_locale' IS NULL THEN RETURN 'locale_policy_unavailable'; END IF;
    IF NOT EXISTS (SELECT 1 FROM content_inventory_scopes c JOIN content_inventory_snapshots s ON s.id=c.current_snapshot_id
        WHERE c.destination_id=o.destination_id AND s.id=sid AND s.status='complete' AND s.synchronized_at<=at_time
            AND s.valid_until>at_time AND s.valid_until>clock_timestamp()) THEN RETURN 'inventory_unavailable'; END IF;
    IF o.action='update' THEN
        tid:=seo_current_target(oid,sid);
        IF tid IS NULL THEN RETURN 'target_unavailable'; END IF;
        SELECT locale INTO loc FROM content_inventory_items WHERE id=tid;
        IF loc IS NULL THEN RETURN 'target_locale_unavailable'; END IF;
    ELSE
        loc:=p->>'create_locale';
        IF o.content_type IN ('destination_guide','destination_page','faq') AND EXISTS (
            SELECT 1 FROM content_inventory_items WHERE snapshot_id=sid AND content_type=o.content_type AND publication_status IN ('published','draft','scheduled'))
        THEN RETURN 'singleton_conflict'; END IF;
        IF seo_slug_candidate(oid,sid,(p->'limits'->>'slug')::int) IS NULL THEN RETURN 'slug_collision'; END IF;
    END IF;
    IF NOT p->'locales' ? loc THEN RETURN 'locale_policy_unavailable'; END IF;
    RETURN NULL;
END $$;

-- The only caller inputs are canonical evaluation/policy/snapshot identities.
-- Every evidence row comes through this exact opportunity's normalized bindings.
CREATE FUNCTION build_seo_content_plan_input(eid bigint, pid bigint, sid bigint) RETURNS jsonb LANGUAGE plpgsql STABLE AS $$
DECLARE result jsonb; p jsonb; pack jsonb; loc text; oid bigint; destination_label text; claim_ids jsonb; phrases jsonb; headings jsonb; questions jsonb;
BEGIN
    SELECT e.opportunity_id INTO STRICT oid FROM seo_content_plan_evaluations e WHERE e.id=eid;
    SELECT payload INTO STRICT p FROM seo_content_planning_policies WHERE id=pid;
    SELECT CASE WHEN o.action='create' THEN p->>'create_locale' ELSE i.locale END,seo_public_text(d.name)
        INTO loc,destination_label FROM content_opportunities o JOIN destinations d ON d.id=o.destination_id
        LEFT JOIN content_inventory_items i ON i.id=seo_current_target(oid,sid) WHERE o.id=oid;
    SELECT jsonb_agg(evidence_claim_id ORDER BY evidence_claim_id) INTO claim_ids FROM content_opportunity_evidence WHERE opportunity_id=oid;
    pack:=p->'locales'->loc;
    SELECT COALESCE(jsonb_agg(jsonb_build_object('text',replace(value,'{destination}',destination_label),'evidence_claim_ids',claim_ids) ORDER BY ord),'[]'::jsonb)
        INTO phrases FROM jsonb_array_elements_text(pack->'topics') WITH ORDINALITY t(value,ord);
    SELECT COALESCE(jsonb_agg(jsonb_build_object('text',replace(value,'{destination}',destination_label),'evidence_claim_ids','[]'::jsonb) ORDER BY ord),'[]'::jsonb)
        INTO headings FROM jsonb_array_elements_text(pack->'headings') WITH ORDINALITY t(value,ord);
    SELECT COALESCE(jsonb_agg(jsonb_build_object('text',replace(value,'{destination}',destination_label),'evidence_claim_ids','[]'::jsonb) ORDER BY ord),'[]'::jsonb)
        INTO questions FROM jsonb_array_elements_text(pack->'questions') WITH ORDINALITY t(value,ord);
    -- Complete verified statements only: no substring/word-bag entailment shortcut,
    -- no model-created factual assertion, number, place name or FAQ premise.
    SELECT phrases||COALESCE(jsonb_agg(jsonb_build_object('text',seo_public_text(c.statement),'evidence_claim_ids',jsonb_build_array(c.id)) ORDER BY c.id),'[]'::jsonb)
        INTO phrases FROM content_opportunity_evidence b JOIN destination_evidence_claims c ON c.id=b.evidence_claim_id
        WHERE b.opportunity_id=oid AND seo_public_text(c.statement) IS NOT NULL;
    SELECT headings||COALESCE(jsonb_agg(jsonb_build_object('text',seo_public_text(c.statement),'evidence_claim_ids',jsonb_build_array(c.id)) ORDER BY c.id),'[]'::jsonb)
        INTO headings FROM content_opportunity_evidence b JOIN destination_evidence_claims c ON c.id=b.evidence_claim_id
        WHERE b.opportunity_id=oid AND seo_public_text(c.statement) IS NOT NULL;
    SELECT jsonb_build_object(
        'evaluation_id',e.id,
        'opportunity',jsonb_build_object('id',o.id,'evaluation_id',o.evaluation_id,'finalization_id',o.finalization_id,
            'action',o.action,'content_type',o.content_type,'priority',o.priority,'subject_fingerprint',o.subject_fingerprint),
        'destination',jsonb_build_object('id',d.id,'name',destination_label),'locale',loc,
        'inventory',jsonb_build_object('snapshot_id',s.id,'fingerprint',s.fingerprint),
        'target',CASE WHEN t.id IS NULL THEN NULL ELSE jsonb_build_object('id',t.id,'content_type',t.content_type,
            'title',seo_public_text(t.title),'locale',t.locale,'publication_status',t.publication_status,'metadata_fingerprint',t.metadata_fingerprint) END,
        'claims',(SELECT jsonb_agg(jsonb_build_object('evidence_claim_id',c.id,'assessment_decision_id',a.id,'classification',a.classification,
            'category',c.category,'statement',seo_public_text(c.statement),'event_date',c.event_date,'claim_hash',c.claim_hash) ORDER BY c.id)
            FROM content_opportunity_evidence b JOIN destination_evidence_claims c ON c.id=b.evidence_claim_id
            JOIN destination_evidence_assessment_claims a ON a.id=b.assessment_decision_id WHERE b.opportunity_id=o.id),
        'policy_id',pid,'policy_fingerprint',(SELECT fingerprint FROM seo_content_planning_policies WHERE id=pid),'policy',p,
        'allowed_search_intents',(SELECT jsonb_agg(value ORDER BY value) FROM jsonb_array_elements_text(p->'search_intents')
            WHERE value='informational' OR (value='navigational' AND o.content_type IN ('destination_guide','destination_page'))),
        'allowed_schema_intents',(SELECT jsonb_agg(value ORDER BY value) FROM jsonb_array_elements_text(p->'schema_intents')
            WHERE value='BreadcrumbList' OR (o.content_type IN ('destination_guide','destination_page') AND value='WebPage')
                OR (o.content_type='article' AND value IN ('Article','BlogPosting')) OR (o.content_type='faq' AND value='FAQPage')),
        'allowed_update_scopes',CASE WHEN o.action='create' THEN '["initial_structure"]'::jsonb
            WHEN EXISTS (SELECT 1 FROM content_opportunity_evidence b JOIN destination_evidence_assessment_claims a ON a.id=b.assessment_decision_id
                WHERE b.opportunity_id=o.id AND a.classification='new_meaningful')
            THEN '["metadata_refresh","faq_refresh","section_refresh","structural_refresh","full_rewrite"]'::jsonb
            ELSE '["metadata_refresh","faq_refresh","section_refresh"]'::jsonb END,
        'catalogue',jsonb_build_object('phrases',phrases,'headings',headings,'questions',questions)
    ) INTO result FROM seo_content_plan_evaluations e JOIN content_opportunities o ON o.id=e.opportunity_id
        JOIN destinations d ON d.id=o.destination_id JOIN content_inventory_snapshots s ON s.id=sid
        LEFT JOIN content_inventory_items t ON t.id=seo_current_target(o.id,sid) WHERE e.id=eid;
    RETURN result;
END $$;

CREATE FUNCTION seo_plan_fields(r jsonb) RETURNS TABLE(path text, kind text, ordinal integer, parent_position integer, node jsonb) LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE k text; h jsonb; child jsonb; n integer:=0; parent integer; ord integer:=0;
BEGIN
    FOREACH k IN ARRAY ARRAY['primary_topic','seo_title','meta_description','h1'] LOOP
        path:=k; kind:=CASE WHEN k='primary_topic' THEN 'topic' ELSE 'metadata' END; ordinal:=0; parent_position:=NULL; node:=r->k; RETURN NEXT;
    END LOOP;
    FOR h IN SELECT value FROM jsonb_array_elements(r->'supporting_topics') LOOP
        ord:=ord+1; path:='supporting_topics.'||(ord-1)::text; kind:='topic'; ordinal:=ord; parent_position:=NULL; node:=h; RETURN NEXT;
    END LOOP;
    ord:=0;
    FOR h IN SELECT value FROM jsonb_array_elements(r->'outline') LOOP
        path:='outline.'||ord::text||'.h2'; kind:='h2'; ordinal:=n; parent:=n; parent_position:=NULL; node:=h->'h2'; RETURN NEXT; n:=n+1;
        FOR child IN SELECT value FROM jsonb_array_elements(h->'h3') LOOP
            path:='outline.'||ord::text||'.h3.'||(n-parent-1)::text; kind:='h3'; ordinal:=n; parent_position:=parent; node:=child; RETURN NEXT; n:=n+1;
        END LOOP;
        ord:=ord+1;
    END LOOP;
    ord:=0;
    FOR h IN SELECT value FROM jsonb_array_elements(r->'faq_questions') LOOP
        path:='faq_questions.'||ord::text; kind:='faq'; ordinal:=ord; parent_position:=NULL; node:=h; RETURN NEXT; ord:=ord+1;
    END LOOP;
END $$;
CREATE FUNCTION seo_validate_response(i jsonb, r jsonb) RETURNS boolean LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE f record; h jsonb; lim jsonb:=i->'policy'->'limits'; catalogue jsonb; max_length integer; ids jsonb; c jsonb;
BEGIN
    IF NOT seo_json_keys(r,ARRAY['search_intent','primary_topic','supporting_topics','seo_title','meta_description','h1','update_scope','outline','faq_questions','schema_intents'])
        OR jsonb_typeof(r->'search_intent')<>'string' OR NOT i->'allowed_search_intents' ? (r->>'search_intent')
        OR jsonb_typeof(r->'update_scope')<>'string' OR NOT i->'allowed_update_scopes' ? (r->>'update_scope')
        OR jsonb_typeof(r->'supporting_topics')<>'array' OR jsonb_array_length(r->'supporting_topics')>(lim->>'topics')::int
        OR jsonb_typeof(r->'outline')<>'array' OR jsonb_array_length(r->'outline') NOT BETWEEN 1 AND (lim->>'sections')::int
        OR jsonb_typeof(r->'faq_questions')<>'array' OR jsonb_array_length(r->'faq_questions')>(lim->>'faqs')::int
        OR (i->'opportunity'->>'content_type'='faq' AND jsonb_array_length(r->'faq_questions')=0)
        OR jsonb_typeof(r->'schema_intents')<>'array' OR jsonb_array_length(r->'schema_intents') NOT BETWEEN 1 AND 3
        OR NOT (r->'schema_intents') <@ (i->'allowed_schema_intents')
        OR (SELECT count(DISTINCT value) FROM jsonb_array_elements(r->'schema_intents'))<>jsonb_array_length(r->'schema_intents')
    THEN RETURN false; END IF;
    FOR h IN SELECT value FROM jsonb_array_elements(r->'outline') LOOP
        IF NOT seo_json_keys(h,ARRAY['h2','h3']) OR jsonb_typeof(h->'h3')<>'array' OR jsonb_array_length(h->'h3')>(lim->>'h3')::int THEN RETURN false; END IF;
    END LOOP;
    FOR f IN SELECT * FROM seo_plan_fields(r) LOOP
        IF NOT seo_json_keys(f.node,ARRAY['text','evidence_claim_ids']) OR jsonb_typeof(f.node->'text')<>'string'
            OR seo_public_text(f.node->>'text') IS DISTINCT FROM f.node->>'text' OR jsonb_typeof(f.node->'evidence_claim_ids')<>'array' THEN RETURN false; END IF;
        max_length:=CASE f.path WHEN 'seo_title' THEN (lim->>'title')::int WHEN 'meta_description' THEN (lim->>'meta')::int
            WHEN 'h1' THEN (lim->>'h1')::int ELSE CASE WHEN f.kind='topic' THEN (lim->>'topic')::int WHEN f.kind='faq' THEN (lim->>'question')::int ELSE (lim->>'heading')::int END END;
        IF length(f.node->>'text')>max_length THEN RETURN false; END IF;
        catalogue:=i->'catalogue'->(CASE WHEN f.kind IN ('h2','h3') THEN 'headings' WHEN f.kind='faq' THEN 'questions' ELSE 'phrases' END);
        IF NOT catalogue @> jsonb_build_array(f.node) THEN RETURN false; END IF;
        ids:=f.node->'evidence_claim_ids';
        IF (SELECT count(DISTINCT value) FROM jsonb_array_elements(ids))<>jsonb_array_length(ids) THEN RETURN false; END IF;
        FOR c IN SELECT value FROM jsonb_array_elements(ids) LOOP
            IF jsonb_typeof(c)<>'number' OR c::text !~ '^[1-9][0-9]*$' OR NOT EXISTS (
                SELECT 1 FROM jsonb_array_elements(i->'claims') b WHERE b->'evidence_claim_id'=c) THEN RETURN false; END IF;
        END LOOP;
    END LOOP;
    IF EXISTS (SELECT 1 FROM seo_plan_fields(r) WHERE kind IN ('topic','faq')
        GROUP BY kind,lower(regexp_replace(btrim(node->>'text'),'[[:space:]]+',' ','g')) HAVING count(*)>1) THEN RETURN false; END IF;
    RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END $$;
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: retain canonical planning provenance and validation.');
    }
};
