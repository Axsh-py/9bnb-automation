--
-- PostgreSQL database dump
--

-- Dumped from database version 17.5 (Debian 17.5-1.pgdg110+1)
-- Dumped by pg_dump version 17.5 (Debian 17.5-1.pgdg110+1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA public;


--
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA public IS 'standard public schema';


--
-- Name: apply_evidence_recovery(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.apply_evidence_recovery() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    UPDATE destination_research_discoveries SET verification_pending=false WHERE id=NEW.discovery_id;
    UPDATE destination_research_states SET status='deferred',retry_at=NEW.created_at,
        fallback_execution_id=NULL,fallback_status='not_evaluated',updated_at=NEW.created_at
        WHERE destination_id=NEW.destination_id;
    RETURN NULL;
END $$;


--
-- Name: automation_property_facts_hash(bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.automation_property_facts_hash(snapshot_id bigint) RETURNS text
    LANGUAGE sql STABLE
    AS $$
    SELECT encode(sha256(convert_to((generation_property_payload(snapshot_id)->'facts')::text,'UTF8')),'hex')
$$;


--
-- Name: automation_property_seo(bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.automation_property_seo(snapshot_id bigint) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
    SELECT jsonb_build_object(
        'locale','en', 'h1',p.title,
        'seo_title',left(p.title || ' in ' || p.city || ' | 9bnb',70),
        'meta_description',left('Explore ' || p.title || ' in ' || p.city || '. Read property details and amenities before planning your stay.',160),
        'slug',trim(both '-' from left(regexp_replace(translate(lower(p.title || '-' || p.city),'áéíóúüñ','aeiouun'),'[^a-z0-9]+','-','g'),80))
            || '-' || substr(md5(p.source_system || '/' || p.source_property_id),1,10),
        'method','property-facts-v1') FROM property_snapshots p WHERE p.id=snapshot_id
$$;


--
-- Name: bind_recovered_research_run(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.bind_recovered_research_run() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE recovery destination_evidence_recoveries%ROWTYPE; s destination_research_states%ROWTYPE;
BEGIN
    IF TG_OP='UPDATE' THEN
        IF NEW.evidence_recovery_id IS DISTINCT FROM OLD.evidence_recovery_id THEN
            RAISE EXCEPTION 'research recovery lineage is immutable';
        END IF;
        RETURN NEW;
    END IF;
    SELECT * INTO STRICT s FROM destination_research_states WHERE destination_id=NEW.destination_id FOR UPDATE;
    SELECT e.* INTO recovery FROM destination_evidence_recoveries e WHERE e.destination_id=NEW.destination_id
        AND NOT EXISTS (SELECT 1 FROM destination_research_runs used WHERE used.evidence_recovery_id=e.id)
        ORDER BY e.id DESC LIMIT 1;
    IF FOUND THEN
        IF s.status<>'deferred' OR s.retry_at IS DISTINCT FROM recovery.created_at
            OR NEW.started_at<recovery.created_at OR NEW.status<>'running' OR NEW.research_mode<>'retry'
            OR (NEW.evidence_recovery_id IS NOT NULL AND NEW.evidence_recovery_id<>recovery.id)
        THEN RAISE EXCEPTION 'fresh research must consume the exact pending recovery'; END IF;
        NEW.evidence_recovery_id := recovery.id;
    ELSIF NEW.evidence_recovery_id IS NOT NULL THEN
        RAISE EXCEPTION 'research recovery cannot be reused or fabricated';
    END IF;
    RETURN NEW;
END $$;


--
-- Name: bind_semantic_draft(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.bind_semantic_draft() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE approved jsonb; payload jsonb;
BEGIN
 SELECT response INTO STRICT approved FROM content_semantic_candidates WHERE attempt_id=NEW.attempt_id AND purpose='generation';
 IF approved IS DISTINCT FROM semantic_canonical_response(semantic_draft_response(NEW.id))
 THEN RAISE EXCEPTION 'draft text or paragraph citations differ from the semantic candidate'; END IF;
 SELECT i.payload INTO STRICT payload FROM content_generation_inputs i WHERE attempt_id=NEW.attempt_id;
 IF render_grounded_content_body(approved,payload) IS DISTINCT FROM NEW.body_markdown THEN RAISE EXCEPTION 'draft body or links differ from the semantic candidate'; END IF;
 RETURN NULL;
END $$;


--
-- Name: build_content_opportunity_input(bigint, bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.build_content_opportunity_input(eid bigint, sid bigint, frozen timestamp with time zone) RETURNS jsonb
    LANGUAGE plpgsql STABLE
    AS $$
DECLARE payload jsonb; request content_article_editorial_requests%ROWTYPE;
BEGIN
    payload := build_general_content_opportunity_input(eid,sid,frozen);
    SELECT r.* INTO request FROM content_article_editorial_requests r
        JOIN content_opportunity_evaluations e ON e.editorial_request_id=r.id WHERE e.id=eid;
    IF FOUND THEN
        payload := jsonb_set(payload,'{policy,content_types}','["article"]'::jsonb);
        payload := jsonb_set(payload,'{policy,actions}','["create"]'::jsonb);
        payload := jsonb_set(payload,'{policy,maximum_opportunities}','1'::jsonb);
        payload := payload || jsonb_build_object('editorial_request',jsonb_build_object(
            'id',request.id,'parent_evaluation_id',request.parent_evaluation_id,
            'requested_content_type',request.requested_content_type,'requested_action',request.requested_action,
            'reason_code',request.reason_code));
    END IF;
    RETURN payload;
END $$;


--
-- Name: build_general_content_opportunity_input(bigint, bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.build_general_content_opportunity_input(eid bigint, sid bigint, frozen timestamp with time zone) RETURNS jsonb
    LANGUAGE plpgsql STABLE
    AS $$
BEGIN RETURN (
WITH identity AS (
    SELECT e.*,r.research_scope,d.name,d.canonical_key,d.status AS destination_status
    FROM content_opportunity_evaluations e JOIN destination_research_finalizations f ON f.id=e.finalization_id
    JOIN destination_research_runs r ON r.id=f.research_run_id JOIN destinations d ON d.id=e.destination_id WHERE e.id=eid
), inventory AS (
    SELECT s.*,c.locale,c.source_system FROM content_inventory_snapshots s
    JOIN content_inventory_scopes c ON c.id=s.scope_id JOIN identity e ON e.destination_id=c.destination_id WHERE s.id=sid
), claims AS (
    SELECT a.id AS assessment_decision_id,c.id AS evidence_claim_id,a.classification,c.category,c.statement,c.event_date,c.claim_hash
    FROM identity e JOIN destination_evidence_assessment_claims a ON a.assessment_id=e.assessment_id
    JOIN destination_evidence_claims c ON c.id=a.evidence_claim_id
    WHERE (e.research_scope='baseline' AND a.classification='baseline_fact')
        OR (e.research_scope='recent_changes' AND a.classification IN ('new_meaningful','new_nonmeaningful'))
    ORDER BY c.id LIMIT 101
), candidates AS (
    SELECT x.* FROM inventory s CROSS JOIN (VALUES ('destination_guide'),('destination_page'),('article'),('faq')) AS t(content_type)
    CROSS JOIN LATERAL (
        SELECT i.id,i.content_type,i.title,i.locale,i.publication_status,i.metadata_fingerprint
        FROM content_inventory_items i WHERE i.snapshot_id=s.id AND i.content_type=t.content_type
            AND i.publication_status IN ('published','draft','scheduled')
        ORDER BY (i.publication_status='published') DESC,i.id LIMIT 8
    ) x
), blocked AS (
    SELECT DISTINCT i.content_type FROM inventory s JOIN content_inventory_items i ON i.snapshot_id=s.id
    WHERE i.content_type IN ('destination_guide','destination_page','faq') AND i.publication_status IN ('published','draft','scheduled')
    UNION
    SELECT DISTINCT o.content_type FROM identity e JOIN content_opportunities o ON o.destination_id=e.destination_id
    WHERE o.evaluation_id<>e.id AND o.action='create' AND o.content_type IN ('destination_guide','destination_page','faq')
)
SELECT jsonb_build_object(
    'finalization',jsonb_build_object('id',e.finalization_id,'assessment_id',e.assessment_id,'research_scope',e.research_scope),
    'destination',jsonb_build_object('id',e.destination_id,'canonical_key',e.canonical_key,'name',e.name,'status',e.destination_status),
    'inventory',(SELECT jsonb_build_object('snapshot_id',id,'fingerprint',fingerprint,'locale',locale,'coverage','all_locales','source_system',source_system) FROM inventory),
    'claims',COALESCE((SELECT jsonb_agg(to_jsonb(c) ORDER BY evidence_claim_id) FROM claims c),'[]'::jsonb),
    'candidates',COALESCE((SELECT jsonb_agg(to_jsonb(c) ORDER BY content_type,id) FROM candidates c),'[]'::jsonb),
    'policy',jsonb_build_object('version','content-opportunity-v1','maximum_opportunities',4,'frozen_date',(frozen AT TIME ZONE 'UTC')::date,
        'actions',jsonb_build_array('create','update'),'content_types',jsonb_build_array('destination_guide','destination_page','article','faq'),
        'create_blocked_types',COALESCE((SELECT jsonb_agg(content_type ORDER BY content_type) FROM blocked),'[]'::jsonb))
) FROM identity e);
END
$$;


--
-- Name: build_legacy_seo_content_plan_input(bigint, bigint, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.build_legacy_seo_content_plan_input(eid bigint, pid bigint, sid bigint) RETURNS jsonb
    LANGUAGE plpgsql STABLE
    AS $$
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


--
-- Name: build_seo_content_plan_input(bigint, bigint, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.build_seo_content_plan_input(eid bigint, pid bigint, sid bigint) RETURNS jsonb
    LANGUAGE plpgsql STABLE
    AS $$
DECLARE payload jsonb; pack jsonb; label text; ids jsonb; phrases jsonb; headings jsonb; questions jsonb; parent_locale text;
BEGIN
    payload:=build_legacy_seo_content_plan_input(eid,pid,sid);
    IF payload->'policy'->>'version'<>'seo-planning-v2' THEN RETURN payload; END IF;
    SELECT d.locale INTO parent_locale FROM seo_content_plan_evaluations e
        JOIN content_editorial_revisions r ON r.id=e.editorial_revision_id JOIN content_drafts d ON d.id=r.parent_draft_id WHERE e.id=eid;
    IF parent_locale IS NOT NULL THEN payload:=jsonb_set(payload,'{locale}',to_jsonb(parent_locale)); END IF;
    pack:=payload->'policy'->'locales'->(payload->>'locale');
    label:=payload->'destination'->>'name';
    SELECT jsonb_agg(c->'evidence_claim_id' ORDER BY (c->>'evidence_claim_id')::bigint) INTO ids
        FROM jsonb_array_elements(payload->'claims') c;
    SELECT COALESCE(jsonb_agg(jsonb_build_object('text',replace(value,'{destination}',label),'evidence_claim_ids',ids) ORDER BY ord),'[]'::jsonb)
        INTO phrases FROM jsonb_array_elements_text(pack->'topics') WITH ORDINALITY t(value,ord);
    SELECT COALESCE(jsonb_agg(jsonb_build_object('text',replace(value,'{destination}',label),'evidence_claim_ids','[]'::jsonb) ORDER BY ord),'[]'::jsonb)
        INTO headings FROM jsonb_array_elements_text(pack->'headings') WITH ORDINALITY t(value,ord);
    SELECT COALESCE(jsonb_agg(jsonb_build_object('text',replace(value,'{destination}',label),'evidence_claim_ids','[]'::jsonb) ORDER BY ord),'[]'::jsonb)
        INTO questions FROM jsonb_array_elements_text(pack->'questions') WITH ORDINALITY t(value,ord);
    RETURN jsonb_set(payload,'{catalogue}',jsonb_build_object('phrases',phrases,'headings',headings,'questions',questions));
END $$;


--
-- Name: content_audit_immutable(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.content_audit_immutable() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN RAISE EXCEPTION 'immutable content audit'; END $$;


--
-- Name: content_finalization_processable(bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.content_finalization_processable(fid bigint) RETURNS boolean
    LANGUAGE sql STABLE
    AS $$
    SELECT EXISTS (SELECT 1 FROM destination_research_finalizations f
        JOIN destination_research_runs r ON r.id=f.research_run_id AND r.destination_id=f.destination_id
        JOIN destination_evidence_assessments a ON a.id=f.assessment_id AND a.destination_id=f.destination_id
            AND a.research_run_id=f.research_run_id AND a.verification_id=f.verification_id
        JOIN destinations d ON d.id=f.destination_id
        WHERE f.id=fid AND a.status='completed' AND a.completed_at<=f.completed_at AND d.status='active'
            AND NOT EXISTS (
                SELECT 1 FROM destination_research_finalizations earlier
                LEFT JOIN content_opportunity_evaluations e ON e.finalization_id=earlier.id
                WHERE earlier.destination_id=f.destination_id AND (earlier.completed_at,earlier.id)<(f.completed_at,f.id)
                    AND (e.id IS NULL OR e.status NOT IN ('completed','exhausted'))))
$$;


--
-- Name: content_inventory_batch_fingerprint(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.content_inventory_batch_fingerprint(items jsonb) RETURNS text
    LANGUAGE sql STABLE
    AS $$
    SELECT encode(sha256(convert_to(COALESCE(jsonb_agg(jsonb_build_array(external_content_id,
        content_inventory_item_fingerprint(external_content_id,content_type,canonical_url,title,locale,publication_status,source_updated_at))
        ORDER BY external_content_id),'[]'::jsonb)::text,'UTF8')),'hex')
    FROM jsonb_to_recordset(items) AS i(external_content_id text,content_type text,canonical_url text,title text,
        locale text,publication_status text,source_updated_at timestamptz)
$$;


--
-- Name: content_inventory_item_fingerprint(text, text, text, text, text, text, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.content_inventory_item_fingerprint(external_id text, typ text, url text, heading text, loc text, pub text, source_at timestamp with time zone) RETURNS text
    LANGUAGE sql STABLE
    AS $$
    SELECT encode(sha256(convert_to(jsonb_build_array(external_id,typ,url,heading,loc,pub,extract(epoch FROM source_at))::text,'UTF8')),'hex')
$$;


--
-- Name: content_opportunity_fingerprint(bigint, text, text, text, bigint, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.content_opportunity_fingerprint(did bigint, loc text, typ text, act text, target bigint, ids jsonb) RETURNS text
    LANGUAGE sql STABLE
    AS $$
    SELECT encode(sha256(convert_to(jsonb_build_array(did,lower(loc),typ,act,
        (SELECT jsonb_build_array(s.source_system,i.external_content_id) FROM content_inventory_items i
            JOIN content_inventory_snapshots v ON v.id=i.snapshot_id JOIN content_inventory_scopes s ON s.id=v.scope_id WHERE i.id=target),
        (SELECT jsonb_agg(DISTINCT claim_hash ORDER BY claim_hash) FROM destination_evidence_claims
            WHERE id IN (SELECT value::bigint FROM jsonb_array_elements_text(ids))))::text,'UTF8')),'hex')
$$;


--
-- Name: content_opportunity_reason(bigint, text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.content_opportunity_reason(eid bigint, act text, ids jsonb) RETURNS text
    LANGUAGE plpgsql STABLE
    AS $$
BEGIN RETURN (
    SELECT CASE WHEN r.research_scope='baseline' THEN
        CASE WHEN act='create' THEN 'baseline_initial_surface_missing' ELSE 'baseline_existing_maintenance' END
    WHEN EXISTS (SELECT 1 FROM destination_evidence_assessment_claims a WHERE a.assessment_id=e.assessment_id
        AND a.classification='new_meaningful' AND a.evidence_claim_id IN (SELECT value::bigint FROM jsonb_array_elements_text(ids))) THEN
        CASE WHEN act='create' THEN 'meaningful_new_surface' ELSE 'meaningful_existing_surface_update' END
    ELSE 'nonmeaningful_existing_maintenance' END
    FROM content_opportunity_evaluations e JOIN destination_research_finalizations f ON f.id=e.finalization_id
    JOIN destination_research_runs r ON r.id=f.research_run_id WHERE e.id=eid);
END
$$;


--
-- Name: editorial_writing_policy_valid(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.editorial_writing_policy_valid(policy jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT CASE WHEN policy->>'version'='content-generation-v4.6-developed-editorial' THEN
   coalesce(policy->'editorial_writing'='{"version":"hospitality-editorial-v1.5","prompt_sha256":"538d28375f963579c74c93aeb9962263d429bc182fcb96b284373c2c708e469e"}'::jsonb
   AND policy->'editorial_composition'->>'quality_version'='explicit-findings-v4'
   AND policy->'editorial_composition'->>'plan_version'='fact-allocation-v3'
   AND editorial_writing_policy_valid_v45(
     jsonb_set(jsonb_set(jsonb_set(jsonb_set(policy,'{version}','"content-generation-v4.5-natural-editorial"'::jsonb),
       '{editorial_writing}','{"version":"hospitality-editorial-v1.4","prompt_sha256":"b40262f21ed5d2c626858236cafccb174e0f5d8cf75cd1bd1a850fd7d32adc1e"}'::jsonb),
       '{editorial_composition,quality_version}','"explicit-findings-v3"'::jsonb),
       '{editorial_composition,plan_version}','"fact-allocation-v2"'::jsonb)),false)
 ELSE editorial_writing_policy_valid_v45(policy) END
$$;


--
-- Name: editorial_writing_policy_valid_v4(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.editorial_writing_policy_valid_v4(policy jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT CASE WHEN policy->>'version'='content-generation-v4-editorial-experience' THEN
  coalesce(policy->'editorial_writing'='{"version":"hospitality-editorial-v1","prompt_sha256":"22d28c7dde8163a8f2a97445b9ffeee988c9ee57514f2573c8fb0762f175148a"}'::jsonb
   AND policy->'local_guide'->>'version'='verified-local-evidence-v1'
   AND policy->'semantic_grounding'->>'version'='closed-world-local-guide-v1',false)
 ELSE NOT (policy ? 'editorial_writing') END
$$;


--
-- Name: editorial_writing_policy_valid_v41(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.editorial_writing_policy_valid_v41(policy jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT CASE WHEN policy->>'version'='content-generation-v4.1-editorial-experience' THEN
  coalesce(policy->'editorial_writing'='{"version":"hospitality-editorial-v1.1","prompt_sha256":"feb9e71177e72ae035459db9a4215c3a14b8a9ea1f05b3bd8e278f81dc68f012"}'::jsonb
   AND policy->'local_guide'->>'version'='verified-local-evidence-v1'
   AND policy->'semantic_grounding'->>'version'='closed-world-local-guide-v1',false)
 ELSE editorial_writing_policy_valid_v4(policy) END
$$;


--
-- Name: editorial_writing_policy_valid_v42(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.editorial_writing_policy_valid_v42(policy jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT CASE WHEN policy->>'version'='content-generation-v4.2-editorial-composition' THEN
  coalesce(policy->'editorial_writing'='{"version":"hospitality-editorial-v1.2","prompt_sha256":"9974c4480eb2e8d0469a34a6efa69fc6bc9b1092ca6975df312c3379230a393a"}'::jsonb
   AND ((policy->'editorial_composition') - 'max_rewrites')='{"version":"editorial-composition-v1","writer_timeout_seconds":60,"plan_version":"fact-allocation-v1","quality_version":"explicit-findings-v1","prompt_sha256":"fff388b858db2ec5099a72d9f960b97da92201576fb8b1f6aee0d6ab4f6d6d26"}'::jsonb
   AND policy->'editorial_composition'->'max_rewrites' IN ('0'::jsonb,'1'::jsonb)
   AND policy->'local_guide'->>'version'='verified-local-evidence-v1'
   AND policy->'semantic_grounding'->>'version'='closed-world-local-guide-v1',false)
 ELSE NOT (policy ? 'editorial_composition') AND editorial_writing_policy_valid_v41(policy) END
$$;


--
-- Name: editorial_writing_policy_valid_v43(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.editorial_writing_policy_valid_v43(policy jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT CASE
  WHEN policy->>'version'='content-generation-v4.3-editorial-composition' THEN
   coalesce(
    policy->'editorial_writing'=
      '{"version":"hospitality-editorial-v1.2","prompt_sha256":"9974c4480eb2e8d0469a34a6efa69fc6bc9b1092ca6975df312c3379230a393a"}'::jsonb
    AND ((policy->'editorial_composition') - 'max_rewrites')=
      '{"version":"editorial-composition-v2","writer_timeout_seconds":120,"plan_version":"fact-allocation-v2","quality_version":"explicit-findings-v1","prompt_sha256":"fff388b858db2ec5099a72d9f960b97da92201576fb8b1f6aee0d6ab4f6d6d26"}'::jsonb
    AND policy->'editorial_composition'->'max_rewrites'
      IN ('0'::jsonb,'1'::jsonb)
    AND policy->'local_guide'->>'version'=
      'verified-local-evidence-v1'
    AND policy->'semantic_grounding'->>'version'=
      'closed-world-local-guide-v1',
    false
   )
  ELSE editorial_writing_policy_valid_v42(policy)
 END
$$;


--
-- Name: editorial_writing_policy_valid_v44(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.editorial_writing_policy_valid_v44(policy jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT CASE
  WHEN policy->>'version'=
       'content-generation-v4.4-editorial-composition'
  THEN
   coalesce(
    policy->'editorial_writing'=
      '{
        "version":"hospitality-editorial-v1.3",
        "prompt_sha256":"95571d3636bf7f1297959f3a6750a573e822c8d74278cfbc6342e8aae8ade08a"
      }'::jsonb

    AND (
        (policy->'editorial_composition') - 'max_rewrites'
    )=
      '{
        "version":"editorial-composition-v3",
        "writer_timeout_seconds":120,
        "plan_version":"fact-allocation-v2",
        "quality_version":"explicit-findings-v2",
        "semantic_scope_version":"identity-location-v2",
        "prompt_sha256":"fff388b858db2ec5099a72d9f960b97da92201576fb8b1f6aee0d6ab4f6d6d26"
      }'::jsonb

    AND policy->'editorial_composition'->'max_rewrites'
      IN ('0'::jsonb, '1'::jsonb)

    AND policy->'local_guide'->>'version'=
      'verified-local-evidence-v1'

    AND policy->'semantic_grounding'->>'version'=
      'closed-world-local-guide-v1',

    false
   )

  ELSE editorial_writing_policy_valid_v43(policy)
 END
$$;


--
-- Name: editorial_writing_policy_valid_v45(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.editorial_writing_policy_valid_v45(policy jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT CASE WHEN policy->>'version'='content-generation-v4.5-natural-editorial' THEN
   coalesce(policy->'editorial_writing'='{"version":"hospitality-editorial-v1.4","prompt_sha256":"b40262f21ed5d2c626858236cafccb174e0f5d8cf75cd1bd1a850fd7d32adc1e"}'::jsonb
   AND policy->'editorial_composition'->>'quality_version'='explicit-findings-v3'
   AND editorial_writing_policy_valid_v44(
     jsonb_set(jsonb_set(jsonb_set(policy,'{version}','"content-generation-v4.4-editorial-composition"'::jsonb),
       '{editorial_writing}','{"version":"hospitality-editorial-v1.3","prompt_sha256":"95571d3636bf7f1297959f3a6750a573e822c8d74278cfbc6342e8aae8ade08a"}'::jsonb),
       '{editorial_composition,quality_version}','"explicit-findings-v2"'::jsonb)),false)
 ELSE editorial_writing_policy_valid_v44(policy) END
$$;


--
-- Name: ensure_assessed_research_finalization(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ensure_assessed_research_finalization() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id
        AND status = NEW.status AND assessment_verification_id IS NULL AND fallback_execution_id IS NULL
        AND last_researched_at = NEW.completed_at AND initial_researched_at = NEW.initial_researched_at
        AND next_research_at = NEW.next_research_at AND last_meaningful_change_at IS NOT DISTINCT FROM NEW.last_meaningful_change_at) THEN
        RAISE EXCEPTION 'Finalization and exact destination cadence must commit atomically';
    END IF;
    RETURN NULL;
END;
$$;


--
-- Name: ensure_atomic_assessment_decisions(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ensure_atomic_assessment_decisions() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE parent_id bigint; expected_attempt bigint;
BEGIN
    IF TG_TABLE_NAME = 'destination_evidence_assessment_claims' THEN
        parent_id := NEW.assessment_id; expected_attempt := NEW.attempt_id;
    ELSE
        expected_attempt := NEW.attempt_id;
        SELECT assessment_id INTO parent_id FROM destination_evidence_assessment_attempts WHERE id = expected_attempt;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM destination_evidence_assessments a
        JOIN destination_evidence_assessment_attempts t ON t.assessment_id = a.id
        WHERE a.id = parent_id AND a.status = 'completed' AND t.id = expected_attempt AND t.status = 'completed'
            AND t.attempt_number = a.attempt_count) THEN
        RAISE EXCEPTION 'All assessment decisions must commit with their completed exact attempt and assessment';
    END IF;
    RETURN NULL;
END;
$$;


--
-- Name: ensure_destination_discovery_handoff(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ensure_destination_discovery_handoff() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM destination_research_runs WHERE id = NEW.research_run_id AND status = 'awaiting_verification')
        OR NOT EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id AND status = 'awaiting_verification') THEN
        RAISE EXCEPTION 'Research discovery must atomically release execution into verification waiting';
    END IF;
    RETURN NULL;
END;
$$;


--
-- Name: ensure_destination_evidence_assessment_attempt_ownership(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ensure_destination_evidence_assessment_attempt_ownership() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    assessment_key bigint;
    a destination_evidence_assessments;
BEGIN
    IF TG_TABLE_NAME = 'destination_evidence_assessments' THEN
        assessment_key := NEW.id;
    ELSE
        assessment_key := NEW.assessment_id;
    END IF;

    SELECT *
    INTO a
    FROM destination_evidence_assessments
    WHERE id = assessment_key;

    IF a.status = 'running' THEN
        IF NOT EXISTS (
            SELECT 1
            FROM destination_evidence_assessment_attempts t
            WHERE t.assessment_id = a.id
              AND t.status = 'running'
              AND t.ownership_token = a.ownership_token
              AND t.attempt_number = a.attempt_count
              AND t.claimed_at = a.claimed_at
              AND t.lease_expires_at = a.lease_expires_at
              AND t.executing_at IS NOT DISTINCT FROM a.executing_at
        ) THEN
            RAISE EXCEPTION
                'Assessment and attempt ownership must commit together';
        END IF;

    ELSIF EXISTS (
        SELECT 1
        FROM destination_evidence_assessment_attempts
        WHERE assessment_id = a.id
          AND status = 'running'
    ) THEN
        RAISE EXCEPTION
            'Inactive assessment cannot retain an active attempt';
    END IF;

    RETURN NULL;
END;
$$;


--
-- Name: ensure_evidence_attempt_ownership(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ensure_evidence_attempt_ownership() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE v destination_evidence_verifications; verification_key bigint;
BEGIN
    IF TG_TABLE_NAME = 'destination_evidence_verifications' THEN
        verification_key := NEW.id;
    ELSE
        verification_key := NEW.verification_id;
    END IF;
    SELECT * INTO v FROM destination_evidence_verifications WHERE id = verification_key;
    IF v.status = 'running' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_evidence_verification_attempts a WHERE a.verification_id = v.id
            AND a.status = 'running' AND a.ownership_token = v.ownership_token AND a.claim_number = v.claim_count
            AND a.claimed_at = v.claimed_at AND a.lease_expires_at = v.lease_expires_at
            AND a.executing_at IS NOT DISTINCT FROM v.executing_at) THEN
            RAISE EXCEPTION 'Verification and attempt ownership must commit together';
        END IF;
    ELSIF EXISTS (SELECT 1 FROM destination_evidence_verification_attempts WHERE verification_id = v.id AND status = 'running') THEN
        RAISE EXCEPTION 'Inactive evidence verification cannot retain an active attempt';
    END IF;
    RETURN NULL;
END;
$$;


--
-- Name: ensure_evidence_completion_handoff(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ensure_evidence_completion_handoff() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NEW.status = 'completed' AND (
        EXISTS (
            SELECT 1
            FROM destination_research_discoveries d
            WHERE d.id = NEW.discovery_id
              AND d.verification_pending
        )
        OR NOT EXISTS (
            SELECT 1
            FROM destination_research_states s
            WHERE s.destination_id = NEW.destination_id
              AND s.status = 'awaiting_assessment'
              AND s.assessment_verification_id = NEW.id
        )
        OR EXISTS (
            SELECT 1
            FROM destination_evidence_verification_attempts a
            WHERE a.verification_id = NEW.id
              AND a.status = 'running'
        )
    ) THEN
        RAISE EXCEPTION
            'Evidence completion must atomically acknowledge its exact discovery and bind its exact assessment verification';
    END IF;

    RETURN NULL;
END;
$$;


--
-- Name: ensure_evidence_source_claims(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ensure_evidence_source_claims() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NEW.verification_status = 'verified' AND NOT EXISTS (SELECT 1 FROM destination_evidence_claims WHERE source_evidence_id = NEW.id) THEN
        RAISE EXCEPTION 'Verified source must atomically persist supported claims';
    END IF;
    RETURN NULL;
END;
$$;


--
-- Name: ensure_research_fallback_ownership(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ensure_research_fallback_ownership() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE root_id bigint; f destination_research_fallbacks;
BEGIN
    IF TG_TABLE_NAME = 'destination_research_fallbacks' THEN root_id := NEW.id; ELSE root_id := NEW.fallback_id; END IF;
    SELECT * INTO f FROM destination_research_fallbacks WHERE id = root_id;
    IF f.attempt_count <> (SELECT count(*) FROM destination_research_fallback_attempts WHERE fallback_id = f.id)
        OR f.failure_count <> (SELECT count(*) FROM destination_research_fallback_attempts WHERE fallback_id = f.id AND status IN ('failed','expired')) THEN
        RAISE EXCEPTION 'Fallback counts must match persisted attempt audit';
    END IF;
    IF f.status = 'running' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_research_fallback_attempts t WHERE t.fallback_id = f.id
            AND t.status = 'running' AND t.ownership_token = f.ownership_token AND t.attempt_number = f.attempt_count
            AND t.executing_at IS NOT DISTINCT FROM f.executing_at AND t.claimed_at = f.claimed_at AND t.lease_expires_at = f.lease_expires_at) THEN
            RAISE EXCEPTION 'Fallback requires matching exact attempt';
        END IF;
    ELSIF EXISTS (SELECT 1 FROM destination_research_fallback_attempts WHERE fallback_id = f.id AND status = 'running') THEN
        RAISE EXCEPTION 'Unowned fallback cannot retain running attempt';
    END IF;
    IF f.status IN ('pending','running','retry_wait','exhausted') AND NOT EXISTS (
        SELECT 1 FROM destination_research_states WHERE destination_id = f.destination_id AND status = 'awaiting_fallback' AND fallback_execution_id = f.id) THEN
        RAISE EXCEPTION 'Fallback authorization must atomically retain its exact lifecycle';
    END IF;
    IF f.status = 'completed' AND NOT EXISTS (SELECT 1 FROM destination_research_states s
        JOIN destination_research_discoveries d ON d.destination_id = s.destination_id
        JOIN destination_research_fallback_attempts t ON t.fallback_id = f.id AND t.ownership_token = d.fallback_ownership_token
        WHERE s.destination_id = f.destination_id AND s.status = 'awaiting_verification'
            AND s.fallback_execution_id = f.id AND d.fallback_execution_id = f.id AND d.verification_pending
            AND t.status = 'completed' AND t.attempt_number = f.attempt_count) THEN
        RAISE EXCEPTION 'Fallback must atomically hand off to verification';
    END IF;
    RETURN NULL;
END;
$$;


--
-- Name: evidence_failure_recoverable(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.evidence_failure_recoverable(reason text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
    SELECT COALESCE(reason IN ('provider_timeout','provider_upstream_unavailable','provider_rate_limited','source_fetch_unavailable',
        'provider_invalid_response','lease_expired','provider_unavailable','provider_configuration','provider_request_unavailable',
        'worker_failed','dispatch_failed','provider_missing_provenance'),false)
$$;


--
-- Name: generation_property_payload(bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.generation_property_payload(snapshot_id bigint) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
    SELECT jsonb_build_object('snapshot_id',p.id,'source_system',p.source_system,'source_property_id',p.source_property_id,
        'facts',COALESCE((
            SELECT jsonb_agg(jsonb_build_object('path',f.path,'value',f.value) ORDER BY f.position)
            FROM (
                SELECT k.key AS path, to_jsonb(p)->>k.key AS value, k.position
                FROM unnest(ARRAY['title','description','property_type','listing_type','bedrooms','bathrooms','guest_capacity','city','region','country','nightly_price','currency']) WITH ORDINALITY k(key,position)
                UNION ALL
                SELECT 'amenities.'||(a.position-1), a.value#>>'{}', 20+a.position
                FROM jsonb_array_elements(COALESCE(p.amenities,'[]'::jsonb)) WITH ORDINALITY a(value,position) WHERE jsonb_typeof(a.value)='string'
                UNION ALL
                SELECT 'features.'||(a.position-1), a.value#>>'{}', 100+a.position
                FROM jsonb_array_elements(COALESCE(p.features,'[]'::jsonb)) WITH ORDINALITY a(value,position) WHERE jsonb_typeof(a.value)='string'
            ) f WHERE f.value IS NOT NULL AND f.value<>'' AND f.position<=180
        ),'[]'::jsonb))
    FROM property_snapshots p WHERE p.id=snapshot_id
$$;


--
-- Name: guard_article_editorial_request(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_article_editorial_request() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE parent content_opportunity_evaluations%ROWTYPE;
BEGIN
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    SELECT * INTO STRICT parent FROM content_opportunity_evaluations WHERE id=NEW.parent_evaluation_id FOR UPDATE;
    IF parent.status<>'completed' OR parent.editorial_request_id IS NOT NULL
        OR parent.finalization_id<>NEW.finalization_id OR parent.destination_id<>NEW.destination_id
        OR NEW.created_at<parent.completed_at OR NOT content_finalization_processable(NEW.finalization_id)
        OR EXISTS (SELECT 1 FROM content_opportunities WHERE finalization_id=NEW.finalization_id AND content_type='article')
    THEN RAISE EXCEPTION 'article intent requires completed general evaluation without an article'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_assessed_research_finalization(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_assessed_research_finalization() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE a destination_evidence_assessments; s destination_research_states; r destination_research_runs;
BEGIN
    IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Research finalization audit is immutable'; END IF;
    SELECT * INTO s FROM destination_research_states WHERE destination_id = NEW.destination_id FOR UPDATE;
    SELECT * INTO a FROM destination_evidence_assessments WHERE id = NEW.assessment_id;
    SELECT * INTO r FROM destination_research_runs WHERE id = NEW.research_run_id;
    IF a.id IS NULL OR r.id IS NULL OR a.status <> 'completed' OR a.destination_id <> NEW.destination_id
        OR a.research_run_id <> r.id OR a.verification_id <> NEW.verification_id
        OR s.status <> 'awaiting_assessment' OR s.assessment_verification_id <> a.verification_id OR s.started_at <> r.started_at
        OR NEW.fallback_execution_id IS DISTINCT FROM s.fallback_execution_id
        OR NEW.usable_evidence_count <> a.usable_evidence_count OR NEW.meaningful_change_detected <> a.meaningful_change_detected
        OR NEW.evidence_references IS DISTINCT FROM a.evidence_references OR NEW.completed_at < a.completed_at
        OR NEW.initial_researched_at IS DISTINCT FROM COALESCE(s.initial_researched_at,NEW.completed_at)
        OR NEW.last_meaningful_change_at IS DISTINCT FROM (CASE WHEN a.meaningful_change_detected THEN NEW.completed_at ELSE s.last_meaningful_change_at END) THEN
        RAISE EXCEPTION 'Finalization requires exact current completed assessment-derived result';
    END IF;
    IF a.phase = 'primary' THEN
        IF NEW.fallback_execution_id IS NOT NULL OR EXISTS (SELECT 1 FROM destination_research_fallbacks WHERE research_run_id = r.id)
            OR (r.research_scope = 'recent_changes' AND a.usable_evidence_count = 0 AND s.initial_researched_at <= r.started_at - interval '7 days') THEN
            RAISE EXCEPTION 'Eligible primary assessment must complete controlled fallback before finalization';
        END IF;
    ELSIF NOT EXISTS (SELECT 1 FROM destination_research_fallbacks f JOIN destination_research_discoveries d ON d.fallback_execution_id = f.id
        WHERE f.id = NEW.fallback_execution_id AND f.status = 'completed' AND f.research_run_id = r.id AND d.id = a.discovery_id) THEN
        RAISE EXCEPTION 'Fallback finalization requires its exact assessed fallback discovery';
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_assessment_completion_input(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_assessment_completion_input() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE expected_references jsonb;
BEGIN
    IF NEW.status = 'completed' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_evidence_assessment_attempts t
            JOIN destination_evidence_assessment_inputs i ON i.attempt_id = t.id AND i.input_token = t.input_token
            WHERE t.assessment_id = NEW.id AND t.ownership_token = OLD.ownership_token AND t.attempt_number = NEW.attempt_count
                AND t.status = 'completed' AND i.assessor_version = NEW.assessor_version) THEN
            RAISE EXCEPTION 'Assessment completion requires immutable exact input and completed attempt';
        END IF;
        SELECT COALESCE(jsonb_agg(canonical_url ORDER BY canonical_url),'[]'::jsonb) INTO expected_references FROM (
            SELECT DISTINCT s.canonical_url FROM destination_source_evidence s JOIN destination_evidence_claims c ON c.source_evidence_id = s.id
            WHERE c.verification_id = NEW.verification_id AND s.verification_status = 'verified' ORDER BY s.canonical_url LIMIT 100
        ) refs;
        IF NEW.evidence_references IS DISTINCT FROM expected_references THEN
            RAISE EXCEPTION 'Assessment references must derive from exact verified source evidence';
        END IF;
        IF NOT EXISTS (SELECT 1 FROM destination_evidence_assessment_claims WHERE assessment_id = NEW.id AND decision_method = 'model_assisted')
            AND (NEW.model_provider IS NOT NULL OR NEW.model_name IS NOT NULL) THEN
            RAISE EXCEPTION 'Deterministic assessment cannot claim model provenance';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_assessment_decision_input(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_assessment_decision_input() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE allowed jsonb;
BEGIN
    SELECT allowed_prior_ids INTO allowed FROM destination_evidence_assessment_inputs WHERE attempt_id = NEW.attempt_id;
    IF allowed IS NULL THEN RAISE EXCEPTION 'Assessment decision requires bound input manifest'; END IF;
    IF NEW.reason_code IS DISTINCT FROM (CASE NEW.classification
        WHEN 'baseline_fact' THEN 'baseline_scope' WHEN 'exact_repeat' THEN 'exact_prior_hash'
        WHEN 'semantic_repeat' THEN 'semantic_prior_match' WHEN 'new_nonmeaningful' THEN 'new_low_materiality'
        WHEN 'new_meaningful' THEN 'new_material_change' END) THEN
        RAISE EXCEPTION 'Assessment reason must follow controlled classification';
    END IF;
    IF NEW.decision_method = 'model_assisted' AND (NOT (allowed ? NEW.evidence_claim_id::text)
        OR (NEW.classification = 'semantic_repeat' AND NOT COALESCE(
            (allowed -> NEW.evidence_claim_id::text) @> jsonb_build_array(NEW.matched_prior_claim_id), false))) THEN
        RAISE EXCEPTION 'Model decision must use its exact supplied current and prior IDs';
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_assessment_input_identity(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_assessment_input_identity() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.input_token IS NOT NULL THEN RAISE EXCEPTION 'Input identity binds at execution start'; END IF;
    ELSIF OLD.input_token IS DISTINCT FROM NEW.input_token THEN
        IF OLD.input_token IS NOT NULL OR OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL
            OR NEW.status <> 'running' OR NEW.input_token IS NULL THEN
            RAISE EXCEPTION 'Assessment input identity is immutable';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_assessment_input_manifest(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_assessment_input_manifest() RETURNS trigger
    LANGUAGE plpgsql
    AS $_$
DECLARE current_id text; prior_ids jsonb; prior_id jsonb; a destination_evidence_assessments; v destination_evidence_verifications;
BEGIN
    IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Assessment input manifest is immutable'; END IF;
    IF NOT EXISTS (SELECT 1 FROM destination_evidence_assessment_attempts t
        JOIN destination_evidence_assessments active ON active.id = t.assessment_id
        JOIN destination_research_states s ON s.destination_id = active.destination_id
        WHERE t.id = NEW.attempt_id AND t.input_token = NEW.input_token AND t.status = 'running'
            AND active.status = 'running' AND active.ownership_token = t.ownership_token AND active.executing_at IS NOT NULL
            AND t.executing_at IS NOT NULL AND active.lease_expires_at > clock_timestamp()
            AND s.status = 'awaiting_assessment' AND s.assessment_verification_id = active.verification_id) THEN
        RAISE EXCEPTION 'Assessment manifest requires exact current execution';
    END IF;
    SELECT parent.* INTO a FROM destination_evidence_assessments parent
        JOIN destination_evidence_assessment_attempts t ON t.assessment_id = parent.id WHERE t.id = NEW.attempt_id;
    SELECT * INTO v FROM destination_evidence_verifications WHERE id = a.verification_id;
    IF (SELECT count(*) FROM jsonb_object_keys(NEW.allowed_prior_ids)) > 100 THEN
        RAISE EXCEPTION 'Assessment current inputs must remain bounded';
    END IF;
    FOR current_id, prior_ids IN SELECT * FROM jsonb_each(NEW.allowed_prior_ids) LOOP
        IF current_id !~ '^[1-9][0-9]{0,17}$' OR jsonb_typeof(prior_ids) <> 'array' THEN
            RAISE EXCEPTION 'Invalid assessment input identifiers';
        END IF;
        IF jsonb_array_length(prior_ids) > 12 OR NOT EXISTS (SELECT 1 FROM destination_evidence_claims c
            WHERE c.id = current_id::bigint AND c.verification_id = a.verification_id AND c.destination_id = a.destination_id) THEN
            RAISE EXCEPTION 'Assessment input must be bounded exact verified current evidence';
        END IF;
        FOR prior_id IN SELECT * FROM jsonb_array_elements(prior_ids) LOOP
            IF jsonb_typeof(prior_id) <> 'number' OR prior_id::text !~ '^[1-9][0-9]{0,17}$' OR NOT EXISTS (
                SELECT 1 FROM destination_evidence_claims p JOIN destination_evidence_verifications pv ON pv.id = p.verification_id
                WHERE p.id = prior_id::text::bigint AND p.destination_id = a.destination_id AND pv.status = 'completed'
                    AND (pv.completed_at,pv.id) < (v.completed_at,v.id)
                    AND p.claim_hash <> (SELECT claim_hash FROM destination_evidence_claims WHERE id = current_id::bigint)) THEN
                RAISE EXCEPTION 'Assessment prior input must be exact earlier verified same-destination different-hash evidence';
            END IF;
        END LOOP;
    END LOOP;
    RETURN NEW;
END;
$_$;


--
-- Name: guard_automatic_property_context(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_automatic_property_context() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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
            OR (automation_property_facts_hash(previous_request.property_snapshot_id)=NEW.facts_hash AND r.property_review_event_id IS NULL)
        THEN RAISE EXCEPTION 'automatic property revision must preserve its exact source and change supported facts'; END IF;
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_automatic_property_draft(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_automatic_property_draft() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM content_property_draft_contexts WHERE request_id=NEW.request_id)
        AND NOT EXISTS (SELECT 1 FROM property_snapshots p JOIN destinations d ON d.id=p.destination_id
            WHERE p.id=NEW.property_snapshot_id AND p.is_current AND p.property_status='listed' AND d.status='active')
    THEN RAISE EXCEPTION 'automatic property draft requires a current listed property and active destination'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_automatic_property_input(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_automatic_property_input() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_content_article_option(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_article_option() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'article option history cannot be deleted'; END IF;
 IF TG_OP = 'UPDATE' AND (OLD.status IN ('chosen','not_chosen') OR NEW.day_id <> OLD.day_id OR NEW.topic_key <> OLD.topic_key
   OR NEW.theme <> OLD.theme OR NEW.created_at <> OLD.created_at)
 THEN RAISE EXCEPTION 'decided article options and option identity are immutable'; END IF;
 IF NEW.status = 'chosen' AND NOT EXISTS(SELECT 1 FROM content_article_days d JOIN content_article_topics t ON t.request_id = d.request_id AND t.day_id = d.id
   WHERE d.id = NEW.day_id AND d.request_id = NEW.request_id AND t.topic_key::text = NEW.topic_key::text)
 THEN RAISE EXCEPTION 'a chosen option must bind its exact daily reservation and topic'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_content_article_option_advice(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_article_option_advice() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'article option advice history cannot be deleted'; END IF;
 IF TG_OP = 'UPDATE' AND (OLD.status IN ('ready','failed') OR NEW.day_id <> OLD.day_id OR NEW.fingerprint <> OLD.fingerprint
   OR NEW.model_name <> OLD.model_name OR NEW.created_at <> OLD.created_at OR NEW.attempts < OLD.attempts)
 THEN RAISE EXCEPTION 'finished advice and advice identity are immutable'; END IF;
 IF TG_OP = 'INSERT' AND (SELECT count(*) FROM content_article_option_advice WHERE day_id = NEW.day_id) >= 2
 THEN RAISE EXCEPTION 'at most two advice requests per daily article day'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_content_article_review(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_article_review() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE account bigint;
BEGIN
 IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'article review history is immutable'; END IF;
 IF NOT EXISTS(SELECT 1 FROM content_drafts d JOIN content_article_topics t ON t.request_id = d.request_id
   WHERE d.id = NEW.draft_id AND d.publication_status = 'not_published')
 THEN RAISE EXCEPTION 'article review requires an unpublished daily topic draft'; END IF;
 PERFORM 1 FROM content_studio_access_grants WHERE id = NEW.grant_id AND can_review AND revoked_at IS NULL
   AND created_at <= NEW.created_at AND expires_at > NEW.created_at AND expires_at > clock_timestamp() FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'article review requires a current authorized access grant'; END IF;
 SELECT account_id INTO account FROM content_studio_account_grants WHERE grant_id = NEW.grant_id;
 IF account IS NOT NULL THEN
  PERFORM 1 FROM content_studio_accounts WHERE id = account AND can_review AND revoked_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'studio account review access is unavailable'; END IF;
 END IF;
 IF NEW.action = 'changes_requested' AND length(trim(NEW.notes)) < 3 THEN RAISE EXCEPTION 'editorial feedback is required'; END IF;
 IF NEW.action = 'approved' AND NOT EXISTS(SELECT 1 FROM content_drafts d JOIN content_semantic_candidates c ON c.attempt_id = d.attempt_id AND c.purpose = 'generation'
   JOIN content_semantic_decisions s ON s.candidate_id = c.id WHERE d.id = NEW.draft_id AND s.verdict = 'passed')
 THEN RAISE EXCEPTION 'approval requires a draft generated with semantic grounding'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_content_draft_grounding(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_draft_grounding() RETURNS trigger
    LANGUAGE plpgsql
    AS $_$
DECLARE d content_drafts%ROWTYPE; r content_generation_requests%ROWTYPE; i content_generation_inputs%ROWTYPE;
BEGIN
    SELECT * INTO STRICT d FROM content_drafts WHERE id=NEW.draft_id;
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=d.request_id;
    SELECT * INTO STRICT i FROM content_generation_inputs WHERE attempt_id=d.attempt_id;
    IF NEW.source_kind='evidence_claim' THEN
        IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(i.payload->'claims') v WHERE (v->>'evidence_claim_id')::bigint=NEW.evidence_claim_id) THEN
            RAISE EXCEPTION 'draft evidence is outside frozen generation input';
        END IF;
        IF r.request_kind='opportunity' THEN
            IF NOT EXISTS (SELECT 1 FROM content_opportunity_evidence WHERE opportunity_id=r.opportunity_id AND evidence_claim_id=NEW.evidence_claim_id) THEN
                RAISE EXCEPTION 'draft evidence is outside exact content opportunity';
            END IF;
        ELSIF NOT EXISTS (
            SELECT 1 FROM destination_evidence_claims c JOIN destination_evidence_assessment_claims a ON a.evidence_claim_id=c.id
            JOIN destination_evidence_assessments x ON x.id=a.assessment_id AND x.status='completed'
            WHERE c.id=NEW.evidence_claim_id AND c.destination_id=r.destination_id AND a.classification IN ('baseline_fact','new_nonmeaningful','new_meaningful')
        ) THEN RAISE EXCEPTION 'property article evidence must be verified non-repeat destination evidence';
        END IF;
    ELSE
        IF (r.request_kind NOT IN ('property','property_topic') AND NOT EXISTS (SELECT 1 FROM content_generation_contexts WHERE request_id=r.id AND property_snapshot_id IS NOT NULL))
            OR NEW.property_fact_path !~ '^(title|description|property_type|listing_type|bedrooms|bathrooms|guest_capacity|city|region|country|nightly_price|currency|amenities\.[0-9]+|features\.[0-9]+)$'
            OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(i.payload->'property'->'facts') f WHERE f->>'path'=NEW.property_fact_path) THEN
            RAISE EXCEPTION 'invalid property fact grounding';
        END IF;
    END IF;
    RETURN NEW;
END $_$;


--
-- Name: guard_content_draft_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_draft_insert() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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
    IF r.request_kind IN ('property','property_topic') AND NOT EXISTS (SELECT 1 FROM property_snapshots p WHERE p.id=r.property_snapshot_id AND p.is_current) THEN
        RAISE EXCEPTION 'stale property output cannot become a draft';
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_draft_link_intent(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_draft_link_intent() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE d content_drafts%ROWTYPE; r content_generation_requests%ROWTYPE; p property_snapshots%ROWTYPE;
BEGIN
    SELECT * INTO STRICT d FROM content_drafts WHERE id=NEW.draft_id;
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=d.request_id;
    IF NEW.target_kind='origin_property' THEN
        IF r.request_kind NOT IN ('property','property_topic') OR NEW.property_snapshot_id<>r.property_snapshot_id OR NEW.relation_reason<>'origin_listing' THEN
            RAISE EXCEPTION 'origin property link must bind exact article property';
        END IF;
    ELSIF NEW.target_kind='related_property' THEN
        SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id;
        IF NOT p.is_current OR p.destination_id<>r.destination_id OR p.id=COALESCE(r.property_snapshot_id,-1) THEN
            RAISE EXCEPTION 'related property link must remain inside current destination inventory';
        END IF;
    ELSE
        IF NOT EXISTS (
            SELECT 1 FROM content_inventory_items i
            JOIN content_inventory_snapshots s ON s.id=i.snapshot_id
            JOIN content_inventory_scopes c ON c.current_snapshot_id=s.id
            WHERE i.id=NEW.inventory_item_id AND c.destination_id=r.destination_id AND i.publication_status<>'deleted'
        ) THEN RAISE EXCEPTION 'destination content link must target current authoritative inventory'; END IF;
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_editorial_revision(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_editorial_revision() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    parent content_drafts%ROWTYPE;
    previous_revision content_editorial_revisions%ROWTYPE;
    expected_revision integer;
BEGIN
    SELECT *
    INTO STRICT parent
    FROM content_drafts
    WHERE id = NEW.parent_draft_id;

    PERFORM 1
    FROM destinations
    WHERE id = parent.destination_id
    FOR UPDATE;

    IF parent.opportunity_id IS NULL
        OR parent.publication_status <> 'not_published'
        OR parent.review_status <> 'needs_review'
        OR NEW.created_at < parent.created_at
        OR NOT EXISTS (
            SELECT 1
            FROM content_generation_evaluations
            WHERE id = parent.evaluation_id
              AND status = 'completed'
        )
        OR NOT EXISTS (
            SELECT 1
            FROM content_generation_contexts
            WHERE request_id = parent.request_id
        )
        OR EXISTS (
            SELECT 1
            FROM content_drafts
            WHERE opportunity_id = parent.opportunity_id
              AND id > parent.id
        )
    THEN
        RAISE EXCEPTION
            'revision requires the latest completed unpublished planned draft';
    END IF;

    SELECT COALESCE(MAX(revision_number), 0) + 1
    INTO expected_revision
    FROM content_editorial_revisions
    WHERE parent_draft_id = NEW.parent_draft_id;

    IF NEW.revision_number <> expected_revision THEN
        RAISE EXCEPTION
            'editorial revision number must be the next sequential version';
    END IF;

    IF NEW.revision_number > 1 THEN
        SELECT *
        INTO STRICT previous_revision
        FROM content_editorial_revisions
        WHERE parent_draft_id = NEW.parent_draft_id
          AND revision_number = NEW.revision_number - 1;

        IF NOT EXISTS (
            SELECT 1
            FROM content_generation_requests r
            JOIN content_generation_evaluations e
              ON e.request_id = r.id
            WHERE r.editorial_revision_id = previous_revision.id
              AND e.status = 'exhausted'
              AND e.reason_code = 'thin_content'
        )
        THEN
            RAISE EXCEPTION
                'new editorial revision requires prior thin-content generation exhaustion';
        END IF;
    END IF;

    RETURN NEW;
END
$$;


--
-- Name: guard_content_generation_attempt(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_generation_attempt() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_content_generation_context(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_generation_context() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE r content_generation_requests%ROWTYPE; s seo_content_plans%ROWTYPE;
BEGIN
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=NEW.request_id FOR UPDATE;
    SELECT * INTO STRICT s FROM seo_content_plans WHERE id=NEW.seo_plan_id;
    IF r.request_kind<>'opportunity' OR r.opportunity_id<>s.opportunity_id OR r.destination_id<>s.destination_id
        OR r.locale<>s.locale OR r.action<>s.action OR r.content_type<>s.content_type
        OR r.target_content_id IS DISTINCT FROM s.target_content_id
        OR EXISTS (SELECT 1 FROM content_generation_evaluations WHERE request_id=r.id)
        OR NOT EXISTS (SELECT 1 FROM seo_content_plan_evaluations WHERE id=s.evaluation_id AND status='completed') THEN
        RAISE EXCEPTION 'generation context must bind an exact completed plan before evaluation';
    END IF;
    IF NEW.property_snapshot_id IS NOT NULL THEN
        PERFORM 1 FROM property_snapshots WHERE id=NEW.property_snapshot_id AND destination_id=r.destination_id AND is_current FOR SHARE;
        IF NOT FOUND THEN RAISE EXCEPTION 'generation context property must be current and in the exact destination'; END IF;
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_generation_evaluation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_generation_evaluation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP='DELETE' THEN RAISE EXCEPTION 'content generation evaluation audit cannot be deleted'; END IF;
    IF TG_OP='INSERT' THEN
        IF NEW.status<>'pending' OR NEW.attempt_count<>0 OR NEW.failure_count<>0 THEN RAISE EXCEPTION 'generation evaluation must start pending'; END IF;
        IF NOT EXISTS (SELECT 1 FROM content_generation_requests r WHERE r.id=NEW.request_id AND r.destination_id=NEW.destination_id) THEN
            RAISE EXCEPTION 'generation evaluation request mismatch';
        END IF;
        RETURN NEW;
    END IF;
    IF OLD.status IN ('completed','stale','exhausted') THEN RAISE EXCEPTION 'terminal generation evaluation is immutable'; END IF;
    IF ROW(NEW.request_id,NEW.destination_id,NEW.created_at) IS DISTINCT FROM ROW(OLD.request_id,OLD.destination_id,OLD.created_at) THEN
        RAISE EXCEPTION 'generation evaluation identity is immutable';
    END IF;
    IF NEW.attempt_count<OLD.attempt_count OR NEW.attempt_count>OLD.attempt_count+1 OR NEW.failure_count<OLD.failure_count OR NEW.failure_count>OLD.failure_count+1 THEN
        RAISE EXCEPTION 'generation accounting must be monotonic';
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_generation_input_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_generation_input_insert() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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
    IF r.request_kind IN ('property','property_topic') AND NOT EXISTS (SELECT 1 FROM property_snapshots p WHERE p.id=r.property_snapshot_id AND p.is_current) THEN
        RAISE EXCEPTION 'generation input cannot freeze a stale property snapshot';
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_generation_policy_state(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_generation_policy_state() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_content_generation_request(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_generation_request() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE p property_snapshots%ROWTYPE; o content_opportunities%ROWTYPE;
BEGIN
    IF TG_OP='DELETE' OR TG_OP='UPDATE' THEN RAISE EXCEPTION 'content generation request is immutable'; END IF;
    IF NEW.request_kind='property' THEN
        SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id;
        IF p.destination_id IS DISTINCT FROM NEW.destination_id OR p.source_system IS DISTINCT FROM NEW.property_source_system
            OR p.source_property_id IS DISTINCT FROM NEW.property_source_id OR NOT p.is_current THEN
            RAISE EXCEPTION 'property generation request must bind the exact current property snapshot';
        END IF;
        IF NEW.opportunity_id IS NOT NULL THEN
            RAISE EXCEPTION 'property generation does not borrow destination opportunity identity';
        END IF;
    ELSIF NEW.request_kind='property_topic' THEN
        SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id;
        IF p.destination_id IS DISTINCT FROM NEW.destination_id OR NOT p.is_current OR p.property_status<>'listed'
         OR NOT EXISTS(SELECT 1 FROM destinations WHERE id=p.destination_id AND status='active')
        THEN RAISE EXCEPTION 'daily article requires a current listed property'; END IF;
    ELSE
        SELECT * INTO STRICT o FROM content_opportunities WHERE id=NEW.opportunity_id;
        IF o.destination_id<>NEW.destination_id OR o.action<>NEW.action OR o.content_type<>NEW.content_type
            OR o.target_existing_content_id IS DISTINCT FROM NEW.target_content_id THEN
            RAISE EXCEPTION 'opportunity generation request changed immutable upstream intent';
        END IF;
        IF NEW.property_snapshot_id IS NOT NULL OR NEW.property_source_system IS NOT NULL OR NEW.property_source_id IS NOT NULL THEN
            RAISE EXCEPTION 'opportunity generation cannot impersonate a property request';
        END IF;
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_inventory_item(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_inventory_item() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_content_inventory_scope(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_inventory_scope() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_content_inventory_snapshot(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_inventory_snapshot() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_content_opportunity_attempt(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_opportunity_attempt() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE e content_opportunity_evaluations%ROWTYPE;
BEGIN
    IF TG_OP='UPDATE' AND OLD.status<>'running' THEN RAISE EXCEPTION 'immutable terminal attempt'; END IF;
    SELECT * INTO STRICT e FROM content_opportunity_evaluations WHERE id=NEW.evaluation_id FOR UPDATE;
    IF e.status<>'running' OR e.ownership_token<>NEW.ownership_token OR e.attempt_count<>NEW.attempt_number
        OR e.claimed_at<>NEW.claimed_at OR e.lease_expires_at<>NEW.lease_expires_at
    THEN RAISE EXCEPTION 'attempt requires exact owner'; END IF;
    IF TG_OP='INSERT' THEN
        IF NEW.status<>'running' OR NEW.executing_at IS NOT NULL THEN RAISE EXCEPTION 'attempt must start unexecuted'; END IF;
    ELSE
        IF OLD.status<>'running' OR
            (to_jsonb(NEW)-ARRAY['status','executing_at','input_token','completed_at','reason_code']) IS DISTINCT FROM
            (to_jsonb(OLD)-ARRAY['status','executing_at','input_token','completed_at','reason_code'])
        THEN RAISE EXCEPTION 'immutable terminal attempt'; END IF;
        IF NEW.status='running' THEN
            IF OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL OR NEW.executing_at<>e.executing_at
                OR e.lease_expires_at<=clock_timestamp() THEN RAISE EXCEPTION 'one-shot attempt start'; END IF;
        ELSE
            IF NEW.executing_at IS DISTINCT FROM OLD.executing_at OR NEW.input_token IS DISTINCT FROM OLD.input_token
                OR (NEW.status='expired' AND (NEW.completed_at<e.lease_expires_at OR NEW.reason_code<>'lease_expired'))
                OR (NEW.status<>'expired' AND (e.lease_expires_at<=clock_timestamp() OR NEW.completed_at>=e.lease_expires_at))
                OR (NEW.status='completed' AND NEW.executing_at IS NULL)
            THEN RAISE EXCEPTION 'invalid attempt terminal transition'; END IF;
        END IF;
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_opportunity_evaluation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_opportunity_evaluation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE f destination_research_finalizations%ROWTYPE;
BEGIN
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    IF TG_OP='INSERT' THEN
        SELECT * INTO STRICT f FROM destination_research_finalizations WHERE id=NEW.finalization_id;
        IF f.assessment_id<>NEW.assessment_id OR f.destination_id<>NEW.destination_id
            OR NOT EXISTS (SELECT 1 FROM destination_evidence_assessments a WHERE a.id=f.assessment_id AND a.status='completed')
            OR NEW.status<>'pending' OR NEW.attempt_count<>0 OR NEW.failure_count<>0 OR NEW.reason_code IS NOT NULL
        THEN RAISE EXCEPTION 'evaluation requires exact completed finalization'; END IF;
        RETURN NEW;
    END IF;
    IF OLD.status IN ('completed','exhausted') OR
        (to_jsonb(NEW)-ARRAY['status','ownership_token','claimed_at','lease_expires_at','executing_at','attempt_count','failure_count','retry_at','completed_at','reason_code','outcome','opportunity_count','policy_version','provider','model_name'])
        IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['status','ownership_token','claimed_at','lease_expires_at','executing_at','attempt_count','failure_count','retry_at','completed_at','reason_code','outcome','opportunity_count','policy_version','provider','model_name'])
    THEN RAISE EXCEPTION 'immutable evaluation identity or terminal audit'; END IF;
    SELECT * INTO STRICT f FROM destination_research_finalizations WHERE id=NEW.finalization_id;
    IF NEW.claimed_at<f.completed_at OR NEW.completed_at<f.completed_at THEN RAISE EXCEPTION 'opportunity predates its finalization'; END IF;
    IF NEW.status='running' THEN
        IF OLD.status='running' THEN
            IF OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL OR OLD.lease_expires_at<=clock_timestamp()
                OR (to_jsonb(NEW)-'executing_at') IS DISTINCT FROM (to_jsonb(OLD)-'executing_at')
            THEN RAISE EXCEPTION 'one-shot exact execution'; END IF;
        ELSIF OLD.status IN ('pending','retry_wait','inventory_wait') THEN
            IF NEW.attempt_count<>OLD.attempt_count+1 OR NEW.failure_count<>OLD.failure_count OR NEW.executing_at IS NOT NULL
                OR NEW.reason_code IS NOT NULL OR NEW.claimed_at<OLD.retry_at OR NEW.lease_expires_at<=clock_timestamp()
                OR NEW.lease_expires_at>NEW.claimed_at+interval '5 minutes' OR NOT content_finalization_processable(NEW.finalization_id)
                OR EXISTS (SELECT 1 FROM destination_research_runs WHERE run_token=NEW.ownership_token)
                OR EXISTS (SELECT 1 FROM destination_evidence_assessment_attempts WHERE ownership_token=NEW.ownership_token)
                OR EXISTS (SELECT 1 FROM destination_evidence_verification_attempts WHERE ownership_token=NEW.ownership_token)
                OR EXISTS (SELECT 1 FROM destination_research_fallback_attempts WHERE ownership_token=NEW.ownership_token)
            THEN RAISE EXCEPTION 'invalid independent opportunity claim'; END IF;
        ELSE RAISE EXCEPTION 'invalid opportunity transition'; END IF;
    ELSIF OLD.status<>'running' OR NEW.status NOT IN ('completed','retry_wait','inventory_wait','exhausted')
        OR NEW.attempt_count<>OLD.attempt_count OR NEW.failure_count NOT BETWEEN OLD.failure_count AND OLD.failure_count+1
    THEN RAISE EXCEPTION 'invalid opportunity release';
    END IF;
    IF NEW.status='completed' THEN
        PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
        PERFORM 1 FROM content_inventory_scopes WHERE destination_id=NEW.destination_id FOR UPDATE;
    END IF;
    IF NEW.status='completed' AND (OLD.lease_expires_at<=clock_timestamp() OR OLD.executing_at IS NULL
        OR NEW.completed_at>=OLD.lease_expires_at OR NEW.completed_at<OLD.executing_at OR NOT content_finalization_processable(NEW.finalization_id))
    THEN RAISE EXCEPTION 'stale opportunity completion'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_opportunity_evidence(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_opportunity_evidence() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE o content_opportunities%ROWTYPE;
BEGIN
    SELECT * INTO STRICT o FROM content_opportunities WHERE id=NEW.opportunity_id;
    IF NOT o.evidence_claim_ids @> jsonb_build_array(NEW.evidence_claim_id) OR NOT EXISTS (
        SELECT 1 FROM destination_evidence_assessment_claims a JOIN content_opportunity_evaluations e ON e.assessment_id=a.assessment_id
        JOIN content_opportunity_attempts t ON t.id=o.attempt_id
        WHERE e.id=o.evaluation_id AND e.status='running' AND t.status='running' AND t.ownership_token=e.ownership_token
            AND e.lease_expires_at>clock_timestamp() AND a.id=NEW.assessment_decision_id AND a.evidence_claim_id=NEW.evidence_claim_id
            AND a.destination_id=o.destination_id)
    THEN RAISE EXCEPTION 'unbound opportunity evidence'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_opportunity_input(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_opportunity_input() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE e content_opportunity_evaluations%ROWTYPE; a content_opportunity_attempts%ROWTYPE; expected jsonb;
BEGIN
    SELECT * INTO STRICT e FROM content_opportunity_evaluations WHERE id=NEW.evaluation_id FOR UPDATE;
    SELECT * INTO STRICT a FROM content_opportunity_attempts WHERE id=NEW.attempt_id;
    IF e.status<>'running' OR a.status<>'running' OR a.ownership_token<>e.ownership_token OR a.attempt_number<>e.attempt_count
        OR a.input_token IS DISTINCT FROM NEW.input_token OR a.executing_at IS NULL OR a.executing_at<>NEW.frozen_at
        OR e.executing_at<>NEW.frozen_at OR e.lease_expires_at<=clock_timestamp() OR NOT content_finalization_processable(e.finalization_id)
    THEN RAISE EXCEPTION 'input requires exact live execution'; END IF;
    expected := build_content_opportunity_input(e.id,NEW.inventory_snapshot_id,NEW.frozen_at);
    NEW.input_hash := encode(sha256(convert_to(NEW.payload::text,'UTF8')),'hex');
    IF NEW.payload IS DISTINCT FROM expected OR jsonb_array_length(expected->'claims')>100 THEN RAISE EXCEPTION 'input must match bounded persisted truth'; END IF;
    IF jsonb_array_length(expected->'claims')>0 AND NOT EXISTS (
        SELECT 1 FROM content_inventory_scopes c JOIN content_inventory_snapshots s ON s.id=c.current_snapshot_id
        WHERE c.destination_id=e.destination_id AND s.id=NEW.inventory_snapshot_id AND s.status='complete'
            AND s.synchronized_at<=NEW.frozen_at AND s.valid_until>NEW.frozen_at AND s.valid_until>clock_timestamp())
    THEN RAISE EXCEPTION 'eligible evidence requires current authoritative inventory'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_opportunity_row(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_opportunity_row() RETURNS trigger
    LANGUAGE plpgsql
    AS $_$
DECLARE
    e content_opportunity_evaluations%ROWTYPE;
    a content_opportunity_attempts%ROWTYPE;
    m content_opportunity_inputs%ROWTYPE;
    c jsonb;
    n integer;
    meaningful boolean := false;
    baseline boolean;
    urgent_allowed boolean := false;
BEGIN
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    PERFORM 1 FROM content_inventory_scopes WHERE destination_id=NEW.destination_id FOR UPDATE;

    SELECT * INTO STRICT e
    FROM content_opportunity_evaluations
    WHERE id=NEW.evaluation_id
    FOR UPDATE;

    SELECT * INTO STRICT a
    FROM content_opportunity_attempts
    WHERE id=NEW.attempt_id;

    SELECT * INTO STRICT m
    FROM content_opportunity_inputs
    WHERE attempt_id=NEW.attempt_id;

    IF e.status<>'running'
        OR a.status<>'running'
        OR a.ownership_token<>e.ownership_token
        OR a.attempt_number<>e.attempt_count
        OR a.input_token<>m.input_token
        OR a.executing_at IS NULL
        OR e.lease_expires_at<=clock_timestamp()
        OR NEW.created_at>=e.lease_expires_at
        OR NEW.created_at<a.executing_at
        OR NOT content_finalization_processable(e.finalization_id)
        OR m.inventory_snapshot_id IS DISTINCT FROM NEW.inventory_snapshot_id
        OR NEW.locale IS DISTINCT FROM (
            CASE WHEN NEW.action='update' THEN
                (
                    SELECT x->>'locale'
                    FROM jsonb_array_elements(m.payload->'candidates') x
                    WHERE (x->>'id')::bigint=NEW.target_existing_content_id
                )
            ELSE NULL END
        )
        OR m.payload IS DISTINCT FROM build_content_opportunity_input(
            e.id,
            m.inventory_snapshot_id,
            m.frozen_at
        )
        OR NOT EXISTS (
            SELECT 1
            FROM content_inventory_scopes s
            JOIN content_inventory_snapshots v
                ON v.id=s.current_snapshot_id
            WHERE s.destination_id=e.destination_id
                AND v.id=m.inventory_snapshot_id
                AND v.valid_until>clock_timestamp()
                AND v.valid_until>NEW.created_at
                AND v.status='complete'
        )
    THEN
        RAISE EXCEPTION 'stale or mismatched opportunity input';
    END IF;

    SELECT count(DISTINCT value)
    INTO n
    FROM jsonb_array_elements(NEW.evidence_claim_ids);

    IF n<>jsonb_array_length(NEW.evidence_claim_ids) THEN
        RAISE EXCEPTION 'duplicate evidence';
    END IF;

    baseline := (m.payload->'finalization'->>'research_scope')='baseline';

    FOR c IN
        SELECT value
        FROM jsonb_array_elements(NEW.evidence_claim_ids)
    LOOP
        IF jsonb_typeof(c)<>'number'
            OR c::text !~ '^[1-9][0-9]*$'
            OR NOT EXISTS (
                SELECT 1
                FROM jsonb_array_elements(m.payload->'claims') x
                WHERE (x->>'evidence_claim_id')::bigint=c::text::bigint
            )
        THEN
            RAISE EXCEPTION 'evidence outside exact eligible manifest';
        END IF;
    END LOOP;

    SELECT
        EXISTS (
            SELECT 1
            FROM jsonb_array_elements(m.payload->'claims') x
            WHERE NEW.evidence_claim_ids @> jsonb_build_array(
                (x->>'evidence_claim_id')::bigint
            )
            AND x->>'classification'='new_meaningful'
        ),
        EXISTS (
            SELECT 1
            FROM jsonb_array_elements(m.payload->'claims') x
            WHERE NEW.evidence_claim_ids @> jsonb_build_array(
                (x->>'evidence_claim_id')::bigint
            )
            AND x->>'classification'='new_meaningful'
            AND x->>'category' IN ('access_update','operating_change')
            AND (x->>'event_date')::date
                BETWEEN (m.frozen_at AT TIME ZONE 'UTC')::date-1
                AND (m.frozen_at AT TIME ZONE 'UTC')::date+3
        )
    INTO meaningful, urgent_allowed;

    IF NEW.priority='urgent' AND NOT urgent_allowed
        OR NEW.priority='high' AND NOT meaningful
        OR (NOT baseline AND NOT meaningful AND NEW.priority<>'low')
    THEN
        RAISE EXCEPTION 'unsupported content priority';
    END IF;

    IF NEW.action='update' THEN
        IF NOT EXISTS (
            SELECT 1
            FROM jsonb_array_elements(m.payload->'candidates') x
            WHERE (x->>'id')::bigint=NEW.target_existing_content_id
                AND x->>'content_type'=NEW.content_type
        )
        THEN
            RAISE EXCEPTION 'update target outside exact type candidates';
        END IF;

        IF NOT meaningful AND NEW.content_type='article' THEN
            RAISE EXCEPTION 'article requires meaningful evidence';
        END IF;
    ELSE
        IF m.payload->'policy'->'create_blocked_types' ? NEW.content_type
            OR (
                baseline
                AND NEW.content_type NOT IN (
                    'destination_guide',
                    'destination_page',
                    'article'
                )
            )
            OR (NOT baseline AND NOT meaningful)
        THEN
            RAISE EXCEPTION 'create conflicts with inventory or evidence policy';
        END IF;
    END IF;

    IF NEW.reason_code<>content_opportunity_reason(
            e.id,
            NEW.action,
            NEW.evidence_claim_ids
        )
        OR NEW.subject_fingerprint<>content_opportunity_fingerprint(
            NEW.destination_id,
            NEW.locale,
            NEW.content_type,
            NEW.action,
            NEW.target_existing_content_id,
            NEW.evidence_claim_ids
        )
        OR EXISTS (
            SELECT 1
            FROM content_opportunities o
            WHERE o.evaluation_id=e.id
                AND o.content_type=NEW.content_type
                AND (
                    NEW.content_type IN (
                        'destination_guide',
                        'destination_page',
                        'faq'
                    )
                    OR (
                        NEW.action='update'
                        AND o.action='update'
                        AND o.target_existing_content_id=
                            NEW.target_existing_content_id
                    )
                )
        )
        OR (
            SELECT count(*)
            FROM content_opportunities
            WHERE evaluation_id=e.id
        )>=4
    THEN
        RAISE EXCEPTION 'invalid reason, fingerprint, duplicate or excessive opportunity';
    END IF;

    RETURN NEW;
END
$_$;


--
-- Name: guard_content_review_event(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_review_event() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE d content_drafts%ROWTYPE; p property_snapshots%ROWTYPE; latest bigint;
BEGIN
    SELECT * INTO STRICT d FROM content_drafts WHERE id=NEW.draft_id;
    PERFORM 1 FROM destinations WHERE id=d.destination_id AND status='active' FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'review requires an active destination'; END IF;
    SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id FOR SHARE;
    PERFORM 1 FROM content_studio_access_grants WHERE id=NEW.grant_id AND can_review AND revoked_at IS NULL
        AND created_at<=NEW.created_at AND expires_at>NEW.created_at AND expires_at>clock_timestamp() FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'review requires a current authorized access grant'; END IF;
    SELECT max(cd.id) INTO latest FROM content_drafts cd JOIN content_generation_requests r ON r.id=cd.request_id
        WHERE r.property_source_system=p.source_system AND r.property_source_id=p.source_property_id;
    IF NOT p.is_current OR p.property_status IS DISTINCT FROM 'listed' OR latest IS DISTINCT FROM d.id
        OR d.publication_status<>'not_published' OR d.property_snapshot_id IS NULL
        OR NOT EXISTS (SELECT 1 FROM content_property_draft_contexts WHERE request_id=d.request_id)
        OR automation_property_facts_hash(d.property_snapshot_id) IS DISTINCT FROM automation_property_facts_hash(p.id)
        OR NEW.created_at<d.created_at
    THEN RAISE EXCEPTION 'review requires the latest unpublished draft with current property facts'; END IF;
    IF NEW.action IN ('changes_requested','regenerate') AND length(trim(NEW.notes))<3
    THEN RAISE EXCEPTION 'editorial feedback is required'; END IF;
    IF NEW.action IN ('approved','regenerate') AND EXISTS (
        SELECT 1 FROM content_generation_requests r LEFT JOIN content_generation_evaluations e ON e.request_id=r.id
        WHERE r.property_source_system=p.source_system AND r.property_source_id=p.source_property_id
        AND r.id>d.request_id AND (e.id IS NULL OR e.status IN ('pending','running','retry_wait')))
    THEN RAISE EXCEPTION 'a newer generation is already processing'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_content_studio_grant(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_content_studio_grant() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP='DELETE' THEN RAISE EXCEPTION 'access grant audit cannot be deleted'; END IF;
    IF (to_jsonb(NEW)-'revoked_at') IS DISTINCT FROM (to_jsonb(OLD)-'revoked_at') OR OLD.revoked_at IS NOT NULL OR NEW.revoked_at IS NULL
    THEN RAISE EXCEPTION 'access grant identity is immutable; only revocation is allowed'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_current_revision_seo_context(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_current_revision_seo_context() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE revision_id bigint; plan seo_content_plans%ROWTYPE; active_version text; plan_version text;
BEGIN
    SELECT editorial_revision_id INTO revision_id FROM content_generation_requests WHERE id=NEW.request_id;
    IF revision_id IS NULL THEN RETURN NEW; END IF;
    SELECT * INTO STRICT plan FROM seo_content_plans WHERE id=NEW.seo_plan_id;
    SELECT payload->>'version' INTO plan_version FROM seo_content_planning_policies WHERE id=plan.policy_id;
    SELECT p.payload->>'version' INTO active_version FROM seo_content_planning_policy_state s
        JOIN seo_content_planning_policies p ON p.id=s.policy_id WHERE s.id;
    IF plan.evaluation_id IS DISTINCT FROM (SELECT id FROM seo_content_plan_evaluations
        WHERE editorial_revision_id=revision_id ORDER BY id DESC LIMIT 1)
        OR (active_version='seo-planning-v2' AND plan_version='seo-planning-v1')
    THEN RAISE EXCEPTION 'generation must use the current locale-safe revision SEO plan'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_destination_evidence_assessment(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_destination_evidence_assessment() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    research_scope varchar(30);
    stored_phase varchar(20);
    expected_verified_claims integer;
    expected_distinct_claims integer;
    assessed_distinct_claims integer;
    assessed_supporting_claims integer;
    exact_count integer;
    semantic_count integer;
    baseline_count integer;
    new_nonmeaningful_count integer;
    new_meaningful_count integer;
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION
            'Evidence assessment audit cannot be deleted';
    END IF;

    /*
     * The root assessment can only be created from the exact verification
     * currently bound into destination awaiting_assessment state.
     */
    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'pending'
           OR NEW.failure_count <> 0
           OR NEW.attempt_count <> 0
           OR NOT EXISTS (
                SELECT 1
                FROM destination_evidence_verifications v
                JOIN destination_research_discoveries d
                  ON d.id = v.discovery_id
                 AND d.destination_id = v.destination_id
                 AND d.research_run_id = v.research_run_id
                JOIN destination_research_runs r
                  ON r.id = v.research_run_id
                 AND r.destination_id = v.destination_id
                JOIN destination_research_states s
                  ON s.destination_id = v.destination_id
                WHERE v.id = NEW.verification_id
                  AND v.destination_id = NEW.destination_id
                  AND v.status = 'completed'
                  AND d.id = NEW.discovery_id
                  AND d.verification_pending = false
                  AND d.phase = NEW.phase
                  AND r.id = NEW.research_run_id
                  AND r.status = 'awaiting_verification'
                  AND s.status = 'awaiting_assessment'
                  AND s.assessment_verification_id = v.id
           ) THEN
            RAISE EXCEPTION
                'Evidence assessment requires the exact completed assessment handoff';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Completed/exhausted rows are permanent audit history.
     */
    IF OLD.status IN ('completed', 'exhausted') THEN
        RAISE EXCEPTION
            'Terminal evidence assessment is immutable';
    END IF;

    /*
     * Provenance can never move to another verification, destination,
     * discovery, run or phase.
     */
    IF ROW(
        NEW.verification_id,
        NEW.destination_id,
        NEW.discovery_id,
        NEW.research_run_id,
        NEW.phase,
        NEW.created_at
    )
    IS DISTINCT FROM
    ROW(
        OLD.verification_id,
        OLD.destination_id,
        OLD.discovery_id,
        OLD.research_run_id,
        OLD.phase,
        OLD.created_at
    ) THEN
        RAISE EXCEPTION
            'Evidence assessment origin is immutable';
    END IF;

    IF NEW.failure_count < OLD.failure_count
       OR NEW.failure_count > OLD.failure_count + 1
       OR NEW.attempt_count < OLD.attempt_count
       OR NEW.attempt_count > OLD.attempt_count + 1 THEN
        RAISE EXCEPTION
            'Evidence assessment accounting must be monotonic';
    END IF;

    /*
     * Every new execution claim requires the exact destination handoff to
     * still be waiting for this verification.
     */
    IF NEW.status = 'running'
       AND OLD.status <> 'running' THEN

        IF OLD.status NOT IN ('pending', 'retry_wait')
           OR NEW.attempt_count <> OLD.attempt_count + 1
           OR NEW.failure_count <> OLD.failure_count
           OR NEW.ownership_token IS NULL
           OR NEW.claimed_at IS NULL
           OR NEW.lease_expires_at IS NULL
           OR NEW.lease_expires_at <= NEW.claimed_at
           OR NEW.executing_at IS NOT NULL
           OR NEW.retry_at IS NOT NULL
           OR NEW.completed_at IS NOT NULL
           OR NOT EXISTS (
                SELECT 1
                FROM destination_research_states s
                JOIN destination_evidence_verifications v
                  ON v.id = s.assessment_verification_id
                 AND v.destination_id = s.destination_id
                JOIN destination_research_discoveries d
                  ON d.id = v.discovery_id
                 AND d.destination_id = v.destination_id
                 AND d.research_run_id = v.research_run_id
                WHERE s.destination_id = NEW.destination_id
                  AND s.status = 'awaiting_assessment'
                  AND v.id = NEW.verification_id
                  AND v.status = 'completed'
                  AND d.id = NEW.discovery_id
                  AND d.verification_pending = false
                  AND v.research_run_id = NEW.research_run_id
           ) THEN
            RAISE EXCEPTION
                'Invalid evidence assessment claim';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Running -> running is only the one-shot execution-start marker.
     */
    IF OLD.status = 'running'
       AND NEW.status = 'running' THEN

        IF NEW.ownership_token IS DISTINCT FROM OLD.ownership_token
           OR NEW.claimed_at IS DISTINCT FROM OLD.claimed_at
           OR NEW.lease_expires_at IS DISTINCT FROM OLD.lease_expires_at
           OR NEW.failure_count <> OLD.failure_count
           OR NEW.attempt_count <> OLD.attempt_count
           OR NEW.retry_at IS DISTINCT FROM OLD.retry_at
           OR NEW.completed_at IS DISTINCT FROM OLD.completed_at
           OR OLD.executing_at IS NOT NULL
           OR NEW.executing_at IS NULL
           OR OLD.lease_expires_at <= clock_timestamp() THEN
            RAISE EXCEPTION
                'Evidence assessment ownership cannot be replaced or restarted';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Retry/exhaustion consumes exactly one assessment failure.
     */
    IF OLD.status = 'running'
       AND NEW.status IN ('retry_wait', 'exhausted') THEN

        IF NEW.failure_count <> OLD.failure_count + 1
           OR NEW.attempt_count <> OLD.attempt_count
           OR NEW.ownership_token IS NOT NULL
           OR NEW.claimed_at IS NOT NULL
           OR NEW.lease_expires_at IS NOT NULL
           OR NEW.executing_at IS NOT NULL
           OR (
                NEW.status = 'retry_wait'
                AND (
                    NEW.retry_at IS NULL
                    OR NEW.completed_at IS NOT NULL
                    OR NEW.failure_count >= 3
                )
           )
           OR (
                NEW.status = 'exhausted'
                AND (
                    NEW.retry_at IS NOT NULL
                    OR NEW.completed_at IS NULL
                    OR NEW.failure_count <> 3
                )
           ) THEN
            RAISE EXCEPTION
                'Invalid evidence assessment failure transition';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Successful completion is derived from persisted assessment decisions.
     */
    IF OLD.status = 'running'
       AND NEW.status = 'completed' THEN

        IF OLD.executing_at IS NULL
           OR OLD.lease_expires_at <= clock_timestamp()
           OR NEW.failure_count <> OLD.failure_count
           OR NEW.attempt_count <> OLD.attempt_count
           OR NEW.ownership_token IS NOT NULL
           OR NEW.claimed_at IS NOT NULL
           OR NEW.lease_expires_at IS NOT NULL
           OR NEW.executing_at IS NOT NULL
           OR NEW.retry_at IS NOT NULL
           OR NEW.completed_at IS NULL THEN
            RAISE EXCEPTION
                'Evidence assessment completion requires live exact ownership';
        END IF;

        SELECT
            r.research_scope,
            d.phase,
            v.verified_claim_count
        INTO
            research_scope,
            stored_phase,
            expected_verified_claims
        FROM destination_evidence_verifications v
        JOIN destination_research_discoveries d
          ON d.id = v.discovery_id
         AND d.destination_id = v.destination_id
         AND d.research_run_id = v.research_run_id
        JOIN destination_research_runs r
          ON r.id = v.research_run_id
         AND r.destination_id = v.destination_id
        JOIN destination_research_states s
          ON s.destination_id = v.destination_id
        WHERE v.id = NEW.verification_id
          AND v.destination_id = NEW.destination_id
          AND v.status = 'completed'
          AND d.id = NEW.discovery_id
          AND d.verification_pending = false
          AND r.id = NEW.research_run_id
          AND r.status = 'awaiting_verification'
          AND s.status = 'awaiting_assessment'
          AND s.assessment_verification_id = v.id;

        IF research_scope IS NULL
           OR stored_phase IS DISTINCT FROM NEW.phase THEN
            RAISE EXCEPTION
                'Evidence assessment completion lost its exact handoff';
        END IF;

        SELECT count(DISTINCT claim_hash)
        INTO expected_distinct_claims
        FROM destination_evidence_claims
        WHERE verification_id = NEW.verification_id;

        SELECT
            count(*),
            COALESCE(sum(supporting_claim_count), 0),
            count(*) FILTER (
                WHERE classification = 'exact_repeat'
            ),
            count(*) FILTER (
                WHERE classification = 'semantic_repeat'
            ),
            count(*) FILTER (
                WHERE classification = 'baseline_fact'
            ),
            count(*) FILTER (
                WHERE classification = 'new_nonmeaningful'
            ),
            count(*) FILTER (
                WHERE classification = 'new_meaningful'
            )
        INTO
            assessed_distinct_claims,
            assessed_supporting_claims,
            exact_count,
            semantic_count,
            baseline_count,
            new_nonmeaningful_count,
            new_meaningful_count
        FROM destination_evidence_assessment_claims
        WHERE assessment_id = NEW.id;

        IF NEW.verified_claim_count
                IS DISTINCT FROM expected_verified_claims
           OR NEW.distinct_claim_count
                IS DISTINCT FROM expected_distinct_claims
           OR assessed_distinct_claims
                IS DISTINCT FROM expected_distinct_claims
           OR assessed_supporting_claims
                IS DISTINCT FROM expected_verified_claims
           OR NEW.exact_repeat_claim_count
                IS DISTINCT FROM exact_count
           OR NEW.semantic_repeat_claim_count
                IS DISTINCT FROM semantic_count
           OR NEW.baseline_claim_count
                IS DISTINCT FROM baseline_count
           OR NEW.new_nonmeaningful_claim_count
                IS DISTINCT FROM new_nonmeaningful_count
           OR NEW.new_meaningful_claim_count
                IS DISTINCT FROM new_meaningful_count THEN
            RAISE EXCEPTION
                'Evidence assessment completion requires complete exact claim accounting';
        END IF;

        /*
         * Baseline establishes destination knowledge.
         *
         * It is not itself interpreted as a new destination change.
         */
        IF research_scope = 'baseline' THEN
            IF NEW.phase <> 'primary'
               OR NEW.outcome <> 'baseline_complete'
               OR NEW.meaningful_change_detected
               OR exact_count <> 0
               OR semantic_count <> 0
               OR new_nonmeaningful_count <> 0
               OR new_meaningful_count <> 0
               OR baseline_count <> expected_distinct_claims THEN
                RAISE EXCEPTION
                    'Baseline assessment must remain baseline evidence';
            END IF;

        ELSIF research_scope = 'recent_changes' THEN
            IF baseline_count <> 0 THEN
                RAISE EXCEPTION
                    'Recent assessment cannot classify baseline facts';
            END IF;

            IF new_meaningful_count > 0 THEN
                IF NEW.outcome <> 'meaningful_change'
                   OR NOT NEW.meaningful_change_detected THEN
                    RAISE EXCEPTION
                        'Meaningful assessment outcome must be evidence derived';
                END IF;

            ELSIF (
                new_nonmeaningful_count > 0
            ) THEN
                IF NEW.outcome <> 'no_meaningful_change'
                   OR NEW.meaningful_change_detected THEN
                    RAISE EXCEPTION
                        'Nonmeaningful new evidence cannot claim a meaningful change';
                END IF;

            ELSE
                IF NEW.outcome <> 'no_usable_evidence'
                   OR NEW.meaningful_change_detected THEN
                    RAISE EXCEPTION
                        'Repeat-only evidence must remain no usable evidence';
                END IF;
            END IF;

        ELSE
            RAISE EXCEPTION
                'Unknown assessment research scope';
        END IF;

        /*
         * Any model-assisted decision must leave bounded model provenance.
         */
        IF EXISTS (
            SELECT 1
            FROM destination_evidence_assessment_claims
            WHERE assessment_id = NEW.id
              AND decision_method = 'model_assisted'
        )
        AND (
            NEW.model_provider IS NULL
            OR NEW.model_name IS NULL
        ) THEN
            RAISE EXCEPTION
                'Model-assisted assessment requires model provenance';
        END IF;

        RETURN NEW;
    END IF;

    RAISE EXCEPTION
        'Invalid evidence assessment transition';
END;
$$;


--
-- Name: guard_destination_evidence_assessment_attempt(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_destination_evidence_assessment_attempt() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION
            'Evidence assessment attempt audit cannot be deleted';
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'running'
           OR NEW.executing_at IS NOT NULL
           OR NOT EXISTS (
                SELECT 1
                FROM destination_evidence_assessments a
                WHERE a.id = NEW.assessment_id
                  AND a.status = 'running'
                  AND a.ownership_token = NEW.ownership_token
                  AND a.attempt_count = NEW.attempt_number
                  AND a.claimed_at = NEW.claimed_at
                  AND a.lease_expires_at = NEW.lease_expires_at
           ) THEN
            RAISE EXCEPTION
                'Evidence assessment attempt requires exact ownership';
        END IF;

        RETURN NEW;
    END IF;

    IF OLD.status <> 'running' THEN
        RAISE EXCEPTION
            'Terminal evidence assessment attempt is immutable';
    END IF;

    IF ROW(
        NEW.assessment_id,
        NEW.ownership_token,
        NEW.attempt_number,
        NEW.claimed_at,
        NEW.lease_expires_at,
        NEW.created_at
    )
    IS DISTINCT FROM
    ROW(
        OLD.assessment_id,
        OLD.ownership_token,
        OLD.attempt_number,
        OLD.claimed_at,
        OLD.lease_expires_at,
        OLD.created_at
    ) THEN
        RAISE EXCEPTION
            'Evidence assessment attempt provenance is immutable';
    END IF;

    IF NEW.status = 'running' THEN
        IF OLD.executing_at IS NOT NULL
           OR NEW.executing_at IS NULL
           OR NEW.completed_at IS NOT NULL
           OR NEW.failure_code IS NOT NULL THEN
            RAISE EXCEPTION
                'Evidence assessment attempt cannot restart execution';
        END IF;

        RETURN NEW;
    END IF;

    IF NEW.status NOT IN (
        'completed',
        'failed',
        'expired'
    )
       OR NEW.completed_at IS NULL THEN
        RAISE EXCEPTION
            'Invalid evidence assessment attempt transition';
    END IF;

    IF OLD.executing_at IS NOT NULL
       AND NEW.executing_at IS DISTINCT FROM OLD.executing_at THEN
        RAISE EXCEPTION
            'Evidence assessment attempt execution start is immutable';
    END IF;

    RETURN NEW;
END;
$$;


--
-- Name: guard_destination_evidence_assessment_claim(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_destination_evidence_assessment_claim() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    current_claim destination_evidence_claims;
    current_verification destination_evidence_verifications;
    research_scope varchar(30);
    representative_id bigint;
    exact_support_count integer;
BEGIN
    IF TG_OP <> 'INSERT' THEN
        RAISE EXCEPTION
            'Persisted evidence assessment decisions are immutable';
    END IF;

    /*
     * Only the currently executing assessment owner can persist decisions.
     */
    IF NOT EXISTS (
        SELECT 1
        FROM destination_evidence_assessments a
        JOIN destination_evidence_assessment_attempts t
          ON t.assessment_id = a.id
         AND t.ownership_token = a.ownership_token
         AND t.attempt_number = a.attempt_count
        WHERE a.id = NEW.assessment_id
          AND a.verification_id = NEW.verification_id
          AND a.destination_id = NEW.destination_id
          AND a.status = 'running'
          AND a.ownership_token = NEW.ownership_token
          AND a.executing_at IS NOT NULL
          AND a.lease_expires_at > clock_timestamp()
          AND t.id = NEW.attempt_id
          AND t.status = 'running'
          AND t.executing_at IS NOT NULL
    ) THEN
        RAISE EXCEPTION
            'Assessment decision requires active exact ownership';
    END IF;

    SELECT *
    INTO current_claim
    FROM destination_evidence_claims
    WHERE id = NEW.evidence_claim_id
      AND verification_id = NEW.verification_id
      AND destination_id = NEW.destination_id;

    IF current_claim.id IS NULL
       OR current_claim.claim_hash IS DISTINCT FROM NEW.claim_hash
       OR current_claim.category IS DISTINCT FROM NEW.category THEN
        RAISE EXCEPTION
            'Assessment decision must reference its exact verified claim';
    END IF;

    /*
     * One deterministic representative row per distinct current hash.
     */
    SELECT
        min(id),
        count(*)
    INTO
        representative_id,
        exact_support_count
    FROM destination_evidence_claims
    WHERE verification_id = NEW.verification_id
      AND destination_id = NEW.destination_id
      AND claim_hash = NEW.claim_hash;

    IF NEW.evidence_claim_id <> representative_id
       OR NEW.supporting_claim_count <> exact_support_count THEN
        RAISE EXCEPTION
            'Assessment claim representative and support count must be deterministic';
    END IF;

    SELECT *
    INTO current_verification
    FROM destination_evidence_verifications
    WHERE id = NEW.verification_id
      AND destination_id = NEW.destination_id
      AND status = 'completed';

    IF current_verification.id IS NULL THEN
        RAISE EXCEPTION
            'Assessment requires finalized verified evidence';
    END IF;

    SELECT r.research_scope
    INTO research_scope
    FROM destination_research_runs r
    JOIN destination_evidence_assessments a
      ON a.research_run_id = r.id
     AND a.destination_id = r.destination_id
    WHERE a.id = NEW.assessment_id;

    /*
     * Baseline evidence establishes knowledge.
     * It is never rewritten as a destination change.
     */
    IF research_scope = 'baseline' THEN
        IF NEW.classification <> 'baseline_fact'
           OR NEW.decision_method <> 'baseline_policy'
           OR NEW.matched_prior_claim_id IS NOT NULL THEN
            RAISE EXCEPTION
                'Baseline evidence must remain baseline evidence';
        END IF;

        RETURN NEW;
    END IF;

    IF research_scope <> 'recent_changes' THEN
        RAISE EXCEPTION
            'Unknown assessment research scope';
    END IF;

    IF NEW.classification = 'baseline_fact' THEN
        RAISE EXCEPTION
            'Recent evidence cannot be classified as baseline';
    END IF;

    /*
     * Exact repeats are deterministic and cannot be delegated to a model.
     */
    IF NEW.classification = 'exact_repeat' THEN
        IF NEW.matched_prior_claim_id IS NULL
           OR NEW.decision_method <> 'exact_hash'
           OR NOT EXISTS (
                SELECT 1
                FROM destination_evidence_claims previous_claim
                JOIN destination_evidence_verifications previous_verification
                  ON previous_verification.id =
                     previous_claim.verification_id
                WHERE previous_claim.id =
                      NEW.matched_prior_claim_id
                  AND previous_claim.destination_id =
                      NEW.destination_id
                  AND previous_claim.claim_hash =
                      NEW.claim_hash
                  AND previous_verification.status =
                      'completed'
                  AND previous_verification.id <>
                      NEW.verification_id
                  AND (
                        previous_verification.completed_at
                            < current_verification.completed_at
                        OR (
                            previous_verification.completed_at
                                = current_verification.completed_at
                            AND previous_verification.id
                                < current_verification.id
                        )
                  )
           ) THEN
            RAISE EXCEPTION
                'Exact repeat requires exact prior finalized evidence';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * A current claim with an exact historical hash can never be promoted
     * to semantic/new evidence by model output.
     */
    IF EXISTS (
        SELECT 1
        FROM destination_evidence_claims previous_claim
        JOIN destination_evidence_verifications previous_verification
          ON previous_verification.id =
             previous_claim.verification_id
        WHERE previous_claim.destination_id =
              NEW.destination_id
          AND previous_claim.claim_hash =
              NEW.claim_hash
          AND previous_verification.status =
              'completed'
          AND previous_verification.id <>
              NEW.verification_id
          AND (
                previous_verification.completed_at
                    < current_verification.completed_at
                OR (
                    previous_verification.completed_at
                        = current_verification.completed_at
                    AND previous_verification.id
                        < current_verification.id
                )
          )
    ) THEN
        RAISE EXCEPTION
            'Exact historical evidence cannot be classified as new';
    END IF;

    /*
     * Semantic repeat must reference real earlier finalized evidence for
     * the same destination, but DB intentionally does not pretend to prove
     * semantic equivalence itself.
     *
     * The model-assisted assessment layer must supply that classification.
     */
    IF NEW.classification = 'semantic_repeat' THEN
        IF NEW.matched_prior_claim_id IS NULL
           OR NEW.decision_method <> 'model_assisted'
           OR NOT EXISTS (
                SELECT 1
                FROM destination_evidence_claims previous_claim
                JOIN destination_evidence_verifications previous_verification
                  ON previous_verification.id =
                     previous_claim.verification_id
                WHERE previous_claim.id =
                      NEW.matched_prior_claim_id
                  AND previous_claim.destination_id =
                      NEW.destination_id
                  AND previous_claim.claim_hash <>
                      NEW.claim_hash
                  AND previous_verification.status =
                      'completed'
                  AND previous_verification.id <>
                      NEW.verification_id
                  AND (
                        previous_verification.completed_at
                            < current_verification.completed_at
                        OR (
                            previous_verification.completed_at
                                = current_verification.completed_at
                            AND previous_verification.id
                                < current_verification.id
                        )
                  )
           ) THEN
            RAISE EXCEPTION
                'Semantic repeat requires bounded prior finalized evidence';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Genuinely new evidence must be model-assessed and cannot fabricate
     * a historical match.
     */
    IF NEW.classification IN (
        'new_nonmeaningful',
        'new_meaningful'
    ) THEN
        IF NEW.decision_method <> 'model_assisted'
           OR NEW.matched_prior_claim_id IS NOT NULL THEN
            RAISE EXCEPTION
                'New evidence classification requires model-assisted current evidence';
        END IF;

        RETURN NEW;
    END IF;

    RAISE EXCEPTION
        'Invalid evidence assessment classification';
END;
$$;


--
-- Name: guard_destination_research_claim_during_verification(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_destination_research_claim_during_verification() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    PERFORM id FROM destination_research_states WHERE destination_id = NEW.destination_id FOR UPDATE;
    IF EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id AND fallback_execution_id IS NOT NULL) THEN
        RAISE EXCEPTION 'Unresolved fallback prevents a new research cycle';
    END IF;

    PERFORM id FROM destination_research_states WHERE destination_id = NEW.destination_id FOR UPDATE;
    IF EXISTS (SELECT 1 FROM destination_research_discoveries WHERE destination_id = NEW.destination_id AND verification_pending)
        OR EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id AND status IN ('awaiting_verification','awaiting_assessment')) THEN
        RAISE EXCEPTION 'Verification waiting prevents a new source-discovery run';
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_destination_research_discovery(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_destination_research_discovery() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP='UPDATE' AND OLD.verification_pending AND NOT NEW.verification_pending
        AND EXISTS (SELECT 1 FROM destination_evidence_recoveries e
            JOIN destination_research_states s ON s.destination_id=e.destination_id
            WHERE e.discovery_id=OLD.id AND e.destination_id=OLD.destination_id
                AND e.research_run_id=OLD.research_run_id AND s.status='awaiting_verification'
                AND e.state_before=to_jsonb(s))
    THEN
        IF (to_jsonb(NEW)-'verification_pending') IS DISTINCT FROM
            (to_jsonb(OLD)-'verification_pending')
        THEN RAISE EXCEPTION 'evidence recovery may only retire operational pending'; END IF;
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT' AND NEW.fallback_execution_id IS NOT NULL THEN
        IF NEW.phase <> 'fallback' OR NOT NEW.verification_pending OR NOT EXISTS (
            SELECT 1 FROM destination_research_fallbacks f
            JOIN destination_research_fallback_attempts t ON t.fallback_id = f.id AND t.ownership_token = f.ownership_token
            JOIN destination_research_states s ON s.destination_id = f.destination_id
            JOIN destination_research_runs r ON r.id = f.research_run_id
            WHERE f.id = NEW.fallback_execution_id AND f.destination_id = NEW.destination_id AND f.research_run_id = NEW.research_run_id
                AND s.status = 'awaiting_fallback' AND s.fallback_execution_id = f.id AND s.started_at = r.started_at
                AND f.status = 'running' AND f.executing_at IS NOT NULL AND f.lease_expires_at > clock_timestamp()
                AND NEW.fallback_ownership_token = f.ownership_token AND t.status = 'running' AND t.executing_at = f.executing_at
                AND t.attempt_number = f.attempt_count AND NEW.discovered_at >= f.executing_at
                AND r.status = 'awaiting_verification') THEN
            RAISE EXCEPTION 'Fallback discovery requires exact live independent authorization';
        END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' AND ROW(NEW.fallback_execution_id,NEW.fallback_ownership_token)
        IS DISTINCT FROM ROW(OLD.fallback_execution_id,OLD.fallback_ownership_token) THEN
        RAISE EXCEPTION 'Fallback discovery provenance is immutable';
    END IF;

    /*
     * Discovery creation still requires the exact actively executing
     * destination research run.
     */
    IF TG_OP = 'INSERT' THEN
        IF NOT EXISTS (
            SELECT 1
            FROM destination_research_runs
            WHERE id = NEW.research_run_id
              AND destination_id = NEW.destination_id
        ) THEN
            RAISE EXCEPTION
                'Research discovery must match its run destination';
        END IF;

        IF NOT NEW.verification_pending
           OR NOT EXISTS (
                SELECT 1
                FROM destination_research_states s
                JOIN destination_research_runs r
                  ON r.run_token = s.run_token
                WHERE s.destination_id = NEW.destination_id
                  AND r.id = NEW.research_run_id
                  AND s.status = 'running'
                  AND r.status = 'running'
                  AND r.executing_at IS NOT NULL
                  AND s.lease_expires_at > clock_timestamp()
                  AND (
                        (
                            NEW.phase = 'primary'
                            AND r.fallback_started_at IS NULL
                        )
                        OR
                        (
                            NEW.phase = 'fallback'
                            AND r.fallback_started_at IS NOT NULL
                        )
                  )
           ) THEN
            RAISE EXCEPTION
                'Research discovery requires active execution ownership';
        END IF;

        RETURN NEW;
    END IF;

    /*
     * Research discovery is permanent provenance.
     */
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION
            'Research discovery provenance cannot be deleted';
    END IF;

    /*
     * All discovery provenance remains immutable.
     */
    IF ROW(
        NEW.research_run_id,
        NEW.destination_id,
        NEW.provider,
        NEW.phase,
        NEW.discovered_at,
        NEW.candidate_count,
        NEW.candidates,
        NEW.provider_metadata,
        NEW.created_at
    )
    IS DISTINCT FROM
    ROW(
        OLD.research_run_id,
        OLD.destination_id,
        OLD.provider,
        OLD.phase,
        OLD.discovered_at,
        OLD.candidate_count,
        OLD.candidates,
        OLD.provider_metadata,
        OLD.created_at
    ) THEN
        RAISE EXCEPTION
            'Research discovery provenance is immutable';
    END IF;

    /*
     * Once acknowledged, acknowledgement can never be reopened or mutated.
     */
    IF NOT OLD.verification_pending THEN
        RAISE EXCEPTION
            'Research discovery acknowledgement is final';
    END IF;

    /*
     * NEW CONTRACT
     * ------------
     *
     * Before pending -> acknowledged is allowed:
     *
     *   destination state
     *       ↕
     *   exact assessment_verification_id
     *       ↕
     *   completed evidence verification
     *       ↕
     *   THIS exact discovery
     *       ↕
     *   THIS exact research run
     *
     * The discovery must still belong to a research run that has already
     * left active execution.
     *
     * This replaces the obsolete requirement that the destination state
     * still be awaiting_verification at acknowledgement time.
     */
    IF NOT NEW.verification_pending THEN
        IF NOT EXISTS (
            SELECT 1
            FROM destination_research_states s
            JOIN destination_evidence_verifications v
              ON v.id = s.assessment_verification_id
             AND v.destination_id = s.destination_id
            WHERE s.destination_id = NEW.destination_id
              AND s.status = 'awaiting_assessment'
              AND v.discovery_id = NEW.id
              AND v.destination_id = NEW.destination_id
              AND v.research_run_id = NEW.research_run_id
              AND v.status = 'completed'
        )
        OR EXISTS (
            SELECT 1
            FROM destination_research_runs r
            WHERE r.id = NEW.research_run_id
              AND r.destination_id = NEW.destination_id
              AND r.status = 'running'
        ) THEN
            RAISE EXCEPTION
                'Research discovery must be handed off before acknowledgement';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;


--
-- Name: guard_destination_research_run_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_destination_research_run_history() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Research run history cannot be deleted';
    END IF;
    IF OLD.status <> 'running' THEN
        RAISE EXCEPTION 'Completed research run history is immutable';
    END IF;
    IF ROW(NEW.destination_id, NEW.run_token, NEW.research_mode, NEW.research_scope, NEW.window_started_at, NEW.window_ended_at, NEW.started_at, NEW.created_at)
        IS DISTINCT FROM ROW(OLD.destination_id, OLD.run_token, OLD.research_mode, OLD.research_scope, OLD.window_started_at, OLD.window_ended_at, OLD.started_at, OLD.created_at) THEN
        RAISE EXCEPTION 'Research claim identity, scope and requested window are immutable';
    END IF;
    IF OLD.executing_at IS NOT NULL AND NEW.executing_at IS DISTINCT FROM OLD.executing_at THEN
        RAISE EXCEPTION 'Execution start is immutable';
    END IF;
    IF OLD.fallback_started_at IS NOT NULL AND ROW(NEW.fallback_started_at, NEW.fallback_window_started_at, NEW.fallback_window_ended_at, NEW.primary_usable_evidence_count, NEW.primary_provider)
        IS DISTINCT FROM ROW(OLD.fallback_started_at, OLD.fallback_window_started_at, OLD.fallback_window_ended_at, OLD.primary_usable_evidence_count, OLD.primary_provider) THEN
        RAISE EXCEPTION 'Fallback request and primary result are immutable';
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_destination_research_run_origin(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_destination_research_run_origin() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NEW.status = 'awaiting_verification' AND NOT EXISTS (
        SELECT 1 FROM destination_research_discoveries d
        WHERE d.research_run_id = NEW.id AND d.destination_id = NEW.destination_id AND d.verification_pending) THEN
        RAISE EXCEPTION 'Awaiting verification requires a pending discovery owned by that exact research run';
    END IF;
    IF NEW.status = 'superseded' THEN
        IF TG_OP <> 'UPDATE' THEN
            RAISE EXCEPTION 'Supersession must reconcile an existing active run';
        END IF;
        IF OLD.status <> 'running' OR NEW.superseded_from_status IS DISTINCT FROM OLD.status
            OR NOT EXISTS (SELECT 1 FROM destination_research_discoveries d
                WHERE d.id = NEW.superseded_by_discovery_id AND d.destination_id = NEW.destination_id
                    AND d.research_run_id <> NEW.id AND d.verification_pending) THEN
            RAISE EXCEPTION 'Supersession requires another originating run pending for the same destination';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_destination_research_wait(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_destination_research_wait() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP='UPDATE' AND OLD.status='awaiting_verification' AND NEW.status='deferred'
        AND EXISTS (SELECT 1 FROM destination_evidence_recoveries e
            JOIN destination_research_discoveries d ON d.id=e.discovery_id
            WHERE e.destination_id=OLD.destination_id AND e.state_before=to_jsonb(OLD)
                AND NOT d.verification_pending AND NEW.retry_at=e.created_at AND NEW.updated_at=e.created_at)
    THEN
        IF NEW.fallback_execution_id IS NOT NULL OR NEW.fallback_status<>'not_evaluated'
            OR (to_jsonb(NEW)-ARRAY['status','retry_at','fallback_execution_id','fallback_status','updated_at']) IS DISTINCT FROM
               (to_jsonb(OLD)-ARRAY['status','retry_at','fallback_execution_id','fallback_status','updated_at'])
        THEN RAISE EXCEPTION 'evidence recovery must preserve research history and counters'; END IF;
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' AND OLD.status = 'awaiting_assessment' AND NEW.status = 'awaiting_fallback' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_research_fallbacks f
            JOIN destination_evidence_assessments a ON a.id = f.primary_assessment_id
            WHERE f.id = NEW.fallback_execution_id AND f.destination_id = OLD.destination_id
                AND f.status = 'pending' AND a.verification_id = OLD.assessment_verification_id)
            OR OLD.fallback_execution_id IS NOT NULL OR NEW.assessment_verification_id IS NOT NULL
            OR NEW.fallback_status <> 'eligible'
            OR (to_jsonb(NEW) - ARRAY['status','assessment_verification_id','fallback_execution_id','fallback_status','updated_at'])
                IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['status','assessment_verification_id','fallback_execution_id','fallback_status','updated_at']) THEN
            RAISE EXCEPTION 'Fallback waiting requires the exact newly authorized primary assessment';
        END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' AND OLD.status = 'awaiting_assessment' AND NEW.status IN ('succeeded_changed','succeeded_no_change') THEN
        IF NOT EXISTS (SELECT 1 FROM destination_research_finalizations f
            WHERE f.destination_id = OLD.destination_id AND f.verification_id = OLD.assessment_verification_id
                AND f.fallback_execution_id IS NOT DISTINCT FROM OLD.fallback_execution_id
                AND f.status = NEW.status AND f.completed_at = NEW.last_researched_at
                AND f.initial_researched_at = NEW.initial_researched_at AND f.next_research_at = NEW.next_research_at
                AND f.last_meaningful_change_at IS NOT DISTINCT FROM NEW.last_meaningful_change_at)
            OR NEW.assessment_verification_id IS NOT NULL OR NEW.fallback_execution_id IS NOT NULL
            OR NEW.failure_count <> 0 OR NEW.consecutive_unsuccessful_cycles <> 0 OR NEW.failed_at IS NOT NULL
            OR NEW.failure_code IS NOT NULL OR NEW.retry_at IS NOT NULL OR NEW.run_token IS NOT NULL OR NEW.lease_expires_at IS NOT NULL
            OR NEW.fallback_status IS DISTINCT FROM (CASE WHEN OLD.fallback_execution_id IS NULL THEN 'not_eligible' ELSE 'executed' END)
            OR (to_jsonb(NEW) - ARRAY['status','assessment_verification_id','fallback_execution_id','initial_researched_at','last_researched_at',
                'next_research_at','last_meaningful_change_at','failure_count','consecutive_unsuccessful_cycles','failed_at','failure_code','retry_at','fallback_status','updated_at'])
                IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['status','assessment_verification_id','fallback_execution_id','initial_researched_at','last_researched_at',
                'next_research_at','last_meaningful_change_at','failure_count','consecutive_unsuccessful_cycles','failed_at','failure_code','retry_at','fallback_status','updated_at']) THEN
            RAISE EXCEPTION 'Successful state requires exact atomic assessment finalization';
        END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' AND OLD.status = 'awaiting_fallback' AND NEW.status = 'awaiting_verification' THEN
        IF NEW.fallback_execution_id IS DISTINCT FROM OLD.fallback_execution_id OR NEW.fallback_status <> 'executed'
            OR NOT EXISTS (SELECT 1 FROM destination_research_fallbacks f
                JOIN destination_research_discoveries d ON d.fallback_execution_id = f.id
                WHERE f.id = NEW.fallback_execution_id AND f.destination_id = NEW.destination_id
                    AND f.status = 'completed' AND d.verification_pending)
            OR (to_jsonb(NEW) - ARRAY['status','fallback_status','updated_at']) IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['status','fallback_status','updated_at']) THEN
            RAISE EXCEPTION 'Fallback handoff requires exact completed authorized discovery';
        END IF;
        RETURN NEW;
    END IF;
    IF NEW.status = 'awaiting_fallback' OR (TG_OP = 'UPDATE' AND OLD.status = 'awaiting_fallback') THEN
        RAISE EXCEPTION 'Fallback waiting cannot be bypassed or fabricated';
    END IF;
    IF TG_OP = 'INSERT' AND NEW.fallback_execution_id IS NOT NULL THEN
        RAISE EXCEPTION 'Fallback identity requires authorized transition';
    END IF;
    IF TG_OP = 'UPDATE' THEN
        IF NEW.fallback_execution_id IS DISTINCT FROM OLD.fallback_execution_id THEN
            RAISE EXCEPTION 'Current fallback identity cannot be replaced';
        END IF;
        IF OLD.status = 'awaiting_assessment' AND NEW.status <> 'awaiting_assessment' THEN
            RAISE EXCEPTION 'Assessment waiting requires authorized fallback or finalization';
        END IF;
    END IF;
    IF NEW.status = 'awaiting_assessment' AND NOT EXISTS (
        SELECT 1 FROM destination_evidence_verifications v JOIN destination_research_discoveries d ON d.id = v.discovery_id
        WHERE v.id = NEW.assessment_verification_id AND d.fallback_execution_id IS NOT DISTINCT FROM NEW.fallback_execution_id) THEN
        RAISE EXCEPTION 'Primary and fallback assessment handoffs cannot be interchanged';
    END IF;

    IF NEW.status = 'awaiting_verification' THEN

        IF NOT EXISTS (
            SELECT 1
            FROM destination_research_discoveries d
            WHERE d.destination_id = NEW.destination_id
        ) THEN
            RAISE EXCEPTION
                'Verification waiting requires a persisted discovery';
        END IF;

        IF TG_OP = 'UPDATE'
           AND ROW(
               NEW.initial_researched_at,
               NEW.last_researched_at,
               NEW.next_research_at,
               NEW.last_meaningful_change_at,
               NEW.failure_count,
               NEW.consecutive_unsuccessful_cycles,
               NEW.failed_at
           )
           IS DISTINCT FROM
           ROW(
               OLD.initial_researched_at,
               OLD.last_researched_at,
               OLD.next_research_at,
               OLD.last_meaningful_change_at,
               OLD.failure_count,
               OLD.consecutive_unsuccessful_cycles,
               OLD.failed_at
           ) THEN
            RAISE EXCEPTION
                'Verification waiting cannot change research cadence or retry budgets';
        END IF;

    ELSIF NEW.status = 'awaiting_assessment' THEN

        IF TG_OP <> 'UPDATE' THEN
            RAISE EXCEPTION
                'Assessment waiting must follow an existing verification workflow';
        END IF;

        IF NEW.assessment_verification_id IS NULL THEN
            RAISE EXCEPTION
                'Assessment waiting requires an exact evidence verification';
        END IF;

        IF OLD.status NOT IN (
            'awaiting_verification',
            'awaiting_assessment'
        ) THEN
            RAISE EXCEPTION
                'Assessment waiting can only follow verification waiting';
        END IF;

        IF OLD.status = 'awaiting_verification' THEN

            IF NOT EXISTS (
                SELECT 1
                FROM destination_evidence_verifications v
                JOIN destination_research_discoveries d
                  ON d.id = v.discovery_id
                 AND d.destination_id = v.destination_id
                 AND d.research_run_id = v.research_run_id
                WHERE v.id = NEW.assessment_verification_id
                  AND v.destination_id = NEW.destination_id
                  AND v.status = 'completed'
                  AND d.verification_pending = true
            ) THEN
                RAISE EXCEPTION
                    'Assessment handoff requires the exact currently pending discovery verification';
            END IF;

        ELSE

            IF NEW.assessment_verification_id
                IS DISTINCT FROM OLD.assessment_verification_id THEN
                RAISE EXCEPTION
                    'Assessment verification identity is immutable while waiting';
            END IF;

            IF NOT EXISTS (
                SELECT 1
                FROM destination_evidence_verifications v
                JOIN destination_research_discoveries d
                  ON d.id = v.discovery_id
                 AND d.destination_id = v.destination_id
                 AND d.research_run_id = v.research_run_id
                WHERE v.id = NEW.assessment_verification_id
                  AND v.destination_id = NEW.destination_id
                  AND v.status = 'completed'
                  AND d.verification_pending = false
            ) THEN
                RAISE EXCEPTION
                    'Assessment waiting requires its exact completed acknowledged verification';
            END IF;

        END IF;

        IF ROW(
            NEW.initial_researched_at,
            NEW.last_researched_at,
            NEW.next_research_at,
            NEW.last_meaningful_change_at,
            NEW.failure_count,
            NEW.consecutive_unsuccessful_cycles,
            NEW.failed_at,
            NEW.failure_code,
            NEW.fallback_status
        )
        IS DISTINCT FROM
        ROW(
            OLD.initial_researched_at,
            OLD.last_researched_at,
            OLD.next_research_at,
            OLD.last_meaningful_change_at,
            OLD.failure_count,
            OLD.consecutive_unsuccessful_cycles,
            OLD.failed_at,
            OLD.failure_code,
            OLD.fallback_status
        ) THEN
            RAISE EXCEPTION
                'Assessment waiting cannot change research cadence or retry budgets';
        END IF;

    ELSE

        IF NEW.assessment_verification_id IS NOT NULL THEN
            RAISE EXCEPTION
                'Assessment verification identity is only valid while awaiting assessment';
        END IF;

        IF TG_OP = 'UPDATE'
           AND OLD.status = 'awaiting_assessment' THEN
            RAISE EXCEPTION
                'Assessment waiting cannot be bypassed before an assessment execution contract exists';
        END IF;

        IF EXISTS (
            SELECT 1
            FROM destination_research_discoveries d
            WHERE d.destination_id = NEW.destination_id
              AND d.verification_pending
        ) THEN
            RAISE EXCEPTION
                'Pending verification prevents another research state transition';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;


--
-- Name: guard_editorial_opportunity_evaluation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_editorial_opportunity_evaluation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE request content_article_editorial_requests%ROWTYPE;
BEGIN
    IF NEW.editorial_request_id IS NOT NULL THEN
        SELECT * INTO STRICT request FROM content_article_editorial_requests WHERE id=NEW.editorial_request_id;
        IF NEW.finalization_id<>request.finalization_id OR NEW.destination_id<>request.destination_id
            OR NEW.created_at<request.created_at THEN RAISE EXCEPTION 'editorial evaluation must match exact intent'; END IF;
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_editorial_opportunity_scope(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_editorial_opportunity_scope() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM content_opportunity_evaluations WHERE id=NEW.evaluation_id AND editorial_request_id IS NOT NULL)
        AND (NEW.content_type<>'article' OR NEW.action<>'create' OR NEW.target_existing_content_id IS NOT NULL
            OR EXISTS (SELECT 1 FROM content_opportunities WHERE evaluation_id=NEW.evaluation_id))
    THEN RAISE EXCEPTION 'editorial intent permits at most one article create'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_editorial_revision_binding(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_editorial_revision_binding() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE parent content_drafts%ROWTYPE;
BEGIN
    IF NEW.editorial_revision_id IS NOT NULL THEN
        SELECT d.* INTO STRICT parent FROM content_editorial_revisions r JOIN content_drafts d ON d.id=r.parent_draft_id
            WHERE r.id=NEW.editorial_revision_id;
        IF NEW.destination_id<>parent.destination_id OR NEW.opportunity_id IS DISTINCT FROM parent.opportunity_id
            OR NEW.created_at<(SELECT created_at FROM content_editorial_revisions WHERE id=NEW.editorial_revision_id)
        THEN RAISE EXCEPTION 'revision cannot change the parent opportunity or destination'; END IF;
        IF TG_TABLE_NAME='content_generation_requests' THEN
            IF NEW.request_kind<>'opportunity' OR NEW.locale<>parent.locale OR NEW.action<>parent.action
                OR NEW.content_type<>parent.content_type OR NEW.target_content_id IS DISTINCT FROM parent.target_content_id
            THEN RAISE EXCEPTION 'revision cannot change draft intent or locale'; END IF;
        END IF;
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_editorial_revision_context(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_editorial_revision_context() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE revision_id bigint; plan_revision_id bigint; parent_property_id bigint; parent_locale text;
BEGIN
    SELECT editorial_revision_id INTO revision_id FROM content_generation_requests WHERE id=NEW.request_id;
    SELECT e.editorial_revision_id INTO plan_revision_id FROM seo_content_plans p JOIN seo_content_plan_evaluations e ON e.id=p.evaluation_id WHERE p.id=NEW.seo_plan_id;
    IF revision_id IS DISTINCT FROM plan_revision_id THEN RAISE EXCEPTION 'generation must bind its exact revision SEO plan'; END IF;
    IF revision_id IS NOT NULL THEN
        SELECT c.property_snapshot_id,d.locale INTO parent_property_id,parent_locale FROM content_editorial_revisions r JOIN content_drafts d ON d.id=r.parent_draft_id
            JOIN content_generation_contexts c ON c.request_id=d.request_id WHERE r.id=revision_id;
        IF NEW.property_snapshot_id IS DISTINCT FROM parent_property_id
            OR (SELECT locale FROM seo_content_plans WHERE id=NEW.seo_plan_id) IS DISTINCT FROM parent_locale
        THEN RAISE EXCEPTION 'revision must preserve exact property context and locale'; END IF;
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_editorial_writing_policy(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_editorial_writing_policy() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF NEW.version IS DISTINCT FROM NEW.policy->>'version' OR NOT editorial_writing_policy_valid(NEW.policy)
 THEN RAISE EXCEPTION 'editorial writing requires its exact versioned prompt and existing grounding policy'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_evidence_attempt(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_evidence_attempt() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'Evidence attempt audit cannot be deleted'; END IF;
    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'running' OR NEW.executing_at IS NOT NULL OR NOT EXISTS (
            SELECT 1 FROM destination_evidence_verifications WHERE id = NEW.verification_id AND status = 'running'
                AND ownership_token = NEW.ownership_token AND claim_count = NEW.claim_number
                AND claimed_at = NEW.claimed_at AND lease_expires_at = NEW.lease_expires_at) THEN
            RAISE EXCEPTION 'Evidence attempt requires exact verification ownership';
        END IF;
    ELSE
        IF OLD.status <> 'running' THEN RAISE EXCEPTION 'Terminal evidence attempt is immutable'; END IF;
        IF ROW(NEW.verification_id,NEW.ownership_token,NEW.claim_number,NEW.claimed_at,NEW.lease_expires_at)
            IS DISTINCT FROM ROW(OLD.verification_id,OLD.ownership_token,OLD.claim_number,OLD.claimed_at,OLD.lease_expires_at)
            OR (OLD.executing_at IS NOT NULL AND NEW.executing_at IS DISTINCT FROM OLD.executing_at) THEN
            RAISE EXCEPTION 'Evidence attempt provenance is immutable';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_evidence_claim(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_evidence_claim() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE scope varchar(30); window_start timestamptz; window_end timestamptz;
BEGIN
    IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Persisted evidence claims are immutable'; END IF;
    PERFORM id FROM destination_evidence_verifications WHERE id = NEW.verification_id FOR UPDATE;
    IF NOT EXISTS (SELECT 1 FROM destination_source_evidence e JOIN destination_evidence_verifications v ON v.id = e.verification_id
        WHERE e.id = NEW.source_evidence_id AND e.verification_status = 'verified'
            AND v.status = 'running' AND v.ownership_token = e.ownership_token
            AND v.executing_at IS NOT NULL AND v.lease_expires_at > clock_timestamp()) THEN
        RAISE EXCEPTION 'Evidence claim requires an owned verified source';
    END IF;
    SELECT r.research_scope,
        CASE WHEN d.phase = 'fallback' THEN COALESCE((SELECT window_started_at FROM destination_research_fallbacks WHERE id = d.fallback_execution_id), r.fallback_window_started_at) ELSE r.window_started_at END,
        CASE WHEN d.phase = 'fallback' THEN COALESCE((SELECT window_ended_at FROM destination_research_fallbacks WHERE id = d.fallback_execution_id), r.fallback_window_ended_at) ELSE r.window_ended_at END
        INTO scope,window_start,window_end
        FROM destination_source_evidence e JOIN destination_research_discoveries d ON d.id = e.discovery_id
        JOIN destination_research_runs r ON r.id = d.research_run_id WHERE e.id = NEW.source_evidence_id;
    IF scope = 'recent_changes' AND (NEW.event_date IS NULL OR window_start IS NULL
        OR NEW.event_date::timestamp AT TIME ZONE 'UTC' < window_start
        OR (NEW.event_date::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC' > window_end) THEN
        RAISE EXCEPTION 'Recent evidence claim requires timing inside the exact originating window';
    END IF;
    IF (SELECT count(*) FROM destination_evidence_claims WHERE source_evidence_id = NEW.source_evidence_id) >= 3 THEN
        RAISE EXCEPTION 'Evidence claims must remain bounded';
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_evidence_recovery(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_evidence_recovery() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE s destination_research_states%ROWTYPE; d destination_research_discoveries%ROWTYPE;
    v destination_evidence_verifications%ROWTYPE; r destination_research_runs%ROWTYPE;
BEGIN
    -- The same order as research claim/persistence; exhausted verifier workers are inert.
    SELECT * INTO STRICT s FROM destination_research_states WHERE destination_id=NEW.destination_id FOR UPDATE;
    SELECT * INTO STRICT d FROM destination_research_discoveries WHERE id=NEW.discovery_id FOR UPDATE;
    SELECT * INTO STRICT v FROM destination_evidence_verifications WHERE id=NEW.verification_id FOR UPDATE;
    SELECT * INTO STRICT r FROM destination_research_runs WHERE id=NEW.research_run_id;
    IF v.status<>'exhausted' OR NOT evidence_failure_recoverable(v.error_code)
        OR NEW.reason_code IS DISTINCT FROM v.error_code
        OR v.discovery_id<>d.id OR v.destination_id<>s.destination_id OR v.research_run_id<>r.id
        OR d.destination_id<>s.destination_id OR d.research_run_id<>r.id OR NOT d.verification_pending
        OR s.status<>'awaiting_verification' OR s.started_at IS DISTINCT FROM r.started_at
        OR s.fallback_execution_id IS DISTINCT FROM d.fallback_execution_id
        OR s.assessment_verification_id IS NOT NULL OR s.run_token IS NOT NULL OR s.lease_expires_at IS NOT NULL
        OR r.status<>'awaiting_verification'
        OR NOT EXISTS (SELECT 1 FROM destinations WHERE id=s.destination_id AND status='active' AND country_code='MX')
        OR EXISTS (SELECT 1 FROM destination_research_runs WHERE destination_id=s.destination_id AND id>r.id)
        OR EXISTS (SELECT 1 FROM destination_research_discoveries WHERE destination_id=s.destination_id AND verification_pending AND id<>d.id)
        OR EXISTS (SELECT 1 FROM destination_evidence_verification_attempts WHERE verification_id=v.id AND status='running')
    THEN RAISE EXCEPTION 'recovery requires the current exhausted transient evidence verification'; END IF;
    NEW.state_before := to_jsonb(s);
    IF NEW.created_at < v.updated_at OR NEW.created_at < r.started_at THEN
        RAISE EXCEPTION 'recovery cannot precede exhausted evidence';
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_evidence_verification(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_evidence_verification() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    d destination_research_discoveries;
    expected_context jsonb;
    consecutive_failures integer;
    source_failures integer;
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Evidence verification audit cannot be deleted';
    END IF;

    SELECT * INTO d
    FROM destination_research_discoveries
    WHERE id = NEW.discovery_id;

    IF TG_OP = 'INSERT' THEN
        SELECT jsonb_build_object(
            'name', name,
            'city', city,
            'region', region,
            'country', country,
            'country_code', country_code
        )
        INTO expected_context
        FROM destinations
        WHERE id = NEW.destination_id;

        IF NEW.status <> 'pending'
            OR NEW.claim_count <> 0
            OR NEW.failure_count <> 0
            OR NEW.geography_context IS DISTINCT FROM expected_context
            OR NOT d.verification_pending
            OR NOT EXISTS (
                SELECT 1
                FROM destination_research_states
                WHERE destination_id = NEW.destination_id
                  AND status = 'awaiting_verification'
            )
        THEN
            RAISE EXCEPTION 'Evidence verification requires the exact pending discovery context';
        END IF;

        RETURN NEW;
    END IF;

    IF OLD.status IN ('completed', 'exhausted') THEN
        RAISE EXCEPTION 'Terminal evidence verification is immutable';
    END IF;

    IF ROW(
        NEW.discovery_id,
        NEW.destination_id,
        NEW.research_run_id,
        NEW.geography_context,
        NEW.created_at
    ) IS DISTINCT FROM ROW(
        OLD.discovery_id,
        OLD.destination_id,
        OLD.research_run_id,
        OLD.geography_context,
        OLD.created_at
    ) THEN
        RAISE EXCEPTION 'Evidence verification origin is immutable';
    END IF;

    IF NEW.failure_count < OLD.failure_count
        OR NEW.failure_count > OLD.failure_count + 1
        OR NEW.claim_count < OLD.claim_count
        OR NEW.claim_count > OLD.claim_count + 1
    THEN
        RAISE EXCEPTION 'Evidence verification accounting must be monotonic';
    END IF;

    IF NEW.status = 'running' AND OLD.status <> 'running' THEN
        /*
         * Each candidate may survive at most two consecutive source failures, or eleven consecutive failures
         * of any kind, before the next one exhausts the cycle. The bounded lifetime claim ceiling is therefore
         * twelve claims per candidate.
         */
        IF OLD.status NOT IN ('pending', 'retry_wait')
            OR NOT d.verification_pending
            OR NEW.claim_count <> OLD.claim_count + 1
            OR NEW.claim_count > GREATEST(1, d.candidate_count) * 12
            OR NEW.executing_at IS NOT NULL
        THEN
            RAISE EXCEPTION 'Invalid evidence verification claim';
        END IF;

    ELSIF OLD.status = 'running' AND NEW.status = 'running' THEN
        IF ROW(
            NEW.ownership_token,
            NEW.claimed_at,
            NEW.lease_expires_at,
            NEW.claim_count
        ) IS DISTINCT FROM ROW(
            OLD.ownership_token,
            OLD.claimed_at,
            OLD.lease_expires_at,
            OLD.claim_count
        )
            OR OLD.executing_at IS NOT NULL
            OR NEW.executing_at IS NULL
            OR OLD.lease_expires_at <= clock_timestamp()
        THEN
            RAISE EXCEPTION 'Evidence verifier ownership cannot be replaced or restarted';
        END IF;

    ELSIF NEW.status = 'completed' THEN
        IF OLD.status <> 'running'
            OR OLD.executing_at IS NULL
            OR OLD.lease_expires_at <= clock_timestamp()
            OR NEW.verified_source_count <> (
                SELECT count(*)
                FROM destination_source_evidence
                WHERE verification_id = NEW.id
                  AND verification_status = 'verified'
            )
            OR NEW.rejected_source_count <> (
                SELECT count(*)
                FROM destination_source_evidence
                WHERE verification_id = NEW.id
                  AND verification_status = 'rejected'
            )
            OR NEW.verified_source_count + NEW.rejected_source_count <> d.candidate_count
            OR NEW.verified_claim_count <> (
                SELECT count(*)
                FROM destination_evidence_claims
                WHERE verification_id = NEW.id
            )
        THEN
            RAISE EXCEPTION 'Evidence completion requires owned complete candidate results';
        END IF;

    ELSIF OLD.status = 'running' AND NEW.status IN ('pending', 'retry_wait', 'exhausted') THEN
        -- Only failures about the current source count towards its exhaustion. Provider, configuration and
        -- infrastructure failures defer the work, bounded by twelve consecutive attempts of any kind.
        SELECT count(*), count(*) FILTER (WHERE a.error_code IN ('source_fetch_unavailable', 'provider_missing_provenance',
            'provider_malformed_response', 'provider_unsafe_response', 'provider_response_too_large', 'provider_invalid_response'))
        INTO consecutive_failures, source_failures
        FROM destination_evidence_verification_attempts a
        WHERE a.verification_id = NEW.id
          AND a.id > COALESCE((
              SELECT max(a2.id)
              FROM destination_evidence_verification_attempts a2
              WHERE a2.verification_id = NEW.id
                AND a2.status = 'completed'
          ), 0)
          AND a.status <> 'completed';

        IF NEW.status = 'pending' THEN
            IF NOT EXISTS (
                SELECT 1
                FROM destination_evidence_verification_attempts a
                WHERE a.verification_id = NEW.id
                  AND a.ownership_token = OLD.ownership_token
                  AND a.status = 'completed'
            ) THEN
                RAISE EXCEPTION 'Pending evidence verification requires a completed checkpoint';
            END IF;

        ELSIF NEW.status = 'retry_wait' THEN
            IF source_failures >= 3 OR consecutive_failures >= 12 THEN
                RAISE EXCEPTION 'Three consecutive source failures or twelve consecutive failures must exhaust verification';
            END IF;

        ELSIF NEW.status = 'exhausted' THEN
            IF source_failures < 3 AND consecutive_failures < 12 THEN
                RAISE EXCEPTION 'Evidence verification exhaustion requires three consecutive source failures or twelve consecutive failures';
            END IF;
        END IF;

    ELSE
        RAISE EXCEPTION 'Invalid evidence verification transition';
    END IF;

    RETURN NEW;
END;
$$;


--
-- Name: guard_local_draft_grounding(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_local_draft_grounding() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM content_drafts d JOIN content_generation_inputs i ON i.attempt_id=d.attempt_id
  CROSS JOIN LATERAL jsonb_array_elements(i.payload->'local_guide'->'items') e
  WHERE d.id=NEW.draft_id AND (e->>'local_evidence_id')::bigint=NEW.local_evidence_id
   AND (e->>'destination_id')::bigint=d.destination_id)
 THEN RAISE EXCEPTION 'local citation is outside the frozen property evidence'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_local_guide_input(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_local_guide_input() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE expected jsonb; snapshot_id bigint;
BEGIN
 IF NEW.payload->'policy' ? 'local_guide' THEN
  IF coalesce(NEW.payload->'policy'->>'version','') NOT IN ('content-generation-v3-local-guide','content-generation-v4-editorial-experience','content-generation-v4.1-editorial-experience','content-generation-v4.2-editorial-composition','content-generation-v4.3-editorial-composition','content-generation-v4.4-editorial-composition','content-generation-v4.5-natural-editorial','content-generation-v4.6-developed-editorial') OR NOT editorial_writing_policy_valid(NEW.payload->'policy')
   OR NEW.payload->'policy'->'local_guide'->>'version' IS DISTINCT FROM 'verified-local-evidence-v1'
   OR NEW.payload->'policy'->'semantic_grounding'->>'version' IS DISTINCT FROM 'closed-world-local-guide-v1'
  THEN RAISE EXCEPTION 'local guide requires its exact immutable generation and semantic policy'; END IF;
  snapshot_id:=CASE WHEN NEW.payload->>'request_kind'='property' THEN NEW.property_snapshot_id ELSE NULL END;
    IF NEW.payload->>'request_kind'='property_topic' THEN
   SELECT jsonb_build_object('version','verified-local-evidence-v1','items',t.local_items,'status','completed') INTO STRICT expected
    FROM content_article_topics t WHERE t.request_id=NEW.request_id;
  ELSE
   expected:=local_guide_input(snapshot_id,NEW.frozen_at);
  END IF;
  IF NEW.payload->'local_guide' IS DISTINCT FROM expected THEN RAISE EXCEPTION 'local guide must match fresh finalized evidence and exact property distance'; END IF;
 ELSIF NEW.payload ? 'local_guide' THEN RAISE EXCEPTION 'local evidence requires a versioned guide policy';
 END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_local_guide_upgrade(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_local_guide_upgrade() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE p property_snapshots; d content_drafts;
BEGIN
 SELECT * INTO STRICT p FROM property_snapshots WHERE id=NEW.property_snapshot_id FOR SHARE;
 SELECT * INTO STRICT d FROM content_drafts WHERE id=NEW.parent_draft_id;
 IF NOT p.is_current OR p.property_status<>'listed' OR NEW.destination_id<>p.destination_id
  OR NOT EXISTS(SELECT 1 FROM destinations WHERE id=p.destination_id AND status='active')
  OR d.publication_status<>'not_published'
  OR automation_property_facts_hash(d.property_snapshot_id) IS DISTINCT FROM automation_property_facts_hash(p.id)
  OR NOT EXISTS(SELECT 1 FROM content_generation_policy_state s JOIN content_generation_policies pol ON pol.id=s.policy_id
   WHERE s.policy_id=NEW.policy_id AND pol.version IN ('content-generation-v3-local-guide','content-generation-v4-editorial-experience','content-generation-v4.1-editorial-experience','content-generation-v4.2-editorial-composition','content-generation-v4.3-editorial-composition','content-generation-v4.4-editorial-composition','content-generation-v4.5-natural-editorial','content-generation-v4.6-developed-editorial'))
  OR NOT EXISTS(SELECT 1 FROM content_generation_requests r JOIN content_property_draft_contexts c ON c.request_id=r.id
   WHERE r.id=d.request_id AND r.property_source_system=p.source_system AND r.property_source_id=p.source_property_id)
  OR d.id IS DISTINCT FROM (SELECT max(cd.id) FROM content_drafts cd JOIN content_generation_requests r ON r.id=cd.request_id
   WHERE r.property_source_system=p.source_system AND r.property_source_id=p.source_property_id)
 THEN RAISE EXCEPTION 'local guide upgrade requires latest unpublished current property and active V3 policy'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_local_guide_upgrade_result(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_local_guide_upgrade_result() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE u content_local_guide_upgrades;
BEGIN
 SELECT * INTO STRICT u FROM content_local_guide_upgrades WHERE id=NEW.upgrade_id FOR UPDATE;
 IF NEW.completed_at<u.requested_at THEN RAISE EXCEPTION 'invalid upgrade completion time'; END IF;
 IF NEW.status='requested' AND NOT EXISTS(SELECT 1 FROM content_generation_requests r
  JOIN content_draft_review_events e ON e.id=r.property_review_event_id
  JOIN content_property_draft_contexts c ON c.request_id=r.id
  WHERE r.id=NEW.request_id AND r.property_snapshot_id=u.property_snapshot_id
   AND e.idempotency_key=u.idempotency_key AND e.action='regenerate' AND c.parent_draft_id=e.draft_id)
 THEN RAISE EXCEPTION 'upgrade must bind its exact authorized regeneration request'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_local_research_demand(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_local_research_demand() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM property_snapshots WHERE id=NEW.property_snapshot_id AND destination_id=NEW.destination_id AND is_current AND property_status='listed')
 THEN RAISE EXCEPTION 'local research demand requires current listed property'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_local_source_check(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_local_source_check() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM destination_source_evidence s JOIN destination_evidence_verifications v ON v.id=s.verification_id
  JOIN destination_evidence_verification_attempts a ON a.id=s.attempt_id
  WHERE s.id=NEW.source_evidence_id AND v.status='running' AND a.status='running' AND a.ownership_token=v.ownership_token
   AND v.lease_expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'local source check requires the owned verification checkpoint'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_local_source_item(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_local_source_item() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE s destination_source_evidence; v destination_evidence_verifications;
BEGIN
 IF NEW.timely_check_id IS NOT NULL THEN
  IF NOT EXISTS(SELECT 1 FROM destination_timely_checks c JOIN destination_timely_tasks t ON t.id=c.task_id
   CROSS JOIN LATERAL (SELECT c.items->NEW.timely_item_index item) x
   WHERE c.id=NEW.timely_check_id AND c.status='verified' AND c.destination_id=NEW.destination_id
    AND t.status='running' AND t.ownership_token=c.ownership_token AND t.lease_expires_at>clock_timestamp()
    AND NEW.source_url=c.source_url AND NEW.source_authority=c.source_authority AND NEW.checked_at=c.fetched_at
    AND NEW.name=x.item->>'name' AND NEW.identity_key='timely:'||(x.item->>'identity')
    AND NEW.description=x.item->>'description' AND NEW.address IS NOT DISTINCT FROM x.item->>'venue'
    AND NEW.category=CASE WHEN x.item->>'kind'='event' THEN 'activity' ELSE 'destination' END
    AND NEW.geography_excerpt=x.item->>'geography_excerpt' AND NEW.excerpts=x.item->'excerpts'
    AND NEW.operating_status=CASE WHEN x.item->>'kind'='event' THEN 'listed' ELSE 'not_applicable' END
    AND NEW.latitude IS NULL AND NEW.longitude IS NULL AND NEW.rating IS NULL AND NEW.rating_count IS NULL AND NEW.opening_hours IS NULL)
  THEN RAISE EXCEPTION 'timely local evidence must exactly match independently verified source facts'; END IF;
  NEW.evidence_hash:=encode(sha256(convert_to((to_jsonb(NEW)-ARRAY['id','evidence_hash'])::text,'UTF8')),'hex');
  RETURN NEW;
 END IF;
 SELECT * INTO STRICT s FROM destination_source_evidence WHERE id=NEW.source_evidence_id;
 SELECT * INTO STRICT v FROM destination_evidence_verifications WHERE id=s.verification_id;
 IF v.status<>'running' OR v.lease_expires_at<=clock_timestamp() OR s.ownership_token IS DISTINCT FROM v.ownership_token
  OR NOT EXISTS(SELECT 1 FROM destination_evidence_verification_attempts WHERE id=s.attempt_id AND status='running')
  OR NOT EXISTS(SELECT 1 FROM destination_local_evidence_checks WHERE source_evidence_id=s.id AND status='completed')
  OR s.fetch_status<>'fetched' OR s.content_fingerprint IS NULL OR s.fetched_at IS NULL
  OR NEW.destination_id<>s.destination_id OR NEW.source_url<>s.canonical_url OR NEW.checked_at IS DISTINCT FROM s.fetched_at
  OR NEW.checked_at>s.verified_at OR NEW.checked_at<s.verified_at-interval '7 days'
 THEN RAISE EXCEPTION 'local item requires exact fetched source, destination, freshness and live ownership'; END IF;
 NEW.evidence_hash:=encode(sha256(convert_to((to_jsonb(NEW)-ARRAY['id','evidence_hash'])::text,'UTF8')),'hex');
 RETURN NEW;
END $$;


--
-- Name: guard_owned_discovery_acknowledgement(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_owned_discovery_acknowledgement() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP='UPDATE' AND OLD.verification_pending AND NOT NEW.verification_pending
        AND EXISTS (SELECT 1 FROM destination_evidence_recoveries e
            JOIN destination_research_states s ON s.destination_id=e.destination_id
            WHERE e.discovery_id=OLD.id AND e.destination_id=OLD.destination_id
                AND e.research_run_id=OLD.research_run_id AND s.status='awaiting_verification'
                AND e.state_before=to_jsonb(s))
    THEN
        IF (to_jsonb(NEW)-'verification_pending') IS DISTINCT FROM
            (to_jsonb(OLD)-'verification_pending')
        THEN RAISE EXCEPTION 'evidence recovery may only retire operational pending'; END IF;
        RETURN NEW;
    END IF;

    IF OLD.verification_pending AND NOT NEW.verification_pending THEN
        IF NOT EXISTS (
            SELECT 1
            FROM destination_evidence_verifications v
            JOIN destination_research_states s
              ON s.destination_id = v.destination_id
            WHERE v.discovery_id = NEW.id
              AND v.destination_id = NEW.destination_id
              AND v.research_run_id = NEW.research_run_id
              AND v.status = 'completed'
              AND s.status = 'awaiting_assessment'
              AND s.assessment_verification_id = v.id
        ) THEN
            RAISE EXCEPTION
                'Discovery acknowledgement requires its exact completed evidence verification';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;


--
-- Name: guard_planned_content_draft(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_planned_content_draft() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE e content_generation_evaluations%ROWTYPE; i content_generation_inputs%ROWTYPE; c content_generation_contexts%ROWTYPE;
BEGIN
    SELECT * INTO STRICT e FROM content_generation_evaluations WHERE id=NEW.evaluation_id;
    SELECT * INTO STRICT i FROM content_generation_inputs WHERE attempt_id=NEW.attempt_id;
    IF e.status<>'running' OR e.lease_expires_at<=clock_timestamp()
        OR NOT EXISTS (SELECT 1 FROM content_generation_attempts a WHERE a.id=NEW.attempt_id AND a.status='running'
            AND a.ownership_token=e.ownership_token AND a.input_token=i.input_token)
        OR NOT EXISTS (SELECT 1 FROM content_generation_policy_state WHERE policy_id=i.policy_id)
        OR NEW.provider IS DISTINCT FROM i.payload->'policy'->>'provider'
        OR NEW.model_name IS DISTINCT FROM i.payload->'policy'->>'model' THEN
        RAISE EXCEPTION 'draft requires the live owned attempt and exact active provider policy';
    END IF;
    SELECT * INTO c FROM content_generation_contexts WHERE request_id=NEW.request_id;
    IF FOUND AND c.property_snapshot_id IS NOT NULL THEN
        PERFORM 1 FROM property_snapshots WHERE id=c.property_snapshot_id AND destination_id=NEW.destination_id AND is_current FOR SHARE;
        IF NOT FOUND THEN RAISE EXCEPTION 'stale context property cannot become a draft'; END IF;
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_planned_generation_input(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_planned_generation_input() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE r content_generation_requests%ROWTYPE; c content_generation_contexts%ROWTYPE; s seo_content_plans%ROWTYPE; e content_generation_evaluations%ROWTYPE; expected jsonb;
BEGIN
    SELECT * INTO STRICT r FROM content_generation_requests WHERE id=NEW.request_id;
    SELECT * INTO STRICT e FROM content_generation_evaluations WHERE id=NEW.evaluation_id;
    IF e.status<>'running' OR e.lease_expires_at<=clock_timestamp() THEN RAISE EXCEPTION 'generation input requires live ownership'; END IF;
    IF NEW.payload->'policy' IS DISTINCT FROM (SELECT policy FROM content_generation_policies WHERE id=NEW.policy_id)
        OR (NEW.payload->>'policy_id')::bigint IS DISTINCT FROM NEW.policy_id
        OR NEW.payload->>'policy_fingerprint' IS DISTINCT FROM (SELECT fingerprint::text FROM content_generation_policies WHERE id=NEW.policy_id) THEN
        RAISE EXCEPTION 'generation input changed immutable policy';
    END IF;
    SELECT * INTO c FROM content_generation_contexts WHERE request_id=r.id;
    IF FOUND THEN
        SELECT * INTO STRICT s FROM seo_content_plans WHERE id=c.seo_plan_id;
        expected := jsonb_build_object('id',s.id,'response_hash',s.response_hash,'slug',s.slug_candidate,'response',s.response);
        IF NEW.payload->'seo_plan' IS DISTINCT FROM expected
            OR (NEW.payload->'opportunity'->>'id')::bigint IS DISTINCT FROM r.opportunity_id
            OR NEW.payload->>'locale' IS DISTINCT FROM r.locale
            OR (NEW.payload->'destination'->>'id')::bigint IS DISTINCT FROM r.destination_id THEN
            RAISE EXCEPTION 'generation input changed exact SEO context';
        END IF;
        SELECT jsonb_build_object('id',o.id,'action',o.action,'content_type',o.content_type,'target_existing_content_id',o.target_existing_content_id,
            'priority',o.priority,'reason_code',o.reason_code,'subject_fingerprint',o.subject_fingerprint) INTO expected
            FROM content_opportunities o WHERE o.id=r.opportunity_id;
        IF NEW.payload->'opportunity' IS DISTINCT FROM expected OR NEW.payload->>'action' IS DISTINCT FROM r.action
            OR NEW.payload->>'content_type' IS DISTINCT FROM r.content_type OR NEW.payload->>'generation_mode' IS DISTINCT FROM r.generation_mode
            OR (NEW.payload->>'request_id')::bigint IS DISTINCT FROM r.id OR NEW.payload->>'request_kind' IS DISTINCT FROM r.request_kind THEN
            RAISE EXCEPTION 'generation input changed immutable opportunity intent';
        END IF;
        SELECT jsonb_build_object('id',d.id,'name',d.name,'location_type',d.location_type,'city',d.city,'region',d.region,'country',d.country,'country_code',d.country_code)
            INTO expected FROM destinations d WHERE d.id=r.destination_id;
        IF NEW.payload->'destination' IS DISTINCT FROM expected THEN RAISE EXCEPTION 'generation input changed destination metadata'; END IF;
        IF c.property_snapshot_id IS NOT NULL THEN
            PERFORM 1 FROM property_snapshots WHERE id=c.property_snapshot_id AND destination_id=r.destination_id AND is_current FOR SHARE;
            IF NOT FOUND OR NEW.payload->'property' IS DISTINCT FROM generation_property_payload(c.property_snapshot_id) THEN
                RAISE EXCEPTION 'generation input changed or outlived property facts';
            END IF;
        ELSIF NEW.payload->'property' IS DISTINCT FROM 'null'::jsonb THEN
            RAISE EXCEPTION 'generation input has an unbound property';
        END IF;
        SELECT COALESCE(jsonb_agg(jsonb_build_object('evidence_claim_id',v.id,'statement',v.statement,'category',v.category,
            'event_date',v.event_date,'classification',a.classification) ORDER BY v.id),'[]'::jsonb) INTO expected
        FROM content_opportunity_evidence oe JOIN destination_evidence_claims v ON v.id=oe.evidence_claim_id
        JOIN destination_evidence_assessment_claims a ON a.id=oe.assessment_decision_id WHERE oe.opportunity_id=r.opportunity_id;
        IF NEW.payload->'claims' IS DISTINCT FROM expected THEN RAISE EXCEPTION 'generation input changed exact opportunity claims'; END IF;
    END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_property_article_day(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_property_article_day() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_property_article_draft(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_property_article_draft() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF EXISTS(SELECT 1 FROM content_article_topics WHERE request_id=NEW.request_id) AND (
  NOT EXISTS(SELECT 1 FROM property_snapshots p JOIN destinations d ON d.id=p.destination_id WHERE p.id=NEW.property_snapshot_id AND p.is_current AND p.property_status='listed' AND d.status='active')
  OR NOT property_article_sources_current(NEW.request_id,NEW.created_at))
 THEN RAISE EXCEPTION 'daily article requires current property and still-fresh exact sources'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_property_article_input(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_property_article_input() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_property_article_topic(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_property_article_topic() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_property_ingestion_event_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_property_ingestion_event_history() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        RAISE EXCEPTION 'Property ingestion event history is immutable';
    END IF;

    RETURN NEW;
END;
$$;


--
-- Name: guard_property_location_resolution_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_property_location_resolution_history() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        RAISE EXCEPTION 'Property location resolution history is immutable';
    END IF;

    RETURN NEW;
END;
$$;


--
-- Name: guard_property_review_binding(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_property_review_binding() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NEW.action='regenerate' AND NOT EXISTS (
        SELECT 1 FROM content_generation_requests r JOIN content_property_draft_contexts c ON c.request_id=r.id
        WHERE r.property_review_event_id=NEW.id AND c.parent_draft_id=NEW.draft_id)
    THEN RAISE EXCEPTION 'regeneration event and exact request/context must commit atomically'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_property_review_feedback(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_property_review_feedback() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE feedback text;
BEGIN
    SELECT e.notes INTO feedback FROM content_generation_requests r JOIN content_draft_review_events e ON e.id=r.property_review_event_id WHERE r.id=NEW.request_id;
    IF (NEW.payload->>'editorial_feedback') IS DISTINCT FROM feedback
    THEN RAISE EXCEPTION 'generation feedback must match the immutable authorized review'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_property_review_request(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_property_review_request() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE e content_draft_review_events%ROWTYPE; parent content_drafts%ROWTYPE;
BEGIN
    IF NEW.property_review_event_id IS NULL THEN RETURN NEW; END IF;
    SELECT * INTO STRICT e FROM content_draft_review_events WHERE id=NEW.property_review_event_id;
    SELECT * INTO STRICT parent FROM content_drafts WHERE id=e.draft_id;
    IF e.action<>'regenerate' OR NEW.request_kind<>'property' OR NEW.property_snapshot_id<>e.property_snapshot_id
        OR NEW.locale<>parent.locale OR NEW.editorial_revision_id IS NOT NULL OR NEW.created_at<e.created_at
    THEN RAISE EXCEPTION 'editorial generation must preserve its exact authorized review event'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_research_fallback(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_research_fallback() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'Fallback authorization audit is immutable'; END IF;
    IF TG_OP = 'INSERT' THEN
        PERFORM id FROM destination_research_states WHERE destination_id = NEW.destination_id FOR UPDATE;
        IF NEW.status <> 'pending' OR NEW.attempt_count <> 0 OR NEW.failure_count <> 0 OR NOT EXISTS (
            SELECT 1 FROM destination_evidence_assessments a
            JOIN destination_research_states s ON s.destination_id = a.destination_id
            JOIN destination_research_runs r ON r.id = a.research_run_id AND r.destination_id = a.destination_id
            WHERE a.id = NEW.primary_assessment_id AND a.destination_id = NEW.destination_id AND r.id = NEW.research_run_id
                AND a.phase = 'primary' AND a.status = 'completed' AND a.usable_evidence_count = 0
                AND a.outcome = 'no_usable_evidence' AND r.research_scope = 'recent_changes'
                AND r.status = 'awaiting_verification' AND r.fallback_started_at IS NULL
                AND s.status = 'awaiting_assessment' AND s.assessment_verification_id = a.verification_id
                AND s.fallback_execution_id IS NULL AND s.started_at = r.started_at
                AND s.initial_researched_at <= r.started_at - interval '7 days'
                AND NEW.authorized_at >= a.completed_at
                AND NEW.window_started_at = r.started_at - interval '7 days' AND NEW.window_ended_at = r.started_at
                AND NOT EXISTS (SELECT 1 FROM destination_research_finalizations f WHERE f.research_run_id = r.id)
        ) THEN RAISE EXCEPTION 'Fallback requires exact current completed zero-new primary assessment and age policy'; END IF;
        RETURN NEW;
    END IF;
    IF OLD.status IN ('completed','exhausted') THEN RAISE EXCEPTION 'Terminal fallback audit is immutable'; END IF;
    IF ROW(NEW.destination_id,NEW.research_run_id,NEW.primary_assessment_id,NEW.authorized_at,NEW.window_started_at,NEW.window_ended_at)
        IS DISTINCT FROM ROW(OLD.destination_id,OLD.research_run_id,OLD.primary_assessment_id,OLD.authorized_at,OLD.window_started_at,OLD.window_ended_at)
        OR NOT EXISTS (SELECT 1 FROM destination_research_states WHERE destination_id = NEW.destination_id
            AND status = 'awaiting_fallback' AND fallback_execution_id = NEW.id) THEN
        RAISE EXCEPTION 'Fallback must retain exact current authorization';
    END IF;
    IF NEW.status = 'running' AND OLD.status IN ('pending','retry_wait') THEN
        IF NEW.attempt_count <> OLD.attempt_count + 1 OR NEW.failure_count <> OLD.failure_count
            OR NEW.executing_at IS NOT NULL OR (OLD.retry_at IS NOT NULL AND NEW.claimed_at < OLD.retry_at)
            OR NEW.ownership_token = (SELECT run_token FROM destination_research_runs WHERE id = NEW.research_run_id) THEN
            RAISE EXCEPTION 'Invalid new fallback ownership';
        END IF;
    ELSIF NEW.status = 'running' AND OLD.status = 'running' THEN
        IF OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL OR OLD.lease_expires_at <= clock_timestamp()
            OR (to_jsonb(NEW) - 'executing_at') IS DISTINCT FROM (to_jsonb(OLD) - 'executing_at') THEN
            RAISE EXCEPTION 'Fallback execution is one shot';
        END IF;
    ELSIF OLD.status = 'running' AND NEW.status IN ('retry_wait','exhausted') THEN
        IF NEW.failure_count <> OLD.failure_count + 1 OR NEW.attempt_count <> OLD.attempt_count THEN
            RAISE EXCEPTION 'Fallback retry accounting must be exact';
        END IF;
    ELSIF OLD.status = 'running' AND NEW.status = 'completed' THEN
        IF OLD.executing_at IS NULL OR OLD.lease_expires_at <= clock_timestamp()
            OR NEW.failure_count <> OLD.failure_count OR NEW.attempt_count <> OLD.attempt_count
            OR NOT EXISTS (SELECT 1 FROM destination_research_discoveries d WHERE d.fallback_execution_id = NEW.id
                AND d.fallback_ownership_token = OLD.ownership_token AND d.verification_pending) THEN
            RAISE EXCEPTION 'Fallback completion requires exact live discovery handoff';
        END IF;
    ELSE RAISE EXCEPTION 'Invalid fallback transition'; END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_research_fallback_attempt(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_research_fallback_attempt() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'Fallback attempt audit cannot be deleted'; END IF;
    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'running' OR NEW.executing_at IS NOT NULL OR NOT EXISTS (
            SELECT 1 FROM destination_research_fallbacks f WHERE f.id = NEW.fallback_id AND f.status = 'running'
                AND f.ownership_token = NEW.ownership_token AND f.attempt_count = NEW.attempt_number
                AND f.claimed_at = NEW.claimed_at AND f.lease_expires_at = NEW.lease_expires_at) THEN
            RAISE EXCEPTION 'Fallback attempt must match exact owner';
        END IF;
    ELSE
        IF OLD.status <> 'running' OR ROW(NEW.fallback_id,NEW.ownership_token,NEW.attempt_number,NEW.claimed_at,NEW.lease_expires_at)
            IS DISTINCT FROM ROW(OLD.fallback_id,OLD.ownership_token,OLD.attempt_number,OLD.claimed_at,OLD.lease_expires_at)
            OR (OLD.executing_at IS NOT NULL AND NEW.executing_at IS DISTINCT FROM OLD.executing_at)
            OR (OLD.executing_at IS NULL AND NEW.status <> 'running' AND NEW.executing_at IS NOT NULL)
            OR (NEW.status = 'running' AND (OLD.executing_at IS NOT NULL OR NEW.executing_at IS NULL)) THEN
            RAISE EXCEPTION 'Fallback attempt provenance and execution are immutable';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_retrospective_article(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_retrospective_article() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'retrospective editions cannot be deleted'; END IF;
 IF TG_OP = 'UPDATE' AND (OLD.status <> 'pending' OR NEW.edition_date <> OLD.edition_date OR NEW.created_at <> OLD.created_at
   OR NEW.evidence_as_of <> OLD.evidence_as_of OR NEW.evidence <> OLD.evidence OR NEW.topic_key <> OLD.topic_key
   OR NEW.property_snapshot_id <> OLD.property_snapshot_id OR NEW.attempt <> OLD.attempt)
 THEN RAISE EXCEPTION 'finished editions and their dates and evidence are immutable'; END IF;
 IF TG_OP = 'INSERT' AND NOT EXISTS(SELECT 1 FROM property_snapshots p WHERE p.id = NEW.property_snapshot_id
   AND p.source_system = NEW.source_system AND p.source_property_id = NEW.source_property_id)
 THEN RAISE EXCEPTION 'retrospective edition must bind its property'; END IF;
 IF TG_OP = 'INSERT' AND NEW.attempt > 1 AND NOT EXISTS(SELECT 1 FROM content_retrospective_articles r
   WHERE r.source_system = NEW.source_system AND r.source_property_id = NEW.source_property_id AND r.edition_date = NEW.edition_date
   AND r.attempt = NEW.attempt - 1 AND r.status = 'failed')
 THEN RAISE EXCEPTION 'a further attempt requires the previous attempt to have failed'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_semantic_candidate(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_semantic_candidate() RETURNS trigger
    LANGUAGE plpgsql
    AS $_$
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
 IF coalesce(NEW.verifier_policy->>'version','') NOT IN ('closed-world-entailment-v1','closed-world-local-guide-v1')
   OR NEW.verifier_policy->>'provider' IS DISTINCT FROM 'anthropic'
   OR coalesce(NEW.verifier_policy->>'model','') !~ '^claude-[a-zA-Z0-9_.-]{1,80}$'
   OR coalesce(NEW.verifier_policy->>'prompt_hash','') !~ '^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'invalid semantic verifier policy'; END IF;
 RETURN NEW;
END $_$;


--
-- Name: guard_semantic_decision(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_semantic_decision() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_semantic_generation_input(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_semantic_generation_input() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_semantic_remediation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_semantic_remediation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_seo_editorial_correction(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_seo_editorial_correction() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE previous seo_content_plan_evaluations%ROWTYPE; active_policy jsonb;
BEGIN
    IF NEW.supersedes_evaluation_id IS NULL THEN RETURN NEW; END IF;
    PERFORM 1 FROM seo_content_planning_policy_state WHERE id FOR SHARE;
    PERFORM 1 FROM destinations WHERE id=NEW.destination_id FOR UPDATE;
    SELECT * INTO STRICT previous FROM seo_content_plan_evaluations WHERE id=NEW.supersedes_evaluation_id;
    SELECT p.payload INTO active_policy FROM seo_content_planning_policy_state s
        JOIN seo_content_planning_policies p ON p.id=s.policy_id WHERE s.id;
    IF NEW.editorial_revision_id IS NULL OR NEW.editorial_revision_id IS DISTINCT FROM previous.editorial_revision_id
        OR NEW.opportunity_id<>previous.opportunity_id OR NEW.destination_id<>previous.destination_id
        OR previous.status<>'completed' OR previous.supersedes_evaluation_id IS NOT NULL
        OR NEW.created_at<previous.completed_at
        OR active_policy->>'version' IS DISTINCT FROM 'seo-planning-v2'
        OR NOT COALESCE((active_policy->>'enabled')::boolean,false)
        OR NOT EXISTS (SELECT 1 FROM seo_content_plans plan JOIN seo_content_planning_policies policy ON policy.id=plan.policy_id
            WHERE plan.evaluation_id=previous.id AND policy.payload->>'version'='seo-planning-v1')
        OR EXISTS (SELECT 1 FROM content_generation_requests WHERE editorial_revision_id=NEW.editorial_revision_id)
    THEN RAISE EXCEPTION 'SEO correction requires an unbound completed legacy revision plan and active locale policy'; END IF;
    RETURN NEW;
END $$;


--
-- Name: guard_seo_plan_attempt(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_seo_plan_attempt() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_seo_plan_child(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_seo_plan_child() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_seo_plan_evaluation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_seo_plan_evaluation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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
            IF NOT seo_plan_due(NEW.opportunity_id,NEW.claimed_at,NEW.editorial_revision_id) OR NEW.attempt_count<>OLD.attempt_count+1 OR NEW.failure_count<>OLD.failure_count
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


--
-- Name: guard_seo_plan_input(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_seo_plan_input() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_seo_plan_row(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_seo_plan_row() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: guard_seo_planning_policy(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_seo_planning_policy() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NOT seo_validate_policy(NEW.payload) THEN RAISE EXCEPTION 'invalid bounded SEO policy'; END IF;
    NEW.fingerprint:=encode(sha256(convert_to(NEW.payload::text,'UTF8')),'hex');
    RETURN NEW;
END $$;


--
-- Name: guard_short_timely_article(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_short_timely_article() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF length(NEW.body_markdown) < 500 AND NOT EXISTS (
   SELECT 1 FROM content_article_topics t WHERE t.request_id=NEW.request_id
   AND t.theme IN ('upcoming_events','visitor_news') AND jsonb_array_length(t.local_items)>0
   AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(t.local_items) item
     WHERE NOT (item ? 'timely') OR item->>'source_authority' NOT IN ('government','official_tourism','official_business'))
 ) THEN RAISE EXCEPTION 'Short articles require verified timely topic evidence'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_source_evidence(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_source_evidence() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE candidate jsonb;
BEGIN
    IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Persisted evidence provenance is immutable'; END IF;
    IF NOT EXISTS (SELECT 1 FROM destination_evidence_verifications v JOIN destination_evidence_verification_attempts a
        ON a.verification_id = v.id AND a.ownership_token = v.ownership_token
        WHERE v.id = NEW.verification_id AND v.status = 'running' AND v.ownership_token = NEW.ownership_token
            AND v.executing_at IS NOT NULL AND v.lease_expires_at > clock_timestamp()
            AND a.id = NEW.attempt_id AND a.status = 'running' AND a.executing_at IS NOT NULL) THEN
        RAISE EXCEPTION 'Evidence persistence requires active exact verifier ownership';
    END IF;
    SELECT candidates -> NEW.candidate_index INTO candidate FROM destination_research_discoveries WHERE id = NEW.discovery_id;
    IF candidate IS NULL OR (NEW.representation <> 'invalid_candidate'
        AND NEW.canonical_url IS DISTINCT FROM split_part(candidate ->> 'source_url','#',1)) THEN
        RAISE EXCEPTION 'Evidence source must match its exact immutable candidate';
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: guard_studio_account_review(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_studio_account_review() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE account bigint;
BEGIN
 SELECT account_id INTO account FROM content_studio_account_grants WHERE grant_id=NEW.grant_id;
 IF account IS NOT NULL THEN
  PERFORM 1 FROM content_studio_accounts WHERE id=account AND can_review AND revoked_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'studio account review access is unavailable'; END IF;
 END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_studio_invitation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_studio_invitation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'studio invitation history is retained'; END IF;
 IF (to_jsonb(NEW)-ARRAY['used_at','used_by','revoked_at']) IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['used_at','used_by','revoked_at'])
  OR OLD.used_at IS NOT NULL OR OLD.revoked_at IS NOT NULL
 THEN RAISE EXCEPTION 'studio invitation identity and terminal state are immutable'; END IF;
 IF NEW.used_at IS NOT NULL AND (NEW.used_at>=OLD.expires_at OR OLD.expires_at<=clock_timestamp())
 THEN RAISE EXCEPTION 'expired studio invitation'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_terminal_draft_children(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_terminal_draft_children() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM content_drafts d JOIN content_generation_evaluations e ON e.id=d.evaluation_id
    WHERE d.id=NEW.draft_id AND e.status='running' AND e.lease_expires_at>clock_timestamp())
 THEN RAISE EXCEPTION 'terminal draft content and citations cannot be extended'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_timely_candidate(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_timely_candidate() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE task destination_timely_tasks%ROWTYPE; scope jsonb;
BEGIN
 IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'Timely discovery provenance is immutable'; END IF;
 SELECT * INTO task FROM destination_timely_tasks WHERE id=NEW.observed_task_id FOR SHARE;
 SELECT r.scope INTO scope FROM destination_timely_runs r WHERE r.id=NEW.run_id FOR UPDATE;
 IF task.id IS NULL OR task.run_id <> NEW.run_id OR task.status <> 'running'
 OR task.ownership_token IS DISTINCT FROM NEW.ownership_token OR task.lease_expires_at <= clock_timestamp()
 OR NOT timely_primary_page(NEW.url,scope)
 OR task.execution_started_at IS NULL OR NEW.observed_at < task.execution_started_at OR NEW.observed_at > task.lease_expires_at
 OR (SELECT count(*) FROM destination_timely_candidates WHERE run_id=NEW.run_id) >= 20
 THEN RAISE EXCEPTION 'Unowned, unapproved or over-budget timely candidate'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_timely_check(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_timely_check() RETURNS trigger
    LANGUAGE plpgsql
    AS $_$
DECLARE item jsonb; excerpt text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM destination_timely_tasks t JOIN destination_timely_runs r ON r.id=t.run_id
  WHERE t.id=NEW.task_id AND t.kind='page' AND t.url=NEW.source_url AND r.destination_id=NEW.destination_id
   AND t.status='running' AND t.ownership_token=NEW.ownership_token AND t.lease_expires_at>clock_timestamp()
   AND NEW.source_authority IS NOT DISTINCT FROM r.scope->'hosts'->>substring(NEW.source_url from '^https://([^/]+)'))
 THEN RAISE EXCEPTION 'timely check requires the exact owned source task'; END IF;
 IF NEW.status='verified' AND (NEW.fetched_at>NEW.checked_at OR NEW.fetched_at<NEW.checked_at-interval '36 hours')
 THEN RAISE EXCEPTION 'timely check requires a fresh fetched document'; END IF;
 IF NEW.status<>'verified' AND NEW.items<>'[]' THEN RAISE EXCEPTION 'unavailable sources cannot supply facts'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(NEW.items) LOOP
  IF jsonb_typeof(item) IS DISTINCT FROM 'object' OR coalesce(item->>'kind','') NOT IN ('event','news')
   OR coalesce(item->>'status','') NOT IN ('scheduled','cancelled','postponed')
   OR coalesce(item->>'identity','') !~ '^[0-9a-f]{64}$'
   OR NOT EXISTS(SELECT 1 FROM pg_timezone_names WHERE name=item->>'timezone')
   OR jsonb_typeof(item->'excerpts') IS DISTINCT FROM 'array'
   OR jsonb_array_length(item->'excerpts') NOT BETWEEN 1 AND 8
   OR coalesce(length(item->>'geography_excerpt'),0) NOT BETWEEN 1 AND 700
   OR position(item->>'geography_excerpt' in NEW.page_text)=0
  THEN RAISE EXCEPTION 'timely facts require exact page fragments and valid geographic/calendar metadata'; END IF;
  FOR excerpt IN SELECT jsonb_array_elements_text(item->'excerpts') LOOP
   IF length(excerpt)=0 OR position(excerpt in NEW.page_text)=0 THEN RAISE EXCEPTION 'timely excerpt is not in fetched page'; END IF;
  END LOOP;
  IF item->>'kind'='event' THEN
   IF coalesce(item->>'starts_on','') !~ '^\d{4}-\d{2}-\d{2}$' OR coalesce(item->>'ends_on','') !~ '^\d{4}-\d{2}-\d{2}$'
    OR (item->>'ends_on')::date<(item->>'starts_on')::date OR (item->>'ends_on')::date>(item->>'starts_on')::date+120
   THEN RAISE EXCEPTION 'event requires a valid explicit calendar range'; END IF;
  ELSE
   IF coalesce(item->>'published_on','') !~ '^\d{4}-\d{2}-\d{2}$'
    OR (item->>'published_on')::date NOT BETWEEN (NEW.checked_at AT TIME ZONE (item->>'timezone'))::date-7
     AND (NEW.checked_at AT TIME ZONE (item->>'timezone'))::date
   THEN RAISE EXCEPTION 'news requires a recent explicit publication date'; END IF;
  END IF;
 END LOOP;
 NEW.page_hash:=CASE WHEN NEW.page_text IS NULL THEN NULL ELSE encode(sha256(convert_to(NEW.page_text,'UTF8')),'hex') END;
 RETURN NEW;
END $_$;


--
-- Name: guard_timely_editorial(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_timely_editorial() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE facts jsonb; item jsonb; destination bigint;
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'editorial history cannot be deleted'; END IF;
 IF TG_OP='UPDATE' THEN
  IF (to_jsonb(NEW)-ARRAY['status','attempts','ownership_token','lease_expires_at','execution_started_at','retry_at','reason','section','verification','body_hash','finished_at'])
   IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['status','attempts','ownership_token','lease_expires_at','execution_started_at','retry_at','reason','section','verification','body_hash','finished_at'])
   OR OLD.status IN ('ready','failed') OR NEW.attempts<OLD.attempts OR NEW.attempts>OLD.attempts+1
  THEN RAISE EXCEPTION 'editorial inputs, terminal results and attempt budgets are immutable'; END IF;
 END IF;
 IF TG_OP='INSERT' OR NEW.status='ready' THEN
  IF TG_OP='INSERT' AND (NEW.status<>'pending' OR NEW.attempts<>0) THEN RAISE EXCEPTION 'editorials start pending'; END IF;
  SELECT r.destination_id INTO destination FROM destination_timely_runs r WHERE r.id=NEW.run_id
   AND r.scheduled_date=(NEW.created_at AT TIME ZONE (r.scope->>'timezone'))::date
   AND NOT EXISTS(SELECT 1 FROM destination_timely_tasks t WHERE t.run_id=r.id AND t.status IN ('pending','running'));
  IF destination IS NULL OR NOT EXISTS(SELECT 1 FROM property_snapshots p WHERE p.id=NEW.property_snapshot_id AND p.destination_id=destination)
  THEN RAISE EXCEPTION 'editorial requires completed research for its property destination'; END IF;
  facts:=timely_article_catalogue(NEW.property_snapshot_id,coalesce(NEW.finished_at,NEW.created_at));
  FOR item IN SELECT value FROM jsonb_array_elements(NEW.evidence) LOOP
   IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(facts) f WHERE f=item)
   THEN RAISE EXCEPTION 'editorial evidence must be current verified destination facts'; END IF;
  END LOOP;
 END IF;
 IF NEW.status='ready' THEN
  IF OLD.status<>'running' OR OLD.lease_expires_at<=clock_timestamp() OR OLD.execution_started_at IS NULL
   OR NEW.verification->>'supported' IS DISTINCT FROM 'true'
   OR NEW.verification->>'narrative' IS DISTINCT FROM 'true'
   OR jsonb_typeof(NEW.section->'paragraphs') IS DISTINCT FROM 'array'
   OR jsonb_array_length(NEW.section->'paragraphs') NOT BETWEEN 1 AND 4
  THEN RAISE EXCEPTION 'editorial needs an owned execution and passing factual and narrative verification'; END IF;
  NEW.body_hash:=encode(sha256(convert_to(NEW.section::text,'UTF8')),'hex');
 END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_timely_editorial_budget(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_timely_editorial_budget() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 PERFORM pg_advisory_xact_lock(hashtext('9bnb-timely-editorial-daily-budget'));
 IF TG_OP='INSERT' THEN
  IF (SELECT count(*) FROM destination_timely_editorials WHERE run_id=NEW.run_id)>=2
   OR (SELECT coalesce(sum(attempts),0) FROM destination_timely_editorials WHERE run_id=NEW.run_id)>=2
  THEN RAISE EXCEPTION 'editorial repairs share the original daily attempt budget'; END IF;
 END IF;
 IF NEW.attempts+(SELECT coalesce(sum(attempts),0) FROM destination_timely_editorials WHERE run_id=NEW.run_id AND id<>NEW.id)>2
 THEN RAISE EXCEPTION 'editorial paid attempt budget cannot be exceeded by a policy repair'; END IF;
 IF NEW.status='ready' AND NEW.verification->'unsupported_claims' IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'editorial verification must report no unsupported claims'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_timely_locality_items(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_timely_locality_items() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF EXISTS(SELECT 1 FROM destination_timely_tasks t JOIN destination_timely_runs r ON r.id=t.run_id,
  jsonb_array_elements(NEW.items) item WHERE t.id=NEW.task_id AND NOT timely_locality_matches(item->>'geography_excerpt',r.scope))
 THEN RAISE EXCEPTION 'event geography must explicitly identify the configured city or reviewed metropolitan locality'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_timely_primary_items(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_timely_primary_items() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF jsonb_array_length(NEW.items)>0 AND NOT EXISTS(SELECT 1 FROM destination_timely_tasks t JOIN destination_timely_runs r ON r.id=t.run_id
  WHERE t.id=NEW.task_id AND timely_primary_page(NEW.source_url,r.scope))
 THEN RAISE EXCEPTION 'event facts require an approved primary page under the current source policy'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_timely_run_budget(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_timely_run_budget() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 PERFORM pg_advisory_xact_lock(hashtext('9bnb-timely-research-daily-budget'));
 IF NEW.revision<>(SELECT count(*)+1 FROM destination_timely_runs WHERE destination_id=NEW.destination_id AND scheduled_date=NEW.scheduled_date)
 THEN RAISE EXCEPTION 'daily research revisions must be consecutive and bounded'; END IF;
 RETURN NEW;
END $$;


--
-- Name: guard_timely_task_identity(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_timely_task_identity() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'timely task history cannot be deleted'; END IF;
 IF NEW.run_id<>OLD.run_id OR NEW.kind<>OLD.kind OR NEW.url<>OLD.url OR NEW.created_at<>OLD.created_at
  OR NEW.attempts<OLD.attempts OR NEW.attempts>OLD.attempts+1 OR OLD.status IN ('completed','failed')
 THEN RAISE EXCEPTION 'timely task identity, terminal results and attempt budgets are immutable'; END IF;
 RETURN NEW;
END $$;


--
-- Name: local_guide_catalogue(bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.local_guide_catalogue(snapshot_id bigint, as_of timestamp with time zone) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
 WITH property AS (SELECT * FROM property_snapshots WHERE id=snapshot_id), latest AS (
  SELECT DISTINCT ON (l.identity_key,l.category) l.*
  FROM destination_local_evidence l JOIN destination_source_evidence s ON s.id=l.source_evidence_id
  JOIN destination_evidence_verifications v ON v.id=s.verification_id
  WHERE l.destination_id=(SELECT destination_id FROM property) AND l.checked_at<=as_of AND v.status='completed'
   AND EXISTS(SELECT 1 FROM destination_research_finalizations f WHERE f.destination_id=l.destination_id AND f.research_run_id=s.research_run_id)
  ORDER BY l.identity_key,l.category,l.checked_at DESC,l.id DESC
 ), measured AS (
  SELECT l.*, CASE WHEN p.latitude IS NOT NULL AND p.longitude IS NOT NULL AND l.latitude IS NOT NULL AND l.longitude IS NOT NULL
   THEN round(ST_Distance(ST_SetSRID(ST_MakePoint(p.longitude,p.latitude),4326)::geography,
        ST_SetSRID(ST_MakePoint(l.longitude,l.latitude),4326)::geography))::integer ELSE NULL END distance_meters
  FROM latest l CROSS JOIN property p
  WHERE l.checked_at>=as_of-interval '7 days' AND l.operating_status IN ('listed','operating','not_applicable')
   AND NOT EXISTS(SELECT 1 FROM destination_local_evidence closed WHERE closed.destination_id=l.destination_id
    AND closed.identity_key=l.identity_key AND closed.operating_status IN ('closed','permanently_closed') AND closed.checked_at>=l.checked_at)
   AND NOT EXISTS(SELECT 1 FROM destination_source_evidence newer JOIN destination_evidence_verifications nv ON nv.id=newer.verification_id
    WHERE newer.destination_id=l.destination_id AND newer.canonical_url=l.source_url AND newer.verified_at>l.checked_at
     AND newer.id>l.source_evidence_id AND nv.status='completed' AND newer.fetch_status IN ('unavailable','unsupported','invalid'))
 ), ranked AS (
  SELECT *, row_number() OVER (PARTITION BY CASE WHEN category IN ('medical','grocery','pharmacy') THEN 'essentials'
   WHEN category IN ('attraction','museum','park','landmark','shopping','activity','experience') THEN 'attractions' ELSE category END
   ORDER BY CASE source_authority WHEN 'official_business' THEN 0 WHEN 'government' THEN 1 WHEN 'official_tourism' THEN 1 WHEN 'authoritative_profile' THEN 2 ELSE 3 END,
    distance_meters NULLS LAST,checked_at DESC,id) rank
  FROM measured WHERE (distance_meters IS NULL OR distance_meters<=10000)
 AND NOT (category='activity' AND (name || ' ' || description) ~* '\m(event|evento|fair|feria|festival|concert|concierto|exhibition|exposicion|exposición|celebration|celebracion|celebración|homenaje|expo|performance)\M'
  AND local_guide_has_calendar_date(description || ' ' ||
   (SELECT string_agg(excerpt.value,' ') FROM jsonb_array_elements_text(excerpts) excerpt(value))))
 ), selected AS (
  SELECT * FROM ranked WHERE rank<=CASE WHEN category='restaurant' THEN 4 WHEN category='cafe' THEN 2
   WHEN category IN ('medical','grocery','pharmacy') THEN 3 WHEN category IN ('food','destination') THEN 2 ELSE 6 END
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object('local_evidence_id',id,'destination_id',destination_id,'name',name,'category',category,
  'description',description,'address',address,'operating_status',operating_status,'opening_hours',opening_hours,
  'rating',rating,'rating_count',rating_count,'distance_meters',distance_meters,
  'distance_basis',CASE WHEN distance_meters IS NULL THEN 'wider_city_area' ELSE 'straight_line_geodesic' END,
  'source_url',source_url,'source_authority',source_authority,'checked_at',checked_at,'evidence_hash',evidence_hash)
  ORDER BY category,rank,id),'[]') FROM selected
$$;


--
-- Name: local_guide_catalogue_before_evergreen_filter(bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.local_guide_catalogue_before_evergreen_filter(snapshot_id bigint, as_of timestamp with time zone) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
 WITH property AS (SELECT * FROM property_snapshots WHERE id=snapshot_id), latest AS (
  SELECT DISTINCT ON (l.identity_key,l.category) l.*
  FROM destination_local_evidence l JOIN destination_source_evidence s ON s.id=l.source_evidence_id
  JOIN destination_evidence_verifications v ON v.id=s.verification_id
  WHERE l.destination_id=(SELECT destination_id FROM property) AND l.checked_at<=as_of AND v.status='completed'
   AND EXISTS(SELECT 1 FROM destination_research_finalizations f WHERE f.destination_id=l.destination_id AND f.research_run_id=s.research_run_id)
  ORDER BY l.identity_key,l.category,l.checked_at DESC,l.id DESC
 ), measured AS (
  SELECT l.*, CASE WHEN p.latitude IS NOT NULL AND p.longitude IS NOT NULL AND l.latitude IS NOT NULL AND l.longitude IS NOT NULL
   THEN round(ST_Distance(ST_SetSRID(ST_MakePoint(p.longitude,p.latitude),4326)::geography,
        ST_SetSRID(ST_MakePoint(l.longitude,l.latitude),4326)::geography))::integer ELSE NULL END distance_meters
  FROM latest l CROSS JOIN property p
  WHERE l.checked_at>=as_of-interval '7 days' AND l.operating_status IN ('listed','operating','not_applicable')
   AND NOT EXISTS(SELECT 1 FROM destination_local_evidence closed WHERE closed.destination_id=l.destination_id
    AND closed.identity_key=l.identity_key AND closed.operating_status IN ('closed','permanently_closed') AND closed.checked_at>=l.checked_at)
   AND NOT EXISTS(SELECT 1 FROM destination_source_evidence newer JOIN destination_evidence_verifications nv ON nv.id=newer.verification_id
    WHERE newer.destination_id=l.destination_id AND newer.canonical_url=l.source_url AND newer.verified_at>l.checked_at
     AND newer.id>l.source_evidence_id AND nv.status='completed' AND newer.fetch_status IN ('unavailable','unsupported','invalid'))
 ), ranked AS (
  SELECT *, row_number() OVER (PARTITION BY CASE WHEN category IN ('medical','grocery','pharmacy') THEN 'essentials'
   WHEN category IN ('attraction','museum','park','landmark','shopping','activity','experience') THEN 'attractions' ELSE category END
   ORDER BY CASE source_authority WHEN 'official_business' THEN 0 WHEN 'government' THEN 1 WHEN 'official_tourism' THEN 1 WHEN 'authoritative_profile' THEN 2 ELSE 3 END,
    distance_meters NULLS LAST,checked_at DESC,id) rank
  FROM measured WHERE distance_meters IS NULL OR distance_meters<=10000
 ), selected AS (
  SELECT * FROM ranked WHERE rank<=CASE WHEN category='restaurant' THEN 4 WHEN category='cafe' THEN 2
   WHEN category IN ('medical','grocery','pharmacy') THEN 3 WHEN category IN ('food','destination') THEN 2 ELSE 6 END
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object('local_evidence_id',id,'destination_id',destination_id,'name',name,'category',category,
  'description',description,'address',address,'operating_status',operating_status,'opening_hours',opening_hours,
  'rating',rating,'rating_count',rating_count,'distance_meters',distance_meters,
  'distance_basis',CASE WHEN distance_meters IS NULL THEN 'wider_city_area' ELSE 'straight_line_geodesic' END,
  'source_url',source_url,'source_authority',source_authority,'checked_at',checked_at,'evidence_hash',evidence_hash)
  ORDER BY category,rank,id),'[]') FROM selected
$$;


--
-- Name: local_guide_has_calendar_date(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.local_guide_has_calendar_date(value text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $_$
 SELECT value ~* $date$(\m[0-9]{1,2}[[:space:]]+(de[[:space:]]+)?(enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre|january|february|march|april|may|june|july|august|september|october|november|december)\M|\m(january|february|march|april|may|june|july|august|september|october|november|december)[[:space:]]+[0-9]{1,2}\M|\m20[0-9]{2}[-/][0-9]{1,2}[-/][0-9]{1,2}\M|\m[0-9]{1,2}[-/.][0-9]{1,2}[-/.]20[0-9]{2}\M)$date$
$_$;


--
-- Name: local_guide_input(bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.local_guide_input(snapshot_id bigint, as_of timestamp with time zone) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
 SELECT jsonb_build_object('version','verified-local-evidence-v1','items',local_guide_catalogue(snapshot_id,as_of),
  'status',CASE WHEN EXISTS(SELECT 1 FROM destination_local_evidence_checks c JOIN destination_source_evidence s ON s.id=c.source_evidence_id
   JOIN destination_evidence_verifications v ON v.id=s.verification_id
   WHERE s.destination_id=(SELECT destination_id FROM property_snapshots WHERE id=snapshot_id)
    AND c.status='completed' AND v.status='completed' AND s.fetched_at BETWEEN as_of-interval '7 days' AND as_of
    AND EXISTS(SELECT 1 FROM destination_research_finalizations f WHERE f.research_run_id=s.research_run_id))
  THEN 'completed' ELSE 'unavailable' END)
$$;


--
-- Name: local_guide_scoped_sources(jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.local_guide_scoped_sources(payload jsonb, ids jsonb) RETURNS jsonb
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT coalesce(jsonb_agg(jsonb_build_object('kind','local_evidence','reference',e->'local_evidence_id',
  'value',e-ARRAY['local_evidence_id','destination_id','evidence_hash']) ORDER BY (e->>'local_evidence_id')::bigint),'[]')
 FROM jsonb_array_elements(coalesce(payload->'local_guide'->'items','[]')) e WHERE ids @> jsonb_build_array(e->'local_evidence_id')
$$;


--
-- Name: property_article_catalogue(bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.property_article_catalogue(snapshot_id bigint, as_of timestamp with time zone) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
 SELECT timely_article_catalogue(snapshot_id,as_of)||property_article_evergreen_catalogue(snapshot_id,as_of)
$$;


--
-- Name: property_article_claims(bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.property_article_claims(snapshot_id bigint, as_of timestamp with time zone) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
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


--
-- Name: property_article_entity_keys(jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.property_article_entity_keys(items jsonb, claims jsonb) RETURNS jsonb
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT coalesce(jsonb_agg(key ORDER BY key COLLATE "C"),'[]') FROM (
  SELECT DISTINCT 'place:'||(e->>'identity_key') key FROM jsonb_array_elements(items) e
  UNION
  SELECT 'claim:'||encode(sha256(convert_to(lower(btrim(e->>'statement'))||'|'||coalesce(e->>'event_date',''),'UTF8')),'hex') FROM jsonb_array_elements(claims) e
 ) keys
$$;


--
-- Name: property_article_evergreen_catalogue(bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.property_article_evergreen_catalogue(snapshot_id bigint, as_of timestamp with time zone) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
 WITH property AS (SELECT * FROM property_snapshots WHERE id=snapshot_id), latest AS (
  SELECT DISTINCT ON (l.identity_key,l.category) l.*
  FROM destination_local_evidence l JOIN destination_source_evidence s ON s.id=l.source_evidence_id
  JOIN destination_evidence_verifications v ON v.id=s.verification_id
  WHERE l.destination_id=(SELECT destination_id FROM property) AND l.checked_at<=as_of AND v.status='completed'
   AND EXISTS(SELECT 1 FROM destination_research_finalizations f WHERE f.destination_id=l.destination_id AND f.research_run_id=s.research_run_id)
  ORDER BY l.identity_key,l.category,l.checked_at DESC,l.id DESC
 ), measured AS (
  SELECT l.*, CASE WHEN p.latitude IS NOT NULL AND p.longitude IS NOT NULL AND l.latitude IS NOT NULL AND l.longitude IS NOT NULL
   THEN round(ST_Distance(ST_SetSRID(ST_MakePoint(p.longitude,p.latitude),4326)::geography,
        ST_SetSRID(ST_MakePoint(l.longitude,l.latitude),4326)::geography))::integer ELSE NULL END distance_meters
  FROM latest l CROSS JOIN property p
  WHERE l.checked_at>=as_of-interval '7 days' AND l.operating_status IN ('listed','operating','not_applicable')
   AND NOT EXISTS(SELECT 1 FROM destination_local_evidence closed WHERE closed.destination_id=l.destination_id
    AND closed.identity_key=l.identity_key AND closed.operating_status IN ('closed','permanently_closed') AND closed.checked_at>=l.checked_at)
   AND NOT EXISTS(SELECT 1 FROM destination_source_evidence newer JOIN destination_evidence_verifications nv ON nv.id=newer.verification_id
    WHERE newer.destination_id=l.destination_id AND newer.canonical_url=l.source_url AND newer.verified_at>l.checked_at
     AND newer.id>l.source_evidence_id AND nv.status='completed' AND newer.fetch_status IN ('unavailable','unsupported','invalid'))
 ), ranked AS (
  SELECT *, row_number() OVER (PARTITION BY category
   ORDER BY CASE source_authority WHEN 'official_business' THEN 0 WHEN 'government' THEN 1 WHEN 'official_tourism' THEN 1 WHEN 'authoritative_profile' THEN 2 ELSE 3 END,
    distance_meters NULLS LAST,checked_at DESC,id) rank
  FROM measured WHERE (distance_meters IS NULL OR distance_meters<=10000)
 AND NOT (category='activity' AND (name || ' ' || description) ~* '\m(event|evento|fair|feria|festival|concert|concierto|exhibition|exposicion|exposición|celebration|celebracion|celebración|homenaje|expo|performance)\M'
  AND local_guide_has_calendar_date(description || ' ' ||
   (SELECT string_agg(excerpt.value,' ') FROM jsonb_array_elements_text(excerpts) excerpt(value))))
 ), selected AS (
  SELECT * FROM ranked WHERE rank<=CASE WHEN category='restaurant' THEN 4 WHEN category='cafe' THEN 2
   WHEN category IN ('medical','grocery','pharmacy') THEN 3 WHEN category IN ('food','destination') THEN 2 ELSE 6 END
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object('local_evidence_id',id,'destination_id',destination_id,'name',name,'category',category,
  'description',description,'address',address,'operating_status',operating_status,'opening_hours',opening_hours,
  'rating',rating,'rating_count',rating_count,'distance_meters',distance_meters,
  'distance_basis',CASE WHEN distance_meters IS NULL THEN 'wider_city_area' ELSE 'straight_line_geodesic' END,
  'source_url',source_url,'source_authority',source_authority,'checked_at',checked_at,'evidence_hash',evidence_hash,'identity_key',identity_key)
  ORDER BY category,rank,id),'[]') FROM selected
$$;


--
-- Name: property_article_sources_current(bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.property_article_sources_current(rid bigint, as_of timestamp with time zone) RETURNS boolean
    LANGUAGE sql STABLE
    AS $$
 SELECT coalesce(bool_and(
   NOT EXISTS(SELECT 1 FROM jsonb_array_elements(t.local_items) selected WHERE NOT EXISTS(
     SELECT 1 FROM jsonb_array_elements(property_article_catalogue(t.property_snapshot_id,as_of)) fresh WHERE fresh=selected))
   AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(t.claims) selected WHERE NOT EXISTS(
     SELECT 1 FROM jsonb_array_elements(property_article_claims(t.property_snapshot_id,as_of)) fresh WHERE fresh=selected))
 ),false) FROM content_article_topics t WHERE t.request_id=rid
$$;


--
-- Name: render_grounded_content_body(jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.render_grounded_content_body(response jsonb, payload jsonb) RETURNS text
    LANGUAGE plpgsql IMMUTABLE
    AS $$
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


--
-- Name: require_atomic_content_draft(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_atomic_content_draft() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: require_atomic_content_evaluation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_atomic_content_evaluation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE eid bigint; e content_opportunity_evaluations%ROWTYPE; a content_opportunity_attempts%ROWTYPE;
    m content_opportunity_inputs%ROWTYPE; n integer; failures integer; running integer; opps integer; eligible integer;
BEGIN
    IF TG_TABLE_NAME='content_opportunity_evaluations' THEN eid:=NEW.id;
    ELSIF TG_TABLE_NAME='content_opportunity_evidence' THEN SELECT evaluation_id INTO eid FROM content_opportunities WHERE id=NEW.opportunity_id;
    ELSE eid:=NEW.evaluation_id; END IF;
    SELECT * INTO STRICT e FROM content_opportunity_evaluations WHERE id=eid;
    SELECT count(*),count(*) FILTER (WHERE status IN ('failed','expired')),count(*) FILTER (WHERE status='running') INTO n,failures,running
        FROM content_opportunity_attempts WHERE evaluation_id=eid;
    SELECT * INTO a FROM content_opportunity_attempts WHERE evaluation_id=eid AND attempt_number=e.attempt_count;
    SELECT count(*) INTO opps FROM content_opportunities WHERE evaluation_id=eid;
    IF e.attempt_count<>n OR e.failure_count<>failures OR
        (e.status='running' AND (running<>1 OR a.status<>'running' OR a.ownership_token IS DISTINCT FROM e.ownership_token
            OR a.executing_at IS DISTINCT FROM e.executing_at OR a.claimed_at<>e.claimed_at OR a.lease_expires_at<>e.lease_expires_at))
        OR (e.status<>'running' AND running<>0) THEN RAISE EXCEPTION 'opportunity attempt accounting mismatch'; END IF;
    IF a.executing_at IS NOT NULL AND NOT EXISTS (SELECT 1 FROM content_opportunity_inputs WHERE attempt_id=a.id AND input_token=a.input_token)
    THEN RAISE EXCEPTION 'execution requires immutable input at commit'; END IF;
    IF e.status<>'completed' AND opps<>0 THEN RAISE EXCEPTION 'partial opportunity commit forbidden'; END IF;
    IF e.status='completed' THEN
        SELECT * INTO STRICT m FROM content_opportunity_inputs WHERE attempt_id=a.id;
        eligible:=jsonb_array_length(m.payload->'claims');
        IF a.status<>'completed' OR a.completed_at<>e.completed_at OR e.opportunity_count<>opps OR NOT content_finalization_processable(e.finalization_id)
            OR m.payload IS DISTINCT FROM build_content_opportunity_input(e.id,m.inventory_snapshot_id,m.frozen_at)
        THEN RAISE EXCEPTION 'invalid atomic opportunity completion'; END IF;
        IF eligible=0 THEN
            IF opps<>0 OR e.provider IS NOT NULL OR e.reason_code<>(CASE WHEN m.payload->'finalization'->>'research_scope'='baseline'
                THEN 'baseline_zero_evidence' ELSE 'repeat_only' END) THEN RAISE EXCEPTION 'zero evidence is deterministic no action'; END IF;
        ELSE
            IF NOT EXISTS (SELECT 1 FROM content_inventory_scopes c JOIN content_inventory_snapshots s ON s.id=c.current_snapshot_id
                WHERE c.destination_id=e.destination_id AND s.id=m.inventory_snapshot_id AND s.valid_until>clock_timestamp() AND s.valid_until>e.completed_at)
                OR (opps>0 AND (e.provider IS NULL OR e.reason_code<>'opportunities_identified'))
                OR (opps=0 AND e.reason_code NOT IN ('insufficient_content_value','duplicate_pending_opportunity'))
            THEN RAISE EXCEPTION 'completion requires current inventory and controlled result'; END IF;
        END IF;
        IF EXISTS (SELECT 1 FROM content_opportunities o WHERE o.evaluation_id=eid AND
            (o.attempt_id<>a.id OR o.created_at<>e.completed_at OR jsonb_array_length(o.evidence_claim_ids)<>
                (SELECT count(*) FROM content_opportunity_evidence b WHERE b.opportunity_id=o.id)))
        THEN RAISE EXCEPTION 'opportunity must commit with exact successful attempt and complete evidence'; END IF;
    ELSIF e.status IN ('retry_wait','inventory_wait','exhausted') AND e.attempt_count>0 THEN
        IF a.status NOT IN ('failed','expired','deferred','discarded') OR a.reason_code IS DISTINCT FROM e.reason_code
            OR (e.status='inventory_wait' AND a.status<>'deferred')
            OR (e.status='exhausted' AND a.status NOT IN ('failed','expired'))
            OR (e.status IN ('retry_wait','inventory_wait') AND e.retry_at<a.completed_at+interval '5 minutes')
        THEN RAISE EXCEPTION 'release must match exact terminal attempt'; END IF;
    END IF;
    RETURN NULL;
END $$;


--
-- Name: require_atomic_seo_plan(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_atomic_seo_plan() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: require_complete_content_snapshot(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_complete_content_snapshot() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM content_inventory_snapshots s JOIN content_inventory_scopes c ON c.current_snapshot_id=s.id
        WHERE s.id=NEW.id AND s.status='complete') THEN RAISE EXCEPTION 'inventory batch must seal and advance pointer atomically'; END IF;
    RETURN NULL;
END $$;


--
-- Name: require_planned_generation_request(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_planned_generation_request() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NEW.request_kind='opportunity' AND NOT EXISTS (SELECT 1 FROM content_generation_contexts WHERE request_id=NEW.id) THEN
        RAISE EXCEPTION 'new opportunity generation requires an atomic SEO plan context';
    END IF;
    RETURN NULL;
END $$;


--
-- Name: require_property_article_context(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_property_article_context() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF NEW.request_kind='property_topic' AND NOT EXISTS(SELECT 1 FROM content_article_topics t JOIN content_article_days day ON day.id=t.day_id AND day.request_id=t.request_id WHERE t.request_id=NEW.id)
 THEN RAISE EXCEPTION 'daily article request requires an atomic topic and daily reservation'; END IF;
 RETURN NULL;
END $$;


--
-- Name: require_semantic_draft(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_semantic_draft() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE approved jsonb;
BEGIN
 SELECT c.response INTO approved FROM content_semantic_candidates c JOIN content_semantic_decisions d ON d.candidate_id=c.id
 WHERE c.attempt_id=NEW.attempt_id AND c.purpose='generation' AND d.verdict='passed';
 IF approved IS NULL OR approved->>'title' IS DISTINCT FROM NEW.title OR approved->>'excerpt' IS DISTINCT FROM NEW.excerpt
 THEN RAISE EXCEPTION 'draft requires independent semantic approval for the exact candidate'; END IF;
 RETURN NEW;
END $$;


--
-- Name: require_semantic_review_approval(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_semantic_review_approval() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
 IF NEW.action='approved' AND NOT EXISTS (SELECT 1 FROM content_drafts d JOIN content_semantic_candidates c ON c.attempt_id=d.attempt_id AND c.purpose='generation'
    JOIN content_semantic_decisions s ON s.candidate_id=c.id WHERE d.id=NEW.draft_id AND s.verdict='passed')
 THEN RAISE EXCEPTION 'approval requires a draft generated with semantic grounding'; END IF;
 RETURN NEW;
END $$;


--
-- Name: semantic_canonical_response(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_canonical_response(r jsonb) RETURNS jsonb
    LANGUAGE plpgsql IMMUTABLE
    AS $$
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


--
-- Name: semantic_canonical_response_v2(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_canonical_response_v2(r jsonb) RETURNS jsonb
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT jsonb_build_object('title',r->'title','excerpt',r->'excerpt','sections',coalesce((SELECT jsonb_agg(
   jsonb_build_object('heading',s->'heading','paragraphs',(SELECT jsonb_agg(jsonb_build_object(
     'text',p->'text','property_fact_paths',(SELECT coalesce(jsonb_agg(v ORDER BY v),'[]') FROM (SELECT DISTINCT v FROM jsonb_array_elements(p->'property_fact_paths') v) x),
     'evidence_claim_ids',(SELECT coalesce(jsonb_agg(v ORDER BY v),'[]') FROM (SELECT DISTINCT v FROM jsonb_array_elements(p->'evidence_claim_ids') v) x)) ORDER BY pi)
      FROM jsonb_array_elements(s->'paragraphs') WITH ORDINALITY ps(p,pi))) ORDER BY si)
   FROM jsonb_array_elements(r->'sections') WITH ORDINALITY ss(s,si)),'[]'))
$$;


--
-- Name: semantic_draft_response(bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_draft_response(draft bigint) RETURNS jsonb
    LANGUAGE plpgsql STABLE
    AS $$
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


--
-- Name: semantic_draft_response_v2(bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_draft_response_v2(draft bigint) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
 SELECT jsonb_build_object('title',d.title,'excerpt',d.excerpt,'sections',coalesce((SELECT jsonb_agg(
   jsonb_build_object('heading',s.heading,'paragraphs',(SELECT jsonb_agg(jsonb_build_object('text',p,
    'property_fact_paths',(SELECT coalesce(jsonb_agg(g.property_fact_path ORDER BY g.property_fact_path),'[]') FROM content_draft_groundings g WHERE g.draft_id=d.id AND g.section_position=s.position AND g.paragraph_position=pi-1 AND g.source_kind='property_fact'),
    'evidence_claim_ids',(SELECT coalesce(jsonb_agg(g.evidence_claim_id ORDER BY g.evidence_claim_id),'[]') FROM content_draft_groundings g WHERE g.draft_id=d.id AND g.section_position=s.position AND g.paragraph_position=pi-1 AND g.source_kind='evidence_claim')) ORDER BY pi)
    FROM jsonb_array_elements(s.paragraphs) WITH ORDINALITY ps(p,pi))) ORDER BY s.position)
    FROM content_draft_sections s WHERE s.draft_id=d.id),'[]')) FROM content_drafts d WHERE d.id=draft
$$;


--
-- Name: semantic_normalized_property_facts(bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_normalized_property_facts(snapshot_id bigint) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
    SELECT '[]'::jsonb
$$;


--
-- Name: semantic_scoped_sources(jsonb, jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_scoped_sources(payload jsonb, paths jsonb, claims jsonb) RETURNS jsonb
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT coalesce((SELECT jsonb_agg(source ORDER BY source->>'kind',source->>'reference') FROM (
   SELECT jsonb_build_object('kind','property_fact','reference',f->'path','value',f->'value') ||
     coalesce((SELECT jsonb_build_object('normalized_meaning',n->'normalized_meaning','source_contract',n->'contract')
      FROM jsonb_array_elements(coalesce(payload->'normalized_property_facts','[]')) n WHERE n->'path'=f->'path' AND n->'raw_value'=f->'value'),'{}'::jsonb) source
    FROM jsonb_array_elements(coalesce(payload->'property'->'facts','[]')) f WHERE paths @> jsonb_build_array(f->'path')
   UNION ALL SELECT jsonb_build_object('kind','evidence_claim','reference',c->'evidence_claim_id','value',c->'statement')
    FROM jsonb_array_elements(coalesce(payload->'claims','[]')) c WHERE claims @> jsonb_build_array(c->'evidence_claim_id')
 ) x),'[]')
$$;


--
-- Name: semantic_scoped_units(jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_scoped_units(payload jsonb, response jsonb) RETURNS jsonb
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT semantic_scoped_units_v45(
   CASE WHEN payload->'policy'->>'version'='content-generation-v4.6-developed-editorial'
    THEN jsonb_set(payload,'{policy,version}','"content-generation-v4.5-natural-editorial"'::jsonb)
    ELSE payload END,response)
$$;


--
-- Name: semantic_scoped_units_v2(jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_scoped_units_v2(payload jsonb, response jsonb) RETURNS jsonb
    LANGUAGE plpgsql IMMUTABLE
    AS $$
DECLARE
    units jsonb := '[]';
    s jsonb;
    p jsonb;
    si integer := 0;
    pi integer;
    sp jsonb;
    sc jsonb;
    ap jsonb := '[]';
    ac jsonb := '[]';
BEGIN
    FOR s IN SELECT value FROM jsonb_array_elements(response->'sections') LOOP
        sp := '[]';
        sc := '[]';
        pi := 0;

        FOR p IN SELECT value FROM jsonb_array_elements(s->'paragraphs') LOOP
            units := units || jsonb_build_array(
                jsonb_build_object(
                    'path', format('sections.%s.paragraphs.%s', si, pi),
                    'text', p->'text',
                    'cited_sources', semantic_scoped_sources(
                        payload,
                        p->'property_fact_paths',
                        p->'evidence_claim_ids'
                    )
                )
            );

            sp := sp || (p->'property_fact_paths');
            sc := sc || (p->'evidence_claim_ids');
            pi := pi + 1;
        END LOOP;

        units := units || jsonb_build_array(
            jsonb_build_object(
                'path', format('sections.%s.heading', si),
                'text', s->'heading',
                'cited_sources', semantic_scoped_sources(payload, sp, sc)
            )
        );

        ap := ap || sp;
        ac := ac || sc;
        si := si + 1;
    END LOOP;

    units := units || jsonb_build_array(
        jsonb_build_object(
            'path', 'title',
            'text', response->'title',
            'cited_sources', semantic_scoped_sources(payload, ap, ac)
        ),
        jsonb_build_object(
            'path', 'excerpt',
            'text', response->'excerpt',
            'cited_sources', semantic_scoped_sources(payload, ap, ac)
        )
    );

    RETURN units;
END
$$;


--
-- Name: semantic_scoped_units_v3(jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_scoped_units_v3(payload jsonb, response jsonb) RETURNS jsonb
    LANGUAGE plpgsql IMMUTABLE
    AS $$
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


--
-- Name: semantic_scoped_units_v44(jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_scoped_units_v44(payload jsonb, response jsonb) RETURNS jsonb
    LANGUAGE plpgsql IMMUTABLE
    AS $$
DECLARE
    units jsonb :=
        semantic_scoped_units_v3(payload, response);

    identity_sources jsonb;
    source jsonb;
    ui integer;
BEGIN
    /*
     * Historical V2/V3/V4/V4.1/V4.2/V4.3 requests retain the
     * exact previous semantic scoped-unit result.
     */
    IF coalesce(payload->'policy'->>'version', '') <>
       'content-generation-v4.4-editorial-composition'
    THEN
        RETURN units;
    END IF;

    IF (
        payload
            ->'policy'
            ->'editorial_composition'
            ->>'semantic_scope_version'
    ) IS DISTINCT FROM 'identity-location-v2'
    THEN
        RAISE EXCEPTION
            'V4.4 semantic scope contract mismatch';
    END IF;

    /*
     * These are direct frozen property identity facts only.
     * Missing paths simply contribute no source.
     *
     * No local proximity, destination inference, route,
     * accessibility or travel fact is created here.
     */
    identity_sources := semantic_scoped_sources(
        payload,
        '[
            "title",
            "property_type",
            "city",
            "region",
            "country"
        ]'::jsonb,
        '[]'::jsonb
    );

    /*
     * Add those exact identity sources only to metadata units.
     * Existing body/heading/local-guide scope remains unchanged.
     */
    IF jsonb_array_length(units) > 0 THEN
        FOR ui IN 0..jsonb_array_length(units) - 1 LOOP
            IF (units->ui->>'path') IN ('title', 'excerpt') THEN
                FOR source IN
                    SELECT value
                    FROM jsonb_array_elements(identity_sources)
                LOOP
                    IF NOT (
                        coalesce(
                            units->ui->'cited_sources',
                            '[]'::jsonb
                        )
                        @> jsonb_build_array(source)
                    ) THEN
                        units := jsonb_set(
                            units,
                            ARRAY[
                                ui::text,
                                'cited_sources'
                            ],
                            coalesce(
                                units->ui->'cited_sources',
                                '[]'::jsonb
                            )
                            || jsonb_build_array(source)
                        );
                    END IF;
                END LOOP;
            END IF;
        END LOOP;
    END IF;

    RETURN units;
END
$$;


--
-- Name: semantic_scoped_units_v45(jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.semantic_scoped_units_v45(payload jsonb, response jsonb) RETURNS jsonb
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT semantic_scoped_units_v44(
   CASE WHEN payload->'policy'->>'version'='content-generation-v4.5-natural-editorial'
    THEN jsonb_set(payload,'{policy,version}','"content-generation-v4.4-editorial-composition"'::jsonb)
    ELSE payload END,response)
$$;


--
-- Name: seo_current_target(bigint, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_current_target(oid bigint, sid bigint) RETURNS bigint
    LANGUAGE sql STABLE
    AS $$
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


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: seo_content_plan_inputs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.seo_content_plan_inputs (
    attempt_id bigint NOT NULL,
    evaluation_id bigint NOT NULL,
    input_token uuid NOT NULL,
    policy_id bigint NOT NULL,
    inventory_snapshot_id bigint NOT NULL,
    frozen_at timestamp with time zone NOT NULL,
    payload jsonb NOT NULL,
    input_hash character(64) NOT NULL,
    CONSTRAINT seo_content_plan_inputs_check CHECK (((input_hash)::text = encode(sha256(convert_to((payload)::text, 'UTF8'::name)), 'hex'::text))),
    CONSTRAINT seo_content_plan_inputs_payload_check CHECK (((jsonb_typeof(payload) = 'object'::text) AND (octet_length((payload)::text) <= 262144)))
);


--
-- Name: seo_input_current(public.seo_content_plan_inputs, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_input_current(m public.seo_content_plan_inputs, at_time timestamp with time zone) RETURNS boolean
    LANGUAGE sql STABLE
    AS $$
    SELECT m.policy_id IS NOT DISTINCT FROM (SELECT policy_id FROM seo_content_planning_policy_state WHERE id)
        AND seo_planning_reason((SELECT opportunity_id FROM seo_content_plan_evaluations WHERE id=m.evaluation_id),m.policy_id,m.inventory_snapshot_id,at_time) IS NULL
        AND m.payload IS NOT DISTINCT FROM build_seo_content_plan_input(m.evaluation_id,m.policy_id,m.inventory_snapshot_id)
$$;


--
-- Name: seo_json_keys(jsonb, text[]); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_json_keys(v jsonb, keys text[]) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
    SELECT jsonb_typeof(v)='object' AND v ?& keys AND (v-keys)='{}'::jsonb
$$;


--
-- Name: seo_plan_due(bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_plan_due(oid bigint, at_time timestamp with time zone) RETURNS boolean
    LANGUAGE sql STABLE
    AS $$
    SELECT seo_plan_due(oid,at_time,NULL)
$$;


--
-- Name: seo_plan_due(bigint, timestamp with time zone, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_plan_due(oid bigint, at_time timestamp with time zone, revision_id bigint) RETURNS boolean
    LANGUAGE sql STABLE
    AS $$
    SELECT EXISTS (SELECT 1 FROM content_opportunities o JOIN content_opportunity_evaluations upstream ON upstream.id=o.evaluation_id AND upstream.status='completed'
        JOIN destinations d ON d.id=o.destination_id AND d.status='active'
        JOIN seo_content_planning_policy_state ps ON ps.id
        JOIN seo_content_planning_policies p ON p.id=ps.policy_id AND (p.payload->>'enabled')::boolean
        LEFT JOIN LATERAL (SELECT candidate.* FROM seo_content_plan_evaluations candidate
            WHERE candidate.opportunity_id=o.id AND candidate.editorial_revision_id IS NOT DISTINCT FROM revision_id
            ORDER BY candidate.id DESC LIMIT 1) e ON true
        LEFT JOIN content_inventory_scopes s ON s.destination_id=o.destination_id
        WHERE o.id=oid AND (revision_id IS NULL OR EXISTS (SELECT 1 FROM content_editorial_revisions r JOIN content_drafts draft ON draft.id=r.parent_draft_id WHERE r.id=revision_id AND draft.opportunity_id=o.id))
        AND (e.id IS NULL OR e.status='pending'
            OR (e.status='running' AND e.lease_expires_at<=at_time)
            OR (e.status='retry_wait' AND e.retry_at<=at_time)
            OR (e.status='policy_wait' AND e.retry_at<=at_time AND e.waiting_policy_id IS DISTINCT FROM ps.policy_id)
            OR (e.status IN ('inventory_wait','reconciliation_required') AND e.retry_at<=at_time
                AND (e.waiting_snapshot_id IS DISTINCT FROM s.current_snapshot_id OR e.waiting_policy_id IS DISTINCT FROM ps.policy_id))))
$$;


--
-- Name: seo_plan_fields(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_plan_fields(r jsonb) RETURNS TABLE(path text, kind text, ordinal integer, parent_position integer, node jsonb)
    LANGUAGE plpgsql IMMUTABLE
    AS $$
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


--
-- Name: seo_planning_reason(bigint, bigint, bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_planning_reason(oid bigint, pid bigint, sid bigint, at_time timestamp with time zone) RETURNS text
    LANGUAGE plpgsql STABLE
    AS $$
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


--
-- Name: seo_public_text(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_public_text(v text) RETURNS text
    LANGUAGE sql IMMUTABLE
    AS $_$
    SELECT CASE WHEN v IS NOT NULL AND length(v) BETWEEN 1 AND 500 AND v !~ '[[:cntrl:]]'
        AND v !~* '(://|www\.|[[:alnum:]-]+\.(com|org|net|io|test|example|mx)([/?#[:space:]]|$)|token[ =]|signature[ =]|sk-ant-|```|<[^>]+>|ignore.{0,30}instructions|send.{0,20}secrets|write.{0,20}(article|body)|search.?volume|keyword.?difficulty|\mcpc\M|rank(ing|s)?|traffic|popular|high.volume|low.competition|click.through|projected.visits)'
        THEN btrim(regexp_replace(v,'[[:space:]]+',' ','g')) ELSE NULL END
$_$;


--
-- Name: seo_release_state(text, text, integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_release_state(attempt_status text, reason text, failures integer, maximum integer) RETURNS text
    LANGUAGE sql IMMUTABLE
    AS $$
    SELECT CASE WHEN failures>=maximum THEN 'exhausted'
        WHEN reason='inventory_unavailable' THEN 'inventory_wait'
        WHEN reason IN ('policy_unavailable','locale_policy_unavailable','target_locale_unavailable','content_type_disabled') THEN 'policy_wait'
        WHEN reason IN ('target_unavailable','target_identity_changed','singleton_conflict','slug_collision') THEN 'reconciliation_required'
        ELSE 'retry_wait' END
$$;


--
-- Name: seo_slug_candidate(bigint, bigint, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_slug_candidate(oid bigint, sid bigint, max_length integer) RETURNS text
    LANGUAGE plpgsql STABLE
    AS $$
DECLARE base text; candidate text; suffix text; n integer;
BEGIN
    IF max_length NOT BETWEEN 40 AND 100 THEN RETURN NULL; END IF;
    SELECT COALESCE(NULLIF(btrim(d.city),''),d.name)||CASE
        WHEN lower(btrim(COALESCE(d.region,'')))=lower(btrim(COALESCE(NULLIF(d.city,''),d.name))) THEN ''
        ELSE ' '||COALESCE(d.region,'') END INTO base
        FROM content_opportunities o JOIN destinations d ON d.id=o.destination_id WHERE o.id=oid;
    base:=translate(lower(base),'áàâäãåāéèêëēíìîïīóòôöõōúùûüūñçýÿ','aaaaaaaeeeeeiiiiioooooouuuuuncyy');
    base:=btrim(regexp_replace(base,'[^a-z0-9]+','-','g'),'-');
    IF base IS NULL OR base='' THEN RETURN NULL; END IF;
    FOR n IN 0..15 LOOP
        suffix:=CASE WHEN n=0 THEN '' ELSE '-'||n::text END;
        candidate:=rtrim(left(base,max_length-length(suffix)),'-')||suffix;
        IF NOT EXISTS (SELECT 1 FROM content_inventory_items WHERE snapshot_id=sid
            AND publication_status IN ('published','draft','scheduled')
            AND lower(regexp_replace(rtrim(split_part(split_part(canonical_url,'?',1),'#',1),'/'),'^.*/',''))=candidate)
            AND NOT EXISTS (SELECT 1 FROM seo_content_plans WHERE opportunity_id<>oid AND slug_candidate=candidate)
        THEN RETURN candidate; END IF;
    END LOOP;
    RETURN NULL;
END $$;


--
-- Name: seo_validate_legacy_policy(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_validate_legacy_policy(p jsonb) RETURNS boolean
    LANGUAGE plpgsql IMMUTABLE
    AS $_$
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
END $_$;


--
-- Name: seo_validate_policy(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_validate_policy(p jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
    SELECT CASE WHEN p->>'version'='seo-planning-v2'
        THEN seo_validate_legacy_policy(jsonb_set(p,'{version}','"seo-planning-v1"'::jsonb))
        ELSE seo_validate_legacy_policy(p) END
$$;


--
-- Name: seo_validate_response(jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seo_validate_response(i jsonb, r jsonb) RETURNS boolean
    LANGUAGE plpgsql IMMUTABLE
    AS $_$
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
END $_$;


--
-- Name: set_content_generation_input_hash(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.set_content_generation_input_hash() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.input_hash := encode(sha256(convert_to(NEW.payload::text,'UTF8')),'hex');
    RETURN NEW;
END $$;


--
-- Name: timely_article_catalogue(bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.timely_article_catalogue(snapshot_id bigint, as_of timestamp with time zone) RETURNS jsonb
    LANGUAGE sql STABLE
    AS $$
 SELECT coalesce(jsonb_agg(item ORDER BY checked_at DESC,id),'[]') FROM (
  SELECT l.id,l.checked_at,jsonb_build_object('local_evidence_id',l.id,'destination_id',l.destination_id,
   'name',l.name,'identity_key',timely_event_group(l.destination_id,c.items->l.timely_item_index,as_of),'category',l.category,'description',l.description,'address',l.address,
   'operating_status',l.operating_status,'opening_hours',NULL,'rating',NULL,'rating_count',NULL,'distance_meters',NULL,
   'distance_basis','wider_city_area','source_url',l.source_url,'source_authority',l.source_authority,
   'checked_at',l.checked_at,'evidence_hash',l.evidence_hash,'timely',(c.items->l.timely_item_index)-ARRAY['description','excerpts','geography_excerpt']) item
  FROM destination_local_evidence l JOIN destination_timely_checks c ON c.id=l.timely_check_id
  WHERE l.destination_id=(SELECT destination_id FROM property_snapshots WHERE id=snapshot_id)
   AND c.status='verified' AND EXISTS(SELECT 1 FROM destination_timely_tasks pt JOIN destination_timely_runs pr ON pr.id=pt.run_id WHERE pt.id=c.task_id AND timely_primary_page(c.source_url,pr.scope) AND timely_locality_matches(l.geography_excerpt,pr.scope)) AND c.checked_at<=as_of AND l.checked_at BETWEEN as_of-interval '36 hours' AND as_of
   AND NOT EXISTS(SELECT 1 FROM destination_timely_checks newer WHERE newer.destination_id=c.destination_id
    AND newer.source_url=c.source_url AND newer.id>c.id AND newer.checked_at<=as_of)
   AND NOT EXISTS(SELECT 1 FROM destination_timely_tasks failed JOIN destination_timely_runs fr ON fr.id=failed.run_id
    WHERE fr.destination_id=c.destination_id AND failed.url=c.source_url AND failed.status='failed' AND failed.finished_at BETWEEN c.checked_at AND as_of)
   AND NOT EXISTS(SELECT 1 FROM destination_local_evidence cancelled JOIN destination_timely_checks cc ON cc.id=cancelled.timely_check_id
    WHERE cancelled.destination_id=l.destination_id AND (cancelled.identity_key=l.identity_key OR timely_same_event(cc.items->cancelled.timely_item_index,c.items->l.timely_item_index))
     AND cc.checked_at<=as_of AND cc.items->cancelled.timely_item_index->>'status' IN ('cancelled','postponed'))
   AND (c.items->l.timely_item_index->>'status')='scheduled'
   AND CASE WHEN c.items->l.timely_item_index->>'kind'='event' THEN
     (c.items->l.timely_item_index->>'ends_on')::date >= (as_of AT TIME ZONE (c.items->l.timely_item_index->>'timezone'))::date
     AND (c.items->l.timely_item_index->>'starts_on')::date <= (as_of AT TIME ZONE (c.items->l.timely_item_index->>'timezone'))::date+7
    ELSE (c.items->l.timely_item_index->>'published_on')::date BETWEEN (as_of AT TIME ZONE (c.items->l.timely_item_index->>'timezone'))::date-7
     AND (as_of AT TIME ZONE (c.items->l.timely_item_index->>'timezone'))::date END
  ORDER BY l.checked_at DESC,l.id LIMIT 12
 ) selected
$$;


--
-- Name: timely_event_group(bigint, jsonb, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.timely_event_group(destination bigint, item jsonb, as_of timestamp with time zone) RETURNS text
    LANGUAGE sql STABLE
    AS $$
 SELECT coalesce((SELECT candidate.identity_key FROM destination_local_evidence candidate
  JOIN destination_timely_checks observation ON observation.id=candidate.timely_check_id
  WHERE candidate.destination_id=destination AND observation.status='verified' AND observation.checked_at<=as_of
   AND (candidate.identity_key='timely:'||(item->>'identity') OR timely_same_event(observation.items->candidate.timely_item_index,item))
  ORDER BY candidate.id LIMIT 1),'timely:'||(item->>'identity'))
$$;


--
-- Name: timely_identity_text(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.timely_identity_text(value text) RETURNS text
    LANGUAGE sql IMMUTABLE STRICT
    AS $$
 SELECT trim(regexp_replace(regexp_replace(
  translate(lower(value),'áéíóúüñàèìòùâêîôûäëïöç','aeiouunaeiouaeiouaeioc'),
  '[^a-z0-9]+',' ','g'),'\m(de|del|la|el|los|las|en|con|at|in|the|and|with|a|an)\M\s*','','g'))
$$;


--
-- Name: timely_locality_matches(text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.timely_locality_matches(value text, scope jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
 WITH normalized AS (
  SELECT ' '||trim(regexp_replace(translate(lower(value),'áéíóúüñàèìòùâêîôûäëïöç','aeiouunaeiouaeiouaeioc'),'[^a-z0-9]+',' ','g'))||' ' body,
   coalesce(scope->>'registry_key',lower(scope->>'city')) city
 ) SELECT coalesce(EXISTS(SELECT 1 FROM normalized,
  unnest(CASE city WHEN 'guadalajara' THEN ARRAY['guadalajara','zapopan','tlaquepaque','tlajomulco','tonala']
   WHEN 'el marques' THEN ARRAY['el marques','queretaro'] WHEN 'mexico city' THEN ARRAY['mexico city','ciudad de mexico','cdmx']
   WHEN 'tepatitlan de morelos' THEN ARRAY['tepatitlan','capilla de guadalupe'] ELSE ARRAY[city] END) locality
  WHERE locality<>'' AND position(' '||locality||' ' IN body)>0),false)
$$;


--
-- Name: timely_one_edit_apart(text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.timely_one_edit_apart(a text, b text) RETURNS boolean
    LANGUAGE plpgsql IMMUTABLE STRICT
    AS $$
DECLARE i integer:=1; j integer:=1; edits integer:=0; al integer:=length(a); bl integer:=length(b);
BEGIN
 IF a=b THEN RETURN true; END IF;
 IF abs(al-bl)>1 OR least(al,bl)<8 THEN RETURN false; END IF;
 WHILE i<=al AND j<=bl LOOP
  IF substr(a,i,1)=substr(b,j,1) THEN i:=i+1; j:=j+1;
  ELSE
   edits:=edits+1;
   IF edits>1 THEN RETURN false; END IF;
   IF al>=bl THEN i:=i+1; END IF;
   IF bl>=al THEN j:=j+1; END IF;
  END IF;
 END LOOP;
 RETURN edits+(al-i+1)+(bl-j+1)<=1;
END $$;


--
-- Name: timely_primary_page(text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.timely_primary_page(url text, scope jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $$
 SELECT coalesce(scope->>'verification_policy'='weekly-primary-pages-v2'
  AND url LIKE 'https://%' AND position('#' IN url)=0
  AND (scope->'hosts') ? lower(split_part(split_part(url,'://',2),'/',1))
  AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(coalesce(scope->'primary_paths'->lower(split_part(split_part(url,'://',2),'/',1)),'[]')) pattern
    WHERE regexp_replace(url,'^https://[^/]+','') ~ pattern),false)
$$;


--
-- Name: timely_same_event(jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.timely_same_event(a jsonb, b jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE STRICT
    AS $_$
 WITH tokens AS (
  SELECT ARRAY(SELECT DISTINCT word FROM regexp_split_to_table(timely_identity_text(a->>'name'),'\s+') word
    WHERE length(word)>1 AND word !~ '^\d+$' AND word NOT IN ('event','evento','concert','concierto','live','tour')) an,
   ARRAY(SELECT DISTINCT word FROM regexp_split_to_table(timely_identity_text(b->>'name'),'\s+') word
    WHERE length(word)>1 AND word !~ '^\d+$' AND word NOT IN ('event','evento','concert','concierto','live','tour')) bn
 ), matching AS (SELECT *,cardinality(ARRAY(SELECT unnest(an) INTERSECT SELECT unnest(bn))) hits FROM tokens)
 SELECT coalesce(a->>'kind'='event' AND b->>'kind'='event' AND a->>'starts_on'=b->>'starts_on'
  AND a->>'ends_on'=b->>'ends_on' AND a->>'timezone'=b->>'timezone'
  AND timely_one_edit_apart(timely_identity_text(a->>'venue'),timely_identity_text(b->>'venue'))
  AND (a->>'identity'=b->>'identity' OR (hits>=2 AND hits*3>=least(cardinality(an),cardinality(bn))*2)),false)
 FROM matching
$_$;


--
-- Name: cache; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cache (
    key character varying(255) NOT NULL,
    value text NOT NULL,
    expiration bigint NOT NULL
);


--
-- Name: cache_locks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cache_locks (
    key character varying(255) NOT NULL,
    owner character varying(255) NOT NULL,
    expiration bigint NOT NULL
);


--
-- Name: content_article_days; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_article_days (
    id bigint NOT NULL,
    property_snapshot_id bigint NOT NULL,
    source_system character varying(100) NOT NULL,
    source_property_id character varying(255) NOT NULL,
    scheduled_date date NOT NULL,
    timezone character varying(64) NOT NULL,
    status character varying(24) NOT NULL,
    reason character varying(64) NOT NULL,
    checked_at timestamp with time zone NOT NULL,
    next_check_at timestamp with time zone,
    request_id bigint,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT content_article_days_check CHECK ((((status)::text = 'requested'::text) = (request_id IS NOT NULL))),
    CONSTRAINT content_article_days_check1 CHECK ((((status)::text = 'requested'::text) = (next_check_at IS NULL))),
    CONSTRAINT content_article_days_status_check CHECK (((status)::text = ANY ((ARRAY['waiting_evidence'::character varying, 'waiting_topic'::character varying, 'waiting_generation'::character varying, 'requested'::character varying])::text[])))
);


--
-- Name: content_article_days_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_article_days_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_article_days_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_article_days_id_seq OWNED BY public.content_article_days.id;


--
-- Name: content_article_editorial_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_article_editorial_requests (
    id bigint NOT NULL,
    parent_evaluation_id bigint NOT NULL,
    finalization_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    requested_content_type text DEFAULT 'article'::text NOT NULL,
    requested_action text DEFAULT 'create'::text NOT NULL,
    reason_code text DEFAULT 'editorial_article_review'::text NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT content_article_editorial_requests_reason_code_check CHECK ((reason_code = 'editorial_article_review'::text)),
    CONSTRAINT content_article_editorial_requests_requested_action_check CHECK ((requested_action = 'create'::text)),
    CONSTRAINT content_article_editorial_requests_requested_content_type_check CHECK ((requested_content_type = 'article'::text))
);


--
-- Name: content_article_editorial_requests_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.content_article_editorial_requests ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.content_article_editorial_requests_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: content_article_option_advice; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_article_option_advice (
    id bigint NOT NULL,
    day_id bigint NOT NULL,
    fingerprint character(64) NOT NULL,
    status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    attempts smallint DEFAULT 0 NOT NULL,
    ownership_token uuid,
    lease_expires_at timestamp with time zone,
    execution_started_at timestamp with time zone,
    retry_at timestamp with time zone,
    reason character varying(64),
    model_name character varying(100) NOT NULL,
    advice jsonb,
    created_at timestamp with time zone NOT NULL,
    finished_at timestamp with time zone,
    CONSTRAINT content_article_option_advice_advice_check CHECK (((advice IS NULL) OR (jsonb_typeof(advice) = 'object'::text))),
    CONSTRAINT content_article_option_advice_attempts_check CHECK (((attempts >= 0) AND (attempts <= 2))),
    CONSTRAINT content_article_option_advice_check CHECK ((((status)::text = 'running'::text) = ((ownership_token IS NOT NULL) AND (lease_expires_at IS NOT NULL)))),
    CONSTRAINT content_article_option_advice_check1 CHECK ((((status)::text = 'ready'::text) = (advice IS NOT NULL))),
    CONSTRAINT content_article_option_advice_fingerprint_check CHECK ((fingerprint ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT content_article_option_advice_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'ready'::character varying, 'failed'::character varying])::text[])))
);


--
-- Name: content_article_option_advice_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_article_option_advice_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_article_option_advice_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_article_option_advice_id_seq OWNED BY public.content_article_option_advice.id;


--
-- Name: content_article_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_article_options (
    id bigint NOT NULL,
    day_id bigint NOT NULL,
    "position" smallint NOT NULL,
    topic_key character(64) NOT NULL,
    theme character varying(40) NOT NULL,
    title_hint text NOT NULL,
    explanation jsonb NOT NULL,
    status character varying(20) DEFAULT 'proposed'::character varying NOT NULL,
    request_id bigint,
    chosen_by uuid,
    chosen_at timestamp with time zone,
    created_at timestamp with time zone NOT NULL,
    updated_at timestamp with time zone NOT NULL,
    CONSTRAINT content_article_options_check CHECK ((((status)::text = 'chosen'::text) = ((request_id IS NOT NULL) AND (chosen_by IS NOT NULL) AND (chosen_at IS NOT NULL)))),
    CONSTRAINT content_article_options_explanation_check CHECK ((jsonb_typeof(explanation) = 'object'::text)),
    CONSTRAINT content_article_options_position_check CHECK ((("position" >= 1) AND ("position" <= 4))),
    CONSTRAINT content_article_options_status_check CHECK (((status)::text = ANY ((ARRAY['proposed'::character varying, 'unavailable'::character varying, 'chosen'::character varying, 'not_chosen'::character varying])::text[]))),
    CONSTRAINT content_article_options_title_hint_check CHECK (((length(title_hint) >= 3) AND (length(title_hint) <= 300))),
    CONSTRAINT content_article_options_topic_key_check CHECK ((topic_key ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: content_article_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_article_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_article_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_article_options_id_seq OWNED BY public.content_article_options.id;


--
-- Name: content_article_reviews; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_article_reviews (
    id bigint NOT NULL,
    draft_id bigint NOT NULL,
    grant_id uuid NOT NULL,
    action character varying(20) NOT NULL,
    notes text DEFAULT ''::text NOT NULL,
    idempotency_key uuid NOT NULL,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT content_article_reviews_action_check CHECK (((action)::text = ANY ((ARRAY['approved'::character varying, 'changes_requested'::character varying])::text[]))),
    CONSTRAINT content_article_reviews_notes_check CHECK ((length(notes) <= 2000))
);


--
-- Name: content_article_reviews_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_article_reviews_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_article_reviews_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_article_reviews_id_seq OWNED BY public.content_article_reviews.id;


--
-- Name: content_article_topics; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_article_topics (
    request_id bigint NOT NULL,
    day_id bigint NOT NULL,
    property_snapshot_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    source_system character varying(100) NOT NULL,
    source_property_id character varying(255) NOT NULL,
    topic_key character(64) NOT NULL,
    theme character varying(40) NOT NULL,
    brief jsonb NOT NULL,
    local_items jsonb NOT NULL,
    claims jsonb NOT NULL,
    entity_keys jsonb NOT NULL,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT content_article_topics_brief_check CHECK ((jsonb_typeof(brief) = 'object'::text)),
    CONSTRAINT content_article_topics_check CHECK (((jsonb_array_length(local_items) + jsonb_array_length(claims)) > 0)),
    CONSTRAINT content_article_topics_claims_check CHECK (((jsonb_typeof(claims) = 'array'::text) AND ((jsonb_array_length(claims) >= 0) AND (jsonb_array_length(claims) <= 12)))),
    CONSTRAINT content_article_topics_entity_keys_check CHECK ((jsonb_typeof(entity_keys) = 'array'::text)),
    CONSTRAINT content_article_topics_local_items_check CHECK (((jsonb_typeof(local_items) = 'array'::text) AND ((jsonb_array_length(local_items) >= 0) AND (jsonb_array_length(local_items) <= 12))))
);


--
-- Name: content_draft_groundings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_draft_groundings (
    id bigint NOT NULL,
    draft_id bigint NOT NULL,
    section_position integer NOT NULL,
    paragraph_position integer NOT NULL,
    source_kind character varying(20) NOT NULL,
    evidence_claim_id bigint,
    property_fact_path character varying(100),
    CONSTRAINT content_draft_groundings_check CHECK ((((source_kind)::text = 'evidence_claim'::text) = (evidence_claim_id IS NOT NULL))),
    CONSTRAINT content_draft_groundings_check1 CHECK ((((source_kind)::text = 'property_fact'::text) = (property_fact_path IS NOT NULL))),
    CONSTRAINT content_draft_groundings_paragraph_position_check CHECK (((paragraph_position >= 0) AND (paragraph_position <= 3))),
    CONSTRAINT content_draft_groundings_source_kind_check CHECK (((source_kind)::text = ANY ((ARRAY['evidence_claim'::character varying, 'property_fact'::character varying])::text[])))
);


--
-- Name: content_draft_groundings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_draft_groundings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_draft_groundings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_draft_groundings_id_seq OWNED BY public.content_draft_groundings.id;


--
-- Name: content_draft_link_intents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_draft_link_intents (
    draft_id bigint NOT NULL,
    "position" integer NOT NULL,
    target_kind character varying(24) NOT NULL,
    property_snapshot_id bigint,
    inventory_item_id bigint,
    relation_reason character varying(48) NOT NULL,
    CONSTRAINT content_draft_link_intents_check CHECK ((((target_kind)::text = ANY ((ARRAY['origin_property'::character varying, 'related_property'::character varying])::text[])) = (property_snapshot_id IS NOT NULL))),
    CONSTRAINT content_draft_link_intents_check1 CHECK ((((target_kind)::text = 'destination_content'::text) = (inventory_item_id IS NOT NULL))),
    CONSTRAINT content_draft_link_intents_position_check CHECK ((("position" >= 0) AND ("position" <= 15))),
    CONSTRAINT content_draft_link_intents_relation_reason_check CHECK (((relation_reason)::text = ANY ((ARRAY['origin_listing'::character varying, 'same_destination'::character varying, 'same_property_type'::character varying, 'destination_relevance'::character varying])::text[]))),
    CONSTRAINT content_draft_link_intents_target_kind_check CHECK (((target_kind)::text = ANY ((ARRAY['origin_property'::character varying, 'related_property'::character varying, 'destination_content'::character varying])::text[])))
);


--
-- Name: content_draft_local_groundings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_draft_local_groundings (
    draft_id bigint NOT NULL,
    section_position integer NOT NULL,
    paragraph_position integer NOT NULL,
    local_evidence_id bigint NOT NULL,
    CONSTRAINT content_draft_local_groundings_paragraph_position_check CHECK (((paragraph_position >= 0) AND (paragraph_position <= 3)))
);


--
-- Name: content_draft_review_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_draft_review_events (
    id bigint NOT NULL,
    draft_id bigint NOT NULL,
    property_snapshot_id bigint NOT NULL,
    grant_id uuid NOT NULL,
    action character varying(24) NOT NULL,
    notes text DEFAULT ''::text NOT NULL,
    idempotency_key uuid NOT NULL,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT content_draft_review_events_action_check CHECK (((action)::text = ANY ((ARRAY['reviewed'::character varying, 'approved'::character varying, 'changes_requested'::character varying, 'regenerate'::character varying])::text[]))),
    CONSTRAINT content_draft_review_events_notes_check CHECK ((length(notes) <= 2000))
);


--
-- Name: content_draft_review_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_draft_review_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_draft_review_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_draft_review_events_id_seq OWNED BY public.content_draft_review_events.id;


--
-- Name: content_draft_sections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_draft_sections (
    id bigint NOT NULL,
    draft_id bigint NOT NULL,
    "position" integer NOT NULL,
    heading character varying(160) NOT NULL,
    paragraphs jsonb NOT NULL,
    CONSTRAINT content_draft_sections_heading_check CHECK (((length((heading)::text) >= 2) AND (length((heading)::text) <= 160))),
    CONSTRAINT content_draft_sections_paragraphs_check CHECK (((jsonb_typeof(paragraphs) = 'array'::text) AND ((jsonb_array_length(paragraphs) >= 1) AND (jsonb_array_length(paragraphs) <= 4)))),
    CONSTRAINT content_draft_sections_position_check CHECK ((("position" >= 0) AND ("position" <= 9)))
);


--
-- Name: content_draft_sections_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_draft_sections_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_draft_sections_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_draft_sections_id_seq OWNED BY public.content_draft_sections.id;


--
-- Name: content_drafts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_drafts (
    id bigint NOT NULL,
    request_id bigint NOT NULL,
    evaluation_id bigint NOT NULL,
    attempt_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    property_snapshot_id bigint,
    opportunity_id bigint,
    target_content_id bigint,
    locale character varying(35) NOT NULL,
    action character varying(8) NOT NULL,
    content_type character varying(24) NOT NULL,
    generation_mode character varying(20) NOT NULL,
    title character varying(140) NOT NULL,
    excerpt character varying(320) NOT NULL,
    body_markdown text NOT NULL,
    body_hash character(64) NOT NULL,
    word_count integer NOT NULL,
    max_prior_similarity numeric(5,4) DEFAULT 0 NOT NULL,
    provider character varying(30) NOT NULL,
    model_name character varying(100) NOT NULL,
    review_status character varying(16) DEFAULT 'draft'::character varying NOT NULL,
    publication_status character varying(16) DEFAULT 'not_published'::character varying NOT NULL,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT content_drafts_action_check CHECK (((action)::text = ANY ((ARRAY['create'::character varying, 'update'::character varying])::text[]))),
    CONSTRAINT content_drafts_body_hash_check CHECK ((body_hash ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT content_drafts_body_markdown_check CHECK (((length(body_markdown) >= 200) AND (length(body_markdown) <= 20000))),
    CONSTRAINT content_drafts_content_type_check CHECK (((content_type)::text = ANY ((ARRAY['destination_guide'::character varying, 'destination_page'::character varying, 'article'::character varying, 'faq'::character varying])::text[]))),
    CONSTRAINT content_drafts_excerpt_check CHECK (((length((excerpt)::text) >= 20) AND (length((excerpt)::text) <= 320))),
    CONSTRAINT content_drafts_generation_mode_check CHECK (((generation_mode)::text = ANY ((ARRAY['full_draft'::character varying, 'update_patch'::character varying])::text[]))),
    CONSTRAINT content_drafts_max_prior_similarity_check CHECK (((max_prior_similarity >= (0)::numeric) AND (max_prior_similarity <= (1)::numeric))),
    CONSTRAINT content_drafts_model_name_check CHECK (((model_name)::text ~ '^claude-[a-zA-Z0-9_.-]{1,80}$'::text)),
    CONSTRAINT content_drafts_provider_check CHECK (((provider)::text = 'anthropic'::text)),
    CONSTRAINT content_drafts_publication_status_check CHECK (((publication_status)::text = 'not_published'::text)),
    CONSTRAINT content_drafts_review_status_check CHECK (((review_status)::text = ANY ((ARRAY['draft'::character varying, 'needs_review'::character varying, 'approved'::character varying, 'rejected'::character varying])::text[]))),
    CONSTRAINT content_drafts_title_check CHECK (((length((title)::text) >= 3) AND (length((title)::text) <= 140))),
    CONSTRAINT content_drafts_word_count_check CHECK (((word_count >= 50) AND (word_count <= 4000)))
);


--
-- Name: content_drafts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_drafts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_drafts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_drafts_id_seq OWNED BY public.content_drafts.id;


--
-- Name: content_editorial_revisions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_editorial_revisions (
    id bigint NOT NULL,
    parent_draft_id bigint NOT NULL,
    reason_code text NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    revision_number integer DEFAULT 1 NOT NULL,
    CONSTRAINT content_editorial_revisions_reason_code_check CHECK ((reason_code = ANY (ARRAY['editorial_quality'::text, 'locale_quality'::text, 'seo_quality'::text]))),
    CONSTRAINT content_editorial_revisions_revision_number_check CHECK ((revision_number >= 1))
);


--
-- Name: content_editorial_revisions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.content_editorial_revisions ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.content_editorial_revisions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: content_generation_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_generation_attempts (
    id bigint NOT NULL,
    evaluation_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    attempt_number integer NOT NULL,
    status character varying(16) NOT NULL,
    claimed_at timestamp with time zone NOT NULL,
    lease_expires_at timestamp with time zone NOT NULL,
    executing_at timestamp with time zone,
    input_token uuid,
    completed_at timestamp with time zone,
    reason_code character varying(48),
    CONSTRAINT content_generation_attempts_attempt_number_check CHECK ((attempt_number > 0)),
    CONSTRAINT content_generation_attempts_check CHECK (((lease_expires_at > claimed_at) AND (lease_expires_at <= (claimed_at + '00:10:00'::interval)))),
    CONSTRAINT content_generation_attempts_check1 CHECK ((((status)::text = 'running'::text) = (completed_at IS NULL))),
    CONSTRAINT content_generation_attempts_check2 CHECK (((executing_at IS NULL) = (input_token IS NULL))),
    CONSTRAINT content_generation_attempts_status_check CHECK (((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying, 'failed'::character varying, 'expired'::character varying, 'deferred'::character varying, 'discarded'::character varying])::text[])))
);


--
-- Name: content_generation_attempts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_generation_attempts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_generation_attempts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_generation_attempts_id_seq OWNED BY public.content_generation_attempts.id;


--
-- Name: content_generation_contexts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_generation_contexts (
    request_id bigint NOT NULL,
    seo_plan_id bigint NOT NULL,
    property_snapshot_id bigint,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL
);


--
-- Name: content_generation_evaluations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_generation_evaluations (
    id bigint NOT NULL,
    request_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    ownership_token uuid,
    claimed_at timestamp with time zone,
    lease_expires_at timestamp with time zone,
    executing_at timestamp with time zone,
    attempt_count integer DEFAULT 0 NOT NULL,
    failure_count integer DEFAULT 0 NOT NULL,
    retry_at timestamp with time zone,
    completed_at timestamp with time zone,
    reason_code character varying(48),
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT content_generation_evaluations_attempt_count_check CHECK ((attempt_count >= 0)),
    CONSTRAINT content_generation_evaluations_check CHECK ((((status)::text = 'running'::text) = ((ownership_token IS NOT NULL) AND (claimed_at IS NOT NULL) AND (lease_expires_at IS NOT NULL)))),
    CONSTRAINT content_generation_evaluations_check1 CHECK ((((status)::text = 'retry_wait'::text) = (retry_at IS NOT NULL))),
    CONSTRAINT content_generation_evaluations_check2 CHECK ((((status)::text = ANY ((ARRAY['completed'::character varying, 'stale'::character varying, 'exhausted'::character varying])::text[])) = (completed_at IS NOT NULL))),
    CONSTRAINT content_generation_evaluations_check3 CHECK ((((status)::text = 'exhausted'::text) = (failure_count = 3))),
    CONSTRAINT content_generation_evaluations_check4 CHECK ((((status)::text = 'running'::text) OR (executing_at IS NULL))),
    CONSTRAINT content_generation_evaluations_failure_count_check CHECK (((failure_count >= 0) AND (failure_count <= 3))),
    CONSTRAINT content_generation_evaluations_reason_code_check CHECK (((reason_code)::text = ANY ((ARRAY['draft_created'::character varying, 'feature_disabled'::character varying, 'policy_unavailable'::character varying, 'policy_changed'::character varying, 'source_changed'::character varying, 'seo_plan_changed'::character varying, 'lease_expired'::character varying, 'dispatch_failed'::character varying, 'generator_unavailable'::character varying, 'generator_configuration'::character varying, 'generator_rate_limited'::character varying, 'generator_timeout'::character varying, 'generator_invalid_response'::character varying, 'generator_upstream_unavailable'::character varying, 'generator_response_too_large'::character varying, 'duplicate_draft'::character varying, 'thin_content'::character varying, 'grounding_failed'::character varying, 'worker_failed'::character varying])::text[]))),
    CONSTRAINT content_generation_evaluations_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'retry_wait'::character varying, 'completed'::character varying, 'stale'::character varying, 'exhausted'::character varying])::text[])))
);


--
-- Name: content_generation_evaluations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_generation_evaluations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_generation_evaluations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_generation_evaluations_id_seq OWNED BY public.content_generation_evaluations.id;


--
-- Name: content_generation_inputs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_generation_inputs (
    attempt_id bigint NOT NULL,
    evaluation_id bigint NOT NULL,
    request_id bigint NOT NULL,
    input_token uuid NOT NULL,
    policy_id bigint NOT NULL,
    property_snapshot_id bigint,
    opportunity_id bigint,
    frozen_at timestamp with time zone NOT NULL,
    payload jsonb NOT NULL,
    input_hash character(64) NOT NULL,
    CONSTRAINT content_generation_inputs_input_hash_check CHECK ((input_hash ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT content_generation_inputs_payload_check CHECK (((jsonb_typeof(payload) = 'object'::text) AND (octet_length((payload)::text) <= 262144)))
);


--
-- Name: content_generation_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_generation_policies (
    id bigint NOT NULL,
    fingerprint character(64) NOT NULL,
    version character varying(80) NOT NULL,
    provider character varying(30) NOT NULL,
    model_name character varying(100) NOT NULL,
    create_locale character varying(35),
    policy jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT content_generation_policies_create_locale_check CHECK (((create_locale)::text ~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$'::text)),
    CONSTRAINT content_generation_policies_fingerprint_check CHECK ((fingerprint ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT content_generation_policies_model_name_check CHECK (((model_name)::text ~ '^claude-[a-zA-Z0-9_.-]{1,80}$'::text)),
    CONSTRAINT content_generation_policies_policy_check CHECK (((jsonb_typeof(policy) = 'object'::text) AND (octet_length((policy)::text) <= 65536))),
    CONSTRAINT content_generation_policies_provider_check CHECK (((provider)::text = 'anthropic'::text))
);


--
-- Name: content_generation_policies_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_generation_policies_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_generation_policies_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_generation_policies_id_seq OWNED BY public.content_generation_policies.id;


--
-- Name: content_generation_policy_state; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_generation_policy_state (
    singleton boolean DEFAULT true NOT NULL,
    policy_id bigint NOT NULL,
    activated_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT content_generation_policy_state_singleton_check CHECK (singleton)
);


--
-- Name: content_generation_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_generation_requests (
    id bigint NOT NULL,
    request_kind character varying(16) NOT NULL,
    destination_id bigint NOT NULL,
    property_snapshot_id bigint,
    property_source_system character varying(80),
    property_source_id character varying(200),
    opportunity_id bigint,
    target_content_id bigint,
    locale character varying(35) NOT NULL,
    action character varying(8) NOT NULL,
    content_type character varying(24) NOT NULL,
    generation_mode character varying(20) NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    editorial_revision_id bigint,
    property_review_event_id bigint,
    CONSTRAINT content_generation_requests_action_check CHECK (((action)::text = ANY ((ARRAY['create'::character varying, 'update'::character varying])::text[]))),
    CONSTRAINT content_generation_requests_check CHECK ((((request_kind)::text = ANY ((ARRAY['property'::character varying, 'property_topic'::character varying])::text[])) = (property_snapshot_id IS NOT NULL))),
    CONSTRAINT content_generation_requests_check1 CHECK ((((request_kind)::text = 'property'::text) = ((property_source_system IS NOT NULL) AND (property_source_id IS NOT NULL)))),
    CONSTRAINT content_generation_requests_check2 CHECK ((((request_kind)::text = 'opportunity'::text) = (opportunity_id IS NOT NULL))),
    CONSTRAINT content_generation_requests_check3 CHECK ((((request_kind)::text <> 'property'::text) OR (((content_type)::text = 'article'::text) AND ((action)::text = 'create'::text) AND (target_content_id IS NULL) AND ((generation_mode)::text = 'full_draft'::text)))),
    CONSTRAINT content_generation_requests_check4 CHECK ((((action)::text = 'update'::text) = (target_content_id IS NOT NULL))),
    CONSTRAINT content_generation_requests_check5 CHECK ((((action)::text = 'update'::text) = ((generation_mode)::text = 'update_patch'::text))),
    CONSTRAINT content_generation_requests_content_type_check CHECK (((content_type)::text = ANY ((ARRAY['destination_guide'::character varying, 'destination_page'::character varying, 'article'::character varying, 'faq'::character varying])::text[]))),
    CONSTRAINT content_generation_requests_generation_mode_check CHECK (((generation_mode)::text = ANY ((ARRAY['full_draft'::character varying, 'update_patch'::character varying])::text[]))),
    CONSTRAINT content_generation_requests_locale_check CHECK (((locale)::text ~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$'::text)),
    CONSTRAINT content_generation_requests_request_kind_check CHECK (((request_kind)::text = ANY ((ARRAY['property'::character varying, 'opportunity'::character varying, 'property_topic'::character varying])::text[]))),
    CONSTRAINT property_topic_request_shape CHECK ((((request_kind)::text <> 'property_topic'::text) OR ((property_source_system IS NULL) AND (property_source_id IS NULL) AND (opportunity_id IS NULL) AND (editorial_revision_id IS NULL) AND (property_review_event_id IS NULL) AND ((content_type)::text = 'article'::text) AND ((action)::text = 'create'::text) AND (target_content_id IS NULL) AND ((generation_mode)::text = 'full_draft'::text))))
);


--
-- Name: content_generation_requests_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_generation_requests_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_generation_requests_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_generation_requests_id_seq OWNED BY public.content_generation_requests.id;


--
-- Name: content_inventory_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_inventory_items (
    id bigint NOT NULL,
    snapshot_id bigint NOT NULL,
    external_content_id character varying(200) NOT NULL,
    content_type character varying(24) NOT NULL,
    canonical_url character varying(2048),
    title character varying(300),
    locale character varying(35),
    publication_status character varying(16) NOT NULL,
    source_updated_at timestamp with time zone,
    metadata_fingerprint character(64) NOT NULL,
    CONSTRAINT content_inventory_items_canonical_url_check CHECK (((canonical_url)::text ~ '^https?://[^[:space:]]+$'::text)),
    CONSTRAINT content_inventory_items_content_type_check CHECK (((content_type)::text = ANY ((ARRAY['destination_guide'::character varying, 'destination_page'::character varying, 'article'::character varying, 'faq'::character varying])::text[]))),
    CONSTRAINT content_inventory_items_external_content_id_check CHECK ((length((external_content_id)::text) > 0)),
    CONSTRAINT content_inventory_items_locale_check CHECK (((locale)::text ~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$'::text)),
    CONSTRAINT content_inventory_items_publication_status_check CHECK (((publication_status)::text = ANY ((ARRAY['published'::character varying, 'draft'::character varying, 'scheduled'::character varying, 'archived'::character varying, 'deleted'::character varying])::text[])))
);


--
-- Name: content_inventory_items_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_inventory_items_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_inventory_items_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_inventory_items_id_seq OWNED BY public.content_inventory_items.id;


--
-- Name: content_inventory_scopes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_inventory_scopes (
    id bigint NOT NULL,
    destination_id bigint NOT NULL,
    source_system character varying(80) NOT NULL,
    locale character varying(35),
    current_snapshot_id bigint,
    CONSTRAINT content_inventory_scopes_source_system_check CHECK (((source_system)::text ~ '^[a-z0-9][a-z0-9_.-]{0,79}$'::text)),
    CONSTRAINT inventory_scope_all_locales CHECK ((locale IS NULL))
);


--
-- Name: content_inventory_scopes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_inventory_scopes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_inventory_scopes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_inventory_scopes_id_seq OWNED BY public.content_inventory_scopes.id;


--
-- Name: content_inventory_snapshots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_inventory_snapshots (
    id bigint NOT NULL,
    scope_id bigint NOT NULL,
    source_version character varying(200) NOT NULL,
    status character varying(16) DEFAULT 'building'::character varying NOT NULL,
    synchronized_at timestamp with time zone NOT NULL,
    valid_until timestamp with time zone NOT NULL,
    item_count integer,
    fingerprint character(64),
    CONSTRAINT content_inventory_snapshots_check CHECK (((valid_until > synchronized_at) AND (valid_until <= (synchronized_at + '24:00:00'::interval)))),
    CONSTRAINT content_inventory_snapshots_check1 CHECK ((((status)::text = 'complete'::text) = ((item_count IS NOT NULL) AND (fingerprint IS NOT NULL)))),
    CONSTRAINT content_inventory_snapshots_item_count_check CHECK ((item_count >= 0)),
    CONSTRAINT content_inventory_snapshots_source_version_check CHECK ((length((source_version)::text) > 0)),
    CONSTRAINT content_inventory_snapshots_status_check CHECK (((status)::text = ANY ((ARRAY['building'::character varying, 'complete'::character varying])::text[])))
);


--
-- Name: content_inventory_snapshots_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_inventory_snapshots_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_inventory_snapshots_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_inventory_snapshots_id_seq OWNED BY public.content_inventory_snapshots.id;


--
-- Name: content_local_guide_upgrade_results; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_local_guide_upgrade_results (
    upgrade_id bigint NOT NULL,
    status character varying(24) NOT NULL,
    request_id bigint,
    completed_at timestamp with time zone NOT NULL,
    CONSTRAINT content_local_guide_upgrade_results_check CHECK ((((status)::text = 'requested'::text) = (request_id IS NOT NULL))),
    CONSTRAINT content_local_guide_upgrade_results_status_check CHECK (((status)::text = ANY ((ARRAY['requested'::character varying, 'superseded'::character varying, 'already_enriched'::character varying])::text[])))
);


--
-- Name: content_local_guide_upgrades; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_local_guide_upgrades (
    id bigint NOT NULL,
    property_snapshot_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    parent_draft_id bigint NOT NULL,
    policy_id bigint NOT NULL,
    idempotency_key uuid NOT NULL,
    requested_by character varying(100) NOT NULL,
    requested_at timestamp with time zone NOT NULL,
    fallback_after timestamp with time zone NOT NULL,
    CONSTRAINT content_local_guide_upgrades_check CHECK ((fallback_after = (requested_at + '00:45:00'::interval))),
    CONSTRAINT content_local_guide_upgrades_requested_by_check CHECK (((length(TRIM(BOTH FROM requested_by)) >= 1) AND (length(TRIM(BOTH FROM requested_by)) <= 100)))
);


--
-- Name: content_local_guide_upgrades_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_local_guide_upgrades_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_local_guide_upgrades_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_local_guide_upgrades_id_seq OWNED BY public.content_local_guide_upgrades.id;


--
-- Name: content_local_research_demands; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_local_research_demands (
    property_snapshot_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    requested_at timestamp with time zone NOT NULL,
    fallback_after timestamp with time zone NOT NULL,
    CONSTRAINT content_local_research_demands_check CHECK ((fallback_after = (requested_at + '00:45:00'::interval)))
);


--
-- Name: content_opportunities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_opportunities (
    id bigint NOT NULL,
    evaluation_id bigint NOT NULL,
    finalization_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    attempt_id bigint NOT NULL,
    inventory_snapshot_id bigint NOT NULL,
    locale character varying(35),
    action character varying(8) NOT NULL,
    content_type character varying(24) NOT NULL,
    target_existing_content_id bigint,
    priority character varying(8) NOT NULL,
    reason_code character varying(48) NOT NULL,
    subject_fingerprint character(64) NOT NULL,
    evidence_claim_ids jsonb NOT NULL,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT content_opportunities_action_check CHECK (((action)::text = ANY ((ARRAY['create'::character varying, 'update'::character varying])::text[]))),
    CONSTRAINT content_opportunities_check CHECK ((((action)::text = 'update'::text) = (target_existing_content_id IS NOT NULL))),
    CONSTRAINT content_opportunities_content_type_check CHECK (((content_type)::text = ANY ((ARRAY['destination_guide'::character varying, 'destination_page'::character varying, 'article'::character varying, 'faq'::character varying])::text[]))),
    CONSTRAINT content_opportunities_evidence_claim_ids_check CHECK (((jsonb_typeof(evidence_claim_ids) = 'array'::text) AND ((jsonb_array_length(evidence_claim_ids) >= 1) AND (jsonb_array_length(evidence_claim_ids) <= 100)))),
    CONSTRAINT content_opportunities_priority_check CHECK (((priority)::text = ANY ((ARRAY['low'::character varying, 'medium'::character varying, 'high'::character varying, 'urgent'::character varying])::text[]))),
    CONSTRAINT content_opportunities_reason_code_check CHECK (((reason_code)::text = ANY ((ARRAY['baseline_initial_surface_missing'::character varying, 'baseline_existing_maintenance'::character varying, 'meaningful_existing_surface_update'::character varying, 'meaningful_new_surface'::character varying, 'nonmeaningful_existing_maintenance'::character varying])::text[]))),
    CONSTRAINT content_opportunities_subject_fingerprint_check CHECK ((subject_fingerprint ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: content_opportunities_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_opportunities_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_opportunities_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_opportunities_id_seq OWNED BY public.content_opportunities.id;


--
-- Name: content_opportunity_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_opportunity_attempts (
    id bigint NOT NULL,
    evaluation_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    attempt_number integer NOT NULL,
    status character varying(16) NOT NULL,
    claimed_at timestamp with time zone NOT NULL,
    lease_expires_at timestamp with time zone NOT NULL,
    executing_at timestamp with time zone,
    input_token uuid,
    completed_at timestamp with time zone,
    reason_code character varying(48),
    CONSTRAINT content_opportunity_attempts_attempt_number_check CHECK ((attempt_number > 0)),
    CONSTRAINT content_opportunity_attempts_check CHECK (((lease_expires_at > claimed_at) AND (lease_expires_at <= (claimed_at + '00:05:00'::interval)))),
    CONSTRAINT content_opportunity_attempts_check1 CHECK ((((status)::text = 'running'::text) = (completed_at IS NULL))),
    CONSTRAINT content_opportunity_attempts_check2 CHECK ((((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying])::text[])) = (reason_code IS NULL))),
    CONSTRAINT content_opportunity_attempts_check3 CHECK (((executing_at IS NULL) = (input_token IS NULL))),
    CONSTRAINT content_opportunity_attempts_check4 CHECK (((executing_at IS NULL) OR ((executing_at >= claimed_at) AND (executing_at < lease_expires_at)))),
    CONSTRAINT content_opportunity_attempts_check5 CHECK (((completed_at IS NULL) OR (completed_at >= COALESCE(executing_at, claimed_at)))),
    CONSTRAINT content_opportunity_attempts_reason_code_check CHECK (((reason_code)::text = ANY ((ARRAY['inventory_unavailable'::character varying, 'inventory_changed'::character varying, 'destination_unavailable'::character varying, 'lease_expired'::character varying, 'worker_failed'::character varying, 'dispatch_failed'::character varying, 'classifier_unavailable'::character varying, 'classifier_configuration'::character varying, 'classifier_rate_limited'::character varying, 'classifier_timeout'::character varying, 'classifier_invalid_response'::character varying, 'classifier_upstream_unavailable'::character varying, 'classifier_response_too_large'::character varying])::text[]))),
    CONSTRAINT content_opportunity_attempts_status_check CHECK (((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying, 'failed'::character varying, 'expired'::character varying, 'deferred'::character varying, 'discarded'::character varying])::text[])))
);


--
-- Name: content_opportunity_attempts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_opportunity_attempts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_opportunity_attempts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_opportunity_attempts_id_seq OWNED BY public.content_opportunity_attempts.id;


--
-- Name: content_opportunity_evaluations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_opportunity_evaluations (
    id bigint NOT NULL,
    finalization_id bigint NOT NULL,
    assessment_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    ownership_token uuid,
    claimed_at timestamp with time zone,
    lease_expires_at timestamp with time zone,
    executing_at timestamp with time zone,
    attempt_count integer DEFAULT 0 NOT NULL,
    failure_count integer DEFAULT 0 NOT NULL,
    retry_at timestamp with time zone,
    completed_at timestamp with time zone,
    reason_code character varying(48),
    outcome character varying(24),
    opportunity_count integer,
    policy_version character varying(40),
    provider character varying(30),
    model_name character varying(100),
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    editorial_request_id bigint,
    CONSTRAINT content_opportunity_evaluations_attempt_count_check CHECK ((attempt_count >= 0)),
    CONSTRAINT content_opportunity_evaluations_check CHECK (((((status)::text = 'running'::text) AND (ownership_token IS NOT NULL) AND (claimed_at IS NOT NULL) AND (lease_expires_at IS NOT NULL) AND (lease_expires_at > claimed_at)) OR (((status)::text <> 'running'::text) AND (ownership_token IS NULL) AND (claimed_at IS NULL) AND (lease_expires_at IS NULL) AND (executing_at IS NULL)))),
    CONSTRAINT content_opportunity_evaluations_check1 CHECK ((((status)::text = ANY ((ARRAY['retry_wait'::character varying, 'inventory_wait'::character varying])::text[])) = (retry_at IS NOT NULL))),
    CONSTRAINT content_opportunity_evaluations_check2 CHECK ((((status)::text = ANY ((ARRAY['completed'::character varying, 'exhausted'::character varying])::text[])) = (completed_at IS NOT NULL))),
    CONSTRAINT content_opportunity_evaluations_check3 CHECK ((((status)::text = 'exhausted'::text) = (failure_count = 3))),
    CONSTRAINT content_opportunity_evaluations_check4 CHECK (((((status)::text = 'completed'::text) AND (outcome IS NOT NULL) AND (opportunity_count IS NOT NULL) AND ((policy_version)::text = 'content-opportunity-v1'::text) AND (reason_code IS NOT NULL) AND (policy_version IS NOT NULL) AND (((provider IS NULL) AND (model_name IS NULL)) OR ((provider IS NOT NULL) AND (model_name IS NOT NULL) AND ((provider)::text = 'anthropic'::text) AND ((model_name)::text ~ '^claude-[a-zA-Z0-9_.-]{1,80}$'::text)))) OR (((status)::text <> 'completed'::text) AND (outcome IS NULL) AND (opportunity_count IS NULL) AND (policy_version IS NULL) AND (provider IS NULL) AND (model_name IS NULL)))),
    CONSTRAINT content_opportunity_evaluations_check5 CHECK ((((status)::text <> 'completed'::text) OR (((outcome)::text = 'no_content_action'::text) = (opportunity_count = 0)))),
    CONSTRAINT content_opportunity_evaluations_check6 CHECK (((executing_at IS NULL) OR ((executing_at >= claimed_at) AND (executing_at < lease_expires_at)))),
    CONSTRAINT content_opportunity_evaluations_failure_count_check CHECK (((failure_count >= 0) AND (failure_count <= 3))),
    CONSTRAINT content_opportunity_evaluations_opportunity_count_check CHECK (((opportunity_count >= 0) AND (opportunity_count <= 4))),
    CONSTRAINT content_opportunity_evaluations_outcome_check CHECK (((outcome)::text = ANY ((ARRAY['no_content_action'::character varying, 'opportunities'::character varying])::text[]))),
    CONSTRAINT content_opportunity_evaluations_reason_code_check CHECK (((reason_code)::text = ANY ((ARRAY['baseline_zero_evidence'::character varying, 'repeat_only'::character varying, 'insufficient_content_value'::character varying, 'duplicate_pending_opportunity'::character varying, 'opportunities_identified'::character varying, 'inventory_unavailable'::character varying, 'inventory_changed'::character varying, 'destination_unavailable'::character varying, 'lease_expired'::character varying, 'worker_failed'::character varying, 'dispatch_failed'::character varying, 'classifier_unavailable'::character varying, 'classifier_configuration'::character varying, 'classifier_rate_limited'::character varying, 'classifier_timeout'::character varying, 'classifier_invalid_response'::character varying, 'classifier_upstream_unavailable'::character varying, 'classifier_response_too_large'::character varying])::text[]))),
    CONSTRAINT content_opportunity_evaluations_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'retry_wait'::character varying, 'inventory_wait'::character varying, 'completed'::character varying, 'exhausted'::character varying])::text[])))
);


--
-- Name: content_opportunity_evaluations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_opportunity_evaluations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_opportunity_evaluations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_opportunity_evaluations_id_seq OWNED BY public.content_opportunity_evaluations.id;


--
-- Name: content_opportunity_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_opportunity_evidence (
    opportunity_id bigint NOT NULL,
    assessment_decision_id bigint NOT NULL,
    evidence_claim_id bigint NOT NULL
);


--
-- Name: content_opportunity_inputs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_opportunity_inputs (
    attempt_id bigint NOT NULL,
    evaluation_id bigint NOT NULL,
    input_token uuid NOT NULL,
    inventory_snapshot_id bigint,
    frozen_at timestamp with time zone NOT NULL,
    payload jsonb NOT NULL,
    input_hash character(64) NOT NULL,
    CONSTRAINT content_opportunity_inputs_check CHECK (((input_hash)::text = encode(sha256(convert_to((payload)::text, 'UTF8'::name)), 'hex'::text))),
    CONSTRAINT content_opportunity_inputs_payload_check CHECK (((jsonb_typeof(payload) = 'object'::text) AND (octet_length((payload)::text) <= 262144)))
);


--
-- Name: content_property_draft_contexts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_property_draft_contexts (
    request_id bigint NOT NULL,
    research_finalization_id bigint NOT NULL,
    parent_draft_id bigint,
    facts_hash character(64) NOT NULL,
    seo jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT content_property_draft_contexts_facts_hash_check CHECK ((facts_hash ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT content_property_draft_contexts_seo_check CHECK ((jsonb_typeof(seo) = 'object'::text))
);


--
-- Name: content_property_freshness_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_property_freshness_events (
    id bigint NOT NULL,
    property_snapshot_id bigint NOT NULL,
    freshness_status character varying(24) NOT NULL,
    observed_at timestamp with time zone NOT NULL,
    CONSTRAINT content_property_freshness_events_freshness_status_check CHECK (((freshness_status)::text = ANY ((ARRAY['up_to_date'::character varying, 'updating'::character varying, 'awaiting_content'::character varying, 'overdue'::character varying, 'needs_attention'::character varying])::text[])))
);


--
-- Name: content_property_freshness_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_property_freshness_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_property_freshness_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_property_freshness_events_id_seq OWNED BY public.content_property_freshness_events.id;


--
-- Name: content_retrospective_articles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_retrospective_articles (
    id bigint NOT NULL,
    property_snapshot_id bigint NOT NULL,
    source_system character varying(100) NOT NULL,
    source_property_id character varying(255) NOT NULL,
    edition_date date NOT NULL,
    timezone character varying(64) NOT NULL,
    evidence_as_of timestamp with time zone NOT NULL,
    theme character varying(40) NOT NULL,
    topic_key character(64) NOT NULL,
    entity_keys jsonb NOT NULL,
    evidence jsonb NOT NULL,
    status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    reason character varying(64),
    title text,
    excerpt text,
    sections jsonb,
    word_count integer,
    semantic_decisions jsonb,
    model_name character varying(100) NOT NULL,
    created_at timestamp with time zone NOT NULL,
    finished_at timestamp with time zone,
    attempt smallint DEFAULT 1 NOT NULL,
    CONSTRAINT content_retrospective_articles_attempt_check CHECK (((attempt >= 1) AND (attempt <= 3))),
    CONSTRAINT content_retrospective_articles_check CHECK ((edition_date < ((created_at AT TIME ZONE timezone))::date)),
    CONSTRAINT content_retrospective_articles_check1 CHECK ((((evidence_as_of AT TIME ZONE timezone))::date = edition_date)),
    CONSTRAINT content_retrospective_articles_check2 CHECK ((((status)::text = 'ready'::text) = ((title IS NOT NULL) AND (sections IS NOT NULL) AND (word_count IS NOT NULL) AND (semantic_decisions IS NOT NULL)))),
    CONSTRAINT content_retrospective_articles_entity_keys_check CHECK ((jsonb_typeof(entity_keys) = 'array'::text)),
    CONSTRAINT content_retrospective_articles_evidence_check CHECK (((jsonb_typeof(evidence) = 'array'::text) AND ((jsonb_array_length(evidence) >= 1) AND (jsonb_array_length(evidence) <= 12)))),
    CONSTRAINT content_retrospective_articles_sections_check CHECK (((sections IS NULL) OR (jsonb_typeof(sections) = 'array'::text))),
    CONSTRAINT content_retrospective_articles_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'ready'::character varying, 'failed'::character varying])::text[]))),
    CONSTRAINT content_retrospective_articles_topic_key_check CHECK ((topic_key ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: content_retrospective_articles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_retrospective_articles_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_retrospective_articles_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_retrospective_articles_id_seq OWNED BY public.content_retrospective_articles.id;


--
-- Name: content_semantic_candidates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_semantic_candidates (
    id bigint NOT NULL,
    attempt_id bigint NOT NULL,
    historical_draft_id bigint,
    purpose character varying(16) NOT NULL,
    check_number integer DEFAULT 1 NOT NULL,
    input_hash character(64) NOT NULL,
    response jsonb NOT NULL,
    response_hash character(64) NOT NULL,
    verifier_policy jsonb NOT NULL,
    scoped_units jsonb NOT NULL,
    scoped_input_hash character(64) NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT content_semantic_candidates_check CHECK (((check_number > 0) AND (((purpose)::text = 'historical'::text) OR (check_number = 1)))),
    CONSTRAINT content_semantic_candidates_check1 CHECK ((((purpose)::text = 'historical'::text) = (historical_draft_id IS NOT NULL))),
    CONSTRAINT content_semantic_candidates_purpose_check CHECK (((purpose)::text = ANY ((ARRAY['generation'::character varying, 'historical'::character varying])::text[]))),
    CONSTRAINT content_semantic_candidates_response_check CHECK (((jsonb_typeof(response) = 'object'::text) AND (octet_length((response)::text) <= 131072))),
    CONSTRAINT content_semantic_candidates_scoped_units_check CHECK (((jsonb_typeof(scoped_units) = 'array'::text) AND ((jsonb_array_length(scoped_units) >= 1) AND (jsonb_array_length(scoped_units) <= 52)) AND (octet_length((scoped_units)::text) <= 1048576)))
);


--
-- Name: content_semantic_candidates_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_semantic_candidates_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_semantic_candidates_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_semantic_candidates_id_seq OWNED BY public.content_semantic_candidates.id;


--
-- Name: content_semantic_decisions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_semantic_decisions (
    candidate_id bigint NOT NULL,
    verdict character varying(16) NOT NULL,
    category character varying(40),
    unit_decisions jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT content_semantic_decisions_category_check CHECK (((category IS NULL) OR ((category)::text = ANY ((ARRAY['opaque_enum'::character varying, 'unsupported_suitability'::character varying, 'unsupported_booking'::character varying, 'unsupported_price'::character varying, 'unsupported_location'::character varying, 'unsupported_description'::character varying, 'contradiction'::character varying, 'insufficient_evidence'::character varying, 'semantic_unavailable'::character varying, 'semantic_malformed'::character varying])::text[])))),
    CONSTRAINT content_semantic_decisions_check CHECK ((((verdict)::text = 'passed'::text) = (category IS NULL))),
    CONSTRAINT content_semantic_decisions_unit_decisions_check CHECK (((jsonb_typeof(unit_decisions) = 'array'::text) AND (octet_length((unit_decisions)::text) <= 131072))),
    CONSTRAINT content_semantic_decisions_verdict_check CHECK (((verdict)::text = ANY ((ARRAY['passed'::character varying, 'rejected'::character varying, 'unavailable'::character varying])::text[])))
);


--
-- Name: content_semantic_remediations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_semantic_remediations (
    id bigint NOT NULL,
    draft_id bigint NOT NULL,
    candidate_id bigint NOT NULL,
    verifier_version character varying(64) NOT NULL,
    review_event_id bigint NOT NULL,
    request_id bigint NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL
);


--
-- Name: content_semantic_remediations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_semantic_remediations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_semantic_remediations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_semantic_remediations_id_seq OWNED BY public.content_semantic_remediations.id;


--
-- Name: content_studio_access_grants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_studio_access_grants (
    id uuid NOT NULL,
    reviewer character varying(100) NOT NULL,
    can_review boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    revoked_at timestamp with time zone,
    CONSTRAINT content_studio_access_grants_check CHECK (((expires_at > created_at) AND (expires_at <= (created_at + '7 days'::interval)))),
    CONSTRAINT content_studio_access_grants_reviewer_check CHECK (((length(TRIM(BOTH FROM reviewer)) >= 1) AND (length(TRIM(BOTH FROM reviewer)) <= 100)))
);


--
-- Name: content_studio_account_grants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_studio_account_grants (
    grant_id uuid NOT NULL,
    account_id bigint NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL
);


--
-- Name: content_studio_accounts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_studio_accounts (
    id bigint NOT NULL,
    name character varying(80) NOT NULL,
    email character varying(254) NOT NULL,
    password character varying(255) NOT NULL,
    can_review boolean DEFAULT false NOT NULL,
    revoked_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    updated_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT content_studio_accounts_email_check CHECK (((email)::text = lower((email)::text)))
);


--
-- Name: content_studio_accounts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.content_studio_accounts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: content_studio_accounts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.content_studio_accounts_id_seq OWNED BY public.content_studio_accounts.id;


--
-- Name: content_studio_invitations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_studio_invitations (
    id uuid NOT NULL,
    token_hash character(64) NOT NULL,
    email character varying(254),
    can_review boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    used_at timestamp with time zone,
    used_by bigint,
    revoked_at timestamp with time zone,
    CONSTRAINT content_studio_invitations_check CHECK (((expires_at > created_at) AND (expires_at <= (created_at + '7 days'::interval)))),
    CONSTRAINT content_studio_invitations_check1 CHECK (((used_at IS NULL) = (used_by IS NULL))),
    CONSTRAINT content_studio_invitations_email_check CHECK (((email IS NULL) OR ((email)::text = lower((email)::text))))
);


--
-- Name: destination_evidence_assessment_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_evidence_assessment_attempts (
    id bigint NOT NULL,
    assessment_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    attempt_number integer NOT NULL,
    status character varying(20) NOT NULL,
    claimed_at timestamp with time zone NOT NULL,
    lease_expires_at timestamp with time zone NOT NULL,
    executing_at timestamp with time zone,
    completed_at timestamp with time zone,
    failure_code character varying(64),
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    input_token uuid,
    CONSTRAINT destination_evidence_assessment_attempt_lease CHECK ((lease_expires_at > claimed_at)),
    CONSTRAINT destination_evidence_assessment_attempt_terminal CHECK (((((status)::text = 'running'::text) AND (completed_at IS NULL) AND (failure_code IS NULL)) OR (((status)::text = 'completed'::text) AND (completed_at IS NOT NULL) AND (failure_code IS NULL)) OR (((status)::text = ANY ((ARRAY['failed'::character varying, 'expired'::character varying])::text[])) AND (completed_at IS NOT NULL) AND (failure_code IS NOT NULL) AND ((failure_code)::text ~ '^[a-z0-9_.-]{1,64}$'::text)))),
    CONSTRAINT destination_evidence_assessment_attempts_attempt_number_check CHECK ((attempt_number > 0)),
    CONSTRAINT destination_evidence_assessment_attempts_status_check CHECK (((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying, 'failed'::character varying, 'expired'::character varying])::text[])))
);


--
-- Name: destination_evidence_assessment_attempts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_evidence_assessment_attempts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_evidence_assessment_attempts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_evidence_assessment_attempts_id_seq OWNED BY public.destination_evidence_assessment_attempts.id;


--
-- Name: destination_evidence_assessment_claims; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_evidence_assessment_claims (
    id bigint NOT NULL,
    assessment_id bigint NOT NULL,
    verification_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    evidence_claim_id bigint NOT NULL,
    claim_hash character(64) NOT NULL,
    category character varying(30) NOT NULL,
    classification character varying(30) NOT NULL,
    matched_prior_claim_id bigint,
    supporting_claim_count integer NOT NULL,
    decision_method character varying(30) NOT NULL,
    reason_code character varying(64) NOT NULL,
    attempt_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    assessed_at timestamp with time zone NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT destination_evidence_assessment_cl_supporting_claim_count_check CHECK ((supporting_claim_count > 0)),
    CONSTRAINT destination_evidence_assessment_claim_method CHECK (((((classification)::text = 'exact_repeat'::text) AND ((decision_method)::text = 'exact_hash'::text) AND (matched_prior_claim_id IS NOT NULL)) OR (((classification)::text = 'semantic_repeat'::text) AND ((decision_method)::text = 'model_assisted'::text) AND (matched_prior_claim_id IS NOT NULL)) OR (((classification)::text = 'baseline_fact'::text) AND ((decision_method)::text = 'baseline_policy'::text) AND (matched_prior_claim_id IS NULL)) OR (((classification)::text = ANY ((ARRAY['new_nonmeaningful'::character varying, 'new_meaningful'::character varying])::text[])) AND ((decision_method)::text = 'model_assisted'::text) AND (matched_prior_claim_id IS NULL)))),
    CONSTRAINT destination_evidence_assessment_claims_category_check CHECK (((category)::text = ANY ((ARRAY['opening'::character varying, 'event'::character varying, 'operating_change'::character varying, 'access_update'::character varying, 'destination_update'::character varying, 'destination_fact'::character varying])::text[]))),
    CONSTRAINT destination_evidence_assessment_claims_claim_hash_check CHECK ((claim_hash ~ '^[a-f0-9]{64}$'::text)),
    CONSTRAINT destination_evidence_assessment_claims_classification_check CHECK (((classification)::text = ANY ((ARRAY['exact_repeat'::character varying, 'semantic_repeat'::character varying, 'baseline_fact'::character varying, 'new_nonmeaningful'::character varying, 'new_meaningful'::character varying])::text[]))),
    CONSTRAINT destination_evidence_assessment_claims_decision_method_check CHECK (((decision_method)::text = ANY ((ARRAY['exact_hash'::character varying, 'baseline_policy'::character varying, 'model_assisted'::character varying])::text[]))),
    CONSTRAINT destination_evidence_assessment_claims_reason_code_check CHECK (((reason_code)::text ~ '^[a-z0-9_.-]{1,64}$'::text))
);


--
-- Name: destination_evidence_assessment_claims_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_evidence_assessment_claims_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_evidence_assessment_claims_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_evidence_assessment_claims_id_seq OWNED BY public.destination_evidence_assessment_claims.id;


--
-- Name: destination_evidence_assessment_inputs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_evidence_assessment_inputs (
    attempt_id bigint NOT NULL,
    input_token uuid NOT NULL,
    input_hash character(64) NOT NULL,
    allowed_prior_ids jsonb NOT NULL,
    assessor_version character varying(100) NOT NULL,
    CONSTRAINT destination_evidence_assessment_inputs_allowed_prior_ids_check CHECK (((jsonb_typeof(allowed_prior_ids) = 'object'::text) AND (octet_length((allowed_prior_ids)::text) <= 65536))),
    CONSTRAINT destination_evidence_assessment_inputs_assessor_version_check CHECK (((assessor_version)::text ~ '^[a-zA-Z0-9_.:-]{1,100}$'::text)),
    CONSTRAINT destination_evidence_assessment_inputs_input_hash_check CHECK ((input_hash ~ '^[a-f0-9]{64}$'::text))
);


--
-- Name: destination_evidence_assessments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_evidence_assessments (
    id bigint NOT NULL,
    verification_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    discovery_id bigint NOT NULL,
    research_run_id bigint NOT NULL,
    phase character varying(20) NOT NULL,
    status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    ownership_token uuid,
    claimed_at timestamp with time zone,
    lease_expires_at timestamp with time zone,
    executing_at timestamp with time zone,
    retry_at timestamp with time zone,
    failure_count integer DEFAULT 0 NOT NULL,
    attempt_count integer DEFAULT 0 NOT NULL,
    verified_claim_count integer,
    distinct_claim_count integer,
    exact_repeat_claim_count integer,
    semantic_repeat_claim_count integer,
    baseline_claim_count integer,
    new_nonmeaningful_claim_count integer,
    new_meaningful_claim_count integer,
    usable_evidence_count integer,
    meaningful_change_detected boolean,
    outcome character varying(40),
    evidence_references jsonb,
    assessor_version character varying(100),
    model_provider character varying(50),
    model_name character varying(100),
    completed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT destination_evidence_assessment_counts_nonnegative CHECK ((((verified_claim_count IS NULL) OR (verified_claim_count >= 0)) AND ((distinct_claim_count IS NULL) OR (distinct_claim_count >= 0)) AND ((exact_repeat_claim_count IS NULL) OR (exact_repeat_claim_count >= 0)) AND ((semantic_repeat_claim_count IS NULL) OR (semantic_repeat_claim_count >= 0)) AND ((baseline_claim_count IS NULL) OR (baseline_claim_count >= 0)) AND ((new_nonmeaningful_claim_count IS NULL) OR (new_nonmeaningful_claim_count >= 0)) AND ((new_meaningful_claim_count IS NULL) OR (new_meaningful_claim_count >= 0)) AND ((usable_evidence_count IS NULL) OR (usable_evidence_count >= 0)))),
    CONSTRAINT destination_evidence_assessment_model_pair CHECK ((((model_provider IS NULL) AND (model_name IS NULL)) OR ((model_provider IS NOT NULL) AND (model_name IS NOT NULL) AND ((model_provider)::text ~ '^[a-zA-Z0-9_.-]{1,50}$'::text) AND ((model_name)::text ~ '^[a-zA-Z0-9_.:/-]{1,100}$'::text)))),
    CONSTRAINT destination_evidence_assessment_ownership CHECK (((((status)::text = 'pending'::text) AND (ownership_token IS NULL) AND (claimed_at IS NULL) AND (lease_expires_at IS NULL) AND (executing_at IS NULL) AND (retry_at IS NULL) AND (completed_at IS NULL)) OR (((status)::text = 'running'::text) AND (ownership_token IS NOT NULL) AND (claimed_at IS NOT NULL) AND (lease_expires_at IS NOT NULL) AND (lease_expires_at > claimed_at) AND (retry_at IS NULL) AND (completed_at IS NULL)) OR (((status)::text = 'retry_wait'::text) AND (ownership_token IS NULL) AND (claimed_at IS NULL) AND (lease_expires_at IS NULL) AND (executing_at IS NULL) AND (retry_at IS NOT NULL) AND (completed_at IS NULL)) OR (((status)::text = 'completed'::text) AND (ownership_token IS NULL) AND (claimed_at IS NULL) AND (lease_expires_at IS NULL) AND (executing_at IS NULL) AND (retry_at IS NULL) AND (completed_at IS NOT NULL)) OR (((status)::text = 'exhausted'::text) AND (ownership_token IS NULL) AND (claimed_at IS NULL) AND (lease_expires_at IS NULL) AND (executing_at IS NULL) AND (retry_at IS NULL) AND (completed_at IS NOT NULL) AND (failure_count = 3)))),
    CONSTRAINT destination_evidence_assessment_result_accounting CHECK ((((status)::text <> 'completed'::text) OR ((verified_claim_count >= distinct_claim_count) AND (distinct_claim_count = ((((exact_repeat_claim_count + semantic_repeat_claim_count) + baseline_claim_count) + new_nonmeaningful_claim_count) + new_meaningful_claim_count)) AND (usable_evidence_count = ((baseline_claim_count + new_nonmeaningful_claim_count) + new_meaningful_claim_count)) AND (meaningful_change_detected = (new_meaningful_claim_count > 0)) AND ((((outcome)::text = 'baseline_complete'::text) AND ((phase)::text = 'primary'::text) AND (NOT meaningful_change_detected) AND (exact_repeat_claim_count = 0) AND (semantic_repeat_claim_count = 0) AND (new_nonmeaningful_claim_count = 0) AND (new_meaningful_claim_count = 0) AND (baseline_claim_count = distinct_claim_count)) OR (((outcome)::text = 'meaningful_change'::text) AND meaningful_change_detected AND (new_meaningful_claim_count > 0)) OR (((outcome)::text = 'no_meaningful_change'::text) AND (NOT meaningful_change_detected) AND (usable_evidence_count > 0) AND (baseline_claim_count = 0)) OR (((outcome)::text = 'no_usable_evidence'::text) AND (NOT meaningful_change_detected) AND (usable_evidence_count = 0) AND (baseline_claim_count = 0)))))),
    CONSTRAINT destination_evidence_assessment_result_shape CHECK (((((status)::text = 'completed'::text) AND (verified_claim_count IS NOT NULL) AND (distinct_claim_count IS NOT NULL) AND (exact_repeat_claim_count IS NOT NULL) AND (semantic_repeat_claim_count IS NOT NULL) AND (baseline_claim_count IS NOT NULL) AND (new_nonmeaningful_claim_count IS NOT NULL) AND (new_meaningful_claim_count IS NOT NULL) AND (usable_evidence_count IS NOT NULL) AND (meaningful_change_detected IS NOT NULL) AND (outcome IS NOT NULL) AND (evidence_references IS NOT NULL) AND (jsonb_typeof(evidence_references) = 'array'::text) AND (jsonb_array_length(evidence_references) <= 100) AND (assessor_version IS NOT NULL) AND ((assessor_version)::text ~ '^[a-zA-Z0-9_.:-]{1,100}$'::text)) OR (((status)::text <> 'completed'::text) AND (verified_claim_count IS NULL) AND (distinct_claim_count IS NULL) AND (exact_repeat_claim_count IS NULL) AND (semantic_repeat_claim_count IS NULL) AND (baseline_claim_count IS NULL) AND (new_nonmeaningful_claim_count IS NULL) AND (new_meaningful_claim_count IS NULL) AND (usable_evidence_count IS NULL) AND (meaningful_change_detected IS NULL) AND (outcome IS NULL) AND (evidence_references IS NULL) AND (assessor_version IS NULL) AND (model_provider IS NULL) AND (model_name IS NULL)))),
    CONSTRAINT destination_evidence_assessments_attempt_count_check CHECK ((attempt_count >= 0)),
    CONSTRAINT destination_evidence_assessments_failure_count_check CHECK (((failure_count >= 0) AND (failure_count <= 3))),
    CONSTRAINT destination_evidence_assessments_outcome_check CHECK (((outcome IS NULL) OR ((outcome)::text = ANY ((ARRAY['baseline_complete'::character varying, 'meaningful_change'::character varying, 'no_meaningful_change'::character varying, 'no_usable_evidence'::character varying])::text[])))),
    CONSTRAINT destination_evidence_assessments_phase_check CHECK (((phase)::text = ANY ((ARRAY['primary'::character varying, 'fallback'::character varying])::text[]))),
    CONSTRAINT destination_evidence_assessments_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'retry_wait'::character varying, 'completed'::character varying, 'exhausted'::character varying])::text[])))
);


--
-- Name: destination_evidence_assessments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_evidence_assessments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_evidence_assessments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_evidence_assessments_id_seq OWNED BY public.destination_evidence_assessments.id;


--
-- Name: destination_evidence_claims; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_evidence_claims (
    id bigint NOT NULL,
    source_evidence_id bigint NOT NULL,
    verification_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    statement character varying(240) NOT NULL,
    category character varying(30) NOT NULL,
    claim_hash character(64) NOT NULL,
    support_extract character varying(240) NOT NULL,
    support_reference character varying(80) NOT NULL,
    event_date date,
    verified_at timestamp with time zone NOT NULL,
    verification_status character varying(20) DEFAULT 'verified'::character varying NOT NULL,
    CONSTRAINT destination_evidence_claims_category_check CHECK (((category)::text = ANY ((ARRAY['opening'::character varying, 'event'::character varying, 'operating_change'::character varying, 'access_update'::character varying, 'destination_update'::character varying, 'destination_fact'::character varying])::text[]))),
    CONSTRAINT destination_evidence_claims_check CHECK (((claim_hash)::text = encode(sha256(convert_to((statement)::text, 'UTF8'::name)), 'hex'::text))),
    CONSTRAINT destination_evidence_claims_check1 CHECK (((support_extract)::text = (statement)::text)),
    CONSTRAINT destination_evidence_claims_check2 CHECK (((support_reference)::text = ('sentence:'::text || encode(sha256(convert_to((statement)::text, 'UTF8'::name)), 'hex'::text)))),
    CONSTRAINT destination_evidence_claims_statement_check CHECK (((length((statement)::text) >= 15) AND (length((statement)::text) <= 240))),
    CONSTRAINT destination_evidence_claims_verification_status_check CHECK (((verification_status)::text = 'verified'::text))
);


--
-- Name: destination_evidence_claims_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_evidence_claims_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_evidence_claims_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_evidence_claims_id_seq OWNED BY public.destination_evidence_claims.id;


--
-- Name: destination_evidence_recoveries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_evidence_recoveries (
    id bigint NOT NULL,
    verification_id bigint NOT NULL,
    discovery_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    research_run_id bigint NOT NULL,
    reason_code text NOT NULL,
    requested_by character varying(100) NOT NULL,
    state_before jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT destination_evidence_recoveries_reason_code_check CHECK (public.evidence_failure_recoverable(reason_code)),
    CONSTRAINT destination_evidence_recoveries_requested_by_check CHECK (((requested_by)::text ~ '^[a-zA-Z0-9_.:@-]{1,100}$'::text)),
    CONSTRAINT destination_evidence_recoveries_state_before_check CHECK ((jsonb_typeof(state_before) = 'object'::text))
);


--
-- Name: destination_evidence_recoveries_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.destination_evidence_recoveries ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.destination_evidence_recoveries_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: destination_evidence_verification_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_evidence_verification_attempts (
    id bigint NOT NULL,
    verification_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    claim_number integer NOT NULL,
    status character varying(20) NOT NULL,
    claimed_at timestamp with time zone NOT NULL,
    lease_expires_at timestamp with time zone NOT NULL,
    executing_at timestamp with time zone,
    completed_at timestamp with time zone,
    error_code character varying(64),
    CONSTRAINT destination_evidence_verification_attempts_check CHECK ((lease_expires_at > claimed_at)),
    CONSTRAINT destination_evidence_verification_attempts_check1 CHECK ((((status)::text = 'running'::text) = (completed_at IS NULL))),
    CONSTRAINT destination_evidence_verification_attempts_check2 CHECK (((completed_at IS NULL) OR (completed_at >= claimed_at))),
    CONSTRAINT destination_evidence_verification_attempts_claim_number_check CHECK ((claim_number > 0)),
    CONSTRAINT destination_evidence_verification_attempts_error_code_check CHECK (((error_code)::text ~ '^[a-z_]{1,64}$'::text)),
    CONSTRAINT destination_evidence_verification_attempts_status_check CHECK (((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying, 'failed'::character varying, 'expired'::character varying])::text[])))
);


--
-- Name: destination_evidence_verification_attempts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_evidence_verification_attempts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_evidence_verification_attempts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_evidence_verification_attempts_id_seq OWNED BY public.destination_evidence_verification_attempts.id;


--
-- Name: destination_evidence_verifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_evidence_verifications (
    id bigint NOT NULL,
    discovery_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    research_run_id bigint NOT NULL,
    geography_context jsonb NOT NULL,
    status character varying(24) DEFAULT 'pending'::character varying NOT NULL,
    ownership_token uuid,
    claimed_at timestamp with time zone,
    lease_expires_at timestamp with time zone,
    executing_at timestamp with time zone,
    retry_at timestamp with time zone,
    failure_count integer DEFAULT 0 NOT NULL,
    claim_count integer DEFAULT 0 NOT NULL,
    error_code character varying(64),
    verified_source_count integer,
    rejected_source_count integer,
    verified_claim_count integer,
    completed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT destination_evidence_verifications_check CHECK ((((status)::text <> 'exhausted'::text) OR (failure_count >= 3))),
    CONSTRAINT destination_evidence_verifications_claim_count_check CHECK ((claim_count >= 0)),
    CONSTRAINT destination_evidence_verifications_error_code_check CHECK (((error_code)::text = ANY ((ARRAY['lease_expired'::character varying, 'worker_failed'::character varying, 'dispatch_failed'::character varying, 'provider_unavailable'::character varying, 'provider_configuration'::character varying, 'provider_rate_limited'::character varying, 'provider_request_unavailable'::character varying, 'provider_upstream_unavailable'::character varying, 'provider_unsafe_response'::character varying, 'provider_malformed_response'::character varying, 'provider_missing_provenance'::character varying, 'source_fetch_unavailable'::character varying, 'provider_timeout'::character varying, 'provider_invalid_response'::character varying, 'provider_response_too_large'::character varying])::text[]))),
    CONSTRAINT destination_evidence_verifications_failure_count_check CHECK ((failure_count >= 0)),
    CONSTRAINT destination_evidence_verifications_geography_context_check CHECK ((jsonb_typeof(geography_context) = 'object'::text)),
    CONSTRAINT destination_evidence_verifications_rejected_source_count_check CHECK ((rejected_source_count >= 0)),
    CONSTRAINT destination_evidence_verifications_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'retry_wait'::character varying, 'completed'::character varying, 'exhausted'::character varying])::text[]))),
    CONSTRAINT destination_evidence_verifications_verified_claim_count_check CHECK ((verified_claim_count >= 0)),
    CONSTRAINT destination_evidence_verifications_verified_source_count_check CHECK ((verified_source_count >= 0)),
    CONSTRAINT evidence_verification_completion CHECK (((((status)::text = 'completed'::text) AND (completed_at IS NOT NULL) AND (verified_source_count IS NOT NULL) AND (rejected_source_count IS NOT NULL) AND (verified_claim_count IS NOT NULL)) OR (((status)::text <> 'completed'::text) AND (completed_at IS NULL) AND (verified_source_count IS NULL) AND (rejected_source_count IS NULL) AND (verified_claim_count IS NULL)))),
    CONSTRAINT evidence_verification_ownership CHECK (((((status)::text = 'running'::text) AND (ownership_token IS NOT NULL) AND (claimed_at IS NOT NULL) AND (lease_expires_at > claimed_at) AND (retry_at IS NULL) AND ((executing_at IS NULL) OR (executing_at >= claimed_at))) OR (((status)::text <> 'running'::text) AND (ownership_token IS NULL) AND (claimed_at IS NULL) AND (lease_expires_at IS NULL) AND (executing_at IS NULL)))),
    CONSTRAINT evidence_verification_retry CHECK ((((status)::text = 'retry_wait'::text) = (retry_at IS NOT NULL)))
);


--
-- Name: destination_evidence_verifications_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_evidence_verifications_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_evidence_verifications_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_evidence_verifications_id_seq OWNED BY public.destination_evidence_verifications.id;


--
-- Name: destination_local_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_local_evidence (
    id bigint NOT NULL,
    source_evidence_id bigint,
    destination_id bigint NOT NULL,
    name character varying(180) NOT NULL,
    identity_key character varying(255) NOT NULL,
    category character varying(24) NOT NULL,
    description text NOT NULL,
    address character varying(500),
    operating_status character varying(24) NOT NULL,
    opening_hours character varying(500),
    latitude numeric(10,7),
    longitude numeric(10,7),
    rating numeric(3,2),
    rating_count integer,
    source_url character varying(2048) NOT NULL,
    source_authority character varying(32) NOT NULL,
    checked_at timestamp with time zone NOT NULL,
    geography_excerpt text NOT NULL,
    excerpts jsonb NOT NULL,
    evidence_hash character(64) NOT NULL,
    timely_check_id bigint,
    timely_item_index smallint,
    CONSTRAINT destination_local_evidence_category_check CHECK (((category)::text = ANY ((ARRAY['restaurant'::character varying, 'cafe'::character varying, 'medical'::character varying, 'grocery'::character varying, 'pharmacy'::character varying, 'attraction'::character varying, 'museum'::character varying, 'park'::character varying, 'landmark'::character varying, 'shopping'::character varying, 'activity'::character varying, 'experience'::character varying, 'food'::character varying, 'destination'::character varying])::text[]))),
    CONSTRAINT destination_local_evidence_check CHECK (((latitude IS NULL) = (longitude IS NULL))),
    CONSTRAINT destination_local_evidence_check1 CHECK ((((operating_status)::text <> 'not_applicable'::text) OR ((category)::text = ANY ((ARRAY['food'::character varying, 'destination'::character varying])::text[])))),
    CONSTRAINT destination_local_evidence_description_check CHECK (((length(description) >= 1) AND (length(description) <= 1800))),
    CONSTRAINT destination_local_evidence_excerpts_check CHECK (((jsonb_typeof(excerpts) = 'array'::text) AND ((jsonb_array_length(excerpts) >= 1) AND (jsonb_array_length(excerpts) <= 8)) AND (octet_length((excerpts)::text) <= 16000))),
    CONSTRAINT destination_local_evidence_geography_excerpt_check CHECK (((length(geography_excerpt) >= 1) AND (length(geography_excerpt) <= 700))),
    CONSTRAINT destination_local_evidence_identity_key_check CHECK ((length((identity_key)::text) > 0)),
    CONSTRAINT destination_local_evidence_latitude_check CHECK (((latitude >= ('-90'::integer)::numeric) AND (latitude <= (90)::numeric))),
    CONSTRAINT destination_local_evidence_longitude_check CHECK (((longitude >= ('-180'::integer)::numeric) AND (longitude <= (180)::numeric))),
    CONSTRAINT destination_local_evidence_name_check CHECK ((length((name)::text) > 0)),
    CONSTRAINT destination_local_evidence_operating_status_check CHECK (((operating_status)::text = ANY ((ARRAY['listed'::character varying, 'operating'::character varying, 'closed'::character varying, 'permanently_closed'::character varying, 'unknown'::character varying, 'not_applicable'::character varying])::text[]))),
    CONSTRAINT destination_local_evidence_rating_check CHECK (((rating >= (0)::numeric) AND (rating <= (5)::numeric))),
    CONSTRAINT destination_local_evidence_rating_count_check CHECK (((rating_count >= 0) AND (rating_count <= 100000000))),
    CONSTRAINT destination_local_evidence_source_authority_check CHECK (((source_authority)::text = ANY ((ARRAY['official_business'::character varying, 'official_tourism'::character varying, 'government'::character varying, 'authoritative_profile'::character varying, 'reputable_editorial'::character varying])::text[]))),
    CONSTRAINT local_evidence_origin CHECK ((((source_evidence_id IS NOT NULL) AND (timely_check_id IS NULL) AND (timely_item_index IS NULL)) OR ((source_evidence_id IS NULL) AND (timely_check_id IS NOT NULL) AND ((timely_item_index >= 0) AND (timely_item_index <= 5)))))
);


--
-- Name: destination_local_evidence_checks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_local_evidence_checks (
    source_evidence_id bigint NOT NULL,
    status character varying(16) NOT NULL,
    version character varying(64) NOT NULL,
    extractor_prompt_hash character(64) NOT NULL,
    verifier_prompt_hash character(64) NOT NULL,
    model_name character varying(100) NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT destination_local_evidence_checks_extractor_prompt_hash_check CHECK ((extractor_prompt_hash ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT destination_local_evidence_checks_model_name_check CHECK (((model_name)::text ~ '^claude-[a-zA-Z0-9_.-]{1,80}$'::text)),
    CONSTRAINT destination_local_evidence_checks_status_check CHECK (((status)::text = ANY ((ARRAY['completed'::character varying, 'unavailable'::character varying, 'ineligible'::character varying])::text[]))),
    CONSTRAINT destination_local_evidence_checks_verifier_prompt_hash_check CHECK ((verifier_prompt_hash ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT destination_local_evidence_checks_version_check CHECK (((version)::text = 'verified-local-evidence-v1'::text))
);


--
-- Name: destination_local_evidence_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_local_evidence_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_local_evidence_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_local_evidence_id_seq OWNED BY public.destination_local_evidence.id;


--
-- Name: destination_region_assignments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_region_assignments (
    id bigint NOT NULL,
    destination_id bigint NOT NULL,
    region character varying(120) NOT NULL,
    actor character varying(120) NOT NULL,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT destination_region_assignments_actor_check CHECK (((actor)::text ~ '^operator:[A-Za-z0-9._-]{1,100}$'::text)),
    CONSTRAINT destination_region_assignments_region_check CHECK ((length(btrim((region)::text)) > 0))
);


--
-- Name: destination_region_assignments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_region_assignments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_region_assignments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_region_assignments_id_seq OWNED BY public.destination_region_assignments.id;


--
-- Name: destination_research_discoveries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_research_discoveries (
    id bigint NOT NULL,
    research_run_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    provider character varying(100) NOT NULL,
    phase character varying(10) NOT NULL,
    discovered_at timestamp(0) with time zone NOT NULL,
    candidate_count smallint NOT NULL,
    candidates jsonb NOT NULL,
    provider_metadata jsonb NOT NULL,
    verification_pending boolean DEFAULT true NOT NULL,
    created_at timestamp(0) with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    fallback_execution_id bigint,
    fallback_ownership_token uuid,
    CONSTRAINT destination_discovery_shape CHECK ((((phase)::text = ANY ((ARRAY['primary'::character varying, 'fallback'::character varying])::text[])) AND ((provider)::text ~ '^[a-zA-Z0-9_.-]{1,100}$'::text) AND ((candidate_count >= 0) AND (candidate_count <= 20)) AND (jsonb_typeof(candidates) = 'array'::text) AND (jsonb_array_length(candidates) = candidate_count) AND (octet_length((candidates)::text) <= 131072) AND (jsonb_typeof(provider_metadata) = 'object'::text) AND (octet_length((provider_metadata)::text) <= 4096))),
    CONSTRAINT discovery_fallback_identity CHECK ((((fallback_execution_id IS NULL) AND (fallback_ownership_token IS NULL)) OR (((phase)::text = 'fallback'::text) AND (fallback_execution_id IS NOT NULL) AND (fallback_ownership_token IS NOT NULL))))
);


--
-- Name: destination_research_discoveries_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_research_discoveries_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_research_discoveries_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_research_discoveries_id_seq OWNED BY public.destination_research_discoveries.id;


--
-- Name: destination_research_fallback_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_research_fallback_attempts (
    id bigint NOT NULL,
    fallback_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    attempt_number integer NOT NULL,
    status character varying(20) NOT NULL,
    claimed_at timestamp with time zone NOT NULL,
    lease_expires_at timestamp with time zone NOT NULL,
    executing_at timestamp with time zone,
    completed_at timestamp with time zone,
    failure_code character varying(64),
    CONSTRAINT destination_research_fallback_attempts_attempt_number_check CHECK ((attempt_number > 0)),
    CONSTRAINT destination_research_fallback_attempts_check CHECK ((lease_expires_at > claimed_at)),
    CONSTRAINT destination_research_fallback_attempts_check1 CHECK (((((status)::text = 'running'::text) AND (completed_at IS NULL) AND (failure_code IS NULL)) OR (((status)::text = 'completed'::text) AND (completed_at IS NOT NULL) AND (executing_at IS NOT NULL) AND (failure_code IS NULL)) OR (((status)::text = ANY ((ARRAY['failed'::character varying, 'expired'::character varying])::text[])) AND (completed_at IS NOT NULL) AND (failure_code IS NOT NULL) AND ((failure_code)::text ~ '^[a-z0-9_.-]{1,64}$'::text)))),
    CONSTRAINT destination_research_fallback_attempts_status_check CHECK (((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying, 'failed'::character varying, 'expired'::character varying])::text[])))
);


--
-- Name: destination_research_fallback_attempts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_research_fallback_attempts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_research_fallback_attempts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_research_fallback_attempts_id_seq OWNED BY public.destination_research_fallback_attempts.id;


--
-- Name: destination_research_fallbacks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_research_fallbacks (
    id bigint NOT NULL,
    destination_id bigint NOT NULL,
    research_run_id bigint NOT NULL,
    primary_assessment_id bigint NOT NULL,
    authorized_at timestamp with time zone NOT NULL,
    window_started_at timestamp with time zone NOT NULL,
    window_ended_at timestamp with time zone NOT NULL,
    status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    ownership_token uuid,
    claimed_at timestamp with time zone,
    lease_expires_at timestamp with time zone,
    executing_at timestamp with time zone,
    attempt_count integer DEFAULT 0 NOT NULL,
    failure_count integer DEFAULT 0 NOT NULL,
    retry_at timestamp with time zone,
    completed_at timestamp with time zone,
    CONSTRAINT destination_research_fallbacks_attempt_count_check CHECK ((attempt_count >= 0)),
    CONSTRAINT destination_research_fallbacks_check CHECK ((window_started_at < window_ended_at)),
    CONSTRAINT destination_research_fallbacks_check1 CHECK (((((status)::text = 'running'::text) AND (ownership_token IS NOT NULL) AND (claimed_at IS NOT NULL) AND (lease_expires_at IS NOT NULL) AND (lease_expires_at > claimed_at)) OR (((status)::text <> 'running'::text) AND (ownership_token IS NULL) AND (claimed_at IS NULL) AND (lease_expires_at IS NULL) AND (executing_at IS NULL)))),
    CONSTRAINT destination_research_fallbacks_check2 CHECK ((((status)::text = 'retry_wait'::text) = (retry_at IS NOT NULL))),
    CONSTRAINT destination_research_fallbacks_check3 CHECK ((((status)::text = ANY ((ARRAY['completed'::character varying, 'exhausted'::character varying])::text[])) = (completed_at IS NOT NULL))),
    CONSTRAINT destination_research_fallbacks_check4 CHECK ((((status)::text = 'exhausted'::text) = (failure_count = 3))),
    CONSTRAINT destination_research_fallbacks_check5 CHECK (((claimed_at IS NULL) OR (claimed_at >= authorized_at))),
    CONSTRAINT destination_research_fallbacks_check6 CHECK (((executing_at IS NULL) OR ((executing_at >= claimed_at) AND (executing_at < lease_expires_at)))),
    CONSTRAINT destination_research_fallbacks_check7 CHECK (((completed_at IS NULL) OR (completed_at >= authorized_at))),
    CONSTRAINT destination_research_fallbacks_failure_count_check CHECK (((failure_count >= 0) AND (failure_count <= 3))),
    CONSTRAINT destination_research_fallbacks_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'retry_wait'::character varying, 'completed'::character varying, 'exhausted'::character varying])::text[])))
);


--
-- Name: destination_research_fallbacks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_research_fallbacks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_research_fallbacks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_research_fallbacks_id_seq OWNED BY public.destination_research_fallbacks.id;


--
-- Name: destination_research_finalizations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_research_finalizations (
    id bigint NOT NULL,
    destination_id bigint NOT NULL,
    research_run_id bigint NOT NULL,
    assessment_id bigint NOT NULL,
    verification_id bigint NOT NULL,
    fallback_execution_id bigint,
    status character varying(30) NOT NULL,
    usable_evidence_count integer NOT NULL,
    meaningful_change_detected boolean NOT NULL,
    evidence_references jsonb NOT NULL,
    completed_at timestamp with time zone NOT NULL,
    initial_researched_at timestamp with time zone NOT NULL,
    next_research_at timestamp with time zone NOT NULL,
    last_meaningful_change_at timestamp with time zone,
    CONSTRAINT destination_research_finalizations_check CHECK ((next_research_at = (completed_at + '3 days'::interval))),
    CONSTRAINT destination_research_finalizations_check1 CHECK ((meaningful_change_detected = ((status)::text = 'succeeded_changed'::text))),
    CONSTRAINT destination_research_finalizations_evidence_references_check CHECK ((jsonb_typeof(evidence_references) = 'array'::text)),
    CONSTRAINT destination_research_finalizations_status_check CHECK (((status)::text = ANY ((ARRAY['succeeded_changed'::character varying, 'succeeded_no_change'::character varying])::text[]))),
    CONSTRAINT destination_research_finalizations_usable_evidence_count_check CHECK ((usable_evidence_count >= 0))
);


--
-- Name: destination_research_finalizations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_research_finalizations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_research_finalizations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_research_finalizations_id_seq OWNED BY public.destination_research_finalizations.id;


--
-- Name: destination_research_recoveries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_research_recoveries (
    id bigint NOT NULL,
    state_id bigint NOT NULL,
    research_run_id bigint NOT NULL,
    requested_by character varying(100) NOT NULL,
    reason text NOT NULL,
    state_before jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT destination_research_recoveries_reason_check CHECK (((length(reason) >= 10) AND (length(reason) <= 1000)))
);


--
-- Name: destination_research_recoveries_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.destination_research_recoveries ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.destination_research_recoveries_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: destination_research_runs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_research_runs (
    id bigint NOT NULL,
    destination_id bigint NOT NULL,
    run_token uuid NOT NULL,
    status character varying(30) DEFAULT 'running'::character varying NOT NULL,
    research_mode character varying(20) NOT NULL,
    window_started_at timestamp(0) with time zone,
    window_ended_at timestamp(0) with time zone NOT NULL,
    started_at timestamp(0) with time zone NOT NULL,
    executing_at timestamp(0) with time zone,
    completed_at timestamp(0) with time zone,
    primary_usable_evidence_count integer,
    primary_provider character varying(100),
    fallback_started_at timestamp(0) with time zone,
    fallback_window_started_at timestamp(0) with time zone,
    fallback_window_ended_at timestamp(0) with time zone,
    fallback_provider character varying(100),
    usable_evidence_count integer,
    meaningful_change_detected boolean,
    evidence_references jsonb,
    failure_code character varying(64),
    failure_message character varying(255),
    created_at timestamp(0) with time zone,
    updated_at timestamp(0) with time zone,
    research_scope character varying(20) NOT NULL,
    superseded_by_discovery_id bigint,
    superseded_from_status character varying(30),
    superseded_at timestamp with time zone,
    evidence_recovery_id bigint,
    CONSTRAINT destination_research_run_handoff CHECK ((((status)::text <> 'awaiting_verification'::text) OR ((usable_evidence_count IS NULL) AND (meaningful_change_detected IS NULL) AND (evidence_references IS NULL) AND (failure_code IS NULL) AND (failure_message IS NULL)))),
    CONSTRAINT destination_research_run_mode CHECK (((research_mode)::text = ANY ((ARRAY['initial'::character varying, 'recurring'::character varying, 'retry'::character varying, 'recovery'::character varying])::text[]))),
    CONSTRAINT destination_research_run_result CHECK ((((primary_usable_evidence_count IS NULL) OR (primary_usable_evidence_count >= 0)) AND ((usable_evidence_count IS NULL) OR (usable_evidence_count >= 0)) AND ((meaningful_change_detected IS NOT TRUE) OR ((usable_evidence_count IS NOT NULL) AND (usable_evidence_count > 0))) AND ((((status)::text = 'running'::text) AND (completed_at IS NULL)) OR (((status)::text <> 'running'::text) AND (completed_at IS NOT NULL))) AND (((status)::text <> ALL ((ARRAY['succeeded_changed'::character varying, 'succeeded_no_change'::character varying])::text[])) OR ((usable_evidence_count IS NOT NULL) AND (meaningful_change_detected IS NOT NULL) AND (primary_usable_evidence_count IS NOT NULL))) AND (((status)::text <> 'succeeded_changed'::text) OR ((usable_evidence_count > 0) AND meaningful_change_detected)) AND (((status)::text <> 'succeeded_no_change'::text) OR (NOT meaningful_change_detected)) AND (((status)::text <> ALL ((ARRAY['failed'::character varying, 'deferred'::character varying, 'expired'::character varying])::text[])) OR ((usable_evidence_count IS NULL) AND (meaningful_change_detected IS NULL))) AND (((fallback_started_at IS NULL) AND (fallback_window_started_at IS NULL) AND (fallback_window_ended_at IS NULL)) OR ((fallback_started_at IS NOT NULL) AND (fallback_window_started_at IS NOT NULL) AND (fallback_window_ended_at IS NOT NULL) AND (primary_usable_evidence_count IS NOT NULL) AND (primary_usable_evidence_count = 0) AND (primary_provider IS NOT NULL) AND (fallback_window_started_at < window_started_at) AND (fallback_window_ended_at = window_ended_at))) AND ((completed_at IS NULL) OR (completed_at >= started_at)))),
    CONSTRAINT destination_research_run_scope CHECK (((((research_scope)::text = 'baseline'::text) AND (window_started_at IS NULL) AND (fallback_started_at IS NULL)) OR (((research_scope)::text = 'recent_changes'::text) AND (window_started_at IS NOT NULL) AND (window_started_at < window_ended_at)))),
    CONSTRAINT destination_research_run_status CHECK (((status)::text = ANY ((ARRAY['running'::character varying, 'succeeded_changed'::character varying, 'succeeded_no_change'::character varying, 'failed'::character varying, 'deferred'::character varying, 'expired'::character varying, 'awaiting_verification'::character varying, 'superseded'::character varying])::text[]))),
    CONSTRAINT destination_research_run_supersession CHECK (((((status)::text = 'superseded'::text) AND (superseded_by_discovery_id IS NOT NULL) AND (superseded_from_status IS NOT NULL) AND ((superseded_from_status)::text = ANY ((ARRAY['running'::character varying, 'awaiting_verification'::character varying])::text[])) AND (superseded_at IS NOT NULL) AND (completed_at IS NOT NULL) AND (superseded_at >= completed_at) AND (usable_evidence_count IS NULL) AND (meaningful_change_detected IS NULL) AND (evidence_references IS NULL) AND (failure_code IS NULL) AND (failure_message IS NULL)) OR (((status)::text <> 'superseded'::text) AND (superseded_by_discovery_id IS NULL) AND (superseded_from_status IS NULL) AND (superseded_at IS NULL))))
);


--
-- Name: destination_research_runs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_research_runs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_research_runs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_research_runs_id_seq OWNED BY public.destination_research_runs.id;


--
-- Name: destination_research_states; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_research_states (
    id bigint NOT NULL,
    destination_id bigint NOT NULL,
    status character varying(30) DEFAULT 'pending'::character varying NOT NULL,
    initial_researched_at timestamp(0) with time zone,
    last_researched_at timestamp(0) with time zone,
    next_research_at timestamp(0) with time zone,
    last_meaningful_change_at timestamp(0) with time zone,
    started_at timestamp(0) with time zone,
    run_token uuid,
    lease_expires_at timestamp(0) with time zone,
    window_started_at timestamp(0) with time zone,
    window_ended_at timestamp(0) with time zone,
    fallback_status character varying(30) DEFAULT 'not_evaluated'::character varying NOT NULL,
    failure_count integer DEFAULT 0 NOT NULL,
    failed_at timestamp(0) with time zone,
    retry_at timestamp(0) with time zone,
    failure_code text,
    created_at timestamp(0) with time zone,
    updated_at timestamp(0) with time zone,
    consecutive_unsuccessful_cycles integer DEFAULT 0 NOT NULL,
    assessment_verification_id bigint,
    fallback_execution_id bigint,
    CONSTRAINT assessment_wait_releases_ownership CHECK ((((status)::text <> 'awaiting_assessment'::text) OR ((run_token IS NULL) AND (lease_expires_at IS NULL) AND (retry_at IS NULL)))),
    CONSTRAINT destination_research_assessment_identity CHECK ((((status)::text = 'awaiting_assessment'::text) = (assessment_verification_id IS NOT NULL))),
    CONSTRAINT destination_research_attempts_nonnegative CHECK ((consecutive_unsuccessful_cycles >= 0)),
    CONSTRAINT destination_research_failure_count CHECK ((failure_count >= 0)),
    CONSTRAINT destination_research_fallback CHECK (((fallback_status)::text = ANY ((ARRAY['not_evaluated'::character varying, 'not_eligible'::character varying, 'eligible'::character varying, 'executed'::character varying])::text[]))),
    CONSTRAINT destination_research_status CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'succeeded_changed'::character varying, 'succeeded_no_change'::character varying, 'failed'::character varying, 'deferred'::character varying, 'awaiting_verification'::character varying, 'awaiting_assessment'::character varying, 'awaiting_fallback'::character varying])::text[]))),
    CONSTRAINT destination_research_wait_releases_ownership CHECK ((((status)::text <> 'awaiting_verification'::text) OR ((run_token IS NULL) AND (lease_expires_at IS NULL) AND (retry_at IS NULL)))),
    CONSTRAINT fallback_state_shape CHECK (((((status)::text <> 'awaiting_fallback'::text) OR ((fallback_execution_id IS NOT NULL) AND (run_token IS NULL) AND (lease_expires_at IS NULL) AND (retry_at IS NULL))) AND ((fallback_execution_id IS NULL) OR ((status)::text = ANY ((ARRAY['awaiting_fallback'::character varying, 'awaiting_verification'::character varying, 'awaiting_assessment'::character varying])::text[])))))
);


--
-- Name: destination_research_states_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_research_states_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_research_states_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_research_states_id_seq OWNED BY public.destination_research_states.id;


--
-- Name: destination_source_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_source_evidence (
    id bigint NOT NULL,
    verification_id bigint NOT NULL,
    discovery_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    research_run_id bigint NOT NULL,
    attempt_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    candidate_index integer NOT NULL,
    canonical_url character varying(2048) NOT NULL,
    url_hash character(64) NOT NULL,
    content_fingerprint character(64),
    site_name character varying(253) NOT NULL,
    source_title character varying(500),
    publisher character varying(255),
    representation character varying(40) NOT NULL,
    fetch_status character varying(20) NOT NULL,
    fetched_at timestamp with time zone,
    verified_at timestamp with time zone NOT NULL,
    published_at timestamp with time zone,
    source_updated_at timestamp with time zone,
    publication_support character varying(160),
    update_support character varying(160),
    geography_status character varying(20) NOT NULL,
    geography_support character varying(240),
    window_status character varying(24) NOT NULL,
    verification_status character varying(20) NOT NULL,
    rejection_reason character varying(64),
    verifier_version character varying(30) NOT NULL,
    CONSTRAINT destination_source_evidence_candidate_index_check CHECK ((candidate_index >= 0)),
    CONSTRAINT destination_source_evidence_check CHECK (((url_hash)::text = encode(sha256(convert_to((canonical_url)::text, 'UTF8'::name)), 'hex'::text))),
    CONSTRAINT destination_source_evidence_check1 CHECK ((((verification_status)::text = 'rejected'::text) = (rejection_reason IS NOT NULL))),
    CONSTRAINT destination_source_evidence_check2 CHECK ((((verification_status)::text <> 'verified'::text) OR (((fetch_status)::text = 'fetched'::text) AND (content_fingerprint IS NOT NULL) AND ((geography_status)::text = 'confirmed'::text) AND (geography_support IS NOT NULL) AND ((window_status)::text = ANY ((ARRAY['baseline_current'::character varying, 'within_window'::character varying])::text[]))))),
    CONSTRAINT destination_source_evidence_check3 CHECK (((published_at IS NULL) = (publication_support IS NULL))),
    CONSTRAINT destination_source_evidence_check4 CHECK (((source_updated_at IS NULL) = (update_support IS NULL))),
    CONSTRAINT destination_source_evidence_check5 CHECK (((published_at IS NULL) OR (published_at <= verified_at))),
    CONSTRAINT destination_source_evidence_check6 CHECK (((source_updated_at IS NULL) OR (source_updated_at <= verified_at))),
    CONSTRAINT destination_source_evidence_check7 CHECK (((fetched_at IS NULL) OR (fetched_at <= verified_at))),
    CONSTRAINT destination_source_evidence_content_fingerprint_check CHECK ((content_fingerprint ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT destination_source_evidence_fetch_status_check CHECK (((fetch_status)::text = ANY ((ARRAY['fetched'::character varying, 'unsupported'::character varying, 'invalid'::character varying, 'unavailable'::character varying])::text[]))),
    CONSTRAINT destination_source_evidence_geography_status_check CHECK (((geography_status)::text = ANY ((ARRAY['confirmed'::character varying, 'probable'::character varying, 'ambiguous'::character varying, 'mismatch'::character varying, 'unknown'::character varying])::text[]))),
    CONSTRAINT destination_source_evidence_rejection_reason_check CHECK (((rejection_reason)::text = ANY ((ARRAY['empty_content'::character varying, 'unsupported_source'::character varying, 'fetch_url_too_long'::character varying, 'geography_mismatch'::character varying, 'geography_unconfirmed'::character varying, 'outside_research_window'::character varying, 'insufficient_event_timing'::character varying, 'no_supported_atomic_claim'::character varying, 'invalid_candidate'::character varying, 'duplicate_source'::character varying, 'duplicate_content'::character varying, 'source_unavailable'::character varying])::text[]))),
    CONSTRAINT destination_source_evidence_representation_check CHECK (((representation)::text = ANY ((ARRAY['persisted_web_fetch_extract'::character varying, 'anthropic_web_fetch'::character varying, 'invalid_candidate'::character varying])::text[]))),
    CONSTRAINT destination_source_evidence_verification_status_check CHECK (((verification_status)::text = ANY ((ARRAY['verified'::character varying, 'rejected'::character varying])::text[]))),
    CONSTRAINT destination_source_evidence_verifier_version_check CHECK (((verifier_version)::text = 'extractive_v1'::text)),
    CONSTRAINT destination_source_evidence_window_status_check CHECK (((window_status)::text = ANY ((ARRAY['baseline_current'::character varying, 'within_window'::character varying, 'outside_window'::character varying, 'unknown'::character varying])::text[])))
);


--
-- Name: destination_source_evidence_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_source_evidence_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_source_evidence_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_source_evidence_id_seq OWNED BY public.destination_source_evidence.id;


--
-- Name: destination_timely_candidates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_timely_candidates (
    id bigint NOT NULL,
    run_id bigint NOT NULL,
    observed_task_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    url text NOT NULL,
    observed_at timestamp with time zone NOT NULL,
    CONSTRAINT destination_timely_candidates_url_check CHECK (((length(url) >= 12) AND (length(url) <= 2048)))
);


--
-- Name: destination_timely_candidates_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_timely_candidates_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_timely_candidates_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_timely_candidates_id_seq OWNED BY public.destination_timely_candidates.id;


--
-- Name: destination_timely_checks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_timely_checks (
    id bigint NOT NULL,
    task_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    source_url character varying(2048) NOT NULL,
    source_title character varying(500),
    source_authority character varying(32) NOT NULL,
    status character varying(16) NOT NULL,
    page_text text,
    page_hash character(64),
    fetched_at timestamp with time zone,
    checked_at timestamp with time zone NOT NULL,
    items jsonb NOT NULL,
    policy_hash character(64) NOT NULL,
    model_name character varying(100) NOT NULL,
    CONSTRAINT destination_timely_checks_check CHECK ((((status)::text <> 'verified'::text) OR ((page_text IS NOT NULL) AND (fetched_at IS NOT NULL) AND (page_hash IS NOT NULL)))),
    CONSTRAINT destination_timely_checks_items_check CHECK (((jsonb_typeof(items) = 'array'::text) AND (jsonb_array_length(items) <= 6))),
    CONSTRAINT destination_timely_checks_page_text_check CHECK ((octet_length(page_text) <= 65536)),
    CONSTRAINT destination_timely_checks_status_check CHECK (((status)::text = ANY ((ARRAY['verified'::character varying, 'unavailable'::character varying, 'rejected'::character varying])::text[])))
);


--
-- Name: destination_timely_checks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_timely_checks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_timely_checks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_timely_checks_id_seq OWNED BY public.destination_timely_checks.id;


--
-- Name: destination_timely_editorials; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_timely_editorials (
    id bigint NOT NULL,
    run_id bigint NOT NULL,
    property_snapshot_id bigint NOT NULL,
    evidence jsonb NOT NULL,
    policy_hash character(64) NOT NULL,
    model_name character varying(100) NOT NULL,
    status character varying(12) NOT NULL,
    attempts smallint DEFAULT 0 NOT NULL,
    ownership_token uuid,
    lease_expires_at timestamp with time zone,
    execution_started_at timestamp with time zone,
    retry_at timestamp with time zone,
    reason character varying(64),
    section jsonb,
    verification jsonb,
    body_hash character(64),
    created_at timestamp with time zone NOT NULL,
    finished_at timestamp with time zone,
    CONSTRAINT destination_timely_editorials_attempts_check CHECK (((attempts >= 0) AND (attempts <= 2))),
    CONSTRAINT destination_timely_editorials_check CHECK ((((status)::text = 'running'::text) = ((ownership_token IS NOT NULL) AND (lease_expires_at IS NOT NULL)))),
    CONSTRAINT destination_timely_editorials_check1 CHECK (((((status)::text = 'ready'::text) AND (section IS NOT NULL) AND (verification IS NOT NULL) AND (body_hash IS NOT NULL)) OR (((status)::text <> 'ready'::text) AND (section IS NULL) AND (verification IS NULL) AND (body_hash IS NULL)))),
    CONSTRAINT destination_timely_editorials_evidence_check CHECK (((jsonb_typeof(evidence) = 'array'::text) AND ((jsonb_array_length(evidence) >= 1) AND (jsonb_array_length(evidence) <= 3)))),
    CONSTRAINT destination_timely_editorials_section_check CHECK ((octet_length((section)::text) <= 16000)),
    CONSTRAINT destination_timely_editorials_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'ready'::character varying, 'failed'::character varying])::text[])))
);


--
-- Name: destination_timely_editorials_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_timely_editorials_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_timely_editorials_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_timely_editorials_id_seq OWNED BY public.destination_timely_editorials.id;


--
-- Name: destination_timely_runs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_timely_runs (
    id bigint NOT NULL,
    destination_id bigint NOT NULL,
    scheduled_date date NOT NULL,
    scope jsonb NOT NULL,
    created_at timestamp with time zone NOT NULL,
    revision smallint DEFAULT 1 NOT NULL,
    CONSTRAINT destination_timely_runs_revision_check CHECK (((revision >= 1) AND (revision <= 2))),
    CONSTRAINT destination_timely_runs_scope_check CHECK ((jsonb_typeof(scope) = 'object'::text))
);


--
-- Name: destination_timely_runs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_timely_runs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_timely_runs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_timely_runs_id_seq OWNED BY public.destination_timely_runs.id;


--
-- Name: destination_timely_tasks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destination_timely_tasks (
    id bigint NOT NULL,
    run_id bigint NOT NULL,
    kind character varying(12) NOT NULL,
    url character varying(2048) NOT NULL,
    status character varying(12) NOT NULL,
    attempts smallint DEFAULT 0 NOT NULL,
    ownership_token uuid,
    lease_expires_at timestamp with time zone,
    execution_started_at timestamp with time zone,
    retry_at timestamp with time zone,
    reason character varying(64),
    created_at timestamp with time zone NOT NULL,
    finished_at timestamp with time zone,
    CONSTRAINT destination_timely_tasks_attempts_check CHECK (((attempts >= 0) AND (attempts <= 2))),
    CONSTRAINT destination_timely_tasks_check CHECK ((((kind)::text = 'discovery'::text) = ((url)::text = ''::text))),
    CONSTRAINT destination_timely_tasks_check1 CHECK ((((status)::text = 'running'::text) = ((ownership_token IS NOT NULL) AND (lease_expires_at IS NOT NULL)))),
    CONSTRAINT destination_timely_tasks_kind_check CHECK (((kind)::text = ANY ((ARRAY['discovery'::character varying, 'page'::character varying])::text[]))),
    CONSTRAINT destination_timely_tasks_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'completed'::character varying, 'failed'::character varying])::text[])))
);


--
-- Name: destination_timely_tasks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destination_timely_tasks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destination_timely_tasks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destination_timely_tasks_id_seq OWNED BY public.destination_timely_tasks.id;


--
-- Name: destinations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.destinations (
    id bigint NOT NULL,
    public_id uuid NOT NULL,
    parent_destination_id bigint,
    canonical_key character varying(255) NOT NULL,
    name character varying(255) NOT NULL,
    slug character varying(255) NOT NULL,
    location_type character varying(50) NOT NULL,
    city character varying(255),
    region character varying(255),
    country character varying(255) NOT NULL,
    country_code character(2) NOT NULL,
    timezone character varying(255),
    latitude numeric(10,7),
    longitude numeric(10,7),
    status character varying(30) DEFAULT 'active'::character varying NOT NULL,
    metadata jsonb,
    created_at timestamp(0) without time zone,
    updated_at timestamp(0) without time zone,
    location public.geography(Point,4326) GENERATED ALWAYS AS (
CASE
    WHEN ((latitude IS NULL) OR (longitude IS NULL)) THEN NULL::public.geography
    ELSE (public.st_setsrid(public.st_makepoint((longitude)::double precision, (latitude)::double precision), 4326))::public.geography
END) STORED
);


--
-- Name: destinations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.destinations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: destinations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.destinations_id_seq OWNED BY public.destinations.id;


--
-- Name: evidence_provider_cooldowns; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.evidence_provider_cooldowns (
    provider character varying(30) NOT NULL,
    paused_until timestamp with time zone NOT NULL,
    CONSTRAINT evidence_provider_cooldowns_provider_check CHECK (((provider)::text = 'anthropic'::text))
);


--
-- Name: failed_jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.failed_jobs (
    id bigint NOT NULL,
    uuid character varying(255) NOT NULL,
    connection character varying(255) NOT NULL,
    queue character varying(255) NOT NULL,
    payload text NOT NULL,
    exception text NOT NULL,
    failed_at timestamp(0) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: failed_jobs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.failed_jobs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: failed_jobs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.failed_jobs_id_seq OWNED BY public.failed_jobs.id;


--
-- Name: finalized_destination_evidence_claims; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.finalized_destination_evidence_claims AS
 SELECT c.id,
    c.source_evidence_id,
    c.verification_id,
    c.destination_id,
    c.statement,
    c.category,
    c.claim_hash,
    c.support_extract,
    c.support_reference,
    c.event_date,
    c.verified_at,
    c.verification_status
   FROM (public.destination_evidence_claims c
     JOIN public.destination_evidence_verifications v ON ((v.id = c.verification_id)))
  WHERE ((v.status)::text = 'completed'::text);


--
-- Name: finalized_destination_source_evidence; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.finalized_destination_source_evidence AS
 SELECT e.id,
    e.verification_id,
    e.discovery_id,
    e.destination_id,
    e.research_run_id,
    e.attempt_id,
    e.ownership_token,
    e.candidate_index,
    e.canonical_url,
    e.url_hash,
    e.content_fingerprint,
    e.site_name,
    e.source_title,
    e.publisher,
    e.representation,
    e.fetch_status,
    e.fetched_at,
    e.verified_at,
    e.published_at,
    e.source_updated_at,
    e.publication_support,
    e.update_support,
    e.geography_status,
    e.geography_support,
    e.window_status,
    e.verification_status,
    e.rejection_reason,
    e.verifier_version
   FROM (public.destination_source_evidence e
     JOIN public.destination_evidence_verifications v ON ((v.id = e.verification_id)))
  WHERE ((v.status)::text = 'completed'::text);


--
-- Name: job_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.job_batches (
    id character varying(255) NOT NULL,
    name character varying(255) NOT NULL,
    total_jobs integer NOT NULL,
    pending_jobs integer NOT NULL,
    failed_jobs integer NOT NULL,
    failed_job_ids text NOT NULL,
    options text,
    cancelled_at integer,
    created_at integer NOT NULL,
    finished_at integer
);


--
-- Name: jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.jobs (
    id bigint NOT NULL,
    queue character varying(255) NOT NULL,
    payload text NOT NULL,
    attempts smallint NOT NULL,
    reserved_at integer,
    available_at integer NOT NULL,
    created_at integer NOT NULL
);


--
-- Name: jobs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.jobs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: jobs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.jobs_id_seq OWNED BY public.jobs.id;


--
-- Name: migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.migrations (
    id integer NOT NULL,
    migration character varying(255) NOT NULL,
    batch integer NOT NULL
);


--
-- Name: migrations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.migrations_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: migrations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.migrations_id_seq OWNED BY public.migrations.id;


--
-- Name: password_reset_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.password_reset_tokens (
    email character varying(255) NOT NULL,
    token character varying(255) NOT NULL,
    created_at timestamp(0) without time zone
);


--
-- Name: property_ingestion_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.property_ingestion_events (
    id bigint NOT NULL,
    source_system character varying(100) NOT NULL,
    source_property_id character varying(191) NOT NULL,
    source_updated_at timestamp(0) with time zone NOT NULL,
    payload_hash character(64) NOT NULL,
    destination_id bigint NOT NULL,
    property_snapshot_id bigint NOT NULL,
    ingestion_outcome character varying(16) NOT NULL,
    received_at timestamp(0) with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT property_ingestion_outcome_check CHECK (((ingestion_outcome)::text = ANY ((ARRAY['created'::character varying, 'updated'::character varying, 'unchanged'::character varying])::text[]))),
    CONSTRAINT property_ingestion_payload_hash_check CHECK ((payload_hash ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: property_ingestion_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.property_ingestion_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: property_ingestion_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.property_ingestion_events_id_seq OWNED BY public.property_ingestion_events.id;


--
-- Name: property_location_resolutions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.property_location_resolutions (
    id bigint NOT NULL,
    source_system character varying(100) NOT NULL,
    source_property_id character varying(191) NOT NULL,
    source_updated_at timestamp(0) with time zone NOT NULL,
    source_location_hash character(64) NOT NULL,
    provider character varying(50) NOT NULL,
    external_place_id text NOT NULL,
    resolver_version character varying(64) NOT NULL,
    resolved_at timestamp(0) with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT property_location_resolution_hash_check CHECK ((source_location_hash ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT property_location_resolution_place_id_check CHECK (((octet_length(external_place_id) > 0) AND (octet_length(external_place_id) <= 262144) AND (external_place_id !~ '[[:cntrl:]]'::text))),
    CONSTRAINT property_location_resolution_provider_check CHECK (((provider)::text ~ '^[a-z0-9_.-]{1,50}$'::text)),
    CONSTRAINT property_location_resolution_version_check CHECK (((resolver_version)::text ~ '^[a-zA-Z0-9_.-]{1,64}$'::text))
);


--
-- Name: property_location_resolutions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.property_location_resolutions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: property_location_resolutions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.property_location_resolutions_id_seq OWNED BY public.property_location_resolutions.id;


--
-- Name: property_snapshots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.property_snapshots (
    id bigint NOT NULL,
    public_id uuid NOT NULL,
    destination_id bigint,
    source_system character varying(100) DEFAULT '9bnb_main_website'::character varying NOT NULL,
    source_property_id character varying(191) NOT NULL,
    source_property_slug character varying(255),
    source_property_url text,
    title character varying(255) NOT NULL,
    description text,
    property_type character varying(100),
    listing_type character varying(50),
    property_status character varying(50),
    address character varying(255),
    city character varying(255),
    region character varying(255),
    country character varying(255),
    country_code character(2),
    bedrooms smallint,
    bathrooms numeric(4,1),
    guest_capacity smallint,
    currency character(3),
    nightly_price numeric(14,2),
    latitude numeric(10,7),
    longitude numeric(10,7),
    amenities jsonb,
    features jsonb,
    images jsonb,
    raw_source_payload jsonb NOT NULL,
    snapshot_hash character(64) NOT NULL,
    is_current boolean DEFAULT true NOT NULL,
    source_updated_at timestamp(0) with time zone,
    snapshot_captured_at timestamp(0) with time zone NOT NULL,
    created_at timestamp(0) without time zone,
    updated_at timestamp(0) without time zone,
    location public.geography(Point,4326) GENERATED ALWAYS AS (
CASE
    WHEN ((latitude IS NULL) OR (longitude IS NULL)) THEN NULL::public.geography
    ELSE (public.st_setsrid(public.st_makepoint((longitude)::double precision, (latitude)::double precision), 4326))::public.geography
END) STORED
);


--
-- Name: property_snapshots_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.property_snapshots_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: property_snapshots_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.property_snapshots_id_seq OWNED BY public.property_snapshots.id;


--
-- Name: provider_calls; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.provider_calls (
    id bigint NOT NULL,
    day date NOT NULL,
    route character varying(32) NOT NULL,
    configured_model character varying(100) NOT NULL,
    response_model character varying(100),
    http_status smallint,
    reserved_tokens integer NOT NULL,
    input_tokens integer,
    output_tokens integer,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT provider_calls_input_tokens_check CHECK ((input_tokens >= 0)),
    CONSTRAINT provider_calls_output_tokens_check CHECK ((output_tokens >= 0)),
    CONSTRAINT provider_calls_reserved_tokens_check CHECK ((reserved_tokens >= 0)),
    CONSTRAINT provider_calls_route_check CHECK (((route)::text ~ '^[a-z_]{1,32}$'::text))
);


--
-- Name: provider_calls_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.provider_calls_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: provider_calls_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.provider_calls_id_seq OWNED BY public.provider_calls.id;


--
-- Name: provider_usage_days; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.provider_usage_days (
    day date NOT NULL,
    calls integer DEFAULT 0 NOT NULL,
    reserved_tokens bigint DEFAULT 0 NOT NULL,
    used_tokens bigint DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone NOT NULL,
    CONSTRAINT provider_usage_days_calls_check CHECK ((calls >= 0)),
    CONSTRAINT provider_usage_days_reserved_tokens_check CHECK ((reserved_tokens >= 0)),
    CONSTRAINT provider_usage_days_used_tokens_check CHECK ((used_tokens >= 0))
);


--
-- Name: seo_content_plan_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.seo_content_plan_attempts (
    id bigint NOT NULL,
    evaluation_id bigint NOT NULL,
    policy_id bigint NOT NULL,
    ownership_token uuid NOT NULL,
    attempt_number integer NOT NULL,
    status character varying(16) NOT NULL,
    claimed_at timestamp with time zone NOT NULL,
    lease_expires_at timestamp with time zone NOT NULL,
    executing_at timestamp with time zone,
    input_token uuid,
    completed_at timestamp with time zone,
    reason_code character varying(48),
    CONSTRAINT seo_attempt_reason_semantics CHECK (((((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying])::text[])) AND (reason_code IS NULL)) OR (((status)::text = 'expired'::text) AND ((reason_code)::text = 'lease_expired'::text)) OR (((status)::text = 'failed'::text) AND ((reason_code)::text = ANY ((ARRAY['worker_failed'::character varying, 'dispatch_failed'::character varying, 'planner_unavailable'::character varying, 'planner_configuration'::character varying, 'planner_rate_limited'::character varying, 'planner_timeout'::character varying, 'planner_invalid_response'::character varying, 'planner_upstream_unavailable'::character varying, 'planner_response_too_large'::character varying])::text[]))) OR (((status)::text = 'deferred'::text) AND ((reason_code)::text = ANY ((ARRAY['feature_disabled'::character varying, 'policy_unavailable'::character varying, 'locale_policy_unavailable'::character varying, 'target_locale_unavailable'::character varying, 'content_type_disabled'::character varying, 'inventory_unavailable'::character varying, 'inventory_changed'::character varying, 'policy_changed'::character varying, 'destination_unavailable'::character varying, 'target_unavailable'::character varying, 'target_identity_changed'::character varying, 'singleton_conflict'::character varying, 'slug_collision'::character varying, 'unsafe_source_data'::character varying])::text[]))) OR (((status)::text = 'discarded'::text) AND ((reason_code)::text = ANY ((ARRAY['feature_disabled'::character varying, 'inventory_changed'::character varying, 'policy_changed'::character varying])::text[]))))),
    CONSTRAINT seo_content_plan_attempts_attempt_number_check CHECK ((attempt_number > 0)),
    CONSTRAINT seo_content_plan_attempts_check CHECK (((lease_expires_at > claimed_at) AND (lease_expires_at <= (claimed_at + '00:05:00'::interval)))),
    CONSTRAINT seo_content_plan_attempts_check1 CHECK ((((status)::text = 'running'::text) = (completed_at IS NULL))),
    CONSTRAINT seo_content_plan_attempts_check2 CHECK ((((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying])::text[])) = (reason_code IS NULL))),
    CONSTRAINT seo_content_plan_attempts_check3 CHECK (((executing_at IS NULL) = (input_token IS NULL))),
    CONSTRAINT seo_content_plan_attempts_check4 CHECK (((executing_at IS NULL) OR ((executing_at >= claimed_at) AND (executing_at < lease_expires_at)))),
    CONSTRAINT seo_content_plan_attempts_check5 CHECK (((completed_at IS NULL) OR (completed_at >= COALESCE(executing_at, claimed_at)))),
    CONSTRAINT seo_content_plan_attempts_status_check CHECK (((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying, 'failed'::character varying, 'expired'::character varying, 'deferred'::character varying, 'discarded'::character varying])::text[])))
);


--
-- Name: seo_content_plan_attempts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.seo_content_plan_attempts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: seo_content_plan_attempts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.seo_content_plan_attempts_id_seq OWNED BY public.seo_content_plan_attempts.id;


--
-- Name: seo_content_plan_evaluations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.seo_content_plan_evaluations (
    id bigint NOT NULL,
    opportunity_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    status character varying(28) DEFAULT 'pending'::character varying NOT NULL,
    ownership_token uuid,
    claimed_at timestamp with time zone,
    lease_expires_at timestamp with time zone,
    executing_at timestamp with time zone,
    attempt_count integer DEFAULT 0 NOT NULL,
    failure_count integer DEFAULT 0 NOT NULL,
    max_failures integer NOT NULL,
    retry_at timestamp with time zone,
    completed_at timestamp with time zone,
    reason_code character varying(48),
    waiting_policy_id bigint,
    waiting_snapshot_id bigint,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    editorial_revision_id bigint,
    supersedes_evaluation_id bigint,
    CONSTRAINT seo_content_plan_evaluations_attempt_count_check CHECK ((attempt_count >= 0)),
    CONSTRAINT seo_content_plan_evaluations_check CHECK ((((max_failures >= 1) AND (max_failures <= 5)) AND (failure_count <= max_failures))),
    CONSTRAINT seo_content_plan_evaluations_check1 CHECK (((((status)::text = 'running'::text) AND (ownership_token IS NOT NULL) AND (claimed_at IS NOT NULL) AND (lease_expires_at IS NOT NULL) AND (lease_expires_at > claimed_at)) OR (((status)::text <> 'running'::text) AND (ownership_token IS NULL) AND (claimed_at IS NULL) AND (lease_expires_at IS NULL) AND (executing_at IS NULL)))),
    CONSTRAINT seo_content_plan_evaluations_check2 CHECK ((((status)::text = ANY ((ARRAY['retry_wait'::character varying, 'inventory_wait'::character varying, 'policy_wait'::character varying, 'reconciliation_required'::character varying])::text[])) = (retry_at IS NOT NULL))),
    CONSTRAINT seo_content_plan_evaluations_check3 CHECK ((((status)::text = ANY ((ARRAY['completed'::character varying, 'exhausted'::character varying])::text[])) = (completed_at IS NOT NULL))),
    CONSTRAINT seo_content_plan_evaluations_check4 CHECK ((((status)::text = 'exhausted'::text) = (failure_count = max_failures))),
    CONSTRAINT seo_content_plan_evaluations_check5 CHECK ((((status)::text = 'completed'::text) = (NOT ((reason_code)::text IS DISTINCT FROM 'plan_created'::text)))),
    CONSTRAINT seo_content_plan_evaluations_check6 CHECK (((executing_at IS NULL) OR ((executing_at >= claimed_at) AND (executing_at < lease_expires_at)))),
    CONSTRAINT seo_content_plan_evaluations_failure_count_check CHECK ((failure_count >= 0)),
    CONSTRAINT seo_content_plan_evaluations_reason_code_check CHECK (((reason_code)::text = ANY ((ARRAY['plan_created'::character varying, 'feature_disabled'::character varying, 'policy_unavailable'::character varying, 'locale_policy_unavailable'::character varying, 'target_locale_unavailable'::character varying, 'content_type_disabled'::character varying, 'inventory_unavailable'::character varying, 'inventory_changed'::character varying, 'policy_changed'::character varying, 'destination_unavailable'::character varying, 'target_unavailable'::character varying, 'target_identity_changed'::character varying, 'singleton_conflict'::character varying, 'slug_collision'::character varying, 'unsafe_source_data'::character varying, 'lease_expired'::character varying, 'worker_failed'::character varying, 'dispatch_failed'::character varying, 'planner_unavailable'::character varying, 'planner_configuration'::character varying, 'planner_rate_limited'::character varying, 'planner_timeout'::character varying, 'planner_invalid_response'::character varying, 'planner_upstream_unavailable'::character varying, 'planner_response_too_large'::character varying])::text[]))),
    CONSTRAINT seo_content_plan_evaluations_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'retry_wait'::character varying, 'inventory_wait'::character varying, 'policy_wait'::character varying, 'reconciliation_required'::character varying, 'completed'::character varying, 'exhausted'::character varying])::text[])))
);


--
-- Name: seo_content_plan_evaluations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.seo_content_plan_evaluations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: seo_content_plan_evaluations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.seo_content_plan_evaluations_id_seq OWNED BY public.seo_content_plan_evaluations.id;


--
-- Name: seo_content_plan_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.seo_content_plan_evidence (
    plan_id bigint NOT NULL,
    opportunity_id bigint NOT NULL,
    field_path character varying(100) NOT NULL,
    evidence_claim_id bigint NOT NULL,
    assessment_decision_id bigint NOT NULL
);


--
-- Name: seo_content_plan_faq_questions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.seo_content_plan_faq_questions (
    plan_id bigint NOT NULL,
    "position" integer NOT NULL,
    text character varying(160) NOT NULL,
    normalized_text text GENERATED ALWAYS AS (lower(regexp_replace(btrim((text)::text), '[[:space:]]+'::text, ' '::text, 'g'::text))) STORED,
    evidence_claim_ids jsonb NOT NULL,
    CONSTRAINT seo_content_plan_faq_questions_evidence_claim_ids_check CHECK ((jsonb_typeof(evidence_claim_ids) = 'array'::text)),
    CONSTRAINT seo_content_plan_faq_questions_position_check CHECK ((("position" >= 0) AND ("position" <= 7))),
    CONSTRAINT seo_content_plan_faq_questions_text_check CHECK ((length((text)::text) > 0))
);


--
-- Name: seo_content_plan_sections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.seo_content_plan_sections (
    plan_id bigint NOT NULL,
    "position" integer NOT NULL,
    parent_position integer,
    level integer NOT NULL,
    text character varying(160) NOT NULL,
    evidence_claim_ids jsonb NOT NULL,
    CONSTRAINT seo_content_plan_sections_check CHECK ((((level = 2) AND (parent_position IS NULL)) OR ((level = 3) AND (parent_position IS NOT NULL) AND (parent_position < "position")))),
    CONSTRAINT seo_content_plan_sections_evidence_claim_ids_check CHECK ((jsonb_typeof(evidence_claim_ids) = 'array'::text)),
    CONSTRAINT seo_content_plan_sections_level_check CHECK ((level = ANY (ARRAY[2, 3]))),
    CONSTRAINT seo_content_plan_sections_position_check CHECK ((("position" >= 0) AND ("position" <= 59))),
    CONSTRAINT seo_content_plan_sections_text_check CHECK ((length((text)::text) > 0))
);


--
-- Name: seo_content_plan_topics; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.seo_content_plan_topics (
    plan_id bigint NOT NULL,
    "position" integer NOT NULL,
    text character varying(120) NOT NULL,
    normalized_text text GENERATED ALWAYS AS (lower(regexp_replace(btrim((text)::text), '[[:space:]]+'::text, ' '::text, 'g'::text))) STORED,
    evidence_claim_ids jsonb NOT NULL,
    CONSTRAINT seo_content_plan_topics_evidence_claim_ids_check CHECK ((jsonb_typeof(evidence_claim_ids) = 'array'::text)),
    CONSTRAINT seo_content_plan_topics_position_check CHECK ((("position" >= 0) AND ("position" <= 8))),
    CONSTRAINT seo_content_plan_topics_text_check CHECK ((length((text)::text) > 0))
);


--
-- Name: seo_content_planning_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.seo_content_planning_policies (
    id bigint NOT NULL,
    fingerprint character(64) NOT NULL,
    payload jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    CONSTRAINT seo_content_planning_policies_check CHECK (((fingerprint)::text = encode(sha256(convert_to((payload)::text, 'UTF8'::name)), 'hex'::text))),
    CONSTRAINT seo_content_planning_policies_payload_check CHECK (((jsonb_typeof(payload) = 'object'::text) AND (octet_length((payload)::text) <= 32768)))
);


--
-- Name: seo_content_planning_policies_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.seo_content_planning_policies_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: seo_content_planning_policies_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.seo_content_planning_policies_id_seq OWNED BY public.seo_content_planning_policies.id;


--
-- Name: seo_content_planning_policy_state; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.seo_content_planning_policy_state (
    id boolean DEFAULT true NOT NULL,
    policy_id bigint NOT NULL,
    CONSTRAINT seo_content_planning_policy_state_id_check CHECK (id)
);


--
-- Name: seo_content_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.seo_content_plans (
    id bigint NOT NULL,
    evaluation_id bigint NOT NULL,
    opportunity_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    attempt_id bigint NOT NULL,
    inventory_snapshot_id bigint NOT NULL,
    policy_id bigint NOT NULL,
    locale character varying(35) NOT NULL,
    action character varying(8) NOT NULL,
    content_type character varying(24) NOT NULL,
    target_content_id bigint,
    preserve_existing_slug boolean NOT NULL,
    slug_candidate character varying(100),
    provider character varying(30) NOT NULL,
    model_name character varying(100),
    response jsonb NOT NULL,
    response_hash character(64) NOT NULL,
    created_at timestamp with time zone NOT NULL,
    created_txid bigint DEFAULT txid_current() NOT NULL,
    CONSTRAINT seo_content_plans_action_check CHECK (((action)::text = ANY ((ARRAY['create'::character varying, 'update'::character varying])::text[]))),
    CONSTRAINT seo_content_plans_check CHECK (((response_hash)::text = encode(sha256(convert_to((response)::text, 'UTF8'::name)), 'hex'::text))),
    CONSTRAINT seo_content_plans_check1 CHECK (((((action)::text = 'update'::text) AND (target_content_id IS NOT NULL) AND preserve_existing_slug AND (slug_candidate IS NULL)) OR (((action)::text = 'create'::text) AND (target_content_id IS NULL) AND (NOT preserve_existing_slug) AND (slug_candidate IS NOT NULL)))),
    CONSTRAINT seo_content_plans_check2 CHECK (((((provider)::text = 'deterministic'::text) AND (model_name IS NULL)) OR (((provider)::text = 'anthropic'::text) AND (model_name IS NOT NULL) AND ((model_name)::text ~ '^claude-[a-zA-Z0-9_.-]{1,80}$'::text)))),
    CONSTRAINT seo_content_plans_content_type_check CHECK (((content_type)::text = ANY ((ARRAY['destination_guide'::character varying, 'destination_page'::character varying, 'article'::character varying, 'faq'::character varying])::text[]))),
    CONSTRAINT seo_content_plans_locale_check CHECK (((locale)::text ~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$'::text)),
    CONSTRAINT seo_content_plans_provider_check CHECK (((provider)::text = ANY ((ARRAY['anthropic'::character varying, 'deterministic'::character varying])::text[]))),
    CONSTRAINT seo_content_plans_response_check CHECK (((jsonb_typeof(response) = 'object'::text) AND (octet_length((response)::text) <= 65536))),
    CONSTRAINT seo_content_plans_slug_candidate_check CHECK (((slug_candidate)::text ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text))
);


--
-- Name: seo_content_plans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.seo_content_plans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: seo_content_plans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.seo_content_plans_id_seq OWNED BY public.seo_content_plans.id;


--
-- Name: sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sessions (
    id character varying(255) NOT NULL,
    user_id bigint,
    ip_address character varying(45),
    user_agent text,
    payload text NOT NULL,
    last_activity integer NOT NULL
);


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    email character varying(255) NOT NULL,
    email_verified_at timestamp(0) without time zone,
    password character varying(255) NOT NULL,
    remember_token character varying(100),
    created_at timestamp(0) without time zone,
    updated_at timestamp(0) without time zone
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: content_article_days id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_days ALTER COLUMN id SET DEFAULT nextval('public.content_article_days_id_seq'::regclass);


--
-- Name: content_article_option_advice id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_option_advice ALTER COLUMN id SET DEFAULT nextval('public.content_article_option_advice_id_seq'::regclass);


--
-- Name: content_article_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_options ALTER COLUMN id SET DEFAULT nextval('public.content_article_options_id_seq'::regclass);


--
-- Name: content_article_reviews id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_reviews ALTER COLUMN id SET DEFAULT nextval('public.content_article_reviews_id_seq'::regclass);


--
-- Name: content_draft_groundings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_groundings ALTER COLUMN id SET DEFAULT nextval('public.content_draft_groundings_id_seq'::regclass);


--
-- Name: content_draft_review_events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_review_events ALTER COLUMN id SET DEFAULT nextval('public.content_draft_review_events_id_seq'::regclass);


--
-- Name: content_draft_sections id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_sections ALTER COLUMN id SET DEFAULT nextval('public.content_draft_sections_id_seq'::regclass);


--
-- Name: content_drafts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts ALTER COLUMN id SET DEFAULT nextval('public.content_drafts_id_seq'::regclass);


--
-- Name: content_generation_attempts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_attempts ALTER COLUMN id SET DEFAULT nextval('public.content_generation_attempts_id_seq'::regclass);


--
-- Name: content_generation_evaluations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_evaluations ALTER COLUMN id SET DEFAULT nextval('public.content_generation_evaluations_id_seq'::regclass);


--
-- Name: content_generation_policies id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_policies ALTER COLUMN id SET DEFAULT nextval('public.content_generation_policies_id_seq'::regclass);


--
-- Name: content_generation_requests id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests ALTER COLUMN id SET DEFAULT nextval('public.content_generation_requests_id_seq'::regclass);


--
-- Name: content_inventory_items id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_items ALTER COLUMN id SET DEFAULT nextval('public.content_inventory_items_id_seq'::regclass);


--
-- Name: content_inventory_scopes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_scopes ALTER COLUMN id SET DEFAULT nextval('public.content_inventory_scopes_id_seq'::regclass);


--
-- Name: content_inventory_snapshots id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_snapshots ALTER COLUMN id SET DEFAULT nextval('public.content_inventory_snapshots_id_seq'::regclass);


--
-- Name: content_local_guide_upgrades id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrades ALTER COLUMN id SET DEFAULT nextval('public.content_local_guide_upgrades_id_seq'::regclass);


--
-- Name: content_opportunities id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunities ALTER COLUMN id SET DEFAULT nextval('public.content_opportunities_id_seq'::regclass);


--
-- Name: content_opportunity_attempts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_attempts ALTER COLUMN id SET DEFAULT nextval('public.content_opportunity_attempts_id_seq'::regclass);


--
-- Name: content_opportunity_evaluations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evaluations ALTER COLUMN id SET DEFAULT nextval('public.content_opportunity_evaluations_id_seq'::regclass);


--
-- Name: content_property_freshness_events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_property_freshness_events ALTER COLUMN id SET DEFAULT nextval('public.content_property_freshness_events_id_seq'::regclass);


--
-- Name: content_retrospective_articles id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_retrospective_articles ALTER COLUMN id SET DEFAULT nextval('public.content_retrospective_articles_id_seq'::regclass);


--
-- Name: content_semantic_candidates id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_candidates ALTER COLUMN id SET DEFAULT nextval('public.content_semantic_candidates_id_seq'::regclass);


--
-- Name: content_semantic_remediations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_remediations ALTER COLUMN id SET DEFAULT nextval('public.content_semantic_remediations_id_seq'::regclass);


--
-- Name: content_studio_accounts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_studio_accounts ALTER COLUMN id SET DEFAULT nextval('public.content_studio_accounts_id_seq'::regclass);


--
-- Name: destination_evidence_assessment_attempts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_attempts ALTER COLUMN id SET DEFAULT nextval('public.destination_evidence_assessment_attempts_id_seq'::regclass);


--
-- Name: destination_evidence_assessment_claims id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_claims ALTER COLUMN id SET DEFAULT nextval('public.destination_evidence_assessment_claims_id_seq'::regclass);


--
-- Name: destination_evidence_assessments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessments ALTER COLUMN id SET DEFAULT nextval('public.destination_evidence_assessments_id_seq'::regclass);


--
-- Name: destination_evidence_claims id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_claims ALTER COLUMN id SET DEFAULT nextval('public.destination_evidence_claims_id_seq'::regclass);


--
-- Name: destination_evidence_verification_attempts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verification_attempts ALTER COLUMN id SET DEFAULT nextval('public.destination_evidence_verification_attempts_id_seq'::regclass);


--
-- Name: destination_evidence_verifications id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verifications ALTER COLUMN id SET DEFAULT nextval('public.destination_evidence_verifications_id_seq'::regclass);


--
-- Name: destination_local_evidence id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_local_evidence ALTER COLUMN id SET DEFAULT nextval('public.destination_local_evidence_id_seq'::regclass);


--
-- Name: destination_region_assignments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_region_assignments ALTER COLUMN id SET DEFAULT nextval('public.destination_region_assignments_id_seq'::regclass);


--
-- Name: destination_research_discoveries id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_discoveries ALTER COLUMN id SET DEFAULT nextval('public.destination_research_discoveries_id_seq'::regclass);


--
-- Name: destination_research_fallback_attempts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallback_attempts ALTER COLUMN id SET DEFAULT nextval('public.destination_research_fallback_attempts_id_seq'::regclass);


--
-- Name: destination_research_fallbacks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallbacks ALTER COLUMN id SET DEFAULT nextval('public.destination_research_fallbacks_id_seq'::regclass);


--
-- Name: destination_research_finalizations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_finalizations ALTER COLUMN id SET DEFAULT nextval('public.destination_research_finalizations_id_seq'::regclass);


--
-- Name: destination_research_runs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_runs ALTER COLUMN id SET DEFAULT nextval('public.destination_research_runs_id_seq'::regclass);


--
-- Name: destination_research_states id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_states ALTER COLUMN id SET DEFAULT nextval('public.destination_research_states_id_seq'::regclass);


--
-- Name: destination_source_evidence id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_source_evidence ALTER COLUMN id SET DEFAULT nextval('public.destination_source_evidence_id_seq'::regclass);


--
-- Name: destination_timely_candidates id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_candidates ALTER COLUMN id SET DEFAULT nextval('public.destination_timely_candidates_id_seq'::regclass);


--
-- Name: destination_timely_checks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_checks ALTER COLUMN id SET DEFAULT nextval('public.destination_timely_checks_id_seq'::regclass);


--
-- Name: destination_timely_editorials id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_editorials ALTER COLUMN id SET DEFAULT nextval('public.destination_timely_editorials_id_seq'::regclass);


--
-- Name: destination_timely_runs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_runs ALTER COLUMN id SET DEFAULT nextval('public.destination_timely_runs_id_seq'::regclass);


--
-- Name: destination_timely_tasks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_tasks ALTER COLUMN id SET DEFAULT nextval('public.destination_timely_tasks_id_seq'::regclass);


--
-- Name: destinations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destinations ALTER COLUMN id SET DEFAULT nextval('public.destinations_id_seq'::regclass);


--
-- Name: failed_jobs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.failed_jobs ALTER COLUMN id SET DEFAULT nextval('public.failed_jobs_id_seq'::regclass);


--
-- Name: jobs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.jobs ALTER COLUMN id SET DEFAULT nextval('public.jobs_id_seq'::regclass);


--
-- Name: migrations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.migrations ALTER COLUMN id SET DEFAULT nextval('public.migrations_id_seq'::regclass);


--
-- Name: property_ingestion_events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_ingestion_events ALTER COLUMN id SET DEFAULT nextval('public.property_ingestion_events_id_seq'::regclass);


--
-- Name: property_location_resolutions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_location_resolutions ALTER COLUMN id SET DEFAULT nextval('public.property_location_resolutions_id_seq'::regclass);


--
-- Name: property_snapshots id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_snapshots ALTER COLUMN id SET DEFAULT nextval('public.property_snapshots_id_seq'::regclass);


--
-- Name: provider_calls id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.provider_calls ALTER COLUMN id SET DEFAULT nextval('public.provider_calls_id_seq'::regclass);


--
-- Name: seo_content_plan_attempts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_attempts ALTER COLUMN id SET DEFAULT nextval('public.seo_content_plan_attempts_id_seq'::regclass);


--
-- Name: seo_content_plan_evaluations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations ALTER COLUMN id SET DEFAULT nextval('public.seo_content_plan_evaluations_id_seq'::regclass);


--
-- Name: seo_content_planning_policies id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_planning_policies ALTER COLUMN id SET DEFAULT nextval('public.seo_content_planning_policies_id_seq'::regclass);


--
-- Name: seo_content_plans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plans ALTER COLUMN id SET DEFAULT nextval('public.seo_content_plans_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Name: cache_locks cache_locks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cache_locks
    ADD CONSTRAINT cache_locks_pkey PRIMARY KEY (key);


--
-- Name: cache cache_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cache
    ADD CONSTRAINT cache_pkey PRIMARY KEY (key);


--
-- Name: content_article_days content_article_days_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_days
    ADD CONSTRAINT content_article_days_pkey PRIMARY KEY (id);


--
-- Name: content_article_days content_article_days_request_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_days
    ADD CONSTRAINT content_article_days_request_id_key UNIQUE (request_id);


--
-- Name: content_article_days content_article_days_source_system_source_property_id_sched_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_days
    ADD CONSTRAINT content_article_days_source_system_source_property_id_sched_key UNIQUE (source_system, source_property_id, scheduled_date);


--
-- Name: content_article_editorial_requests content_article_editorial_requests_finalization_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_editorial_requests
    ADD CONSTRAINT content_article_editorial_requests_finalization_id_key UNIQUE (finalization_id);


--
-- Name: content_article_editorial_requests content_article_editorial_requests_parent_evaluation_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_editorial_requests
    ADD CONSTRAINT content_article_editorial_requests_parent_evaluation_id_key UNIQUE (parent_evaluation_id);


--
-- Name: content_article_editorial_requests content_article_editorial_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_editorial_requests
    ADD CONSTRAINT content_article_editorial_requests_pkey PRIMARY KEY (id);


--
-- Name: content_article_option_advice content_article_option_advice_day_id_fingerprint_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_option_advice
    ADD CONSTRAINT content_article_option_advice_day_id_fingerprint_key UNIQUE (day_id, fingerprint);


--
-- Name: content_article_option_advice content_article_option_advice_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_option_advice
    ADD CONSTRAINT content_article_option_advice_pkey PRIMARY KEY (id);


--
-- Name: content_article_options content_article_options_day_id_topic_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_options
    ADD CONSTRAINT content_article_options_day_id_topic_key_key UNIQUE (day_id, topic_key);


--
-- Name: content_article_options content_article_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_options
    ADD CONSTRAINT content_article_options_pkey PRIMARY KEY (id);


--
-- Name: content_article_options content_article_options_request_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_options
    ADD CONSTRAINT content_article_options_request_id_key UNIQUE (request_id);


--
-- Name: content_article_reviews content_article_reviews_idempotency_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_reviews
    ADD CONSTRAINT content_article_reviews_idempotency_key_key UNIQUE (idempotency_key);


--
-- Name: content_article_reviews content_article_reviews_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_reviews
    ADD CONSTRAINT content_article_reviews_pkey PRIMARY KEY (id);


--
-- Name: content_article_topics content_article_topics_day_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_topics
    ADD CONSTRAINT content_article_topics_day_id_key UNIQUE (day_id);


--
-- Name: content_article_topics content_article_topics_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_topics
    ADD CONSTRAINT content_article_topics_pkey PRIMARY KEY (request_id);


--
-- Name: content_article_topics content_article_topics_source_system_source_property_id_top_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_topics
    ADD CONSTRAINT content_article_topics_source_system_source_property_id_top_key UNIQUE (source_system, source_property_id, topic_key);


--
-- Name: content_draft_groundings content_draft_groundings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_groundings
    ADD CONSTRAINT content_draft_groundings_pkey PRIMARY KEY (id);


--
-- Name: content_draft_link_intents content_draft_link_intents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_link_intents
    ADD CONSTRAINT content_draft_link_intents_pkey PRIMARY KEY (draft_id, "position");


--
-- Name: content_draft_local_groundings content_draft_local_groundings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_local_groundings
    ADD CONSTRAINT content_draft_local_groundings_pkey PRIMARY KEY (draft_id, section_position, paragraph_position, local_evidence_id);


--
-- Name: content_draft_review_events content_draft_review_events_idempotency_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_review_events
    ADD CONSTRAINT content_draft_review_events_idempotency_key_key UNIQUE (idempotency_key);


--
-- Name: content_draft_review_events content_draft_review_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_review_events
    ADD CONSTRAINT content_draft_review_events_pkey PRIMARY KEY (id);


--
-- Name: content_draft_sections content_draft_sections_draft_id_position_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_sections
    ADD CONSTRAINT content_draft_sections_draft_id_position_key UNIQUE (draft_id, "position");


--
-- Name: content_draft_sections content_draft_sections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_sections
    ADD CONSTRAINT content_draft_sections_pkey PRIMARY KEY (id);


--
-- Name: content_drafts content_drafts_attempt_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_attempt_id_key UNIQUE (attempt_id);


--
-- Name: content_drafts content_drafts_body_hash_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_body_hash_key UNIQUE (body_hash);


--
-- Name: content_drafts content_drafts_evaluation_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_evaluation_id_key UNIQUE (evaluation_id);


--
-- Name: content_drafts content_drafts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_pkey PRIMARY KEY (id);


--
-- Name: content_drafts content_drafts_request_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_request_id_key UNIQUE (request_id);


--
-- Name: content_editorial_revisions content_editorial_revisions_parent_revision_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_editorial_revisions
    ADD CONSTRAINT content_editorial_revisions_parent_revision_key UNIQUE (parent_draft_id, revision_number);


--
-- Name: content_editorial_revisions content_editorial_revisions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_editorial_revisions
    ADD CONSTRAINT content_editorial_revisions_pkey PRIMARY KEY (id);


--
-- Name: content_generation_attempts content_generation_attempts_evaluation_id_attempt_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_attempts
    ADD CONSTRAINT content_generation_attempts_evaluation_id_attempt_number_key UNIQUE (evaluation_id, attempt_number);


--
-- Name: content_generation_attempts content_generation_attempts_id_evaluation_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_attempts
    ADD CONSTRAINT content_generation_attempts_id_evaluation_id_key UNIQUE (id, evaluation_id);


--
-- Name: content_generation_attempts content_generation_attempts_input_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_attempts
    ADD CONSTRAINT content_generation_attempts_input_token_key UNIQUE (input_token);


--
-- Name: content_generation_attempts content_generation_attempts_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_attempts
    ADD CONSTRAINT content_generation_attempts_ownership_token_key UNIQUE (ownership_token);


--
-- Name: content_generation_attempts content_generation_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_attempts
    ADD CONSTRAINT content_generation_attempts_pkey PRIMARY KEY (id);


--
-- Name: content_generation_contexts content_generation_contexts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_contexts
    ADD CONSTRAINT content_generation_contexts_pkey PRIMARY KEY (request_id);


--
-- Name: content_generation_contexts content_generation_contexts_seo_plan_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_contexts
    ADD CONSTRAINT content_generation_contexts_seo_plan_id_key UNIQUE (seo_plan_id);


--
-- Name: content_generation_evaluations content_generation_evaluations_id_request_id_destination_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_evaluations
    ADD CONSTRAINT content_generation_evaluations_id_request_id_destination_id_key UNIQUE (id, request_id, destination_id);


--
-- Name: content_generation_evaluations content_generation_evaluations_id_request_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_evaluations
    ADD CONSTRAINT content_generation_evaluations_id_request_id_key UNIQUE (id, request_id);


--
-- Name: content_generation_evaluations content_generation_evaluations_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_evaluations
    ADD CONSTRAINT content_generation_evaluations_ownership_token_key UNIQUE (ownership_token);


--
-- Name: content_generation_evaluations content_generation_evaluations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_evaluations
    ADD CONSTRAINT content_generation_evaluations_pkey PRIMARY KEY (id);


--
-- Name: content_generation_evaluations content_generation_evaluations_request_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_evaluations
    ADD CONSTRAINT content_generation_evaluations_request_id_key UNIQUE (request_id);


--
-- Name: content_generation_inputs content_generation_inputs_input_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_inputs
    ADD CONSTRAINT content_generation_inputs_input_token_key UNIQUE (input_token);


--
-- Name: content_generation_inputs content_generation_inputs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_inputs
    ADD CONSTRAINT content_generation_inputs_pkey PRIMARY KEY (attempt_id);


--
-- Name: content_generation_policies content_generation_policies_fingerprint_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_policies
    ADD CONSTRAINT content_generation_policies_fingerprint_key UNIQUE (fingerprint);


--
-- Name: content_generation_policies content_generation_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_policies
    ADD CONSTRAINT content_generation_policies_pkey PRIMARY KEY (id);


--
-- Name: content_generation_policy_state content_generation_policy_state_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_policy_state
    ADD CONSTRAINT content_generation_policy_state_pkey PRIMARY KEY (singleton);


--
-- Name: content_generation_requests content_generation_requests_editorial_revision_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests
    ADD CONSTRAINT content_generation_requests_editorial_revision_id_key UNIQUE (editorial_revision_id);


--
-- Name: content_generation_requests content_generation_requests_id_destination_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests
    ADD CONSTRAINT content_generation_requests_id_destination_id_key UNIQUE (id, destination_id);


--
-- Name: content_generation_requests content_generation_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests
    ADD CONSTRAINT content_generation_requests_pkey PRIMARY KEY (id);


--
-- Name: content_generation_requests content_generation_requests_property_review_event_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests
    ADD CONSTRAINT content_generation_requests_property_review_event_id_key UNIQUE (property_review_event_id);


--
-- Name: content_inventory_items content_inventory_items_id_snapshot_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_items
    ADD CONSTRAINT content_inventory_items_id_snapshot_id_key UNIQUE (id, snapshot_id);


--
-- Name: content_inventory_items content_inventory_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_items
    ADD CONSTRAINT content_inventory_items_pkey PRIMARY KEY (id);


--
-- Name: content_inventory_items content_inventory_items_snapshot_id_external_content_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_items
    ADD CONSTRAINT content_inventory_items_snapshot_id_external_content_id_key UNIQUE (snapshot_id, external_content_id);


--
-- Name: content_inventory_scopes content_inventory_scopes_destination_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_scopes
    ADD CONSTRAINT content_inventory_scopes_destination_id_key UNIQUE (destination_id);


--
-- Name: content_inventory_scopes content_inventory_scopes_id_destination_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_scopes
    ADD CONSTRAINT content_inventory_scopes_id_destination_id_key UNIQUE (id, destination_id);


--
-- Name: content_inventory_scopes content_inventory_scopes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_scopes
    ADD CONSTRAINT content_inventory_scopes_pkey PRIMARY KEY (id);


--
-- Name: content_inventory_snapshots content_inventory_snapshots_id_scope_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_snapshots
    ADD CONSTRAINT content_inventory_snapshots_id_scope_id_key UNIQUE (id, scope_id);


--
-- Name: content_inventory_snapshots content_inventory_snapshots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_snapshots
    ADD CONSTRAINT content_inventory_snapshots_pkey PRIMARY KEY (id);


--
-- Name: content_inventory_snapshots content_inventory_snapshots_scope_id_source_version_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_snapshots
    ADD CONSTRAINT content_inventory_snapshots_scope_id_source_version_key UNIQUE (scope_id, source_version);


--
-- Name: content_local_guide_upgrade_results content_local_guide_upgrade_results_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrade_results
    ADD CONSTRAINT content_local_guide_upgrade_results_pkey PRIMARY KEY (upgrade_id);


--
-- Name: content_local_guide_upgrade_results content_local_guide_upgrade_results_request_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrade_results
    ADD CONSTRAINT content_local_guide_upgrade_results_request_id_key UNIQUE (request_id);


--
-- Name: content_local_guide_upgrades content_local_guide_upgrades_idempotency_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrades
    ADD CONSTRAINT content_local_guide_upgrades_idempotency_key_key UNIQUE (idempotency_key);


--
-- Name: content_local_guide_upgrades content_local_guide_upgrades_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrades
    ADD CONSTRAINT content_local_guide_upgrades_pkey PRIMARY KEY (id);


--
-- Name: content_local_guide_upgrades content_local_guide_upgrades_property_snapshot_id_policy_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrades
    ADD CONSTRAINT content_local_guide_upgrades_property_snapshot_id_policy_id_key UNIQUE (property_snapshot_id, policy_id);


--
-- Name: content_local_research_demands content_local_research_demands_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_research_demands
    ADD CONSTRAINT content_local_research_demands_pkey PRIMARY KEY (property_snapshot_id);


--
-- Name: content_opportunities content_opportunities_evaluation_id_content_type_target_exi_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunities
    ADD CONSTRAINT content_opportunities_evaluation_id_content_type_target_exi_key UNIQUE (evaluation_id, content_type, target_existing_content_id);


--
-- Name: content_opportunities content_opportunities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunities
    ADD CONSTRAINT content_opportunities_pkey PRIMARY KEY (id);


--
-- Name: content_opportunities content_opportunities_subject_fingerprint_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunities
    ADD CONSTRAINT content_opportunities_subject_fingerprint_key UNIQUE (subject_fingerprint);


--
-- Name: content_opportunity_attempts content_opportunity_attempts_evaluation_id_attempt_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_attempts
    ADD CONSTRAINT content_opportunity_attempts_evaluation_id_attempt_number_key UNIQUE (evaluation_id, attempt_number);


--
-- Name: content_opportunity_attempts content_opportunity_attempts_id_evaluation_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_attempts
    ADD CONSTRAINT content_opportunity_attempts_id_evaluation_id_key UNIQUE (id, evaluation_id);


--
-- Name: content_opportunity_attempts content_opportunity_attempts_input_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_attempts
    ADD CONSTRAINT content_opportunity_attempts_input_token_key UNIQUE (input_token);


--
-- Name: content_opportunity_attempts content_opportunity_attempts_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_attempts
    ADD CONSTRAINT content_opportunity_attempts_ownership_token_key UNIQUE (ownership_token);


--
-- Name: content_opportunity_attempts content_opportunity_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_attempts
    ADD CONSTRAINT content_opportunity_attempts_pkey PRIMARY KEY (id);


--
-- Name: content_opportunity_evaluations content_opportunity_evaluatio_id_finalization_id_destinatio_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evaluations
    ADD CONSTRAINT content_opportunity_evaluatio_id_finalization_id_destinatio_key UNIQUE (id, finalization_id, destination_id);


--
-- Name: content_opportunity_evaluations content_opportunity_evaluations_editorial_request_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evaluations
    ADD CONSTRAINT content_opportunity_evaluations_editorial_request_id_key UNIQUE (editorial_request_id);


--
-- Name: content_opportunity_evaluations content_opportunity_evaluations_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evaluations
    ADD CONSTRAINT content_opportunity_evaluations_ownership_token_key UNIQUE (ownership_token);


--
-- Name: content_opportunity_evaluations content_opportunity_evaluations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evaluations
    ADD CONSTRAINT content_opportunity_evaluations_pkey PRIMARY KEY (id);


--
-- Name: content_opportunity_evidence content_opportunity_evidence_opportunity_id_assessment_deci_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evidence
    ADD CONSTRAINT content_opportunity_evidence_opportunity_id_assessment_deci_key UNIQUE (opportunity_id, assessment_decision_id);


--
-- Name: content_opportunity_evidence content_opportunity_evidence_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evidence
    ADD CONSTRAINT content_opportunity_evidence_pkey PRIMARY KEY (opportunity_id, evidence_claim_id);


--
-- Name: content_opportunity_inputs content_opportunity_inputs_input_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_inputs
    ADD CONSTRAINT content_opportunity_inputs_input_token_key UNIQUE (input_token);


--
-- Name: content_opportunity_inputs content_opportunity_inputs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_inputs
    ADD CONSTRAINT content_opportunity_inputs_pkey PRIMARY KEY (attempt_id);


--
-- Name: content_property_draft_contexts content_property_draft_contexts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_property_draft_contexts
    ADD CONSTRAINT content_property_draft_contexts_pkey PRIMARY KEY (request_id);


--
-- Name: content_property_freshness_events content_property_freshness_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_property_freshness_events
    ADD CONSTRAINT content_property_freshness_events_pkey PRIMARY KEY (id);


--
-- Name: content_retrospective_articles content_retrospective_articles_day_attempt; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_retrospective_articles
    ADD CONSTRAINT content_retrospective_articles_day_attempt UNIQUE (source_system, source_property_id, edition_date, attempt);


--
-- Name: content_retrospective_articles content_retrospective_articles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_retrospective_articles
    ADD CONSTRAINT content_retrospective_articles_pkey PRIMARY KEY (id);


--
-- Name: content_semantic_candidates content_semantic_candidates_attempt_id_purpose_check_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_candidates
    ADD CONSTRAINT content_semantic_candidates_attempt_id_purpose_check_number_key UNIQUE (attempt_id, purpose, check_number);


--
-- Name: content_semantic_candidates content_semantic_candidates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_candidates
    ADD CONSTRAINT content_semantic_candidates_pkey PRIMARY KEY (id);


--
-- Name: content_semantic_decisions content_semantic_decisions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_decisions
    ADD CONSTRAINT content_semantic_decisions_pkey PRIMARY KEY (candidate_id);


--
-- Name: content_semantic_remediations content_semantic_remediations_draft_id_verifier_version_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_remediations
    ADD CONSTRAINT content_semantic_remediations_draft_id_verifier_version_key UNIQUE (draft_id, verifier_version);


--
-- Name: content_semantic_remediations content_semantic_remediations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_remediations
    ADD CONSTRAINT content_semantic_remediations_pkey PRIMARY KEY (id);


--
-- Name: content_semantic_remediations content_semantic_remediations_request_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_remediations
    ADD CONSTRAINT content_semantic_remediations_request_id_key UNIQUE (request_id);


--
-- Name: content_semantic_remediations content_semantic_remediations_review_event_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_remediations
    ADD CONSTRAINT content_semantic_remediations_review_event_id_key UNIQUE (review_event_id);


--
-- Name: content_studio_access_grants content_studio_access_grants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_studio_access_grants
    ADD CONSTRAINT content_studio_access_grants_pkey PRIMARY KEY (id);


--
-- Name: content_studio_account_grants content_studio_account_grants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_studio_account_grants
    ADD CONSTRAINT content_studio_account_grants_pkey PRIMARY KEY (grant_id);


--
-- Name: content_studio_accounts content_studio_accounts_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_studio_accounts
    ADD CONSTRAINT content_studio_accounts_email_key UNIQUE (email);


--
-- Name: content_studio_accounts content_studio_accounts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_studio_accounts
    ADD CONSTRAINT content_studio_accounts_pkey PRIMARY KEY (id);


--
-- Name: content_studio_invitations content_studio_invitations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_studio_invitations
    ADD CONSTRAINT content_studio_invitations_pkey PRIMARY KEY (id);


--
-- Name: content_studio_invitations content_studio_invitations_token_hash_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_studio_invitations
    ADD CONSTRAINT content_studio_invitations_token_hash_key UNIQUE (token_hash);


--
-- Name: destination_research_discoveries destination_discovery_run_phase_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_discoveries
    ADD CONSTRAINT destination_discovery_run_phase_unique UNIQUE (research_run_id, phase);


--
-- Name: destination_evidence_assessment_attempts destination_evidence_assessmen_assessment_id_attempt_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_attempts
    ADD CONSTRAINT destination_evidence_assessmen_assessment_id_attempt_number_key UNIQUE (assessment_id, attempt_number);


--
-- Name: destination_evidence_assessment_attempts destination_evidence_assessment_attempts_input_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_attempts
    ADD CONSTRAINT destination_evidence_assessment_attempts_input_token_key UNIQUE (input_token);


--
-- Name: destination_evidence_assessment_attempts destination_evidence_assessment_attempts_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_attempts
    ADD CONSTRAINT destination_evidence_assessment_attempts_ownership_token_key UNIQUE (ownership_token);


--
-- Name: destination_evidence_assessment_attempts destination_evidence_assessment_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_attempts
    ADD CONSTRAINT destination_evidence_assessment_attempts_pkey PRIMARY KEY (id);


--
-- Name: destination_evidence_assessment_claims destination_evidence_assessment_cl_assessment_id_claim_hash_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_claims
    ADD CONSTRAINT destination_evidence_assessment_cl_assessment_id_claim_hash_key UNIQUE (assessment_id, claim_hash);


--
-- Name: destination_evidence_assessment_claims destination_evidence_assessment_claims_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_claims
    ADD CONSTRAINT destination_evidence_assessment_claims_pkey PRIMARY KEY (id);


--
-- Name: destination_evidence_assessment_inputs destination_evidence_assessment_inputs_input_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_inputs
    ADD CONSTRAINT destination_evidence_assessment_inputs_input_token_key UNIQUE (input_token);


--
-- Name: destination_evidence_assessment_inputs destination_evidence_assessment_inputs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_inputs
    ADD CONSTRAINT destination_evidence_assessment_inputs_pkey PRIMARY KEY (attempt_id);


--
-- Name: destination_evidence_assessments destination_evidence_assessments_discovery_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessments
    ADD CONSTRAINT destination_evidence_assessments_discovery_id_key UNIQUE (discovery_id);


--
-- Name: destination_evidence_assessments destination_evidence_assessments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessments
    ADD CONSTRAINT destination_evidence_assessments_pkey PRIMARY KEY (id);


--
-- Name: destination_evidence_assessments destination_evidence_assessments_verification_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessments
    ADD CONSTRAINT destination_evidence_assessments_verification_id_key UNIQUE (verification_id);


--
-- Name: destination_evidence_claims destination_evidence_claims_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_claims
    ADD CONSTRAINT destination_evidence_claims_pkey PRIMARY KEY (id);


--
-- Name: destination_evidence_claims destination_evidence_claims_source_evidence_id_claim_hash_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_claims
    ADD CONSTRAINT destination_evidence_claims_source_evidence_id_claim_hash_key UNIQUE (source_evidence_id, claim_hash);


--
-- Name: destination_evidence_recoveries destination_evidence_recoveries_discovery_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_recoveries
    ADD CONSTRAINT destination_evidence_recoveries_discovery_id_key UNIQUE (discovery_id);


--
-- Name: destination_evidence_recoveries destination_evidence_recoveries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_recoveries
    ADD CONSTRAINT destination_evidence_recoveries_pkey PRIMARY KEY (id);


--
-- Name: destination_evidence_recoveries destination_evidence_recoveries_verification_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_recoveries
    ADD CONSTRAINT destination_evidence_recoveries_verification_id_key UNIQUE (verification_id);


--
-- Name: destination_evidence_verifications destination_evidence_verifica_id_discovery_id_destination_i_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verifications
    ADD CONSTRAINT destination_evidence_verifica_id_discovery_id_destination_i_key UNIQUE (id, discovery_id, destination_id, research_run_id);


--
-- Name: destination_evidence_verification_attempts destination_evidence_verifica_id_verification_id_ownership__key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verification_attempts
    ADD CONSTRAINT destination_evidence_verifica_id_verification_id_ownership__key UNIQUE (id, verification_id, ownership_token);


--
-- Name: destination_evidence_verification_attempts destination_evidence_verificat_verification_id_claim_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verification_attempts
    ADD CONSTRAINT destination_evidence_verificat_verification_id_claim_number_key UNIQUE (verification_id, claim_number);


--
-- Name: destination_evidence_verification_attempts destination_evidence_verification_attempts_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verification_attempts
    ADD CONSTRAINT destination_evidence_verification_attempts_ownership_token_key UNIQUE (ownership_token);


--
-- Name: destination_evidence_verification_attempts destination_evidence_verification_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verification_attempts
    ADD CONSTRAINT destination_evidence_verification_attempts_pkey PRIMARY KEY (id);


--
-- Name: destination_evidence_verifications destination_evidence_verifications_discovery_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verifications
    ADD CONSTRAINT destination_evidence_verifications_discovery_id_key UNIQUE (discovery_id);


--
-- Name: destination_evidence_verifications destination_evidence_verifications_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verifications
    ADD CONSTRAINT destination_evidence_verifications_ownership_token_key UNIQUE (ownership_token);


--
-- Name: destination_evidence_verifications destination_evidence_verifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verifications
    ADD CONSTRAINT destination_evidence_verifications_pkey PRIMARY KEY (id);


--
-- Name: destination_local_evidence_checks destination_local_evidence_checks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_local_evidence_checks
    ADD CONSTRAINT destination_local_evidence_checks_pkey PRIMARY KEY (source_evidence_id);


--
-- Name: destination_local_evidence destination_local_evidence_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_local_evidence
    ADD CONSTRAINT destination_local_evidence_pkey PRIMARY KEY (id);


--
-- Name: destination_local_evidence destination_local_evidence_source_evidence_id_identity_key__key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_local_evidence
    ADD CONSTRAINT destination_local_evidence_source_evidence_id_identity_key__key UNIQUE (source_evidence_id, identity_key, category);


--
-- Name: destination_region_assignments destination_region_assignments_destination_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_region_assignments
    ADD CONSTRAINT destination_region_assignments_destination_id_key UNIQUE (destination_id);


--
-- Name: destination_region_assignments destination_region_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_region_assignments
    ADD CONSTRAINT destination_region_assignments_pkey PRIMARY KEY (id);


--
-- Name: destination_research_discoveries destination_research_discoveries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_discoveries
    ADD CONSTRAINT destination_research_discoveries_pkey PRIMARY KEY (id);


--
-- Name: destination_research_fallback_attempts destination_research_fallback_a_fallback_id_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallback_attempts
    ADD CONSTRAINT destination_research_fallback_a_fallback_id_ownership_token_key UNIQUE (fallback_id, ownership_token);


--
-- Name: destination_research_fallback_attempts destination_research_fallback_at_fallback_id_attempt_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallback_attempts
    ADD CONSTRAINT destination_research_fallback_at_fallback_id_attempt_number_key UNIQUE (fallback_id, attempt_number);


--
-- Name: destination_research_fallback_attempts destination_research_fallback_attempts_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallback_attempts
    ADD CONSTRAINT destination_research_fallback_attempts_ownership_token_key UNIQUE (ownership_token);


--
-- Name: destination_research_fallback_attempts destination_research_fallback_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallback_attempts
    ADD CONSTRAINT destination_research_fallback_attempts_pkey PRIMARY KEY (id);


--
-- Name: destination_research_fallbacks destination_research_fallback_id_destination_id_research_ru_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallbacks
    ADD CONSTRAINT destination_research_fallback_id_destination_id_research_ru_key UNIQUE (id, destination_id, research_run_id);


--
-- Name: destination_research_fallbacks destination_research_fallbacks_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallbacks
    ADD CONSTRAINT destination_research_fallbacks_ownership_token_key UNIQUE (ownership_token);


--
-- Name: destination_research_fallbacks destination_research_fallbacks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallbacks
    ADD CONSTRAINT destination_research_fallbacks_pkey PRIMARY KEY (id);


--
-- Name: destination_research_fallbacks destination_research_fallbacks_primary_assessment_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallbacks
    ADD CONSTRAINT destination_research_fallbacks_primary_assessment_id_key UNIQUE (primary_assessment_id);


--
-- Name: destination_research_fallbacks destination_research_fallbacks_research_run_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallbacks
    ADD CONSTRAINT destination_research_fallbacks_research_run_id_key UNIQUE (research_run_id);


--
-- Name: destination_research_finalizations destination_research_finalizations_assessment_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_finalizations
    ADD CONSTRAINT destination_research_finalizations_assessment_id_key UNIQUE (assessment_id);


--
-- Name: destination_research_finalizations destination_research_finalizations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_finalizations
    ADD CONSTRAINT destination_research_finalizations_pkey PRIMARY KEY (id);


--
-- Name: destination_research_finalizations destination_research_finalizations_research_run_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_finalizations
    ADD CONSTRAINT destination_research_finalizations_research_run_id_key UNIQUE (research_run_id);


--
-- Name: destination_research_recoveries destination_research_recoveries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_recoveries
    ADD CONSTRAINT destination_research_recoveries_pkey PRIMARY KEY (id);


--
-- Name: destination_research_recoveries destination_research_recoveries_research_run_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_recoveries
    ADD CONSTRAINT destination_research_recoveries_research_run_id_key UNIQUE (research_run_id);


--
-- Name: destination_research_runs destination_research_runs_evidence_recovery_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_runs
    ADD CONSTRAINT destination_research_runs_evidence_recovery_id_key UNIQUE (evidence_recovery_id);


--
-- Name: destination_research_runs destination_research_runs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_runs
    ADD CONSTRAINT destination_research_runs_pkey PRIMARY KEY (id);


--
-- Name: destination_research_runs destination_research_runs_run_token_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_runs
    ADD CONSTRAINT destination_research_runs_run_token_unique UNIQUE (run_token);


--
-- Name: destination_research_states destination_research_states_destination_id_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_states
    ADD CONSTRAINT destination_research_states_destination_id_unique UNIQUE (destination_id);


--
-- Name: destination_research_states destination_research_states_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_states
    ADD CONSTRAINT destination_research_states_pkey PRIMARY KEY (id);


--
-- Name: destination_source_evidence destination_source_evidence_id_verification_id_destination__key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_source_evidence
    ADD CONSTRAINT destination_source_evidence_id_verification_id_destination__key UNIQUE (id, verification_id, destination_id);


--
-- Name: destination_source_evidence destination_source_evidence_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_source_evidence
    ADD CONSTRAINT destination_source_evidence_pkey PRIMARY KEY (id);


--
-- Name: destination_source_evidence destination_source_evidence_verification_id_candidate_index_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_source_evidence
    ADD CONSTRAINT destination_source_evidence_verification_id_candidate_index_key UNIQUE (verification_id, candidate_index);


--
-- Name: destination_timely_candidates destination_timely_candidates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_candidates
    ADD CONSTRAINT destination_timely_candidates_pkey PRIMARY KEY (id);


--
-- Name: destination_timely_candidates destination_timely_candidates_run_id_url_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_candidates
    ADD CONSTRAINT destination_timely_candidates_run_id_url_key UNIQUE (run_id, url);


--
-- Name: destination_timely_checks destination_timely_checks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_checks
    ADD CONSTRAINT destination_timely_checks_pkey PRIMARY KEY (id);


--
-- Name: destination_timely_checks destination_timely_checks_task_id_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_checks
    ADD CONSTRAINT destination_timely_checks_task_id_ownership_token_key UNIQUE (task_id, ownership_token);


--
-- Name: destination_timely_editorials destination_timely_editorials_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_editorials
    ADD CONSTRAINT destination_timely_editorials_pkey PRIMARY KEY (id);


--
-- Name: destination_timely_runs destination_timely_runs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_runs
    ADD CONSTRAINT destination_timely_runs_pkey PRIMARY KEY (id);


--
-- Name: destination_timely_tasks destination_timely_tasks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_tasks
    ADD CONSTRAINT destination_timely_tasks_pkey PRIMARY KEY (id);


--
-- Name: destination_timely_tasks destination_timely_tasks_run_id_url_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_tasks
    ADD CONSTRAINT destination_timely_tasks_run_id_url_key UNIQUE (run_id, url);


--
-- Name: destinations destinations_canonical_key_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destinations
    ADD CONSTRAINT destinations_canonical_key_unique UNIQUE (canonical_key);


--
-- Name: destinations destinations_coordinate_bounds; Type: CHECK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE public.destinations
    ADD CONSTRAINT destinations_coordinate_bounds CHECK ((((latitude IS NULL) OR ((latitude >= ('-90'::integer)::numeric) AND (latitude <= (90)::numeric))) AND ((longitude IS NULL) OR ((longitude >= ('-180'::integer)::numeric) AND (longitude <= (180)::numeric))))) NOT VALID;


--
-- Name: destinations destinations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destinations
    ADD CONSTRAINT destinations_pkey PRIMARY KEY (id);


--
-- Name: destinations destinations_public_id_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destinations
    ADD CONSTRAINT destinations_public_id_unique UNIQUE (public_id);


--
-- Name: destination_research_discoveries discovery_exact_evidence_origin; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_discoveries
    ADD CONSTRAINT discovery_exact_evidence_origin UNIQUE (id, destination_id, research_run_id);


--
-- Name: evidence_provider_cooldowns evidence_provider_cooldowns_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.evidence_provider_cooldowns
    ADD CONSTRAINT evidence_provider_cooldowns_pkey PRIMARY KEY (provider);


--
-- Name: destination_evidence_verifications evidence_verification_id_destination_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verifications
    ADD CONSTRAINT evidence_verification_id_destination_unique UNIQUE (id, destination_id);


--
-- Name: failed_jobs failed_jobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.failed_jobs
    ADD CONSTRAINT failed_jobs_pkey PRIMARY KEY (id);


--
-- Name: failed_jobs failed_jobs_uuid_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.failed_jobs
    ADD CONSTRAINT failed_jobs_uuid_unique UNIQUE (uuid);


--
-- Name: job_batches job_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_batches
    ADD CONSTRAINT job_batches_pkey PRIMARY KEY (id);


--
-- Name: jobs jobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.jobs
    ADD CONSTRAINT jobs_pkey PRIMARY KEY (id);


--
-- Name: migrations migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.migrations
    ADD CONSTRAINT migrations_pkey PRIMARY KEY (id);


--
-- Name: password_reset_tokens password_reset_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.password_reset_tokens
    ADD CONSTRAINT password_reset_tokens_pkey PRIMARY KEY (email);


--
-- Name: property_ingestion_events property_ingestion_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_ingestion_events
    ADD CONSTRAINT property_ingestion_events_pkey PRIMARY KEY (id);


--
-- Name: property_ingestion_events property_ingestion_source_version_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_ingestion_events
    ADD CONSTRAINT property_ingestion_source_version_unique UNIQUE (source_system, source_property_id, source_updated_at);


--
-- Name: property_location_resolutions property_location_resolution_source_version_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_location_resolutions
    ADD CONSTRAINT property_location_resolution_source_version_unique UNIQUE (source_system, source_property_id, source_updated_at);


--
-- Name: property_location_resolutions property_location_resolutions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_location_resolutions
    ADD CONSTRAINT property_location_resolutions_pkey PRIMARY KEY (id);


--
-- Name: property_snapshots property_snapshots_coordinate_bounds; Type: CHECK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE public.property_snapshots
    ADD CONSTRAINT property_snapshots_coordinate_bounds CHECK ((((latitude IS NULL) OR ((latitude >= ('-90'::integer)::numeric) AND (latitude <= (90)::numeric))) AND ((longitude IS NULL) OR ((longitude >= ('-180'::integer)::numeric) AND (longitude <= (180)::numeric))))) NOT VALID;


--
-- Name: property_snapshots property_snapshots_ingestion_reference_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_snapshots
    ADD CONSTRAINT property_snapshots_ingestion_reference_unique UNIQUE (id, source_system, source_property_id, destination_id);


--
-- Name: property_snapshots property_snapshots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_snapshots
    ADD CONSTRAINT property_snapshots_pkey PRIMARY KEY (id);


--
-- Name: property_snapshots property_snapshots_public_id_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_snapshots
    ADD CONSTRAINT property_snapshots_public_id_unique UNIQUE (public_id);


--
-- Name: property_snapshots property_snapshots_valid_content; Type: CHECK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE public.property_snapshots
    ADD CONSTRAINT property_snapshots_valid_content CHECK (((btrim((source_system)::text) <> ''::text) AND (btrim((source_property_id)::text) <> ''::text) AND (snapshot_hash ~ '^[a-fA-F0-9]{64}$'::text) AND ((bedrooms IS NULL) OR (bedrooms >= 0)) AND ((bathrooms IS NULL) OR (bathrooms >= (0)::numeric)) AND ((guest_capacity IS NULL) OR (guest_capacity >= 0)) AND ((nightly_price IS NULL) OR (nightly_price >= (0)::numeric)))) NOT VALID;


--
-- Name: provider_calls provider_calls_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.provider_calls
    ADD CONSTRAINT provider_calls_pkey PRIMARY KEY (id);


--
-- Name: provider_usage_days provider_usage_days_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.provider_usage_days
    ADD CONSTRAINT provider_usage_days_pkey PRIMARY KEY (day);


--
-- Name: seo_content_plan_attempts seo_content_plan_attempts_evaluation_id_attempt_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_attempts
    ADD CONSTRAINT seo_content_plan_attempts_evaluation_id_attempt_number_key UNIQUE (evaluation_id, attempt_number);


--
-- Name: seo_content_plan_attempts seo_content_plan_attempts_id_evaluation_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_attempts
    ADD CONSTRAINT seo_content_plan_attempts_id_evaluation_id_key UNIQUE (id, evaluation_id);


--
-- Name: seo_content_plan_attempts seo_content_plan_attempts_input_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_attempts
    ADD CONSTRAINT seo_content_plan_attempts_input_token_key UNIQUE (input_token);


--
-- Name: seo_content_plan_attempts seo_content_plan_attempts_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_attempts
    ADD CONSTRAINT seo_content_plan_attempts_ownership_token_key UNIQUE (ownership_token);


--
-- Name: seo_content_plan_attempts seo_content_plan_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_attempts
    ADD CONSTRAINT seo_content_plan_attempts_pkey PRIMARY KEY (id);


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_id_opportunity_id_destination__key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations
    ADD CONSTRAINT seo_content_plan_evaluations_id_opportunity_id_destination__key UNIQUE (id, opportunity_id, destination_id);


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_ownership_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations
    ADD CONSTRAINT seo_content_plan_evaluations_ownership_token_key UNIQUE (ownership_token);


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations
    ADD CONSTRAINT seo_content_plan_evaluations_pkey PRIMARY KEY (id);


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_supersedes_evaluation_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations
    ADD CONSTRAINT seo_content_plan_evaluations_supersedes_evaluation_id_key UNIQUE (supersedes_evaluation_id);


--
-- Name: seo_content_plan_evidence seo_content_plan_evidence_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evidence
    ADD CONSTRAINT seo_content_plan_evidence_pkey PRIMARY KEY (plan_id, field_path, evidence_claim_id);


--
-- Name: seo_content_plan_faq_questions seo_content_plan_faq_questions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_faq_questions
    ADD CONSTRAINT seo_content_plan_faq_questions_pkey PRIMARY KEY (plan_id, "position");


--
-- Name: seo_content_plan_faq_questions seo_content_plan_faq_questions_plan_id_normalized_text_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_faq_questions
    ADD CONSTRAINT seo_content_plan_faq_questions_plan_id_normalized_text_key UNIQUE (plan_id, normalized_text);


--
-- Name: seo_content_plan_inputs seo_content_plan_inputs_input_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_inputs
    ADD CONSTRAINT seo_content_plan_inputs_input_token_key UNIQUE (input_token);


--
-- Name: seo_content_plan_inputs seo_content_plan_inputs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_inputs
    ADD CONSTRAINT seo_content_plan_inputs_pkey PRIMARY KEY (attempt_id);


--
-- Name: seo_content_plan_sections seo_content_plan_sections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_sections
    ADD CONSTRAINT seo_content_plan_sections_pkey PRIMARY KEY (plan_id, "position");


--
-- Name: seo_content_plan_topics seo_content_plan_topics_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_topics
    ADD CONSTRAINT seo_content_plan_topics_pkey PRIMARY KEY (plan_id, "position");


--
-- Name: seo_content_plan_topics seo_content_plan_topics_plan_id_normalized_text_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_topics
    ADD CONSTRAINT seo_content_plan_topics_plan_id_normalized_text_key UNIQUE (plan_id, normalized_text);


--
-- Name: seo_content_planning_policies seo_content_planning_policies_fingerprint_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_planning_policies
    ADD CONSTRAINT seo_content_planning_policies_fingerprint_key UNIQUE (fingerprint);


--
-- Name: seo_content_planning_policies seo_content_planning_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_planning_policies
    ADD CONSTRAINT seo_content_planning_policies_pkey PRIMARY KEY (id);


--
-- Name: seo_content_planning_policy_state seo_content_planning_policy_state_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_planning_policy_state
    ADD CONSTRAINT seo_content_planning_policy_state_pkey PRIMARY KEY (id);


--
-- Name: seo_content_plans seo_content_plans_attempt_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plans
    ADD CONSTRAINT seo_content_plans_attempt_id_key UNIQUE (attempt_id);


--
-- Name: seo_content_plans seo_content_plans_evaluation_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plans
    ADD CONSTRAINT seo_content_plans_evaluation_id_key UNIQUE (evaluation_id);


--
-- Name: seo_content_plans seo_content_plans_id_opportunity_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plans
    ADD CONSTRAINT seo_content_plans_id_opportunity_id_key UNIQUE (id, opportunity_id);


--
-- Name: seo_content_plans seo_content_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plans
    ADD CONSTRAINT seo_content_plans_pkey PRIMARY KEY (id);


--
-- Name: sessions sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT sessions_pkey PRIMARY KEY (id);


--
-- Name: destination_timely_editorials timely_editorial_policy_version; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_editorials
    ADD CONSTRAINT timely_editorial_policy_version UNIQUE (run_id, policy_hash);


--
-- Name: users users_email_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_email_unique UNIQUE (email);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: article_topics_destination; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX article_topics_destination ON public.content_article_topics USING btree (destination_id, created_at DESC);


--
-- Name: cache_expiration_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX cache_expiration_index ON public.cache USING btree (expiration);


--
-- Name: cache_locks_expiration_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX cache_locks_expiration_index ON public.cache_locks USING btree (expiration);


--
-- Name: content_article_option_advice_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX content_article_option_advice_status ON public.content_article_option_advice USING btree (status, retry_at);


--
-- Name: content_article_options_day_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX content_article_options_day_status ON public.content_article_options USING btree (day_id, status);


--
-- Name: content_article_reviews_draft; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX content_article_reviews_draft ON public.content_article_reviews USING btree (draft_id, id);


--
-- Name: content_draft_grounding_claim_uq; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX content_draft_grounding_claim_uq ON public.content_draft_groundings USING btree (draft_id, section_position, paragraph_position, evidence_claim_id) WHERE (evidence_claim_id IS NOT NULL);


--
-- Name: content_draft_grounding_fact_uq; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX content_draft_grounding_fact_uq ON public.content_draft_groundings USING btree (draft_id, section_position, paragraph_position, property_fact_path) WHERE (property_fact_path IS NOT NULL);


--
-- Name: content_drafts_destination_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX content_drafts_destination_idx ON public.content_drafts USING btree (destination_id, created_at, id);


--
-- Name: content_drafts_property_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX content_drafts_property_idx ON public.content_drafts USING btree (property_snapshot_id, id) WHERE (property_snapshot_id IS NOT NULL);


--
-- Name: content_freshness_latest; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX content_freshness_latest ON public.content_property_freshness_events USING btree (property_snapshot_id, id DESC);


--
-- Name: content_generation_dispatch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX content_generation_dispatch_idx ON public.content_generation_evaluations USING btree (status, retry_at, id);


--
-- Name: content_generation_one_opportunity; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX content_generation_one_opportunity ON public.content_generation_requests USING btree (opportunity_id) WHERE (((request_kind)::text = 'opportunity'::text) AND (editorial_revision_id IS NULL));


--
-- Name: content_generation_one_property_snapshot; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX content_generation_one_property_snapshot ON public.content_generation_requests USING btree (property_snapshot_id) WHERE (((request_kind)::text = 'property'::text) AND (property_review_event_id IS NULL));


--
-- Name: content_generation_one_running_attempt; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX content_generation_one_running_attempt ON public.content_generation_attempts USING btree (evaluation_id) WHERE ((status)::text = 'running'::text);


--
-- Name: content_generation_one_running_destination; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX content_generation_one_running_destination ON public.content_generation_evaluations USING btree (destination_id) WHERE ((status)::text = 'running'::text);


--
-- Name: content_generation_property_identity; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX content_generation_property_identity ON public.content_generation_requests USING btree (property_source_system, property_source_id, id) WHERE ((request_kind)::text = 'property'::text);


--
-- Name: content_retrospective_articles_one_ready; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX content_retrospective_articles_one_ready ON public.content_retrospective_articles USING btree (source_system, source_property_id, edition_date) WHERE ((status)::text = 'ready'::text);


--
-- Name: content_review_draft_latest; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX content_review_draft_latest ON public.content_draft_review_events USING btree (draft_id, id DESC);


--
-- Name: destination_discovery_pending_unique; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX destination_discovery_pending_unique ON public.destination_research_discoveries USING btree (destination_id) WHERE verification_pending;


--
-- Name: destination_evidence_assessment_attempt_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_evidence_assessment_attempt_idx ON public.destination_evidence_assessment_attempts USING btree (assessment_id, status);


--
-- Name: destination_evidence_assessment_claim_classification_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_evidence_assessment_claim_classification_idx ON public.destination_evidence_assessment_claims USING btree (assessment_id, classification);


--
-- Name: destination_evidence_assessment_claim_verification_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_evidence_assessment_claim_verification_idx ON public.destination_evidence_assessment_claims USING btree (verification_id, claim_hash);


--
-- Name: destination_evidence_assessment_destination_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_evidence_assessment_destination_idx ON public.destination_evidence_assessments USING btree (destination_id, created_at);


--
-- Name: destination_evidence_assessment_dispatch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_evidence_assessment_dispatch_idx ON public.destination_evidence_assessments USING btree (status, retry_at, created_at);


--
-- Name: destination_evidence_one_running_assessment_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX destination_evidence_one_running_assessment_idx ON public.destination_evidence_assessments USING btree (destination_id) WHERE ((status)::text = 'running'::text);


--
-- Name: destination_research_active_token_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX destination_research_active_token_idx ON public.destination_research_states USING btree (run_token) WHERE (run_token IS NOT NULL);


--
-- Name: destination_research_assessment_verification_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_research_assessment_verification_idx ON public.destination_research_states USING btree (assessment_verification_id);


--
-- Name: destination_research_lease_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_research_lease_idx ON public.destination_research_states USING btree (status, lease_expires_at);


--
-- Name: destination_research_one_running_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX destination_research_one_running_idx ON public.destination_research_runs USING btree (destination_id) WHERE ((status)::text = 'running'::text);


--
-- Name: destination_research_runs_destination_id_started_at_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_research_runs_destination_id_started_at_index ON public.destination_research_runs USING btree (destination_id, started_at);


--
-- Name: destination_research_runs_status_started_at_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_research_runs_status_started_at_index ON public.destination_research_runs USING btree (status, started_at);


--
-- Name: destination_research_states_next_research_at_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_research_states_next_research_at_index ON public.destination_research_states USING btree (next_research_at);


--
-- Name: destination_research_states_retry_at_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destination_research_states_retry_at_index ON public.destination_research_states USING btree (retry_at);


--
-- Name: destinations_country_code_slug_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destinations_country_code_slug_index ON public.destinations USING btree (country_code, slug);


--
-- Name: destinations_location_gist_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destinations_location_gist_idx ON public.destinations USING gist (location);


--
-- Name: destinations_location_type_status_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destinations_location_type_status_index ON public.destinations USING btree (location_type, status);


--
-- Name: destinations_parent_destination_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX destinations_parent_destination_id_index ON public.destinations USING btree (parent_destination_id);


--
-- Name: discovery_fallback_execution_unique; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX discovery_fallback_execution_unique ON public.destination_research_discoveries USING btree (fallback_execution_id) WHERE (fallback_execution_id IS NOT NULL);


--
-- Name: evidence_claim_hash; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX evidence_claim_hash ON public.destination_evidence_claims USING btree (claim_hash);


--
-- Name: evidence_destination_hash_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX evidence_destination_hash_idx ON public.destination_evidence_claims USING btree (destination_id, claim_hash, verification_id, id);


--
-- Name: evidence_history_category_recency_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX evidence_history_category_recency_idx ON public.destination_evidence_claims USING btree (destination_id, category, verified_at DESC, id DESC);


--
-- Name: evidence_history_completion_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX evidence_history_completion_idx ON public.destination_evidence_verifications USING btree (destination_id, completed_at DESC, id DESC) WHERE ((status)::text = 'completed'::text);


--
-- Name: evidence_history_event_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX evidence_history_event_idx ON public.destination_evidence_claims USING btree (destination_id, event_date, verified_at DESC, id DESC);


--
-- Name: evidence_history_recency_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX evidence_history_recency_idx ON public.destination_evidence_claims USING btree (destination_id, verified_at DESC, id DESC);


--
-- Name: evidence_one_active_attempt; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX evidence_one_active_attempt ON public.destination_evidence_verification_attempts USING btree (verification_id) WHERE ((status)::text = 'running'::text);


--
-- Name: evidence_source_fingerprint; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX evidence_source_fingerprint ON public.destination_source_evidence USING btree (content_fingerprint);


--
-- Name: evidence_source_url_hash; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX evidence_source_url_hash ON public.destination_source_evidence USING btree (url_hash);


--
-- Name: evidence_verification_due; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX evidence_verification_due ON public.destination_evidence_verifications USING btree (status, retry_at, lease_expires_at);


--
-- Name: failed_jobs_connection_queue_failed_at_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX failed_jobs_connection_queue_failed_at_index ON public.failed_jobs USING btree (connection, queue, failed_at);


--
-- Name: inventory_candidates_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX inventory_candidates_idx ON public.content_inventory_items USING btree (snapshot_id, content_type, publication_status, id);


--
-- Name: jobs_queue_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX jobs_queue_index ON public.jobs USING btree (queue);


--
-- Name: local_evidence_destination_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX local_evidence_destination_idx ON public.destination_local_evidence USING btree (destination_id, identity_key, checked_at DESC, id DESC);


--
-- Name: local_guide_upgrades_destination; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX local_guide_upgrades_destination ON public.content_local_guide_upgrades USING btree (destination_id, requested_at);


--
-- Name: local_research_demands_destination_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX local_research_demands_destination_idx ON public.content_local_research_demands USING btree (destination_id, requested_at);


--
-- Name: opportunity_destination_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX opportunity_destination_idx ON public.content_opportunities USING btree (destination_id, content_type, id);


--
-- Name: opportunity_dispatch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX opportunity_dispatch_idx ON public.content_opportunity_evaluations USING btree (status, retry_at, id);


--
-- Name: opportunity_finalization_order; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX opportunity_finalization_order ON public.destination_research_finalizations USING btree (destination_id, completed_at, id);


--
-- Name: opportunity_one_general_evaluation; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX opportunity_one_general_evaluation ON public.content_opportunity_evaluations USING btree (finalization_id) WHERE (editorial_request_id IS NULL);


--
-- Name: opportunity_one_running_attempt; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX opportunity_one_running_attempt ON public.content_opportunity_attempts USING btree (evaluation_id) WHERE ((status)::text = 'running'::text);


--
-- Name: opportunity_one_running_destination; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX opportunity_one_running_destination ON public.content_opportunity_evaluations USING btree (destination_id) WHERE ((status)::text = 'running'::text);


--
-- Name: opportunity_singleton_reservation; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX opportunity_singleton_reservation ON public.content_opportunities USING btree (destination_id, content_type) WHERE (((action)::text = 'create'::text) AND ((content_type)::text = ANY ((ARRAY['destination_guide'::character varying, 'destination_page'::character varying, 'faq'::character varying])::text[])));


--
-- Name: property_ingestion_events_destination_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX property_ingestion_events_destination_id_index ON public.property_ingestion_events USING btree (destination_id);


--
-- Name: property_ingestion_events_property_snapshot_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX property_ingestion_events_property_snapshot_id_index ON public.property_ingestion_events USING btree (property_snapshot_id);


--
-- Name: property_ingestion_latest_source_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX property_ingestion_latest_source_idx ON public.property_ingestion_events USING btree (source_system, source_property_id, source_updated_at);


--
-- Name: property_location_resolution_reuse_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX property_location_resolution_reuse_idx ON public.property_location_resolutions USING btree (source_system, source_property_id, source_location_hash);


--
-- Name: property_snapshots_destination_current_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX property_snapshots_destination_current_idx ON public.property_snapshots USING btree (destination_id, is_current);


--
-- Name: property_snapshots_location_gist_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX property_snapshots_location_gist_idx ON public.property_snapshots USING gist (location);


--
-- Name: property_snapshots_one_current_per_source_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX property_snapshots_one_current_per_source_idx ON public.property_snapshots USING btree (source_system, source_property_id) WHERE (is_current = true);


--
-- Name: property_snapshots_snapshot_captured_at_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX property_snapshots_snapshot_captured_at_index ON public.property_snapshots USING btree (snapshot_captured_at);


--
-- Name: property_snapshots_source_hash_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX property_snapshots_source_hash_idx ON public.property_snapshots USING btree (source_system, source_property_id, snapshot_hash);


--
-- Name: property_snapshots_source_property_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX property_snapshots_source_property_idx ON public.property_snapshots USING btree (source_system, source_property_id);


--
-- Name: provider_calls_day_route; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX provider_calls_day_route ON public.provider_calls USING btree (day, route);


--
-- Name: research_fallback_dispatch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX research_fallback_dispatch_idx ON public.destination_research_fallbacks USING btree (status, retry_at, id);


--
-- Name: seo_one_initial_evaluation; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX seo_one_initial_evaluation ON public.seo_content_plan_evaluations USING btree (opportunity_id) WHERE (editorial_revision_id IS NULL);


--
-- Name: seo_one_original_revision_evaluation; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX seo_one_original_revision_evaluation ON public.seo_content_plan_evaluations USING btree (editorial_revision_id) WHERE (supersedes_evaluation_id IS NULL);


--
-- Name: seo_plan_destination_order; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX seo_plan_destination_order ON public.seo_content_plans USING btree (destination_id, opportunity_id);


--
-- Name: seo_plan_dispatch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX seo_plan_dispatch_idx ON public.seo_content_plan_evaluations USING btree (status, retry_at, destination_id, opportunity_id);


--
-- Name: seo_plan_one_running_attempt; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX seo_plan_one_running_attempt ON public.seo_content_plan_attempts USING btree (evaluation_id) WHERE ((status)::text = 'running'::text);


--
-- Name: sessions_last_activity_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX sessions_last_activity_index ON public.sessions USING btree (last_activity);


--
-- Name: sessions_user_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX sessions_user_id_index ON public.sessions USING btree (user_id);


--
-- Name: studio_grants_account_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX studio_grants_account_idx ON public.content_studio_account_grants USING btree (account_id);


--
-- Name: timely_checks_source; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX timely_checks_source ON public.destination_timely_checks USING btree (destination_id, source_url, id DESC);


--
-- Name: timely_daily_revision; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX timely_daily_revision ON public.destination_timely_runs USING btree (destination_id, scheduled_date, revision);


--
-- Name: timely_daily_scope; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX timely_daily_scope ON public.destination_timely_runs USING btree (destination_id, scheduled_date, md5((scope)::text));


--
-- Name: timely_editorials_due; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX timely_editorials_due ON public.destination_timely_editorials USING btree (status, retry_at, lease_expires_at);


--
-- Name: timely_local_destination; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX timely_local_destination ON public.destination_local_evidence USING btree (destination_id, id) WHERE (timely_check_id IS NOT NULL);


--
-- Name: timely_local_item; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX timely_local_item ON public.destination_local_evidence USING btree (timely_check_id, timely_item_index) WHERE (timely_check_id IS NOT NULL);


--
-- Name: timely_tasks_due; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX timely_tasks_due ON public.destination_timely_tasks USING btree (status, retry_at, lease_expires_at);


--
-- Name: content_article_editorial_requests article_editorial_request_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER article_editorial_request_guard BEFORE INSERT ON public.content_article_editorial_requests FOR EACH ROW EXECUTE FUNCTION public.guard_article_editorial_request();


--
-- Name: content_article_editorial_requests article_editorial_request_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER article_editorial_request_immutable BEFORE DELETE OR UPDATE ON public.content_article_editorial_requests FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_article_topics article_topics_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER article_topics_immutable BEFORE DELETE OR UPDATE ON public.content_article_topics FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_property_draft_contexts automatic_property_context_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER automatic_property_context_guard BEFORE INSERT ON public.content_property_draft_contexts FOR EACH ROW EXECUTE FUNCTION public.guard_automatic_property_context();


--
-- Name: content_property_draft_contexts automatic_property_context_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER automatic_property_context_immutable BEFORE DELETE OR UPDATE ON public.content_property_draft_contexts FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_drafts automatic_property_draft_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER automatic_property_draft_guard BEFORE INSERT ON public.content_drafts FOR EACH ROW EXECUTE FUNCTION public.guard_automatic_property_draft();


--
-- Name: content_generation_inputs automatic_property_input_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER automatic_property_input_guard BEFORE INSERT ON public.content_generation_inputs FOR EACH ROW EXECUTE FUNCTION public.guard_automatic_property_input();


--
-- Name: destination_research_runs bind_recovered_research_run; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER bind_recovered_research_run BEFORE INSERT OR UPDATE ON public.destination_research_runs FOR EACH ROW EXECUTE FUNCTION public.bind_recovered_research_run();


--
-- Name: content_article_option_advice content_article_option_advice_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_article_option_advice_guard BEFORE INSERT OR DELETE OR UPDATE ON public.content_article_option_advice FOR EACH ROW EXECUTE FUNCTION public.guard_content_article_option_advice();


--
-- Name: content_article_options content_article_option_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_article_option_guard BEFORE INSERT OR DELETE OR UPDATE ON public.content_article_options FOR EACH ROW EXECUTE FUNCTION public.guard_content_article_option();


--
-- Name: content_article_reviews content_article_review_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_article_review_guard BEFORE INSERT OR DELETE OR UPDATE ON public.content_article_reviews FOR EACH ROW EXECUTE FUNCTION public.guard_content_article_review();


--
-- Name: content_draft_groundings content_draft_grounding_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_draft_grounding_guard BEFORE INSERT ON public.content_draft_groundings FOR EACH ROW EXECUTE FUNCTION public.guard_content_draft_grounding();


--
-- Name: content_draft_groundings content_draft_grounding_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_draft_grounding_immutable BEFORE DELETE OR UPDATE ON public.content_draft_groundings FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_drafts content_draft_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_draft_immutable BEFORE DELETE OR UPDATE ON public.content_drafts FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_drafts content_draft_insert_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_draft_insert_guard BEFORE INSERT ON public.content_drafts FOR EACH ROW EXECUTE FUNCTION public.guard_content_draft_insert();


--
-- Name: content_draft_link_intents content_draft_link_intent_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_draft_link_intent_guard BEFORE INSERT ON public.content_draft_link_intents FOR EACH ROW EXECUTE FUNCTION public.guard_content_draft_link_intent();


--
-- Name: content_draft_link_intents content_draft_link_intent_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_draft_link_intent_immutable BEFORE DELETE OR UPDATE ON public.content_draft_link_intents FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_draft_sections content_draft_section_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_draft_section_immutable BEFORE DELETE OR UPDATE ON public.content_draft_sections FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_editorial_revisions content_editorial_revision_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_editorial_revision_guard BEFORE INSERT ON public.content_editorial_revisions FOR EACH ROW EXECUTE FUNCTION public.guard_content_editorial_revision();


--
-- Name: content_editorial_revisions content_editorial_revision_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_editorial_revision_immutable BEFORE DELETE OR UPDATE ON public.content_editorial_revisions FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_property_freshness_events content_freshness_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_freshness_immutable BEFORE DELETE OR UPDATE ON public.content_property_freshness_events FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_generation_evaluations content_generation_atomic_completion; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER content_generation_atomic_completion AFTER INSERT OR UPDATE ON public.content_generation_evaluations DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_content_draft();


--
-- Name: content_generation_attempts content_generation_attempt_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_generation_attempt_guard BEFORE INSERT OR DELETE OR UPDATE ON public.content_generation_attempts FOR EACH ROW EXECUTE FUNCTION public.guard_content_generation_attempt();


--
-- Name: content_generation_contexts content_generation_context_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_generation_context_guard BEFORE INSERT ON public.content_generation_contexts FOR EACH ROW EXECUTE FUNCTION public.guard_content_generation_context();


--
-- Name: content_generation_contexts content_generation_context_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_generation_context_immutable BEFORE DELETE OR UPDATE ON public.content_generation_contexts FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_generation_evaluations content_generation_evaluation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_generation_evaluation_guard BEFORE INSERT OR DELETE OR UPDATE ON public.content_generation_evaluations FOR EACH ROW EXECUTE FUNCTION public.guard_content_generation_evaluation();


--
-- Name: content_generation_inputs content_generation_input_hash; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_generation_input_hash BEFORE INSERT ON public.content_generation_inputs FOR EACH ROW EXECUTE FUNCTION public.set_content_generation_input_hash();


--
-- Name: content_generation_inputs content_generation_input_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_generation_input_immutable BEFORE DELETE OR UPDATE ON public.content_generation_inputs FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_generation_inputs content_generation_input_insert_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_generation_input_insert_guard BEFORE INSERT ON public.content_generation_inputs FOR EACH ROW EXECUTE FUNCTION public.guard_content_generation_input_insert();


--
-- Name: content_generation_policies content_generation_policy_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_generation_policy_immutable BEFORE DELETE OR UPDATE ON public.content_generation_policies FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_generation_policy_state content_generation_policy_state_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_generation_policy_state_guard BEFORE INSERT OR DELETE OR UPDATE ON public.content_generation_policy_state FOR EACH ROW EXECUTE FUNCTION public.guard_content_generation_policy_state();


--
-- Name: content_generation_requests content_generation_request_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_generation_request_guard BEFORE INSERT OR DELETE OR UPDATE ON public.content_generation_requests FOR EACH ROW EXECUTE FUNCTION public.guard_content_generation_request();


--
-- Name: content_generation_requests content_generation_request_plan; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER content_generation_request_plan AFTER INSERT ON public.content_generation_requests DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_planned_generation_request();


--
-- Name: content_draft_review_events content_review_event_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_review_event_guard BEFORE INSERT ON public.content_draft_review_events FOR EACH ROW EXECUTE FUNCTION public.guard_content_review_event();


--
-- Name: content_draft_review_events content_review_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_review_immutable BEFORE DELETE OR UPDATE ON public.content_draft_review_events FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_studio_access_grants content_studio_grant_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER content_studio_grant_guard BEFORE DELETE OR UPDATE ON public.content_studio_access_grants FOR EACH ROW EXECUTE FUNCTION public.guard_content_studio_grant();


--
-- Name: destination_region_assignments destination_region_assignments_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER destination_region_assignments_immutable BEFORE DELETE OR UPDATE ON public.destination_region_assignments FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_draft_local_groundings draft_local_grounding_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER draft_local_grounding_guard BEFORE INSERT ON public.content_draft_local_groundings FOR EACH ROW EXECUTE FUNCTION public.guard_local_draft_grounding();


--
-- Name: content_draft_local_groundings draft_local_groundings_closed; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER draft_local_groundings_closed BEFORE INSERT ON public.content_draft_local_groundings FOR EACH ROW EXECUTE FUNCTION public.guard_terminal_draft_children();


--
-- Name: content_draft_local_groundings draft_local_groundings_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER draft_local_groundings_immutable BEFORE DELETE OR UPDATE ON public.content_draft_local_groundings FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_opportunity_evaluations editorial_opportunity_evaluation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER editorial_opportunity_evaluation_guard BEFORE INSERT ON public.content_opportunity_evaluations FOR EACH ROW EXECUTE FUNCTION public.guard_editorial_opportunity_evaluation();


--
-- Name: content_opportunities editorial_opportunity_scope_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER editorial_opportunity_scope_guard BEFORE INSERT ON public.content_opportunities FOR EACH ROW EXECUTE FUNCTION public.guard_editorial_opportunity_scope();


--
-- Name: content_generation_contexts editorial_revision_context_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER editorial_revision_context_guard BEFORE INSERT ON public.content_generation_contexts FOR EACH ROW EXECUTE FUNCTION public.guard_editorial_revision_context();


--
-- Name: content_generation_policies editorial_writing_policy_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER editorial_writing_policy_guard BEFORE INSERT ON public.content_generation_policies FOR EACH ROW EXECUTE FUNCTION public.guard_editorial_writing_policy();


--
-- Name: destination_evidence_recoveries evidence_recovery_apply; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER evidence_recovery_apply AFTER INSERT ON public.destination_evidence_recoveries FOR EACH ROW EXECUTE FUNCTION public.apply_evidence_recovery();


--
-- Name: destination_evidence_recoveries evidence_recovery_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER evidence_recovery_guard BEFORE INSERT ON public.destination_evidence_recoveries FOR EACH ROW EXECUTE FUNCTION public.guard_evidence_recovery();


--
-- Name: destination_evidence_recoveries evidence_recovery_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER evidence_recovery_immutable BEFORE DELETE OR UPDATE ON public.destination_evidence_recoveries FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_generation_requests generation_editorial_revision_binding; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER generation_editorial_revision_binding BEFORE INSERT ON public.content_generation_requests FOR EACH ROW EXECUTE FUNCTION public.guard_editorial_revision_binding();


--
-- Name: content_inventory_items inventory_item_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER inventory_item_immutable BEFORE DELETE OR UPDATE ON public.content_inventory_items FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_inventory_items inventory_item_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER inventory_item_insert BEFORE INSERT ON public.content_inventory_items FOR EACH ROW EXECUTE FUNCTION public.guard_content_inventory_item();


--
-- Name: content_inventory_scopes inventory_scope_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER inventory_scope_delete BEFORE DELETE ON public.content_inventory_scopes FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_inventory_scopes inventory_scope_write; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER inventory_scope_write BEFORE INSERT OR UPDATE ON public.content_inventory_scopes FOR EACH ROW EXECUTE FUNCTION public.guard_content_inventory_scope();


--
-- Name: content_inventory_snapshots inventory_snapshot_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER inventory_snapshot_atomic AFTER INSERT OR UPDATE ON public.content_inventory_snapshots DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_complete_content_snapshot();


--
-- Name: content_inventory_snapshots inventory_snapshot_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER inventory_snapshot_delete BEFORE DELETE ON public.content_inventory_snapshots FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_inventory_snapshots inventory_snapshot_write; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER inventory_snapshot_write BEFORE INSERT OR UPDATE ON public.content_inventory_snapshots FOR EACH ROW EXECUTE FUNCTION public.guard_content_inventory_snapshot();


--
-- Name: destination_local_evidence_checks local_checks_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_checks_immutable BEFORE DELETE OR UPDATE ON public.destination_local_evidence_checks FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: destination_local_evidence local_evidence_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_evidence_immutable BEFORE DELETE OR UPDATE ON public.destination_local_evidence FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_generation_inputs local_guide_input_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_guide_input_guard BEFORE INSERT ON public.content_generation_inputs FOR EACH ROW EXECUTE FUNCTION public.guard_local_guide_input();


--
-- Name: content_local_guide_upgrades local_guide_upgrade_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_guide_upgrade_guard BEFORE INSERT ON public.content_local_guide_upgrades FOR EACH ROW EXECUTE FUNCTION public.guard_local_guide_upgrade();


--
-- Name: content_local_guide_upgrade_results local_guide_upgrade_result_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_guide_upgrade_result_guard BEFORE INSERT ON public.content_local_guide_upgrade_results FOR EACH ROW EXECUTE FUNCTION public.guard_local_guide_upgrade_result();


--
-- Name: content_local_guide_upgrade_results local_guide_upgrade_results_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_guide_upgrade_results_immutable BEFORE DELETE OR UPDATE ON public.content_local_guide_upgrade_results FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_local_guide_upgrades local_guide_upgrades_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_guide_upgrades_immutable BEFORE DELETE OR UPDATE ON public.content_local_guide_upgrades FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_local_research_demands local_research_demand_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_research_demand_guard BEFORE INSERT ON public.content_local_research_demands FOR EACH ROW EXECUTE FUNCTION public.guard_local_research_demand();


--
-- Name: content_local_research_demands local_research_demand_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_research_demand_immutable BEFORE DELETE OR UPDATE ON public.content_local_research_demands FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: destination_local_evidence_checks local_source_check_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_source_check_guard BEFORE INSERT ON public.destination_local_evidence_checks FOR EACH ROW EXECUTE FUNCTION public.guard_local_source_check();


--
-- Name: destination_local_evidence local_source_item_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER local_source_item_guard BEFORE INSERT ON public.destination_local_evidence FOR EACH ROW EXECUTE FUNCTION public.guard_local_source_item();


--
-- Name: content_opportunity_attempts opportunity_attempt_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER opportunity_attempt_atomic AFTER INSERT OR UPDATE ON public.content_opportunity_attempts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_content_evaluation();


--
-- Name: content_opportunity_attempts opportunity_attempt_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER opportunity_attempt_delete BEFORE DELETE ON public.content_opportunity_attempts FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_opportunity_attempts opportunity_attempt_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER opportunity_attempt_guard BEFORE INSERT OR UPDATE ON public.content_opportunity_attempts FOR EACH ROW EXECUTE FUNCTION public.guard_content_opportunity_attempt();


--
-- Name: content_opportunity_evaluations opportunity_evaluation_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER opportunity_evaluation_atomic AFTER INSERT OR UPDATE ON public.content_opportunity_evaluations DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_content_evaluation();


--
-- Name: content_opportunity_evaluations opportunity_evaluation_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER opportunity_evaluation_delete BEFORE DELETE ON public.content_opportunity_evaluations FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_opportunity_evaluations opportunity_evaluation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER opportunity_evaluation_guard BEFORE INSERT OR UPDATE ON public.content_opportunity_evaluations FOR EACH ROW EXECUTE FUNCTION public.guard_content_opportunity_evaluation();


--
-- Name: content_opportunity_evidence opportunity_evidence_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER opportunity_evidence_atomic AFTER INSERT ON public.content_opportunity_evidence DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_content_evaluation();


--
-- Name: content_opportunity_evidence opportunity_evidence_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER opportunity_evidence_guard BEFORE INSERT ON public.content_opportunity_evidence FOR EACH ROW EXECUTE FUNCTION public.guard_content_opportunity_evidence();


--
-- Name: content_opportunity_evidence opportunity_evidence_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER opportunity_evidence_immutable BEFORE DELETE OR UPDATE ON public.content_opportunity_evidence FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_opportunities opportunity_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER opportunity_immutable BEFORE DELETE OR UPDATE ON public.content_opportunities FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_opportunity_inputs opportunity_input_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER opportunity_input_atomic AFTER INSERT ON public.content_opportunity_inputs DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_content_evaluation();


--
-- Name: content_opportunity_inputs opportunity_input_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER opportunity_input_guard BEFORE INSERT ON public.content_opportunity_inputs FOR EACH ROW EXECUTE FUNCTION public.guard_content_opportunity_input();


--
-- Name: content_opportunity_inputs opportunity_input_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER opportunity_input_immutable BEFORE DELETE OR UPDATE ON public.content_opportunity_inputs FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_opportunities opportunity_row_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER opportunity_row_atomic AFTER INSERT ON public.content_opportunities DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_content_evaluation();


--
-- Name: content_opportunities opportunity_row_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER opportunity_row_guard BEFORE INSERT ON public.content_opportunities FOR EACH ROW EXECUTE FUNCTION public.guard_content_opportunity_row();


--
-- Name: content_drafts planned_content_draft_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER planned_content_draft_guard BEFORE INSERT ON public.content_drafts FOR EACH ROW EXECUTE FUNCTION public.guard_planned_content_draft();


--
-- Name: content_generation_inputs planned_generation_input_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER planned_generation_input_guard BEFORE INSERT ON public.content_generation_inputs FOR EACH ROW EXECUTE FUNCTION public.guard_planned_generation_input();


--
-- Name: content_generation_requests property_article_context_required; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER property_article_context_required AFTER INSERT ON public.content_generation_requests DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_property_article_context();


--
-- Name: content_article_days property_article_day_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER property_article_day_guard BEFORE INSERT OR DELETE OR UPDATE ON public.content_article_days FOR EACH ROW EXECUTE FUNCTION public.guard_property_article_day();


--
-- Name: content_drafts property_article_draft_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER property_article_draft_guard BEFORE INSERT ON public.content_drafts FOR EACH ROW EXECUTE FUNCTION public.guard_property_article_draft();


--
-- Name: content_generation_inputs property_article_input_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER property_article_input_guard BEFORE INSERT ON public.content_generation_inputs FOR EACH ROW EXECUTE FUNCTION public.guard_property_article_input();


--
-- Name: content_article_topics property_article_topic_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER property_article_topic_guard BEFORE INSERT ON public.content_article_topics FOR EACH ROW EXECUTE FUNCTION public.guard_property_article_topic();


--
-- Name: property_ingestion_events property_ingestion_event_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER property_ingestion_event_immutable BEFORE DELETE OR UPDATE ON public.property_ingestion_events FOR EACH ROW EXECUTE FUNCTION public.guard_property_ingestion_event_history();


--
-- Name: property_location_resolutions property_location_resolution_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER property_location_resolution_immutable BEFORE DELETE OR UPDATE ON public.property_location_resolutions FOR EACH ROW EXECUTE FUNCTION public.guard_property_location_resolution_history();


--
-- Name: content_draft_review_events property_review_binding; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER property_review_binding AFTER INSERT ON public.content_draft_review_events DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.guard_property_review_binding();


--
-- Name: content_generation_inputs property_review_feedback_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER property_review_feedback_guard BEFORE INSERT ON public.content_generation_inputs FOR EACH ROW EXECUTE FUNCTION public.guard_property_review_feedback();


--
-- Name: content_generation_requests property_review_request_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER property_review_request_guard BEFORE INSERT ON public.content_generation_requests FOR EACH ROW EXECUTE FUNCTION public.guard_property_review_request();


--
-- Name: destination_research_finalizations protect_assessed_research_finalization; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_assessed_research_finalization BEFORE INSERT OR DELETE OR UPDATE ON public.destination_research_finalizations FOR EACH ROW EXECUTE FUNCTION public.guard_assessed_research_finalization();


--
-- Name: destination_evidence_assessments protect_assessment_completion_input; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_assessment_completion_input BEFORE UPDATE ON public.destination_evidence_assessments FOR EACH ROW EXECUTE FUNCTION public.guard_assessment_completion_input();


--
-- Name: destination_evidence_assessment_claims protect_assessment_decision_input; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_assessment_decision_input BEFORE INSERT ON public.destination_evidence_assessment_claims FOR EACH ROW EXECUTE FUNCTION public.guard_assessment_decision_input();


--
-- Name: destination_evidence_assessment_attempts protect_assessment_input_identity; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_assessment_input_identity BEFORE INSERT OR UPDATE ON public.destination_evidence_assessment_attempts FOR EACH ROW EXECUTE FUNCTION public.guard_assessment_input_identity();


--
-- Name: destination_evidence_assessment_inputs protect_assessment_input_manifest; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_assessment_input_manifest BEFORE INSERT OR DELETE OR UPDATE ON public.destination_evidence_assessment_inputs FOR EACH ROW EXECUTE FUNCTION public.guard_assessment_input_manifest();


--
-- Name: destination_evidence_assessments protect_destination_evidence_assessment; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_destination_evidence_assessment BEFORE INSERT OR DELETE OR UPDATE ON public.destination_evidence_assessments FOR EACH ROW EXECUTE FUNCTION public.guard_destination_evidence_assessment();


--
-- Name: destination_evidence_assessment_attempts protect_destination_evidence_assessment_attempt; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_destination_evidence_assessment_attempt BEFORE INSERT OR DELETE OR UPDATE ON public.destination_evidence_assessment_attempts FOR EACH ROW EXECUTE FUNCTION public.guard_destination_evidence_assessment_attempt();


--
-- Name: destination_evidence_assessment_claims protect_destination_evidence_assessment_claim; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_destination_evidence_assessment_claim BEFORE INSERT OR DELETE OR UPDATE ON public.destination_evidence_assessment_claims FOR EACH ROW EXECUTE FUNCTION public.guard_destination_evidence_assessment_claim();


--
-- Name: destination_research_runs protect_destination_research_claim_during_verification; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_destination_research_claim_during_verification BEFORE INSERT ON public.destination_research_runs FOR EACH ROW EXECUTE FUNCTION public.guard_destination_research_claim_during_verification();


--
-- Name: destination_research_discoveries protect_destination_research_discovery; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_destination_research_discovery BEFORE INSERT OR DELETE OR UPDATE ON public.destination_research_discoveries FOR EACH ROW EXECUTE FUNCTION public.guard_destination_research_discovery();


--
-- Name: destination_research_runs protect_destination_research_run_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_destination_research_run_history BEFORE DELETE OR UPDATE ON public.destination_research_runs FOR EACH ROW EXECUTE FUNCTION public.guard_destination_research_run_history();


--
-- Name: destination_research_runs protect_destination_research_run_origin; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_destination_research_run_origin BEFORE INSERT OR UPDATE ON public.destination_research_runs FOR EACH ROW EXECUTE FUNCTION public.guard_destination_research_run_origin();


--
-- Name: destination_research_states protect_destination_research_wait; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_destination_research_wait BEFORE INSERT OR UPDATE ON public.destination_research_states FOR EACH ROW EXECUTE FUNCTION public.guard_destination_research_wait();


--
-- Name: destination_evidence_verification_attempts protect_evidence_attempt; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_evidence_attempt BEFORE INSERT OR DELETE OR UPDATE ON public.destination_evidence_verification_attempts FOR EACH ROW EXECUTE FUNCTION public.guard_evidence_attempt();


--
-- Name: destination_evidence_claims protect_evidence_claim; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_evidence_claim BEFORE INSERT OR DELETE OR UPDATE ON public.destination_evidence_claims FOR EACH ROW EXECUTE FUNCTION public.guard_evidence_claim();


--
-- Name: destination_evidence_verifications protect_evidence_verification; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_evidence_verification BEFORE INSERT OR DELETE OR UPDATE ON public.destination_evidence_verifications FOR EACH ROW EXECUTE FUNCTION public.guard_evidence_verification();


--
-- Name: destination_research_discoveries protect_owned_discovery_acknowledgement; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_owned_discovery_acknowledgement BEFORE UPDATE ON public.destination_research_discoveries FOR EACH ROW EXECUTE FUNCTION public.guard_owned_discovery_acknowledgement();


--
-- Name: destination_research_fallbacks protect_research_fallback; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_research_fallback BEFORE INSERT OR DELETE OR UPDATE ON public.destination_research_fallbacks FOR EACH ROW EXECUTE FUNCTION public.guard_research_fallback();


--
-- Name: destination_research_fallback_attempts protect_research_fallback_attempt; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_research_fallback_attempt BEFORE INSERT OR DELETE OR UPDATE ON public.destination_research_fallback_attempts FOR EACH ROW EXECUTE FUNCTION public.guard_research_fallback_attempt();


--
-- Name: destination_source_evidence protect_source_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_source_evidence BEFORE INSERT OR DELETE OR UPDATE ON public.destination_source_evidence FOR EACH ROW EXECUTE FUNCTION public.guard_source_evidence();


--
-- Name: provider_calls provider_calls_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER provider_calls_immutable BEFORE DELETE OR UPDATE ON public.provider_calls FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: destination_research_finalizations require_assessed_research_finalization; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_assessed_research_finalization AFTER INSERT ON public.destination_research_finalizations DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_assessed_research_finalization();


--
-- Name: destination_evidence_assessment_claims require_atomic_assessment_decisions; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_atomic_assessment_decisions AFTER INSERT ON public.destination_evidence_assessment_claims DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_atomic_assessment_decisions();


--
-- Name: destination_evidence_assessment_inputs require_atomic_assessment_input; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_atomic_assessment_input AFTER INSERT ON public.destination_evidence_assessment_inputs DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_atomic_assessment_decisions();


--
-- Name: destination_research_discoveries require_destination_discovery_handoff; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_destination_discovery_handoff AFTER INSERT ON public.destination_research_discoveries DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_destination_discovery_handoff();


--
-- Name: destination_evidence_assessments require_destination_evidence_assessment_attempt; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_destination_evidence_assessment_attempt AFTER INSERT OR UPDATE ON public.destination_evidence_assessments DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_destination_evidence_assessment_attempt_ownership();


--
-- Name: destination_evidence_assessment_attempts require_destination_evidence_assessment_parent; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_destination_evidence_assessment_parent AFTER INSERT OR UPDATE ON public.destination_evidence_assessment_attempts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_destination_evidence_assessment_attempt_ownership();


--
-- Name: destination_evidence_verifications require_evidence_attempt_ownership; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_evidence_attempt_ownership AFTER INSERT OR UPDATE ON public.destination_evidence_verifications DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_evidence_attempt_ownership();


--
-- Name: destination_evidence_verification_attempts require_evidence_attempt_parent; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_evidence_attempt_parent AFTER INSERT OR UPDATE ON public.destination_evidence_verification_attempts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_evidence_attempt_ownership();


--
-- Name: destination_evidence_verifications require_evidence_completion_handoff; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_evidence_completion_handoff AFTER UPDATE ON public.destination_evidence_verifications DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_evidence_completion_handoff();


--
-- Name: destination_source_evidence require_evidence_source_claims; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_evidence_source_claims AFTER INSERT ON public.destination_source_evidence DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_evidence_source_claims();


--
-- Name: destination_research_fallback_attempts require_research_fallback_attempt_parent; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_research_fallback_attempt_parent AFTER INSERT OR UPDATE ON public.destination_research_fallback_attempts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_research_fallback_ownership();


--
-- Name: destination_research_fallbacks require_research_fallback_ownership; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER require_research_fallback_ownership AFTER INSERT OR UPDATE ON public.destination_research_fallbacks DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.ensure_research_fallback_ownership();


--
-- Name: destination_research_recoveries research_recovery_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER research_recovery_immutable BEFORE DELETE OR UPDATE ON public.destination_research_recoveries FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_retrospective_articles retrospective_article_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER retrospective_article_guard BEFORE INSERT OR DELETE OR UPDATE ON public.content_retrospective_articles FOR EACH ROW EXECUTE FUNCTION public.guard_retrospective_article();


--
-- Name: content_generation_contexts revision_seo_quality_context; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER revision_seo_quality_context BEFORE INSERT ON public.content_generation_contexts FOR EACH ROW EXECUTE FUNCTION public.guard_current_revision_seo_context();


--
-- Name: content_semantic_candidates semantic_candidate_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_candidate_guard BEFORE INSERT ON public.content_semantic_candidates FOR EACH ROW EXECUTE FUNCTION public.guard_semantic_candidate();


--
-- Name: content_semantic_candidates semantic_candidate_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_candidate_immutable BEFORE DELETE OR UPDATE ON public.content_semantic_candidates FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_semantic_decisions semantic_decision_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_decision_guard BEFORE INSERT ON public.content_semantic_decisions FOR EACH ROW EXECUTE FUNCTION public.guard_semantic_decision();


--
-- Name: content_semantic_decisions semantic_decision_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_decision_immutable BEFORE DELETE OR UPDATE ON public.content_semantic_decisions FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_drafts semantic_draft_binding; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER semantic_draft_binding AFTER INSERT ON public.content_drafts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.bind_semantic_draft();


--
-- Name: content_drafts semantic_draft_required; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_draft_required BEFORE INSERT ON public.content_drafts FOR EACH ROW EXECUTE FUNCTION public.require_semantic_draft();


--
-- Name: content_generation_inputs semantic_generation_input_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_generation_input_guard BEFORE INSERT ON public.content_generation_inputs FOR EACH ROW EXECUTE FUNCTION public.guard_semantic_generation_input();


--
-- Name: content_draft_groundings semantic_groundings_closed; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_groundings_closed BEFORE INSERT ON public.content_draft_groundings FOR EACH ROW EXECUTE FUNCTION public.guard_terminal_draft_children();


--
-- Name: content_draft_link_intents semantic_links_closed; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_links_closed BEFORE INSERT ON public.content_draft_link_intents FOR EACH ROW EXECUTE FUNCTION public.guard_terminal_draft_children();


--
-- Name: content_semantic_remediations semantic_remediation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_remediation_guard BEFORE INSERT ON public.content_semantic_remediations FOR EACH ROW EXECUTE FUNCTION public.guard_semantic_remediation();


--
-- Name: content_semantic_remediations semantic_remediation_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_remediation_immutable BEFORE DELETE OR UPDATE ON public.content_semantic_remediations FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_draft_review_events semantic_review_approval; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_review_approval BEFORE INSERT ON public.content_draft_review_events FOR EACH ROW EXECUTE FUNCTION public.require_semantic_review_approval();


--
-- Name: content_draft_sections semantic_sections_closed; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER semantic_sections_closed BEFORE INSERT ON public.content_draft_sections FOR EACH ROW EXECUTE FUNCTION public.guard_terminal_draft_children();


--
-- Name: seo_content_plan_attempts seo_attempt_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_attempt_guard BEFORE INSERT OR UPDATE ON public.seo_content_plan_attempts FOR EACH ROW EXECUTE FUNCTION public.guard_seo_plan_attempt();


--
-- Name: seo_content_plan_attempts seo_content_plan_attempts_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER seo_content_plan_attempts_atomic AFTER INSERT OR UPDATE ON public.seo_content_plan_attempts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_seo_plan();


--
-- Name: seo_content_plan_attempts seo_content_plan_attempts_no_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_attempts_no_delete BEFORE DELETE ON public.seo_content_plan_attempts FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER seo_content_plan_evaluations_atomic AFTER INSERT OR UPDATE ON public.seo_content_plan_evaluations DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_seo_plan();


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_no_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_evaluations_no_delete BEFORE DELETE ON public.seo_content_plan_evaluations FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: seo_content_plan_evidence seo_content_plan_evidence_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER seo_content_plan_evidence_atomic AFTER INSERT ON public.seo_content_plan_evidence DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_seo_plan();


--
-- Name: seo_content_plan_evidence seo_content_plan_evidence_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_evidence_immutable BEFORE DELETE OR UPDATE ON public.seo_content_plan_evidence FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: seo_content_plan_evidence seo_content_plan_evidence_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_evidence_insert BEFORE INSERT ON public.seo_content_plan_evidence FOR EACH ROW EXECUTE FUNCTION public.guard_seo_plan_child();


--
-- Name: seo_content_plan_faq_questions seo_content_plan_faq_questions_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER seo_content_plan_faq_questions_atomic AFTER INSERT ON public.seo_content_plan_faq_questions DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_seo_plan();


--
-- Name: seo_content_plan_faq_questions seo_content_plan_faq_questions_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_faq_questions_immutable BEFORE DELETE OR UPDATE ON public.seo_content_plan_faq_questions FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: seo_content_plan_faq_questions seo_content_plan_faq_questions_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_faq_questions_insert BEFORE INSERT ON public.seo_content_plan_faq_questions FOR EACH ROW EXECUTE FUNCTION public.guard_seo_plan_child();


--
-- Name: seo_content_plan_inputs seo_content_plan_inputs_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER seo_content_plan_inputs_atomic AFTER INSERT ON public.seo_content_plan_inputs DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_seo_plan();


--
-- Name: seo_content_plan_inputs seo_content_plan_inputs_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_inputs_immutable BEFORE DELETE OR UPDATE ON public.seo_content_plan_inputs FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: seo_content_plan_sections seo_content_plan_sections_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER seo_content_plan_sections_atomic AFTER INSERT ON public.seo_content_plan_sections DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_seo_plan();


--
-- Name: seo_content_plan_sections seo_content_plan_sections_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_sections_immutable BEFORE DELETE OR UPDATE ON public.seo_content_plan_sections FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: seo_content_plan_sections seo_content_plan_sections_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_sections_insert BEFORE INSERT ON public.seo_content_plan_sections FOR EACH ROW EXECUTE FUNCTION public.guard_seo_plan_child();


--
-- Name: seo_content_plan_topics seo_content_plan_topics_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER seo_content_plan_topics_atomic AFTER INSERT ON public.seo_content_plan_topics DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_seo_plan();


--
-- Name: seo_content_plan_topics seo_content_plan_topics_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_topics_immutable BEFORE DELETE OR UPDATE ON public.seo_content_plan_topics FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: seo_content_plan_topics seo_content_plan_topics_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plan_topics_insert BEFORE INSERT ON public.seo_content_plan_topics FOR EACH ROW EXECUTE FUNCTION public.guard_seo_plan_child();


--
-- Name: seo_content_planning_policies seo_content_planning_policies_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_planning_policies_immutable BEFORE DELETE OR UPDATE ON public.seo_content_planning_policies FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: seo_content_planning_policy_state seo_content_planning_policy_state_no_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_planning_policy_state_no_delete BEFORE DELETE ON public.seo_content_planning_policy_state FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: seo_content_plans seo_content_plans_atomic; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER seo_content_plans_atomic AFTER INSERT ON public.seo_content_plans DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_atomic_seo_plan();


--
-- Name: seo_content_plans seo_content_plans_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_content_plans_immutable BEFORE DELETE OR UPDATE ON public.seo_content_plans FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: seo_content_plan_evaluations seo_editorial_correction_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_editorial_correction_guard BEFORE INSERT ON public.seo_content_plan_evaluations FOR EACH ROW EXECUTE FUNCTION public.guard_seo_editorial_correction();


--
-- Name: seo_content_plan_evaluations seo_editorial_revision_binding; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_editorial_revision_binding BEFORE INSERT ON public.seo_content_plan_evaluations FOR EACH ROW EXECUTE FUNCTION public.guard_editorial_revision_binding();


--
-- Name: seo_content_plan_evaluations seo_evaluation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_evaluation_guard BEFORE INSERT OR UPDATE ON public.seo_content_plan_evaluations FOR EACH ROW EXECUTE FUNCTION public.guard_seo_plan_evaluation();


--
-- Name: seo_content_plan_inputs seo_input_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_input_guard BEFORE INSERT ON public.seo_content_plan_inputs FOR EACH ROW EXECUTE FUNCTION public.guard_seo_plan_input();


--
-- Name: seo_content_plans seo_plan_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_plan_guard BEFORE INSERT ON public.seo_content_plans FOR EACH ROW EXECUTE FUNCTION public.guard_seo_plan_row();


--
-- Name: seo_content_planning_policies seo_policy_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER seo_policy_guard BEFORE INSERT ON public.seo_content_planning_policies FOR EACH ROW EXECUTE FUNCTION public.guard_seo_planning_policy();


--
-- Name: content_drafts short_timely_article_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER short_timely_article_guard BEFORE INSERT OR UPDATE ON public.content_drafts FOR EACH ROW EXECUTE FUNCTION public.guard_short_timely_article();


--
-- Name: content_studio_account_grants studio_account_grant_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER studio_account_grant_immutable BEFORE DELETE OR UPDATE ON public.content_studio_account_grants FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: content_draft_review_events studio_account_review_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER studio_account_review_guard BEFORE INSERT ON public.content_draft_review_events FOR EACH ROW EXECUTE FUNCTION public.guard_studio_account_review();


--
-- Name: content_studio_invitations studio_invitation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER studio_invitation_guard BEFORE DELETE OR UPDATE ON public.content_studio_invitations FOR EACH ROW EXECUTE FUNCTION public.guard_studio_invitation();


--
-- Name: destination_timely_candidates timely_candidate_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER timely_candidate_guard BEFORE INSERT OR DELETE OR UPDATE ON public.destination_timely_candidates FOR EACH ROW EXECUTE FUNCTION public.guard_timely_candidate();


--
-- Name: destination_timely_checks timely_check_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER timely_check_guard BEFORE INSERT ON public.destination_timely_checks FOR EACH ROW EXECUTE FUNCTION public.guard_timely_check();


--
-- Name: destination_timely_checks timely_checks_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER timely_checks_immutable BEFORE DELETE OR UPDATE ON public.destination_timely_checks FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: destination_timely_editorials timely_editorial_budget; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER timely_editorial_budget BEFORE INSERT OR UPDATE ON public.destination_timely_editorials FOR EACH ROW EXECUTE FUNCTION public.guard_timely_editorial_budget();


--
-- Name: destination_timely_editorials timely_editorial_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER timely_editorial_guard BEFORE INSERT OR DELETE OR UPDATE ON public.destination_timely_editorials FOR EACH ROW EXECUTE FUNCTION public.guard_timely_editorial();


--
-- Name: destination_timely_checks timely_locality_items; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER timely_locality_items BEFORE INSERT ON public.destination_timely_checks FOR EACH ROW EXECUTE FUNCTION public.guard_timely_locality_items();


--
-- Name: destination_timely_checks timely_primary_items; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER timely_primary_items BEFORE INSERT ON public.destination_timely_checks FOR EACH ROW EXECUTE FUNCTION public.guard_timely_primary_items();


--
-- Name: destination_timely_runs timely_run_budget; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER timely_run_budget BEFORE INSERT ON public.destination_timely_runs FOR EACH ROW EXECUTE FUNCTION public.guard_timely_run_budget();


--
-- Name: destination_timely_runs timely_runs_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER timely_runs_immutable BEFORE DELETE OR UPDATE ON public.destination_timely_runs FOR EACH ROW EXECUTE FUNCTION public.content_audit_immutable();


--
-- Name: destination_timely_tasks timely_task_identity_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER timely_task_identity_guard BEFORE DELETE OR UPDATE ON public.destination_timely_tasks FOR EACH ROW EXECUTE FUNCTION public.guard_timely_task_identity();


--
-- Name: content_article_days content_article_days_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_days
    ADD CONSTRAINT content_article_days_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id);


--
-- Name: content_article_days content_article_days_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_days
    ADD CONSTRAINT content_article_days_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.content_generation_requests(id);


--
-- Name: content_article_editorial_requests content_article_editorial_req_parent_evaluation_id_finaliz_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_editorial_requests
    ADD CONSTRAINT content_article_editorial_req_parent_evaluation_id_finaliz_fkey FOREIGN KEY (parent_evaluation_id, finalization_id, destination_id) REFERENCES public.content_opportunity_evaluations(id, finalization_id, destination_id) ON DELETE RESTRICT;


--
-- Name: content_article_option_advice content_article_option_advice_day_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_option_advice
    ADD CONSTRAINT content_article_option_advice_day_id_fkey FOREIGN KEY (day_id) REFERENCES public.content_article_days(id);


--
-- Name: content_article_options content_article_options_day_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_options
    ADD CONSTRAINT content_article_options_day_id_fkey FOREIGN KEY (day_id) REFERENCES public.content_article_days(id);


--
-- Name: content_article_options content_article_options_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_options
    ADD CONSTRAINT content_article_options_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.content_generation_requests(id);


--
-- Name: content_article_reviews content_article_reviews_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_reviews
    ADD CONSTRAINT content_article_reviews_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES public.content_drafts(id);


--
-- Name: content_article_topics content_article_topics_day_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_topics
    ADD CONSTRAINT content_article_topics_day_id_fkey FOREIGN KEY (day_id) REFERENCES public.content_article_days(id);


--
-- Name: content_article_topics content_article_topics_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_topics
    ADD CONSTRAINT content_article_topics_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id);


--
-- Name: content_article_topics content_article_topics_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_topics
    ADD CONSTRAINT content_article_topics_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id);


--
-- Name: content_article_topics content_article_topics_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_article_topics
    ADD CONSTRAINT content_article_topics_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.content_generation_requests(id);


--
-- Name: content_draft_groundings content_draft_groundings_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_groundings
    ADD CONSTRAINT content_draft_groundings_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES public.content_drafts(id) ON DELETE RESTRICT;


--
-- Name: content_draft_groundings content_draft_groundings_draft_id_section_position_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_groundings
    ADD CONSTRAINT content_draft_groundings_draft_id_section_position_fkey FOREIGN KEY (draft_id, section_position) REFERENCES public.content_draft_sections(draft_id, "position") ON DELETE RESTRICT;


--
-- Name: content_draft_groundings content_draft_groundings_evidence_claim_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_groundings
    ADD CONSTRAINT content_draft_groundings_evidence_claim_id_fkey FOREIGN KEY (evidence_claim_id) REFERENCES public.destination_evidence_claims(id) ON DELETE RESTRICT;


--
-- Name: content_draft_link_intents content_draft_link_intents_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_link_intents
    ADD CONSTRAINT content_draft_link_intents_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES public.content_drafts(id) ON DELETE RESTRICT;


--
-- Name: content_draft_link_intents content_draft_link_intents_inventory_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_link_intents
    ADD CONSTRAINT content_draft_link_intents_inventory_item_id_fkey FOREIGN KEY (inventory_item_id) REFERENCES public.content_inventory_items(id) ON DELETE RESTRICT;


--
-- Name: content_draft_link_intents content_draft_link_intents_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_link_intents
    ADD CONSTRAINT content_draft_link_intents_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id) ON DELETE RESTRICT;


--
-- Name: content_draft_local_groundings content_draft_local_groundings_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_local_groundings
    ADD CONSTRAINT content_draft_local_groundings_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES public.content_drafts(id);


--
-- Name: content_draft_local_groundings content_draft_local_groundings_draft_id_section_position_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_local_groundings
    ADD CONSTRAINT content_draft_local_groundings_draft_id_section_position_fkey FOREIGN KEY (draft_id, section_position) REFERENCES public.content_draft_sections(draft_id, "position");


--
-- Name: content_draft_local_groundings content_draft_local_groundings_local_evidence_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_local_groundings
    ADD CONSTRAINT content_draft_local_groundings_local_evidence_id_fkey FOREIGN KEY (local_evidence_id) REFERENCES public.destination_local_evidence(id);


--
-- Name: content_draft_review_events content_draft_review_events_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_review_events
    ADD CONSTRAINT content_draft_review_events_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES public.content_drafts(id);


--
-- Name: content_draft_review_events content_draft_review_events_grant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_review_events
    ADD CONSTRAINT content_draft_review_events_grant_id_fkey FOREIGN KEY (grant_id) REFERENCES public.content_studio_access_grants(id);


--
-- Name: content_draft_review_events content_draft_review_events_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_review_events
    ADD CONSTRAINT content_draft_review_events_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id);


--
-- Name: content_draft_sections content_draft_sections_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_draft_sections
    ADD CONSTRAINT content_draft_sections_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES public.content_drafts(id) ON DELETE RESTRICT;


--
-- Name: content_drafts content_drafts_attempt_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES public.content_generation_inputs(attempt_id) ON DELETE RESTRICT;


--
-- Name: content_drafts content_drafts_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: content_drafts content_drafts_evaluation_id_request_id_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_evaluation_id_request_id_destination_id_fkey FOREIGN KEY (evaluation_id, request_id, destination_id) REFERENCES public.content_generation_evaluations(id, request_id, destination_id) ON DELETE RESTRICT;


--
-- Name: content_drafts content_drafts_opportunity_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_opportunity_id_fkey FOREIGN KEY (opportunity_id) REFERENCES public.content_opportunities(id) ON DELETE RESTRICT;


--
-- Name: content_drafts content_drafts_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id) ON DELETE RESTRICT;


--
-- Name: content_drafts content_drafts_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.content_generation_requests(id) ON DELETE RESTRICT;


--
-- Name: content_drafts content_drafts_target_content_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_drafts
    ADD CONSTRAINT content_drafts_target_content_id_fkey FOREIGN KEY (target_content_id) REFERENCES public.content_inventory_items(id) ON DELETE RESTRICT;


--
-- Name: content_editorial_revisions content_editorial_revisions_parent_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_editorial_revisions
    ADD CONSTRAINT content_editorial_revisions_parent_draft_id_fkey FOREIGN KEY (parent_draft_id) REFERENCES public.content_drafts(id) ON DELETE RESTRICT;


--
-- Name: content_generation_attempts content_generation_attempts_evaluation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_attempts
    ADD CONSTRAINT content_generation_attempts_evaluation_id_fkey FOREIGN KEY (evaluation_id) REFERENCES public.content_generation_evaluations(id) ON DELETE RESTRICT;


--
-- Name: content_generation_contexts content_generation_contexts_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_contexts
    ADD CONSTRAINT content_generation_contexts_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id) ON DELETE RESTRICT;


--
-- Name: content_generation_contexts content_generation_contexts_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_contexts
    ADD CONSTRAINT content_generation_contexts_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.content_generation_requests(id) ON DELETE RESTRICT;


--
-- Name: content_generation_contexts content_generation_contexts_seo_plan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_contexts
    ADD CONSTRAINT content_generation_contexts_seo_plan_id_fkey FOREIGN KEY (seo_plan_id) REFERENCES public.seo_content_plans(id) ON DELETE RESTRICT;


--
-- Name: content_generation_evaluations content_generation_evaluations_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_evaluations
    ADD CONSTRAINT content_generation_evaluations_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: content_generation_evaluations content_generation_evaluations_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_evaluations
    ADD CONSTRAINT content_generation_evaluations_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.content_generation_requests(id) ON DELETE RESTRICT;


--
-- Name: content_generation_inputs content_generation_inputs_attempt_id_evaluation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_inputs
    ADD CONSTRAINT content_generation_inputs_attempt_id_evaluation_id_fkey FOREIGN KEY (attempt_id, evaluation_id) REFERENCES public.content_generation_attempts(id, evaluation_id) ON DELETE RESTRICT;


--
-- Name: content_generation_inputs content_generation_inputs_evaluation_id_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_inputs
    ADD CONSTRAINT content_generation_inputs_evaluation_id_request_id_fkey FOREIGN KEY (evaluation_id, request_id) REFERENCES public.content_generation_evaluations(id, request_id) ON DELETE RESTRICT;


--
-- Name: content_generation_inputs content_generation_inputs_input_token_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_inputs
    ADD CONSTRAINT content_generation_inputs_input_token_fkey FOREIGN KEY (input_token) REFERENCES public.content_generation_attempts(input_token) ON DELETE RESTRICT;


--
-- Name: content_generation_inputs content_generation_inputs_opportunity_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_inputs
    ADD CONSTRAINT content_generation_inputs_opportunity_id_fkey FOREIGN KEY (opportunity_id) REFERENCES public.content_opportunities(id) ON DELETE RESTRICT;


--
-- Name: content_generation_inputs content_generation_inputs_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_inputs
    ADD CONSTRAINT content_generation_inputs_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.content_generation_policies(id) ON DELETE RESTRICT;


--
-- Name: content_generation_inputs content_generation_inputs_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_inputs
    ADD CONSTRAINT content_generation_inputs_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id) ON DELETE RESTRICT;


--
-- Name: content_generation_policy_state content_generation_policy_state_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_policy_state
    ADD CONSTRAINT content_generation_policy_state_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.content_generation_policies(id) ON DELETE RESTRICT;


--
-- Name: content_generation_requests content_generation_requests_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests
    ADD CONSTRAINT content_generation_requests_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: content_generation_requests content_generation_requests_editorial_revision_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests
    ADD CONSTRAINT content_generation_requests_editorial_revision_id_fkey FOREIGN KEY (editorial_revision_id) REFERENCES public.content_editorial_revisions(id) ON DELETE RESTRICT;


--
-- Name: content_generation_requests content_generation_requests_opportunity_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests
    ADD CONSTRAINT content_generation_requests_opportunity_id_fkey FOREIGN KEY (opportunity_id) REFERENCES public.content_opportunities(id) ON DELETE RESTRICT;


--
-- Name: content_generation_requests content_generation_requests_property_review_event_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests
    ADD CONSTRAINT content_generation_requests_property_review_event_id_fkey FOREIGN KEY (property_review_event_id) REFERENCES public.content_draft_review_events(id);


--
-- Name: content_generation_requests content_generation_requests_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests
    ADD CONSTRAINT content_generation_requests_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id) ON DELETE RESTRICT;


--
-- Name: content_generation_requests content_generation_requests_target_content_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_generation_requests
    ADD CONSTRAINT content_generation_requests_target_content_id_fkey FOREIGN KEY (target_content_id) REFERENCES public.content_inventory_items(id) ON DELETE RESTRICT;


--
-- Name: content_inventory_items content_inventory_items_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_items
    ADD CONSTRAINT content_inventory_items_snapshot_id_fkey FOREIGN KEY (snapshot_id) REFERENCES public.content_inventory_snapshots(id) ON DELETE RESTRICT;


--
-- Name: content_inventory_scopes content_inventory_scopes_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_scopes
    ADD CONSTRAINT content_inventory_scopes_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: content_inventory_snapshots content_inventory_snapshots_scope_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_snapshots
    ADD CONSTRAINT content_inventory_snapshots_scope_id_fkey FOREIGN KEY (scope_id) REFERENCES public.content_inventory_scopes(id) ON DELETE RESTRICT;


--
-- Name: content_local_guide_upgrade_results content_local_guide_upgrade_results_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrade_results
    ADD CONSTRAINT content_local_guide_upgrade_results_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.content_generation_requests(id);


--
-- Name: content_local_guide_upgrade_results content_local_guide_upgrade_results_upgrade_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrade_results
    ADD CONSTRAINT content_local_guide_upgrade_results_upgrade_id_fkey FOREIGN KEY (upgrade_id) REFERENCES public.content_local_guide_upgrades(id);


--
-- Name: content_local_guide_upgrades content_local_guide_upgrades_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrades
    ADD CONSTRAINT content_local_guide_upgrades_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id);


--
-- Name: content_local_guide_upgrades content_local_guide_upgrades_parent_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrades
    ADD CONSTRAINT content_local_guide_upgrades_parent_draft_id_fkey FOREIGN KEY (parent_draft_id) REFERENCES public.content_drafts(id);


--
-- Name: content_local_guide_upgrades content_local_guide_upgrades_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrades
    ADD CONSTRAINT content_local_guide_upgrades_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.content_generation_policies(id);


--
-- Name: content_local_guide_upgrades content_local_guide_upgrades_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_guide_upgrades
    ADD CONSTRAINT content_local_guide_upgrades_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id);


--
-- Name: content_local_research_demands content_local_research_demands_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_research_demands
    ADD CONSTRAINT content_local_research_demands_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id);


--
-- Name: content_local_research_demands content_local_research_demands_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_local_research_demands
    ADD CONSTRAINT content_local_research_demands_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id);


--
-- Name: content_opportunities content_opportunities_attempt_id_evaluation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunities
    ADD CONSTRAINT content_opportunities_attempt_id_evaluation_id_fkey FOREIGN KEY (attempt_id, evaluation_id) REFERENCES public.content_opportunity_attempts(id, evaluation_id) ON DELETE RESTRICT;


--
-- Name: content_opportunities content_opportunities_attempt_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunities
    ADD CONSTRAINT content_opportunities_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES public.content_opportunity_inputs(attempt_id) ON DELETE RESTRICT;


--
-- Name: content_opportunities content_opportunities_evaluation_id_finalization_id_destin_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunities
    ADD CONSTRAINT content_opportunities_evaluation_id_finalization_id_destin_fkey FOREIGN KEY (evaluation_id, finalization_id, destination_id) REFERENCES public.content_opportunity_evaluations(id, finalization_id, destination_id) ON DELETE RESTRICT;


--
-- Name: content_opportunities content_opportunities_inventory_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunities
    ADD CONSTRAINT content_opportunities_inventory_snapshot_id_fkey FOREIGN KEY (inventory_snapshot_id) REFERENCES public.content_inventory_snapshots(id) ON DELETE RESTRICT;


--
-- Name: content_opportunities content_opportunities_target_existing_content_id_inventory_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunities
    ADD CONSTRAINT content_opportunities_target_existing_content_id_inventory_fkey FOREIGN KEY (target_existing_content_id, inventory_snapshot_id) REFERENCES public.content_inventory_items(id, snapshot_id) ON DELETE RESTRICT;


--
-- Name: content_opportunity_attempts content_opportunity_attempts_evaluation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_attempts
    ADD CONSTRAINT content_opportunity_attempts_evaluation_id_fkey FOREIGN KEY (evaluation_id) REFERENCES public.content_opportunity_evaluations(id) ON DELETE RESTRICT;


--
-- Name: content_opportunity_evaluations content_opportunity_evaluations_assessment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evaluations
    ADD CONSTRAINT content_opportunity_evaluations_assessment_id_fkey FOREIGN KEY (assessment_id) REFERENCES public.destination_evidence_assessments(id) ON DELETE RESTRICT;


--
-- Name: content_opportunity_evaluations content_opportunity_evaluations_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evaluations
    ADD CONSTRAINT content_opportunity_evaluations_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: content_opportunity_evaluations content_opportunity_evaluations_editorial_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evaluations
    ADD CONSTRAINT content_opportunity_evaluations_editorial_request_id_fkey FOREIGN KEY (editorial_request_id) REFERENCES public.content_article_editorial_requests(id) ON DELETE RESTRICT;


--
-- Name: content_opportunity_evaluations content_opportunity_evaluations_finalization_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evaluations
    ADD CONSTRAINT content_opportunity_evaluations_finalization_id_fkey FOREIGN KEY (finalization_id) REFERENCES public.destination_research_finalizations(id) ON DELETE RESTRICT;


--
-- Name: content_opportunity_evidence content_opportunity_evidence_assessment_decision_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evidence
    ADD CONSTRAINT content_opportunity_evidence_assessment_decision_id_fkey FOREIGN KEY (assessment_decision_id) REFERENCES public.destination_evidence_assessment_claims(id) ON DELETE RESTRICT;


--
-- Name: content_opportunity_evidence content_opportunity_evidence_evidence_claim_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evidence
    ADD CONSTRAINT content_opportunity_evidence_evidence_claim_id_fkey FOREIGN KEY (evidence_claim_id) REFERENCES public.destination_evidence_claims(id) ON DELETE RESTRICT;


--
-- Name: content_opportunity_evidence content_opportunity_evidence_opportunity_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_evidence
    ADD CONSTRAINT content_opportunity_evidence_opportunity_id_fkey FOREIGN KEY (opportunity_id) REFERENCES public.content_opportunities(id) ON DELETE RESTRICT;


--
-- Name: content_opportunity_inputs content_opportunity_inputs_attempt_id_evaluation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_inputs
    ADD CONSTRAINT content_opportunity_inputs_attempt_id_evaluation_id_fkey FOREIGN KEY (attempt_id, evaluation_id) REFERENCES public.content_opportunity_attempts(id, evaluation_id) ON DELETE RESTRICT;


--
-- Name: content_opportunity_inputs content_opportunity_inputs_input_token_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_inputs
    ADD CONSTRAINT content_opportunity_inputs_input_token_fkey FOREIGN KEY (input_token) REFERENCES public.content_opportunity_attempts(input_token) ON DELETE RESTRICT;


--
-- Name: content_opportunity_inputs content_opportunity_inputs_inventory_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_opportunity_inputs
    ADD CONSTRAINT content_opportunity_inputs_inventory_snapshot_id_fkey FOREIGN KEY (inventory_snapshot_id) REFERENCES public.content_inventory_snapshots(id) ON DELETE RESTRICT;


--
-- Name: content_property_draft_contexts content_property_draft_contexts_parent_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_property_draft_contexts
    ADD CONSTRAINT content_property_draft_contexts_parent_draft_id_fkey FOREIGN KEY (parent_draft_id) REFERENCES public.content_drafts(id) ON DELETE RESTRICT;


--
-- Name: content_property_draft_contexts content_property_draft_contexts_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_property_draft_contexts
    ADD CONSTRAINT content_property_draft_contexts_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.content_generation_requests(id) ON DELETE RESTRICT;


--
-- Name: content_property_draft_contexts content_property_draft_contexts_research_finalization_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_property_draft_contexts
    ADD CONSTRAINT content_property_draft_contexts_research_finalization_id_fkey FOREIGN KEY (research_finalization_id) REFERENCES public.destination_research_finalizations(id) ON DELETE RESTRICT;


--
-- Name: content_property_freshness_events content_property_freshness_events_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_property_freshness_events
    ADD CONSTRAINT content_property_freshness_events_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id);


--
-- Name: content_retrospective_articles content_retrospective_articles_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_retrospective_articles
    ADD CONSTRAINT content_retrospective_articles_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id);


--
-- Name: content_semantic_candidates content_semantic_candidates_attempt_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_candidates
    ADD CONSTRAINT content_semantic_candidates_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES public.content_generation_attempts(id);


--
-- Name: content_semantic_candidates content_semantic_candidates_historical_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_candidates
    ADD CONSTRAINT content_semantic_candidates_historical_draft_id_fkey FOREIGN KEY (historical_draft_id) REFERENCES public.content_drafts(id);


--
-- Name: content_semantic_decisions content_semantic_decisions_candidate_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_decisions
    ADD CONSTRAINT content_semantic_decisions_candidate_id_fkey FOREIGN KEY (candidate_id) REFERENCES public.content_semantic_candidates(id);


--
-- Name: content_semantic_remediations content_semantic_remediations_candidate_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_remediations
    ADD CONSTRAINT content_semantic_remediations_candidate_id_fkey FOREIGN KEY (candidate_id) REFERENCES public.content_semantic_candidates(id);


--
-- Name: content_semantic_remediations content_semantic_remediations_draft_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_remediations
    ADD CONSTRAINT content_semantic_remediations_draft_id_fkey FOREIGN KEY (draft_id) REFERENCES public.content_drafts(id);


--
-- Name: content_semantic_remediations content_semantic_remediations_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_remediations
    ADD CONSTRAINT content_semantic_remediations_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.content_generation_requests(id);


--
-- Name: content_semantic_remediations content_semantic_remediations_review_event_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_semantic_remediations
    ADD CONSTRAINT content_semantic_remediations_review_event_id_fkey FOREIGN KEY (review_event_id) REFERENCES public.content_draft_review_events(id);


--
-- Name: content_studio_account_grants content_studio_account_grants_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_studio_account_grants
    ADD CONSTRAINT content_studio_account_grants_account_id_fkey FOREIGN KEY (account_id) REFERENCES public.content_studio_accounts(id);


--
-- Name: content_studio_account_grants content_studio_account_grants_grant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_studio_account_grants
    ADD CONSTRAINT content_studio_account_grants_grant_id_fkey FOREIGN KEY (grant_id) REFERENCES public.content_studio_access_grants(id);


--
-- Name: content_studio_invitations content_studio_invitations_used_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_studio_invitations
    ADD CONSTRAINT content_studio_invitations_used_by_fkey FOREIGN KEY (used_by) REFERENCES public.content_studio_accounts(id);


--
-- Name: destination_evidence_assessment_attempts destination_evidence_assessment_attempts_assessment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_attempts
    ADD CONSTRAINT destination_evidence_assessment_attempts_assessment_id_fkey FOREIGN KEY (assessment_id) REFERENCES public.destination_evidence_assessments(id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessment_claims destination_evidence_assessment_cla_matched_prior_claim_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_claims
    ADD CONSTRAINT destination_evidence_assessment_cla_matched_prior_claim_id_fkey FOREIGN KEY (matched_prior_claim_id) REFERENCES public.destination_evidence_claims(id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessment_claims destination_evidence_assessment_claim_origin_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_claims
    ADD CONSTRAINT destination_evidence_assessment_claim_origin_fk FOREIGN KEY (verification_id, destination_id) REFERENCES public.destination_evidence_verifications(id, destination_id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessment_claims destination_evidence_assessment_claims_assessment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_claims
    ADD CONSTRAINT destination_evidence_assessment_claims_assessment_id_fkey FOREIGN KEY (assessment_id) REFERENCES public.destination_evidence_assessments(id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessment_claims destination_evidence_assessment_claims_attempt_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_claims
    ADD CONSTRAINT destination_evidence_assessment_claims_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES public.destination_evidence_assessment_attempts(id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessment_claims destination_evidence_assessment_claims_evidence_claim_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_claims
    ADD CONSTRAINT destination_evidence_assessment_claims_evidence_claim_id_fkey FOREIGN KEY (evidence_claim_id) REFERENCES public.destination_evidence_claims(id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessments destination_evidence_assessment_destination_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessments
    ADD CONSTRAINT destination_evidence_assessment_destination_fk FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessments destination_evidence_assessment_discovery_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessments
    ADD CONSTRAINT destination_evidence_assessment_discovery_fk FOREIGN KEY (discovery_id) REFERENCES public.destination_research_discoveries(id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessment_inputs destination_evidence_assessment_inputs_attempt_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_inputs
    ADD CONSTRAINT destination_evidence_assessment_inputs_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES public.destination_evidence_assessment_attempts(id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessment_inputs destination_evidence_assessment_inputs_input_token_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessment_inputs
    ADD CONSTRAINT destination_evidence_assessment_inputs_input_token_fkey FOREIGN KEY (input_token) REFERENCES public.destination_evidence_assessment_attempts(input_token) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessments destination_evidence_assessment_run_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessments
    ADD CONSTRAINT destination_evidence_assessment_run_fk FOREIGN KEY (research_run_id) REFERENCES public.destination_research_runs(id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_assessments destination_evidence_assessment_verification_destination_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_assessments
    ADD CONSTRAINT destination_evidence_assessment_verification_destination_fk FOREIGN KEY (verification_id, destination_id) REFERENCES public.destination_evidence_verifications(id, destination_id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_claims destination_evidence_claims_source_evidence_id_verificatio_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_claims
    ADD CONSTRAINT destination_evidence_claims_source_evidence_id_verificatio_fkey FOREIGN KEY (source_evidence_id, verification_id, destination_id) REFERENCES public.destination_source_evidence(id, verification_id, destination_id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_recoveries destination_evidence_recoveri_verification_id_discovery_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_recoveries
    ADD CONSTRAINT destination_evidence_recoveri_verification_id_discovery_id_fkey FOREIGN KEY (verification_id, discovery_id, destination_id, research_run_id) REFERENCES public.destination_evidence_verifications(id, discovery_id, destination_id, research_run_id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_verifications destination_evidence_verifica_discovery_id_destination_id__fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verifications
    ADD CONSTRAINT destination_evidence_verifica_discovery_id_destination_id__fkey FOREIGN KEY (discovery_id, destination_id, research_run_id) REFERENCES public.destination_research_discoveries(id, destination_id, research_run_id) ON DELETE RESTRICT;


--
-- Name: destination_evidence_verification_attempts destination_evidence_verification_attempts_verification_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_evidence_verification_attempts
    ADD CONSTRAINT destination_evidence_verification_attempts_verification_id_fkey FOREIGN KEY (verification_id) REFERENCES public.destination_evidence_verifications(id) ON DELETE RESTRICT;


--
-- Name: destination_local_evidence_checks destination_local_evidence_checks_source_evidence_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_local_evidence_checks
    ADD CONSTRAINT destination_local_evidence_checks_source_evidence_id_fkey FOREIGN KEY (source_evidence_id) REFERENCES public.destination_source_evidence(id);


--
-- Name: destination_local_evidence destination_local_evidence_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_local_evidence
    ADD CONSTRAINT destination_local_evidence_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id);


--
-- Name: destination_local_evidence destination_local_evidence_source_evidence_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_local_evidence
    ADD CONSTRAINT destination_local_evidence_source_evidence_id_fkey FOREIGN KEY (source_evidence_id) REFERENCES public.destination_local_evidence_checks(source_evidence_id);


--
-- Name: destination_local_evidence destination_local_evidence_timely_check_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_local_evidence
    ADD CONSTRAINT destination_local_evidence_timely_check_id_fkey FOREIGN KEY (timely_check_id) REFERENCES public.destination_timely_checks(id);


--
-- Name: destination_region_assignments destination_region_assignments_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_region_assignments
    ADD CONSTRAINT destination_region_assignments_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id);


--
-- Name: destination_research_states destination_research_assessment_verification_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_states
    ADD CONSTRAINT destination_research_assessment_verification_fk FOREIGN KEY (assessment_verification_id, destination_id) REFERENCES public.destination_evidence_verifications(id, destination_id) ON DELETE RESTRICT;


--
-- Name: destination_research_discoveries destination_research_discoveries_destination_id_foreign; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_discoveries
    ADD CONSTRAINT destination_research_discoveries_destination_id_foreign FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: destination_research_discoveries destination_research_discoveries_research_run_id_foreign; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_discoveries
    ADD CONSTRAINT destination_research_discoveries_research_run_id_foreign FOREIGN KEY (research_run_id) REFERENCES public.destination_research_runs(id) ON DELETE RESTRICT;


--
-- Name: destination_research_fallback_attempts destination_research_fallback_attempts_fallback_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallback_attempts
    ADD CONSTRAINT destination_research_fallback_attempts_fallback_id_fkey FOREIGN KEY (fallback_id) REFERENCES public.destination_research_fallbacks(id) ON DELETE RESTRICT;


--
-- Name: destination_research_fallbacks destination_research_fallbacks_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallbacks
    ADD CONSTRAINT destination_research_fallbacks_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: destination_research_fallbacks destination_research_fallbacks_primary_assessment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallbacks
    ADD CONSTRAINT destination_research_fallbacks_primary_assessment_id_fkey FOREIGN KEY (primary_assessment_id) REFERENCES public.destination_evidence_assessments(id) ON DELETE RESTRICT;


--
-- Name: destination_research_fallbacks destination_research_fallbacks_research_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_fallbacks
    ADD CONSTRAINT destination_research_fallbacks_research_run_id_fkey FOREIGN KEY (research_run_id) REFERENCES public.destination_research_runs(id) ON DELETE RESTRICT;


--
-- Name: destination_research_finalizations destination_research_finalizations_assessment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_finalizations
    ADD CONSTRAINT destination_research_finalizations_assessment_id_fkey FOREIGN KEY (assessment_id) REFERENCES public.destination_evidence_assessments(id) ON DELETE RESTRICT;


--
-- Name: destination_research_finalizations destination_research_finalizations_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_finalizations
    ADD CONSTRAINT destination_research_finalizations_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: destination_research_finalizations destination_research_finalizations_fallback_execution_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_finalizations
    ADD CONSTRAINT destination_research_finalizations_fallback_execution_id_fkey FOREIGN KEY (fallback_execution_id) REFERENCES public.destination_research_fallbacks(id) ON DELETE RESTRICT;


--
-- Name: destination_research_finalizations destination_research_finalizations_research_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_finalizations
    ADD CONSTRAINT destination_research_finalizations_research_run_id_fkey FOREIGN KEY (research_run_id) REFERENCES public.destination_research_runs(id) ON DELETE RESTRICT;


--
-- Name: destination_research_finalizations destination_research_finalizations_verification_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_finalizations
    ADD CONSTRAINT destination_research_finalizations_verification_id_fkey FOREIGN KEY (verification_id) REFERENCES public.destination_evidence_verifications(id) ON DELETE RESTRICT;


--
-- Name: destination_research_recoveries destination_research_recoveries_research_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_recoveries
    ADD CONSTRAINT destination_research_recoveries_research_run_id_fkey FOREIGN KEY (research_run_id) REFERENCES public.destination_research_runs(id);


--
-- Name: destination_research_recoveries destination_research_recoveries_state_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_recoveries
    ADD CONSTRAINT destination_research_recoveries_state_id_fkey FOREIGN KEY (state_id) REFERENCES public.destination_research_states(id);


--
-- Name: destination_research_runs destination_research_runs_destination_id_foreign; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_runs
    ADD CONSTRAINT destination_research_runs_destination_id_foreign FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: destination_research_runs destination_research_runs_evidence_recovery_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_runs
    ADD CONSTRAINT destination_research_runs_evidence_recovery_id_fkey FOREIGN KEY (evidence_recovery_id) REFERENCES public.destination_evidence_recoveries(id) ON DELETE RESTRICT;


--
-- Name: destination_research_runs destination_research_runs_superseded_by_discovery_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_runs
    ADD CONSTRAINT destination_research_runs_superseded_by_discovery_id_fkey FOREIGN KEY (superseded_by_discovery_id) REFERENCES public.destination_research_discoveries(id) ON DELETE RESTRICT;


--
-- Name: destination_research_states destination_research_states_destination_id_foreign; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_states
    ADD CONSTRAINT destination_research_states_destination_id_foreign FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: destination_research_states destination_research_states_fallback_execution_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_states
    ADD CONSTRAINT destination_research_states_fallback_execution_id_fkey FOREIGN KEY (fallback_execution_id) REFERENCES public.destination_research_fallbacks(id) ON DELETE RESTRICT;


--
-- Name: destination_source_evidence destination_source_evidence_attempt_id_verification_id_own_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_source_evidence
    ADD CONSTRAINT destination_source_evidence_attempt_id_verification_id_own_fkey FOREIGN KEY (attempt_id, verification_id, ownership_token) REFERENCES public.destination_evidence_verification_attempts(id, verification_id, ownership_token) ON DELETE RESTRICT;


--
-- Name: destination_source_evidence destination_source_evidence_verification_id_discovery_id_d_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_source_evidence
    ADD CONSTRAINT destination_source_evidence_verification_id_discovery_id_d_fkey FOREIGN KEY (verification_id, discovery_id, destination_id, research_run_id) REFERENCES public.destination_evidence_verifications(id, discovery_id, destination_id, research_run_id) ON DELETE RESTRICT;


--
-- Name: destination_timely_candidates destination_timely_candidates_observed_task_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_candidates
    ADD CONSTRAINT destination_timely_candidates_observed_task_id_fkey FOREIGN KEY (observed_task_id) REFERENCES public.destination_timely_tasks(id);


--
-- Name: destination_timely_candidates destination_timely_candidates_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_candidates
    ADD CONSTRAINT destination_timely_candidates_run_id_fkey FOREIGN KEY (run_id) REFERENCES public.destination_timely_runs(id);


--
-- Name: destination_timely_checks destination_timely_checks_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_checks
    ADD CONSTRAINT destination_timely_checks_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id);


--
-- Name: destination_timely_checks destination_timely_checks_task_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_checks
    ADD CONSTRAINT destination_timely_checks_task_id_fkey FOREIGN KEY (task_id) REFERENCES public.destination_timely_tasks(id);


--
-- Name: destination_timely_editorials destination_timely_editorials_property_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_editorials
    ADD CONSTRAINT destination_timely_editorials_property_snapshot_id_fkey FOREIGN KEY (property_snapshot_id) REFERENCES public.property_snapshots(id);


--
-- Name: destination_timely_editorials destination_timely_editorials_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_editorials
    ADD CONSTRAINT destination_timely_editorials_run_id_fkey FOREIGN KEY (run_id) REFERENCES public.destination_timely_runs(id);


--
-- Name: destination_timely_runs destination_timely_runs_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_runs
    ADD CONSTRAINT destination_timely_runs_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id);


--
-- Name: destination_timely_tasks destination_timely_tasks_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_timely_tasks
    ADD CONSTRAINT destination_timely_tasks_run_id_fkey FOREIGN KEY (run_id) REFERENCES public.destination_timely_runs(id);


--
-- Name: destinations destinations_parent_destination_id_foreign; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destinations
    ADD CONSTRAINT destinations_parent_destination_id_foreign FOREIGN KEY (parent_destination_id) REFERENCES public.destinations(id) ON DELETE SET NULL;


--
-- Name: destination_research_discoveries discovery_fallback_attempt_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_discoveries
    ADD CONSTRAINT discovery_fallback_attempt_fk FOREIGN KEY (fallback_execution_id, fallback_ownership_token) REFERENCES public.destination_research_fallback_attempts(fallback_id, ownership_token) ON DELETE RESTRICT;


--
-- Name: destination_research_discoveries discovery_fallback_origin_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.destination_research_discoveries
    ADD CONSTRAINT discovery_fallback_origin_fk FOREIGN KEY (fallback_execution_id, destination_id, research_run_id) REFERENCES public.destination_research_fallbacks(id, destination_id, research_run_id) ON DELETE RESTRICT;


--
-- Name: content_inventory_scopes inventory_current_snapshot_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_inventory_scopes
    ADD CONSTRAINT inventory_current_snapshot_fk FOREIGN KEY (current_snapshot_id, id) REFERENCES public.content_inventory_snapshots(id, scope_id) ON DELETE RESTRICT;


--
-- Name: property_ingestion_events property_ingestion_destination_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_ingestion_events
    ADD CONSTRAINT property_ingestion_destination_fk FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: property_ingestion_events property_ingestion_snapshot_origin_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_ingestion_events
    ADD CONSTRAINT property_ingestion_snapshot_origin_fk FOREIGN KEY (property_snapshot_id, source_system, source_property_id, destination_id) REFERENCES public.property_snapshots(id, source_system, source_property_id, destination_id) ON DELETE RESTRICT;


--
-- Name: property_snapshots property_snapshots_destination_id_foreign; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.property_snapshots
    ADD CONSTRAINT property_snapshots_destination_id_foreign FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE SET NULL;


--
-- Name: provider_calls provider_calls_day_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.provider_calls
    ADD CONSTRAINT provider_calls_day_fkey FOREIGN KEY (day) REFERENCES public.provider_usage_days(day);


--
-- Name: seo_content_plan_attempts seo_content_plan_attempts_evaluation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_attempts
    ADD CONSTRAINT seo_content_plan_attempts_evaluation_id_fkey FOREIGN KEY (evaluation_id) REFERENCES public.seo_content_plan_evaluations(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_attempts seo_content_plan_attempts_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_attempts
    ADD CONSTRAINT seo_content_plan_attempts_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.seo_content_planning_policies(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_destination_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations
    ADD CONSTRAINT seo_content_plan_evaluations_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES public.destinations(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_editorial_revision_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations
    ADD CONSTRAINT seo_content_plan_evaluations_editorial_revision_id_fkey FOREIGN KEY (editorial_revision_id) REFERENCES public.content_editorial_revisions(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_opportunity_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations
    ADD CONSTRAINT seo_content_plan_evaluations_opportunity_id_fkey FOREIGN KEY (opportunity_id) REFERENCES public.content_opportunities(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_supersedes_evaluation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations
    ADD CONSTRAINT seo_content_plan_evaluations_supersedes_evaluation_id_fkey FOREIGN KEY (supersedes_evaluation_id) REFERENCES public.seo_content_plan_evaluations(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_waiting_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations
    ADD CONSTRAINT seo_content_plan_evaluations_waiting_policy_id_fkey FOREIGN KEY (waiting_policy_id) REFERENCES public.seo_content_planning_policies(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_evaluations seo_content_plan_evaluations_waiting_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evaluations
    ADD CONSTRAINT seo_content_plan_evaluations_waiting_snapshot_id_fkey FOREIGN KEY (waiting_snapshot_id) REFERENCES public.content_inventory_snapshots(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_evidence seo_content_plan_evidence_assessment_decision_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evidence
    ADD CONSTRAINT seo_content_plan_evidence_assessment_decision_id_fkey FOREIGN KEY (assessment_decision_id) REFERENCES public.destination_evidence_assessment_claims(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_evidence seo_content_plan_evidence_opportunity_id_evidence_claim_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evidence
    ADD CONSTRAINT seo_content_plan_evidence_opportunity_id_evidence_claim_id_fkey FOREIGN KEY (opportunity_id, evidence_claim_id) REFERENCES public.content_opportunity_evidence(opportunity_id, evidence_claim_id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_evidence seo_content_plan_evidence_plan_id_opportunity_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_evidence
    ADD CONSTRAINT seo_content_plan_evidence_plan_id_opportunity_id_fkey FOREIGN KEY (plan_id, opportunity_id) REFERENCES public.seo_content_plans(id, opportunity_id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_faq_questions seo_content_plan_faq_questions_plan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_faq_questions
    ADD CONSTRAINT seo_content_plan_faq_questions_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.seo_content_plans(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_inputs seo_content_plan_inputs_attempt_id_evaluation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_inputs
    ADD CONSTRAINT seo_content_plan_inputs_attempt_id_evaluation_id_fkey FOREIGN KEY (attempt_id, evaluation_id) REFERENCES public.seo_content_plan_attempts(id, evaluation_id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_inputs seo_content_plan_inputs_input_token_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_inputs
    ADD CONSTRAINT seo_content_plan_inputs_input_token_fkey FOREIGN KEY (input_token) REFERENCES public.seo_content_plan_attempts(input_token) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_inputs seo_content_plan_inputs_inventory_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_inputs
    ADD CONSTRAINT seo_content_plan_inputs_inventory_snapshot_id_fkey FOREIGN KEY (inventory_snapshot_id) REFERENCES public.content_inventory_snapshots(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_inputs seo_content_plan_inputs_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_inputs
    ADD CONSTRAINT seo_content_plan_inputs_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.seo_content_planning_policies(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_sections seo_content_plan_sections_plan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_sections
    ADD CONSTRAINT seo_content_plan_sections_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.seo_content_plans(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plan_sections seo_content_plan_sections_plan_id_parent_position_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_sections
    ADD CONSTRAINT seo_content_plan_sections_plan_id_parent_position_fkey FOREIGN KEY (plan_id, parent_position) REFERENCES public.seo_content_plan_sections(plan_id, "position") ON DELETE RESTRICT;


--
-- Name: seo_content_plan_topics seo_content_plan_topics_plan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plan_topics
    ADD CONSTRAINT seo_content_plan_topics_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.seo_content_plans(id) ON DELETE RESTRICT;


--
-- Name: seo_content_planning_policy_state seo_content_planning_policy_state_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_planning_policy_state
    ADD CONSTRAINT seo_content_planning_policy_state_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.seo_content_planning_policies(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plans seo_content_plans_attempt_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plans
    ADD CONSTRAINT seo_content_plans_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES public.seo_content_plan_inputs(attempt_id) ON DELETE RESTRICT;


--
-- Name: seo_content_plans seo_content_plans_evaluation_id_opportunity_id_destination_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plans
    ADD CONSTRAINT seo_content_plans_evaluation_id_opportunity_id_destination_fkey FOREIGN KEY (evaluation_id, opportunity_id, destination_id) REFERENCES public.seo_content_plan_evaluations(id, opportunity_id, destination_id) ON DELETE RESTRICT;


--
-- Name: seo_content_plans seo_content_plans_inventory_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plans
    ADD CONSTRAINT seo_content_plans_inventory_snapshot_id_fkey FOREIGN KEY (inventory_snapshot_id) REFERENCES public.content_inventory_snapshots(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plans seo_content_plans_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plans
    ADD CONSTRAINT seo_content_plans_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.seo_content_planning_policies(id) ON DELETE RESTRICT;


--
-- Name: seo_content_plans seo_content_plans_target_content_id_inventory_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.seo_content_plans
    ADD CONSTRAINT seo_content_plans_target_content_id_inventory_snapshot_id_fkey FOREIGN KEY (target_content_id, inventory_snapshot_id) REFERENCES public.content_inventory_items(id, snapshot_id) ON DELETE RESTRICT;


--
-- PostgreSQL database dump complete
--
