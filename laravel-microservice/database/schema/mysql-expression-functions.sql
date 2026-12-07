-- Native expression routines. Other routines and transaction contracts are installed separately.
DELIMITER $$
CREATE FUNCTION `automation_property_facts_hash`(`snapshot_id` BIGINT) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN SHA2(app_json_text((app_json_get(`generation_property_payload`(`snapshot_id`), 'facts'))), 256);
END$$

CREATE FUNCTION `automation_property_seo`(`snapshot_id` BIGINT) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (SELECT JSON_OBJECT('locale', 'en', 'h1', `p`.`title`, 'seo_title', LEFT(CONCAT(CONCAT(CONCAT(`p`.`title`, ' in '), `p`.`city`), ' | 9bnb'), 70), 'meta_description', LEFT(CONCAT(CONCAT(CONCAT(CONCAT('Explore ', `p`.`title`), ' in '), `p`.`city`), '. Read property details and amenities before planning your stay.'), 160), 'slug', CONCAT(CONCAT(app_trim(LEFT(REGEXP_REPLACE(app_translate(LOWER(CONCAT(CONCAT(`p`.`title`, '-'), `p`.`city`)), 'áéíóúüñ', 'aeiouun'), '[^a-z0-9]+', '-', 1, 0, 'c'), 80), '-', 'BOTH'), '-'), SUBSTR(MD5(CONCAT(CONCAT(`p`.`source_system`, '/'), `p`.`source_property_id`)), 1, 10)), 'method', 'property-facts-v1') AS `value` FROM `property_snapshots` AS `p` WHERE (`p`.`id` = `snapshot_id`));
END$$

CREATE FUNCTION `build_content_opportunity_input`(`eid` BIGINT, `sid` BIGINT, `frozen` DATETIME(6)) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `payload` JSON;
DECLARE `request` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `payload` = `build_general_content_opportunity_input`(`eid`, `sid`, `frozen`);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `request` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `r`.`id`, 'parent_evaluation_id', `r`.`parent_evaluation_id`, 'finalization_id', `r`.`finalization_id`, 'destination_id', `r`.`destination_id`, 'requested_content_type', `r`.`requested_content_type`, 'requested_action', `r`.`requested_action`, 'reason_code', `r`.`reason_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`r`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `request` FROM `content_article_editorial_requests` AS `r` JOIN `content_opportunity_evaluations` AS `e` ON (`e`.`editorial_request_id` = `r`.`id`) WHERE (`e`.`id` = `eid`) LIMIT 1;
END;
IF `_found` THEN
SET `payload` = app_json_set(`payload`, JSON_ARRAY('policy', 'content_types'), CAST('["article"]' AS JSON));
SET `payload` = app_json_set(`payload`, JSON_ARRAY('policy', 'actions'), CAST('["create"]' AS JSON));
SET `payload` = app_json_set(`payload`, JSON_ARRAY('policy', 'maximum_opportunities'), CAST('1' AS JSON));
SET `payload` = app_json_concat(`payload`, JSON_OBJECT('editorial_request', CAST(JSON_OBJECT('id', CAST(app_json_scalar_text(app_json_get(`request`, 'id')) AS SIGNED), 'parent_evaluation_id', CAST(app_json_scalar_text(app_json_get(`request`, 'parent_evaluation_id')) AS SIGNED), 'requested_content_type', app_json_scalar_text(app_json_get(`request`, 'requested_content_type')), 'requested_action', app_json_scalar_text(app_json_get(`request`, 'requested_action')), 'reason_code', app_json_scalar_text(app_json_get(`request`, 'reason_code'))) AS JSON)));
END IF;
RETURN `payload`;
END$$

CREATE FUNCTION `build_general_content_opportunity_input`(`eid` BIGINT, `sid` BIGINT, `frozen` DATETIME(6)) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

RETURN (WITH `identity` AS (SELECT `e`.*, `r`.`research_scope` AS `research_scope`, `d`.`name` AS `name`, `d`.`canonical_key` AS `canonical_key`, `d`.`status` AS `destination_status` FROM `content_opportunity_evaluations` AS `e` JOIN `destination_research_finalizations` AS `f` ON (`f`.`id` = `e`.`finalization_id`) JOIN `destination_research_runs` AS `r` ON (`r`.`id` = `f`.`research_run_id`) JOIN `destinations` AS `d` ON (`d`.`id` = `e`.`destination_id`) WHERE (`e`.`id` = `eid`)), `inventory` AS (SELECT /*+ NO_MERGE(`e`) */ `s`.*, `c`.`locale` AS `locale`, `c`.`source_system` AS `source_system` FROM `content_inventory_snapshots` AS `s` JOIN `content_inventory_scopes` AS `c` ON (`c`.`id` = `s`.`scope_id`) JOIN `identity` AS `e` ON (`e`.`destination_id` = `c`.`destination_id`) WHERE (`s`.`id` = `sid`)), `claims` AS (SELECT /*+ NO_MERGE(`e`) */ `a`.`id` AS `assessment_decision_id`, `c`.`id` AS `evidence_claim_id`, `a`.`classification` AS `classification`, `c`.`category` AS `category`, `c`.`statement` AS `statement`, `c`.`event_date` AS `event_date`, `c`.`claim_hash` AS `claim_hash` FROM `identity` AS `e` JOIN `destination_evidence_assessment_claims` AS `a` ON (`a`.`assessment_id` = `e`.`assessment_id`) JOIN `destination_evidence_claims` AS `c` ON (`c`.`id` = `a`.`evidence_claim_id`) WHERE ((((`e`.`research_scope` = 'baseline') AND (`a`.`classification` = 'baseline_fact'))) OR (((`e`.`research_scope` = 'recent_changes') AND (`a`.`classification` IN ('new_meaningful', 'new_nonmeaningful'))))) ORDER BY (`c`.`id` IS NULL) ASC, `c`.`id` ASC LIMIT 101), `candidates` AS (SELECT /*+ NO_MERGE(`s`) */ `x`.* FROM `inventory` AS `s` CROSS JOIN (SELECT `_derived`.`column0` AS `content_type` FROM (SELECT 'destination_guide' AS `column0` UNION ALL SELECT 'destination_page' UNION ALL SELECT 'article' UNION ALL SELECT 'faq') AS `_derived`) AS `t` CROSS JOIN LATERAL (SELECT `i`.`id` AS `id`, `i`.`content_type` AS `content_type`, `i`.`title` AS `title`, `i`.`locale` AS `locale`, `i`.`publication_status` AS `publication_status`, `i`.`metadata_fingerprint` AS `metadata_fingerprint` FROM `content_inventory_items` AS `i` WHERE (((`i`.`snapshot_id` = `s`.`id`) AND (`i`.`content_type` = `t`.`content_type`)) AND (`i`.`publication_status` IN ('published', 'draft', 'scheduled'))) ORDER BY (((`i`.`publication_status` = 'published')) IS NULL) DESC, ((`i`.`publication_status` = 'published')) DESC, (`i`.`id` IS NULL) ASC, `i`.`id` ASC LIMIT 8) AS `x`), `blocked` AS (SELECT /*+ NO_MERGE(`s`) */ DISTINCT `i`.`content_type` AS `content_type` FROM `inventory` AS `s` JOIN `content_inventory_items` AS `i` ON (`i`.`snapshot_id` = `s`.`id`) WHERE ((`i`.`content_type` IN ('destination_guide', 'destination_page', 'faq')) AND (`i`.`publication_status` IN ('published', 'draft', 'scheduled'))) UNION SELECT /*+ NO_MERGE(`e`) */ DISTINCT `o`.`content_type` AS `content_type` FROM `identity` AS `e` JOIN `content_opportunities` AS `o` ON (`o`.`destination_id` = `e`.`destination_id`) WHERE (((`o`.`evaluation_id` <> `e`.`id`) AND (`o`.`action` = 'create')) AND (`o`.`content_type` IN ('destination_guide', 'destination_page', 'faq')))) SELECT /*+ NO_MERGE(`e`) */ JSON_OBJECT('finalization', CAST(JSON_OBJECT('id', `e`.`finalization_id`, 'assessment_id', `e`.`assessment_id`, 'research_scope', `e`.`research_scope`) AS JSON), 'destination', CAST(JSON_OBJECT('id', `e`.`destination_id`, 'canonical_key', `e`.`canonical_key`, 'name', `e`.`name`, 'status', `e`.`destination_status`) AS JSON), 'inventory', CAST((SELECT /*+ NO_MERGE(`inventory`) */ JSON_OBJECT('snapshot_id', `inventory`.`id`, 'fingerprint', `inventory`.`fingerprint`, 'locale', `inventory`.`locale`, 'coverage', 'all_locales', 'source_system', `inventory`.`source_system`) AS `value` FROM `inventory` AS `inventory`) AS JSON), 'claims', CAST(COALESCE((SELECT /*+ NO_MERGE(`c`) */ app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('assessment_decision_id', `c`.`assessment_decision_id`, 'evidence_claim_id', `c`.`evidence_claim_id`, 'classification', `c`.`classification`, 'category', `c`.`category`, 'statement', `c`.`statement`, 'event_date', DATE_FORMAT(`c`.`event_date`, '%Y-%m-%d'), 'claim_hash', `c`.`claim_hash`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`c`.`evidence_claim_id` IS NULL) ASC, `c`.`evidence_claim_id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('assessment_decision_id', `c`.`assessment_decision_id`, 'evidence_claim_id', `c`.`evidence_claim_id`, 'classification', `c`.`classification`, 'category', `c`.`category`, 'statement', `c`.`statement`, 'event_date', DATE_FORMAT(`c`.`event_date`, '%Y-%m-%d'), 'claim_hash', `c`.`claim_hash`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM `claims` AS `c`), JSON_ARRAY()) AS JSON), 'candidates', CAST(COALESCE((SELECT /*+ NO_MERGE(`c`) */ app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('id', `c`.`id`, 'content_type', `c`.`content_type`, 'title', `c`.`title`, 'locale', `c`.`locale`, 'publication_status', `c`.`publication_status`, 'metadata_fingerprint', `c`.`metadata_fingerprint`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`c`.`content_type` IS NULL) ASC, `c`.`content_type` ASC, (`c`.`id` IS NULL) ASC, `c`.`id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('id', `c`.`id`, 'content_type', `c`.`content_type`, 'title', `c`.`title`, 'locale', `c`.`locale`, 'publication_status', `c`.`publication_status`, 'metadata_fingerprint', `c`.`metadata_fingerprint`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM `candidates` AS `c`), JSON_ARRAY()) AS JSON), 'policy', CAST(JSON_OBJECT('version', 'content-opportunity-v1', 'maximum_opportunities', 4, 'frozen_date', DATE_FORMAT(app_date((app_local_time(`frozen`, 'UTC'))), '%Y-%m-%d'), 'actions', CAST(JSON_ARRAY('create', 'update') AS JSON), 'content_types', CAST(JSON_ARRAY('destination_guide', 'destination_page', 'article', 'faq') AS JSON), 'create_blocked_types', CAST(COALESCE((SELECT /*+ NO_MERGE(`blocked`) */ app_json_array_aggregate(GROUP_CONCAT(COALESCE(JSON_QUOTE(`blocked`.`content_type`), 'null') ORDER BY (`blocked`.`content_type` IS NULL) ASC, `blocked`.`content_type` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(JSON_QUOTE(`blocked`.`content_type`), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM `blocked` AS `blocked`), JSON_ARRAY()) AS JSON)) AS JSON)) AS `value` FROM `identity` AS `e`);
END$$

CREATE FUNCTION `build_legacy_seo_content_plan_input`(`eid` BIGINT, `pid` BIGINT, `sid` BIGINT) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `result` JSON;
DECLARE `p` JSON;
DECLARE `pack` JSON;
DECLARE `loc` LONGTEXT;
DECLARE `oid` BIGINT;
DECLARE `destination_label` LONGTEXT;
DECLARE `claim_ids` JSON;
DECLARE `phrases` JSON;
DECLARE `headings` JSON;
DECLARE `questions` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `oid` = NULL;
END;
SET `_found` = TRUE;
SELECT `e`.`opportunity_id` AS `opportunity_id` INTO `oid` FROM `seo_content_plan_evaluations` AS `e` WHERE (`e`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT `seo_content_planning_policies`.`payload` AS `payload` INTO `p` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = `pid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `loc` = NULL;
SET `destination_label` = NULL;
END;
SET `_found` = TRUE;
SELECT (CASE WHEN (`o`.`action` = 'create') THEN app_json_scalar_text(app_json_get(`p`, 'create_locale')) ELSE `i`.`locale` END) AS `value`, `seo_public_text`(`d`.`name`) AS `value` INTO `loc`, `destination_label` FROM `content_opportunities` AS `o` JOIN `destinations` AS `d` ON (`d`.`id` = `o`.`destination_id`) LEFT JOIN `content_inventory_items` AS `i` ON (`i`.`id` = `seo_current_target`(`oid`, `sid`)) WHERE (`o`.`id` = `oid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `claim_ids` = NULL;
END;
SET `_found` = TRUE;
SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(`content_opportunity_evidence`.`evidence_claim_id` AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`content_opportunity_evidence`.`evidence_claim_id` IS NULL) ASC, `content_opportunity_evidence`.`evidence_claim_id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(`content_opportunity_evidence`.`evidence_claim_id` AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` INTO `claim_ids` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = `oid`) LIMIT 1;
END;
SET `pack` = app_json_get(app_json_get(`p`, 'locales'), `loc`);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `phrases` = NULL;
END;
SET `_found` = TRUE;
SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `destination_label`), 'evidence_claim_ids', CAST(`claim_ids` AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`t`.`ord` IS NULL) ASC, `t`.`ord` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `destination_label`), 'evidence_claim_ids', CAST(`claim_ids` AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY()) AS `value` INTO `phrases` FROM JSON_TABLE(app_json_get(`pack`, 'topics'), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR, `ord` FOR ORDINALITY)) AS `t` LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `headings` = NULL;
END;
SET `_found` = TRUE;
SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `destination_label`), 'evidence_claim_ids', CAST(JSON_ARRAY() AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`t`.`ord` IS NULL) ASC, `t`.`ord` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `destination_label`), 'evidence_claim_ids', CAST(JSON_ARRAY() AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY()) AS `value` INTO `headings` FROM JSON_TABLE(app_json_get(`pack`, 'headings'), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR, `ord` FOR ORDINALITY)) AS `t` LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `questions` = NULL;
END;
SET `_found` = TRUE;
SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `destination_label`), 'evidence_claim_ids', CAST(JSON_ARRAY() AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`t`.`ord` IS NULL) ASC, `t`.`ord` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `destination_label`), 'evidence_claim_ids', CAST(JSON_ARRAY() AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY()) AS `value` INTO `questions` FROM JSON_TABLE(app_json_get(`pack`, 'questions'), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR, `ord` FOR ORDINALITY)) AS `t` LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `phrases` = NULL;
END;
SET `_found` = TRUE;
SELECT app_json_concat(`phrases`, COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', `seo_public_text`(`c`.`statement`), 'evidence_claim_ids', CAST(JSON_ARRAY(`c`.`id`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`c`.`id` IS NULL) ASC, `c`.`id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', `seo_public_text`(`c`.`statement`), 'evidence_claim_ids', CAST(JSON_ARRAY(`c`.`id`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY())) AS `value` INTO `phrases` FROM `content_opportunity_evidence` AS `b` JOIN `destination_evidence_claims` AS `c` ON (`c`.`id` = `b`.`evidence_claim_id`) WHERE ((`b`.`opportunity_id` = `oid`) AND (`seo_public_text`(`c`.`statement`) IS NOT NULL)) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `headings` = NULL;
END;
SET `_found` = TRUE;
SELECT app_json_concat(`headings`, COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', `seo_public_text`(`c`.`statement`), 'evidence_claim_ids', CAST(JSON_ARRAY(`c`.`id`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`c`.`id` IS NULL) ASC, `c`.`id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', `seo_public_text`(`c`.`statement`), 'evidence_claim_ids', CAST(JSON_ARRAY(`c`.`id`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY())) AS `value` INTO `headings` FROM `content_opportunity_evidence` AS `b` JOIN `destination_evidence_claims` AS `c` ON (`c`.`id` = `b`.`evidence_claim_id`) WHERE ((`b`.`opportunity_id` = `oid`) AND (`seo_public_text`(`c`.`statement`) IS NOT NULL)) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `result` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('evaluation_id', `e`.`id`, 'opportunity', CAST(JSON_OBJECT('id', `o`.`id`, 'evaluation_id', `o`.`evaluation_id`, 'finalization_id', `o`.`finalization_id`, 'action', `o`.`action`, 'content_type', `o`.`content_type`, 'priority', `o`.`priority`, 'subject_fingerprint', `o`.`subject_fingerprint`) AS JSON), 'destination', CAST(JSON_OBJECT('id', `d`.`id`, 'name', `destination_label`) AS JSON), 'locale', `loc`, 'inventory', CAST(JSON_OBJECT('snapshot_id', `s`.`id`, 'fingerprint', `s`.`fingerprint`) AS JSON), 'target', CAST((CASE WHEN (`t`.`id` IS NULL) THEN NULL ELSE JSON_OBJECT('id', `t`.`id`, 'content_type', `t`.`content_type`, 'title', `seo_public_text`(`t`.`title`), 'locale', `t`.`locale`, 'publication_status', `t`.`publication_status`, 'metadata_fingerprint', `t`.`metadata_fingerprint`) END) AS JSON), 'claims', CAST((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('evidence_claim_id', `c`.`id`, 'assessment_decision_id', `a`.`id`, 'classification', `a`.`classification`, 'category', `c`.`category`, 'statement', `seo_public_text`(`c`.`statement`), 'event_date', DATE_FORMAT(`c`.`event_date`, '%Y-%m-%d'), 'claim_hash', `c`.`claim_hash`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`c`.`id` IS NULL) ASC, `c`.`id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('evidence_claim_id', `c`.`id`, 'assessment_decision_id', `a`.`id`, 'classification', `a`.`classification`, 'category', `c`.`category`, 'statement', `seo_public_text`(`c`.`statement`), 'event_date', DATE_FORMAT(`c`.`event_date`, '%Y-%m-%d'), 'claim_hash', `c`.`claim_hash`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM `content_opportunity_evidence` AS `b` JOIN `destination_evidence_claims` AS `c` ON (`c`.`id` = `b`.`evidence_claim_id`) JOIN `destination_evidence_assessment_claims` AS `a` ON (`a`.`id` = `b`.`assessment_decision_id`) WHERE (`b`.`opportunity_id` = `o`.`id`)) AS JSON), 'policy_id', `pid`, 'policy_fingerprint', (SELECT `seo_content_planning_policies`.`fingerprint` AS `fingerprint` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = `pid`)), 'policy', CAST(`p` AS JSON), 'allowed_search_intents', CAST((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(JSON_QUOTE(`jsonb_array_elements_text`.`value`), 'null') ORDER BY (`jsonb_array_elements_text`.`value` IS NULL) ASC, `jsonb_array_elements_text`.`value` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(JSON_QUOTE(`jsonb_array_elements_text`.`value`), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM JSON_TABLE(app_json_get(`p`, 'search_intents'), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements_text` WHERE ((`jsonb_array_elements_text`.`value` = 'informational') OR (((`jsonb_array_elements_text`.`value` = 'navigational') AND (`o`.`content_type` IN ('destination_guide', 'destination_page')))))) AS JSON), 'allowed_schema_intents', CAST((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(JSON_QUOTE(`jsonb_array_elements_text`.`value`), 'null') ORDER BY (`jsonb_array_elements_text`.`value` IS NULL) ASC, `jsonb_array_elements_text`.`value` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(JSON_QUOTE(`jsonb_array_elements_text`.`value`), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM JSON_TABLE(app_json_get(`p`, 'schema_intents'), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements_text` WHERE ((((`jsonb_array_elements_text`.`value` = 'BreadcrumbList') OR (((`o`.`content_type` IN ('destination_guide', 'destination_page')) AND (`jsonb_array_elements_text`.`value` = 'WebPage')))) OR (((`o`.`content_type` = 'article') AND (`jsonb_array_elements_text`.`value` IN ('Article', 'BlogPosting'))))) OR (((`o`.`content_type` = 'faq') AND (`jsonb_array_elements_text`.`value` = 'FAQPage'))))) AS JSON), 'allowed_update_scopes', CAST((CASE WHEN (`o`.`action` = 'create') THEN CAST('["initial_structure"]' AS JSON) WHEN EXISTS (SELECT 1 AS `value` FROM `content_opportunity_evidence` AS `b` JOIN `destination_evidence_assessment_claims` AS `a` ON (`a`.`id` = `b`.`assessment_decision_id`) WHERE ((`b`.`opportunity_id` = `o`.`id`) AND (`a`.`classification` = 'new_meaningful'))) THEN CAST('["metadata_refresh","faq_refresh","section_refresh","structural_refresh","full_rewrite"]' AS JSON) ELSE CAST('["metadata_refresh","faq_refresh","section_refresh"]' AS JSON) END) AS JSON), 'catalogue', CAST(JSON_OBJECT('phrases', CAST(`phrases` AS JSON), 'headings', CAST(`headings` AS JSON), 'questions', CAST(`questions` AS JSON)) AS JSON)) AS `value` INTO `result` FROM `seo_content_plan_evaluations` AS `e` JOIN `content_opportunities` AS `o` ON (`o`.`id` = `e`.`opportunity_id`) JOIN `destinations` AS `d` ON (`d`.`id` = `o`.`destination_id`) JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `sid`) LEFT JOIN `content_inventory_items` AS `t` ON (`t`.`id` = `seo_current_target`(`o`.`id`, `sid`)) WHERE (`e`.`id` = `eid`) LIMIT 1;
END;
RETURN `result`;
END$$

CREATE FUNCTION `build_seo_content_plan_input`(`eid` BIGINT, `pid` BIGINT, `sid` BIGINT) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `payload` JSON;
DECLARE `pack` JSON;
DECLARE `label` LONGTEXT;
DECLARE `ids` JSON;
DECLARE `phrases` JSON;
DECLARE `headings` JSON;
DECLARE `questions` JSON;
DECLARE `parent_locale` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `payload` = `build_legacy_seo_content_plan_input`(`eid`, `pid`, `sid`);
IF (app_json_scalar_text(app_json_get(app_json_get(`payload`, 'policy'), 'version')) <> 'seo-planning-v2') THEN
RETURN `payload`;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `parent_locale` = NULL;
END;
SET `_found` = TRUE;
SELECT `d`.`locale` AS `locale` INTO `parent_locale` FROM `seo_content_plan_evaluations` AS `e` JOIN `content_editorial_revisions` AS `r` ON (`r`.`id` = `e`.`editorial_revision_id`) JOIN `content_drafts` AS `d` ON (`d`.`id` = `r`.`parent_draft_id`) WHERE (`e`.`id` = `eid`) LIMIT 1;
END;
IF (`parent_locale` IS NOT NULL) THEN
SET `payload` = app_json_set(`payload`, JSON_ARRAY('locale'), CAST(JSON_QUOTE(`parent_locale`) AS JSON));
END IF;
SET `pack` = app_json_get(app_json_get(app_json_get(`payload`, 'policy'), 'locales'), (app_json_scalar_text(app_json_get(`payload`, 'locale'))));
SET `label` = app_json_scalar_text(app_json_get(app_json_get(`payload`, 'destination'), 'name'));
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `ids` = NULL;
END;
SET `_found` = TRUE;
SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(app_json_get(`c`.`value`, 'evidence_claim_id') AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (app_integer((app_json_scalar_text(app_json_get(`c`.`value`, 'evidence_claim_id'))), 'bigint') IS NULL) ASC, app_integer((app_json_scalar_text(app_json_get(`c`.`value`, 'evidence_claim_id'))), 'bigint') ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(app_json_get(`c`.`value`, 'evidence_claim_id') AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` INTO `ids` FROM JSON_TABLE(app_json_get(`payload`, 'claims'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `c` LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `phrases` = NULL;
END;
SET `_found` = TRUE;
SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `label`), 'evidence_claim_ids', CAST(`ids` AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`t`.`ord` IS NULL) ASC, `t`.`ord` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `label`), 'evidence_claim_ids', CAST(`ids` AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY()) AS `value` INTO `phrases` FROM JSON_TABLE(app_json_get(`pack`, 'topics'), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR, `ord` FOR ORDINALITY)) AS `t` LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `headings` = NULL;
END;
SET `_found` = TRUE;
SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `label`), 'evidence_claim_ids', CAST(JSON_ARRAY() AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`t`.`ord` IS NULL) ASC, `t`.`ord` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `label`), 'evidence_claim_ids', CAST(JSON_ARRAY() AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY()) AS `value` INTO `headings` FROM JSON_TABLE(app_json_get(`pack`, 'headings'), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR, `ord` FOR ORDINALITY)) AS `t` LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `questions` = NULL;
END;
SET `_found` = TRUE;
SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `label`), 'evidence_claim_ids', CAST(JSON_ARRAY() AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`t`.`ord` IS NULL) ASC, `t`.`ord` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', REPLACE(`t`.`value`, '{destination}', `label`), 'evidence_claim_ids', CAST(JSON_ARRAY() AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY()) AS `value` INTO `questions` FROM JSON_TABLE(app_json_get(`pack`, 'questions'), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR, `ord` FOR ORDINALITY)) AS `t` LIMIT 1;
END;
RETURN app_json_set(`payload`, JSON_ARRAY('catalogue'), JSON_OBJECT('phrases', CAST(`phrases` AS JSON), 'headings', CAST(`headings` AS JSON), 'questions', CAST(`questions` AS JSON)));
END$$

CREATE FUNCTION `content_finalization_processable`(`fid` BIGINT) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN EXISTS (SELECT 1 AS `value` FROM `destination_research_finalizations` AS `f` JOIN `destination_research_runs` AS `r` ON ((`r`.`id` = `f`.`research_run_id`) AND (`r`.`destination_id` = `f`.`destination_id`)) JOIN `destination_evidence_assessments` AS `a` ON ((((`a`.`id` = `f`.`assessment_id`) AND (`a`.`destination_id` = `f`.`destination_id`)) AND (`a`.`research_run_id` = `f`.`research_run_id`)) AND (`a`.`verification_id` = `f`.`verification_id`)) JOIN `destinations` AS `d` ON (`d`.`id` = `f`.`destination_id`) WHERE (((((`f`.`id` = `fid`) AND (`a`.`status` = 'completed')) AND (`a`.`completed_at` <= `f`.`completed_at`)) AND (`d`.`status` = 'active')) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_finalizations` AS `earlier` LEFT JOIN `content_opportunity_evaluations` AS `e` ON (`e`.`finalization_id` = `earlier`.`id`) WHERE (((`earlier`.`destination_id` = `f`.`destination_id`) AND (ROW(`earlier`.`completed_at`, `earlier`.`id`) < ROW(`f`.`completed_at`, `f`.`id`))) AND (((`e`.`id` IS NULL) OR (`e`.`status` NOT IN ('completed', 'exhausted')))))))));
END$$

CREATE FUNCTION `content_inventory_batch_fingerprint`(`items` JSON) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (SELECT SHA2(app_json_text(COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_ARRAY(`i`.`external_content_id`, `content_inventory_item_fingerprint`(`i`.`external_content_id`, `i`.`content_type`, `i`.`canonical_url`, `i`.`title`, `i`.`locale`, `i`.`publication_status`, app_timestamp(`i`.`source_updated_at`))) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`i`.`external_content_id` IS NULL) ASC, `i`.`external_content_id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_ARRAY(`i`.`external_content_id`, `content_inventory_item_fingerprint`(`i`.`external_content_id`, `i`.`content_type`, `i`.`canonical_url`, `i`.`title`, `i`.`locale`, `i`.`publication_status`, app_timestamp(`i`.`source_updated_at`))) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY())), 256) AS `value` FROM JSON_TABLE(`items`, '$[*]' COLUMNS (`external_content_id` LONGTEXT PATH '$."external_content_id"' NULL ON EMPTY ERROR ON ERROR, `content_type` LONGTEXT PATH '$."content_type"' NULL ON EMPTY ERROR ON ERROR, `canonical_url` LONGTEXT PATH '$."canonical_url"' NULL ON EMPTY ERROR ON ERROR, `title` LONGTEXT PATH '$."title"' NULL ON EMPTY ERROR ON ERROR, `locale` LONGTEXT PATH '$."locale"' NULL ON EMPTY ERROR ON ERROR, `publication_status` LONGTEXT PATH '$."publication_status"' NULL ON EMPTY ERROR ON ERROR, `source_updated_at` LONGTEXT PATH '$."source_updated_at"' NULL ON EMPTY ERROR ON ERROR)) AS `i`);
END$$

CREATE FUNCTION `content_inventory_item_fingerprint`(`external_id` LONGTEXT, `typ` LONGTEXT, `url` LONGTEXT, `heading` LONGTEXT, `loc` LONGTEXT, `pub` LONGTEXT, `source_at` DATETIME(6)) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN SHA2(app_json_text(JSON_ARRAY(`external_id`, `typ`, `url`, `heading`, `loc`, `pub`, app_epoch(`source_at`))), 256);
END$$

CREATE FUNCTION `content_opportunity_fingerprint`(`did` BIGINT, `loc` LONGTEXT, `typ` LONGTEXT, `act` LONGTEXT, `target` BIGINT, `ids` JSON) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN SHA2(app_json_text(JSON_ARRAY(`did`, LOWER(`loc`), `typ`, `act`, CAST((SELECT JSON_ARRAY(`s`.`source_system`, `i`.`external_content_id`) AS `value` FROM `content_inventory_items` AS `i` JOIN `content_inventory_snapshots` AS `v` ON (`v`.`id` = `i`.`snapshot_id`) JOIN `content_inventory_scopes` AS `s` ON (`s`.`id` = `v`.`scope_id`) WHERE (`i`.`id` = `target`)) AS JSON), CAST((SELECT app_json_unique(app_json_array_aggregate(GROUP_CONCAT(COALESCE(JSON_QUOTE(`destination_evidence_claims`.`claim_hash`), 'null') ORDER BY (`destination_evidence_claims`.`claim_hash` IS NULL) ASC, `destination_evidence_claims`.`claim_hash` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(JSON_QUOTE(`destination_evidence_claims`.`claim_hash`), 'null'))),0) + GREATEST(COUNT(*) - 1,0))) AS `value` FROM `destination_evidence_claims` AS `destination_evidence_claims` WHERE (`destination_evidence_claims`.`id` IN (SELECT app_integer(`jsonb_array_elements_text`.`value`, 'bigint') AS `value` FROM JSON_TABLE(`ids`, '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements_text`))) AS JSON))), 256);
END$$

CREATE FUNCTION `content_opportunity_reason`(`eid` BIGINT, `act` LONGTEXT, `ids` JSON) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

RETURN (SELECT (CASE WHEN (`r`.`research_scope` = 'baseline') THEN (CASE WHEN (`act` = 'create') THEN 'baseline_initial_surface_missing' ELSE 'baseline_existing_maintenance' END) WHEN EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_claims` AS `a` WHERE (((`a`.`assessment_id` = `e`.`assessment_id`) AND (`a`.`classification` = 'new_meaningful')) AND (`a`.`evidence_claim_id` IN (SELECT app_integer(`jsonb_array_elements_text`.`value`, 'bigint') AS `value` FROM JSON_TABLE(`ids`, '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements_text`)))) THEN (CASE WHEN (`act` = 'create') THEN 'meaningful_new_surface' ELSE 'meaningful_existing_surface_update' END) ELSE 'nonmeaningful_existing_maintenance' END) AS `value` FROM `content_opportunity_evaluations` AS `e` JOIN `destination_research_finalizations` AS `f` ON (`f`.`id` = `e`.`finalization_id`) JOIN `destination_research_runs` AS `r` ON (`r`.`id` = `f`.`research_run_id`) WHERE (`e`.`id` = `eid`));
END$$

CREATE FUNCTION `editorial_writing_policy_valid`(`policy` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (CASE WHEN (app_json_scalar_text(app_json_get(`policy`, 'version')) = 'content-generation-v4.6-developed-editorial') THEN COALESCE(((((app_json_get(`policy`, 'editorial_writing') = CAST('{"version":"hospitality-editorial-v1.5","prompt_sha256":"538d28375f963579c74c93aeb9962263d429bc182fcb96b284373c2c708e469e"}' AS JSON)) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'editorial_composition'), 'quality_version')) = 'explicit-findings-v4')) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'editorial_composition'), 'plan_version')) = 'fact-allocation-v3')) AND `editorial_writing_policy_valid_v45`(app_json_set(app_json_set(app_json_set(app_json_set(`policy`, JSON_ARRAY('version'), CAST('"content-generation-v4.5-natural-editorial"' AS JSON)), JSON_ARRAY('editorial_writing'), CAST('{"version":"hospitality-editorial-v1.4","prompt_sha256":"b40262f21ed5d2c626858236cafccb174e0f5d8cf75cd1bd1a850fd7d32adc1e"}' AS JSON)), JSON_ARRAY('editorial_composition', 'quality_version'), CAST('"explicit-findings-v3"' AS JSON)), JSON_ARRAY('editorial_composition', 'plan_version'), CAST('"fact-allocation-v2"' AS JSON)))), FALSE) ELSE `editorial_writing_policy_valid_v45`(`policy`) END);
END$$

CREATE FUNCTION `editorial_writing_policy_valid_v4`(`policy` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (CASE WHEN (app_json_scalar_text(app_json_get(`policy`, 'version')) = 'content-generation-v4-editorial-experience') THEN COALESCE((((app_json_get(`policy`, 'editorial_writing') = CAST('{"version":"hospitality-editorial-v1","prompt_sha256":"22d28c7dde8163a8f2a97445b9ffeee988c9ee57514f2573c8fb0762f175148a"}' AS JSON)) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'local_guide'), 'version')) = 'verified-local-evidence-v1')) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'semantic_grounding'), 'version')) = 'closed-world-local-guide-v1')), FALSE) ELSE (NOT (app_json_has_keys(`policy`, JSON_ARRAY('editorial_writing'), TRUE))) END);
END$$

CREATE FUNCTION `editorial_writing_policy_valid_v41`(`policy` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (CASE WHEN (app_json_scalar_text(app_json_get(`policy`, 'version')) = 'content-generation-v4.1-editorial-experience') THEN COALESCE((((app_json_get(`policy`, 'editorial_writing') = CAST('{"version":"hospitality-editorial-v1.1","prompt_sha256":"feb9e71177e72ae035459db9a4215c3a14b8a9ea1f05b3bd8e278f81dc68f012"}' AS JSON)) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'local_guide'), 'version')) = 'verified-local-evidence-v1')) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'semantic_grounding'), 'version')) = 'closed-world-local-guide-v1')), FALSE) ELSE `editorial_writing_policy_valid_v4`(`policy`) END);
END$$

CREATE FUNCTION `editorial_writing_policy_valid_v42`(`policy` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (CASE WHEN (app_json_scalar_text(app_json_get(`policy`, 'version')) = 'content-generation-v4.2-editorial-composition') THEN COALESCE((((((app_json_get(`policy`, 'editorial_writing') = CAST('{"version":"hospitality-editorial-v1.2","prompt_sha256":"9974c4480eb2e8d0469a34a6efa69fc6bc9b1092ca6975df312c3379230a393a"}' AS JSON)) AND ((app_json_remove((app_json_get(`policy`, 'editorial_composition')), JSON_ARRAY('max_rewrites'))) = CAST('{"version":"editorial-composition-v1","writer_timeout_seconds":60,"plan_version":"fact-allocation-v1","quality_version":"explicit-findings-v1","prompt_sha256":"fff388b858db2ec5099a72d9f960b97da92201576fb8b1f6aee0d6ab4f6d6d26"}' AS JSON))) AND (app_json_get(app_json_get(`policy`, 'editorial_composition'), 'max_rewrites') IN (CAST('0' AS JSON), CAST('1' AS JSON)))) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'local_guide'), 'version')) = 'verified-local-evidence-v1')) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'semantic_grounding'), 'version')) = 'closed-world-local-guide-v1')), FALSE) ELSE ((NOT (app_json_has_keys(`policy`, JSON_ARRAY('editorial_composition'), TRUE))) AND `editorial_writing_policy_valid_v41`(`policy`)) END);
END$$

CREATE FUNCTION `editorial_writing_policy_valid_v43`(`policy` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (CASE WHEN (app_json_scalar_text(app_json_get(`policy`, 'version')) = 'content-generation-v4.3-editorial-composition') THEN COALESCE((((((app_json_get(`policy`, 'editorial_writing') = CAST('{"version":"hospitality-editorial-v1.2","prompt_sha256":"9974c4480eb2e8d0469a34a6efa69fc6bc9b1092ca6975df312c3379230a393a"}' AS JSON)) AND ((app_json_remove((app_json_get(`policy`, 'editorial_composition')), JSON_ARRAY('max_rewrites'))) = CAST('{"version":"editorial-composition-v2","writer_timeout_seconds":120,"plan_version":"fact-allocation-v2","quality_version":"explicit-findings-v1","prompt_sha256":"fff388b858db2ec5099a72d9f960b97da92201576fb8b1f6aee0d6ab4f6d6d26"}' AS JSON))) AND (app_json_get(app_json_get(`policy`, 'editorial_composition'), 'max_rewrites') IN (CAST('0' AS JSON), CAST('1' AS JSON)))) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'local_guide'), 'version')) = 'verified-local-evidence-v1')) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'semantic_grounding'), 'version')) = 'closed-world-local-guide-v1')), FALSE) ELSE `editorial_writing_policy_valid_v42`(`policy`) END);
END$$

CREATE FUNCTION `editorial_writing_policy_valid_v44`(`policy` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (CASE WHEN (app_json_scalar_text(app_json_get(`policy`, 'version')) = 'content-generation-v4.4-editorial-composition') THEN COALESCE((((((app_json_get(`policy`, 'editorial_writing') = CAST('{
        "version":"hospitality-editorial-v1.3",
        "prompt_sha256":"95571d3636bf7f1297959f3a6750a573e822c8d74278cfbc6342e8aae8ade08a"
      }' AS JSON)) AND ((app_json_remove((app_json_get(`policy`, 'editorial_composition')), JSON_ARRAY('max_rewrites'))) = CAST('{
        "version":"editorial-composition-v3",
        "writer_timeout_seconds":120,
        "plan_version":"fact-allocation-v2",
        "quality_version":"explicit-findings-v2",
        "semantic_scope_version":"identity-location-v2",
        "prompt_sha256":"fff388b858db2ec5099a72d9f960b97da92201576fb8b1f6aee0d6ab4f6d6d26"
      }' AS JSON))) AND (app_json_get(app_json_get(`policy`, 'editorial_composition'), 'max_rewrites') IN (CAST('0' AS JSON), CAST('1' AS JSON)))) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'local_guide'), 'version')) = 'verified-local-evidence-v1')) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'semantic_grounding'), 'version')) = 'closed-world-local-guide-v1')), FALSE) ELSE `editorial_writing_policy_valid_v43`(`policy`) END);
END$$

CREATE FUNCTION `editorial_writing_policy_valid_v45`(`policy` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (CASE WHEN (app_json_scalar_text(app_json_get(`policy`, 'version')) = 'content-generation-v4.5-natural-editorial') THEN COALESCE((((app_json_get(`policy`, 'editorial_writing') = CAST('{"version":"hospitality-editorial-v1.4","prompt_sha256":"b40262f21ed5d2c626858236cafccb174e0f5d8cf75cd1bd1a850fd7d32adc1e"}' AS JSON)) AND (app_json_scalar_text(app_json_get(app_json_get(`policy`, 'editorial_composition'), 'quality_version')) = 'explicit-findings-v3')) AND `editorial_writing_policy_valid_v44`(app_json_set(app_json_set(app_json_set(`policy`, JSON_ARRAY('version'), CAST('"content-generation-v4.4-editorial-composition"' AS JSON)), JSON_ARRAY('editorial_writing'), CAST('{"version":"hospitality-editorial-v1.3","prompt_sha256":"95571d3636bf7f1297959f3a6750a573e822c8d74278cfbc6342e8aae8ade08a"}' AS JSON)), JSON_ARRAY('editorial_composition', 'quality_version'), CAST('"explicit-findings-v2"' AS JSON)))), FALSE) ELSE `editorial_writing_policy_valid_v44`(`policy`) END);
END$$

CREATE FUNCTION `evidence_failure_recoverable`(`reason` LONGTEXT) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN COALESCE((`reason` IN ('provider_timeout', 'provider_upstream_unavailable', 'provider_rate_limited', 'source_fetch_unavailable', 'provider_invalid_response', 'lease_expired', 'provider_unavailable', 'provider_configuration', 'provider_request_unavailable', 'worker_failed', 'dispatch_failed', 'provider_missing_provenance')), FALSE);
END$$

CREATE FUNCTION `generation_property_payload`(`snapshot_id` BIGINT) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (SELECT JSON_OBJECT('snapshot_id', `p`.`id`, 'source_system', `p`.`source_system`, 'source_property_id', `p`.`source_property_id`, 'facts', CAST(COALESCE((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('path', `f`.`path`, 'value', `f`.`value`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`f`.`position` IS NULL) ASC, `f`.`position` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('path', `f`.`path`, 'value', `f`.`value`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM (SELECT `k`.`key` AS `path`, app_json_scalar_text(app_json_get(JSON_OBJECT('id', `p`.`id`, 'public_id', `p`.`public_id`, 'destination_id', `p`.`destination_id`, 'source_system', `p`.`source_system`, 'source_property_id', `p`.`source_property_id`, 'source_property_slug', `p`.`source_property_slug`, 'source_property_url', `p`.`source_property_url`, 'title', `p`.`title`, 'description', `p`.`description`, 'property_type', `p`.`property_type`, 'listing_type', `p`.`listing_type`, 'property_status', `p`.`property_status`, 'address', `p`.`address`, 'city', `p`.`city`, 'region', `p`.`region`, 'country', `p`.`country`, 'country_code', `p`.`country_code`, 'bedrooms', `p`.`bedrooms`, 'bathrooms', `p`.`bathrooms`, 'guest_capacity', `p`.`guest_capacity`, 'currency', `p`.`currency`, 'nightly_price', `p`.`nightly_price`, 'latitude', `p`.`latitude`, 'longitude', `p`.`longitude`, 'amenities', CAST(`p`.`amenities` AS JSON), 'features', CAST(`p`.`features` AS JSON), 'images', CAST(`p`.`images` AS JSON), 'raw_source_payload', CAST(`p`.`raw_source_payload` AS JSON), 'snapshot_hash', `p`.`snapshot_hash`, 'is_current', CAST(IF(`p`.`is_current` IS NULL, 'null', IF(`p`.`is_current`, 'true', 'false')) AS JSON), 'source_updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`p`.`source_updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'snapshot_captured_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`p`.`snapshot_captured_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`p`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'updated_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`p`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'location', app_geography_text(`p`.`location`)), `k`.`key`)) AS `value`, `k`.`position` AS `position` FROM JSON_TABLE(JSON_ARRAY('title', 'description', 'property_type', 'listing_type', 'bedrooms', 'bathrooms', 'guest_capacity', 'city', 'region', 'country', 'nightly_price', 'currency'), '$[*]' COLUMNS (`key` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR, `position` FOR ORDINALITY)) AS `k` UNION ALL SELECT CONCAT('amenities.', ((`a`.`position` - 1))) AS `value`, app_json_scalar_text(app_json_path(`a`.`value`, '{}')) AS `value`, (20 + `a`.`position`) AS `value` FROM JSON_TABLE(COALESCE(`p`.`amenities`, JSON_ARRAY()), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR, `position` FOR ORDINALITY)) AS `a` WHERE (app_json_type(`a`.`value`) = 'string') UNION ALL SELECT CONCAT('features.', ((`a`.`position` - 1))) AS `value`, app_json_scalar_text(app_json_path(`a`.`value`, '{}')) AS `value`, (100 + `a`.`position`) AS `value` FROM JSON_TABLE(COALESCE(`p`.`features`, JSON_ARRAY()), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR, `position` FOR ORDINALITY)) AS `a` WHERE (app_json_type(`a`.`value`) = 'string')) AS `f` WHERE (((`f`.`value` IS NOT NULL) AND (`f`.`value` <> '')) AND (`f`.`position` <= 180))), JSON_ARRAY()) AS JSON)) AS `value` FROM `property_snapshots` AS `p` WHERE (`p`.`id` = `snapshot_id`));
END$$

CREATE FUNCTION `local_guide_catalogue`(`snapshot_id` BIGINT, `as_of` DATETIME(6)) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (WITH `property` AS (SELECT * FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = `snapshot_id`)), `latest` AS (SELECT `_ranked`.`id`, `_ranked`.`source_evidence_id`, `_ranked`.`destination_id`, `_ranked`.`name`, `_ranked`.`identity_key`, `_ranked`.`category`, `_ranked`.`description`, `_ranked`.`address`, `_ranked`.`operating_status`, `_ranked`.`opening_hours`, `_ranked`.`latitude`, `_ranked`.`longitude`, `_ranked`.`rating`, `_ranked`.`rating_count`, `_ranked`.`source_url`, `_ranked`.`source_authority`, `_ranked`.`checked_at`, `_ranked`.`geography_excerpt`, `_ranked`.`excerpts`, `_ranked`.`evidence_hash`, `_ranked`.`timely_check_id`, `_ranked`.`timely_item_index` FROM (SELECT `l`.`id` AS `id`, `l`.`source_evidence_id` AS `source_evidence_id`, `l`.`destination_id` AS `destination_id`, `l`.`name` AS `name`, `l`.`identity_key` AS `identity_key`, `l`.`category` AS `category`, `l`.`description` AS `description`, `l`.`address` AS `address`, `l`.`operating_status` AS `operating_status`, `l`.`opening_hours` AS `opening_hours`, `l`.`latitude` AS `latitude`, `l`.`longitude` AS `longitude`, `l`.`rating` AS `rating`, `l`.`rating_count` AS `rating_count`, `l`.`source_url` AS `source_url`, `l`.`source_authority` AS `source_authority`, `l`.`checked_at` AS `checked_at`, `l`.`geography_excerpt` AS `geography_excerpt`, `l`.`excerpts` AS `excerpts`, `l`.`evidence_hash` AS `evidence_hash`, `l`.`timely_check_id` AS `timely_check_id`, `l`.`timely_item_index` AS `timely_item_index`, ROW_NUMBER() OVER (PARTITION BY `l`.`identity_key`, `l`.`category` ORDER BY (`l`.`identity_key` IS NULL) ASC, `l`.`identity_key` ASC, (`l`.`category` IS NULL) ASC, `l`.`category` ASC, (`l`.`checked_at` IS NULL) DESC, `l`.`checked_at` DESC, (`l`.`id` IS NULL) DESC, `l`.`id` DESC) AS `_row_rank` FROM `destination_local_evidence` AS `l` JOIN `destination_source_evidence` AS `s` ON (`s`.`id` = `l`.`source_evidence_id`) JOIN `destination_evidence_verifications` AS `v` ON (`v`.`id` = `s`.`verification_id`) WHERE ((((`l`.`destination_id` = (SELECT /*+ NO_MERGE(`property`) */ `property`.`destination_id` AS `destination_id` FROM `property` AS `property`)) AND (`l`.`checked_at` <= `as_of`)) AND (`v`.`status` = 'completed')) AND EXISTS (SELECT 1 AS `value` FROM `destination_research_finalizations` AS `f` WHERE ((`f`.`destination_id` = `l`.`destination_id`) AND (`f`.`research_run_id` = `s`.`research_run_id`))))) AS `_ranked` WHERE `_row_rank`=1 ORDER BY (`_ranked`.`identity_key` IS NULL) ASC, `_ranked`.`identity_key` ASC, (`_ranked`.`category` IS NULL) ASC, `_ranked`.`category` ASC, (`_ranked`.`checked_at` IS NULL) DESC, `_ranked`.`checked_at` DESC, (`_ranked`.`id` IS NULL) DESC, `_ranked`.`id` DESC), `measured` AS (SELECT /*+ NO_MERGE(`l`) NO_MERGE(`p`) */ `l`.*, (CASE WHEN ((((`p`.`latitude` IS NOT NULL) AND (`p`.`longitude` IS NOT NULL)) AND (`l`.`latitude` IS NOT NULL)) AND (`l`.`longitude` IS NOT NULL)) THEN app_integer(ROUND(ROUND(ST_Distance(ST_SRID(POINT(`p`.`longitude`, `p`.`latitude`), 4326), ST_SRID(POINT(`l`.`longitude`, `l`.`latitude`), 4326))),0), 'integer') ELSE NULL END) AS `distance_meters` FROM `latest` AS `l` CROSS JOIN `property` AS `p` WHERE ((((`l`.`checked_at` >= (`as_of` - INTERVAL 7 DAY)) AND (`l`.`operating_status` IN ('listed', 'operating', 'not_applicable'))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_local_evidence` AS `closed` WHERE ((((`closed`.`destination_id` = `l`.`destination_id`) AND (`closed`.`identity_key` = `l`.`identity_key`)) AND (`closed`.`operating_status` IN ('closed', 'permanently_closed'))) AND (`closed`.`checked_at` >= `l`.`checked_at`))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_source_evidence` AS `newer` JOIN `destination_evidence_verifications` AS `nv` ON (`nv`.`id` = `newer`.`verification_id`) WHERE ((((((`newer`.`destination_id` = `l`.`destination_id`) AND (`newer`.`canonical_url` = `l`.`source_url`)) AND (`newer`.`verified_at` > `l`.`checked_at`)) AND (`newer`.`id` > `l`.`source_evidence_id`)) AND (`nv`.`status` = 'completed')) AND (`newer`.`fetch_status` IN ('unavailable', 'unsupported', 'invalid'))))))), `ranked` AS (SELECT /*+ NO_MERGE(`measured`) */ *, ROW_NUMBER() OVER (PARTITION BY (CASE WHEN (`measured`.`category` IN ('medical', 'grocery', 'pharmacy')) THEN 'essentials' WHEN (`measured`.`category` IN ('attraction', 'museum', 'park', 'landmark', 'shopping', 'activity', 'experience')) THEN 'attractions' ELSE `measured`.`category` END) ORDER BY ((CASE `measured`.`source_authority` WHEN 'official_business' THEN 0 WHEN 'government' THEN 1 WHEN 'official_tourism' THEN 1 WHEN 'authoritative_profile' THEN 2 ELSE 3 END) IS NULL) ASC, (CASE `measured`.`source_authority` WHEN 'official_business' THEN 0 WHEN 'government' THEN 1 WHEN 'official_tourism' THEN 1 WHEN 'authoritative_profile' THEN 2 ELSE 3 END) ASC, (`measured`.`distance_meters` IS NULL) ASC, `measured`.`distance_meters` ASC, (`measured`.`checked_at` IS NULL) DESC, `measured`.`checked_at` DESC, (`measured`.`id` IS NULL) ASC, `measured`.`id` ASC) AS `rank` FROM `measured` AS `measured` WHERE ((((`measured`.`distance_meters` IS NULL) OR (`measured`.`distance_meters` <= 10000))) AND (NOT ((((`measured`.`category` = 'activity') AND REGEXP_LIKE((CONCAT(CONCAT(`measured`.`name`, ' '), `measured`.`description`)), '\b(event|evento|fair|feria|festival|concert|concierto|exhibition|exposicion|exposición|celebration|celebracion|celebración|homenaje|expo|performance)\b', 'i')) AND `local_guide_has_calendar_date`(CONCAT(CONCAT(`measured`.`description`, ' '), (SELECT app_array_join(app_json_array_aggregate(GROUP_CONCAT(IF(`excerpt`.`value` IS NULL,NULL,COALESCE(JSON_QUOTE(`excerpt`.`value`), 'null')) SEPARATOR ','), COUNT(`excerpt`.`value`), COALESCE(SUM(OCTET_LENGTH(IF(`excerpt`.`value` IS NULL,NULL,COALESCE(JSON_QUOTE(`excerpt`.`value`), 'null')))),0) + GREATEST(COUNT(`excerpt`.`value`) - 1,0)), ' ') AS `value` FROM JSON_TABLE(`measured`.`excerpts`, '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `excerpt`)))))))), `selected` AS (SELECT /*+ NO_MERGE(`ranked`) */ * FROM `ranked` AS `ranked` WHERE (`ranked`.`rank` <= (CASE WHEN (`ranked`.`category` = 'restaurant') THEN 4 WHEN (`ranked`.`category` = 'cafe') THEN 2 WHEN (`ranked`.`category` IN ('medical', 'grocery', 'pharmacy')) THEN 3 WHEN (`ranked`.`category` IN ('food', 'destination')) THEN 2 ELSE 6 END))) SELECT /*+ NO_MERGE(`selected`) */ COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('local_evidence_id', `selected`.`id`, 'destination_id', `selected`.`destination_id`, 'name', `selected`.`name`, 'category', `selected`.`category`, 'description', `selected`.`description`, 'address', `selected`.`address`, 'operating_status', `selected`.`operating_status`, 'opening_hours', `selected`.`opening_hours`, 'rating', `selected`.`rating`, 'rating_count', `selected`.`rating_count`, 'distance_meters', `selected`.`distance_meters`, 'distance_basis', (CASE WHEN (`selected`.`distance_meters` IS NULL) THEN 'wider_city_area' ELSE 'straight_line_geodesic' END), 'source_url', `selected`.`source_url`, 'source_authority', `selected`.`source_authority`, 'checked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`selected`.`checked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'evidence_hash', `selected`.`evidence_hash`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`selected`.`category` IS NULL) ASC, `selected`.`category` ASC, (`selected`.`rank` IS NULL) ASC, `selected`.`rank` ASC, (`selected`.`id` IS NULL) ASC, `selected`.`id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('local_evidence_id', `selected`.`id`, 'destination_id', `selected`.`destination_id`, 'name', `selected`.`name`, 'category', `selected`.`category`, 'description', `selected`.`description`, 'address', `selected`.`address`, 'operating_status', `selected`.`operating_status`, 'opening_hours', `selected`.`opening_hours`, 'rating', `selected`.`rating`, 'rating_count', `selected`.`rating_count`, 'distance_meters', `selected`.`distance_meters`, 'distance_basis', (CASE WHEN (`selected`.`distance_meters` IS NULL) THEN 'wider_city_area' ELSE 'straight_line_geodesic' END), 'source_url', `selected`.`source_url`, 'source_authority', `selected`.`source_authority`, 'checked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`selected`.`checked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'evidence_hash', `selected`.`evidence_hash`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `selected` AS `selected`);
END$$

CREATE FUNCTION `local_guide_catalogue_before_evergreen_filter`(`snapshot_id` BIGINT, `as_of` DATETIME(6)) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (WITH `property` AS (SELECT * FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = `snapshot_id`)), `latest` AS (SELECT `_ranked`.`id`, `_ranked`.`source_evidence_id`, `_ranked`.`destination_id`, `_ranked`.`name`, `_ranked`.`identity_key`, `_ranked`.`category`, `_ranked`.`description`, `_ranked`.`address`, `_ranked`.`operating_status`, `_ranked`.`opening_hours`, `_ranked`.`latitude`, `_ranked`.`longitude`, `_ranked`.`rating`, `_ranked`.`rating_count`, `_ranked`.`source_url`, `_ranked`.`source_authority`, `_ranked`.`checked_at`, `_ranked`.`geography_excerpt`, `_ranked`.`excerpts`, `_ranked`.`evidence_hash`, `_ranked`.`timely_check_id`, `_ranked`.`timely_item_index` FROM (SELECT `l`.`id` AS `id`, `l`.`source_evidence_id` AS `source_evidence_id`, `l`.`destination_id` AS `destination_id`, `l`.`name` AS `name`, `l`.`identity_key` AS `identity_key`, `l`.`category` AS `category`, `l`.`description` AS `description`, `l`.`address` AS `address`, `l`.`operating_status` AS `operating_status`, `l`.`opening_hours` AS `opening_hours`, `l`.`latitude` AS `latitude`, `l`.`longitude` AS `longitude`, `l`.`rating` AS `rating`, `l`.`rating_count` AS `rating_count`, `l`.`source_url` AS `source_url`, `l`.`source_authority` AS `source_authority`, `l`.`checked_at` AS `checked_at`, `l`.`geography_excerpt` AS `geography_excerpt`, `l`.`excerpts` AS `excerpts`, `l`.`evidence_hash` AS `evidence_hash`, `l`.`timely_check_id` AS `timely_check_id`, `l`.`timely_item_index` AS `timely_item_index`, ROW_NUMBER() OVER (PARTITION BY `l`.`identity_key`, `l`.`category` ORDER BY (`l`.`identity_key` IS NULL) ASC, `l`.`identity_key` ASC, (`l`.`category` IS NULL) ASC, `l`.`category` ASC, (`l`.`checked_at` IS NULL) DESC, `l`.`checked_at` DESC, (`l`.`id` IS NULL) DESC, `l`.`id` DESC) AS `_row_rank` FROM `destination_local_evidence` AS `l` JOIN `destination_source_evidence` AS `s` ON (`s`.`id` = `l`.`source_evidence_id`) JOIN `destination_evidence_verifications` AS `v` ON (`v`.`id` = `s`.`verification_id`) WHERE ((((`l`.`destination_id` = (SELECT /*+ NO_MERGE(`property`) */ `property`.`destination_id` AS `destination_id` FROM `property` AS `property`)) AND (`l`.`checked_at` <= `as_of`)) AND (`v`.`status` = 'completed')) AND EXISTS (SELECT 1 AS `value` FROM `destination_research_finalizations` AS `f` WHERE ((`f`.`destination_id` = `l`.`destination_id`) AND (`f`.`research_run_id` = `s`.`research_run_id`))))) AS `_ranked` WHERE `_row_rank`=1 ORDER BY (`_ranked`.`identity_key` IS NULL) ASC, `_ranked`.`identity_key` ASC, (`_ranked`.`category` IS NULL) ASC, `_ranked`.`category` ASC, (`_ranked`.`checked_at` IS NULL) DESC, `_ranked`.`checked_at` DESC, (`_ranked`.`id` IS NULL) DESC, `_ranked`.`id` DESC), `measured` AS (SELECT /*+ NO_MERGE(`l`) NO_MERGE(`p`) */ `l`.*, (CASE WHEN ((((`p`.`latitude` IS NOT NULL) AND (`p`.`longitude` IS NOT NULL)) AND (`l`.`latitude` IS NOT NULL)) AND (`l`.`longitude` IS NOT NULL)) THEN app_integer(ROUND(ROUND(ST_Distance(ST_SRID(POINT(`p`.`longitude`, `p`.`latitude`), 4326), ST_SRID(POINT(`l`.`longitude`, `l`.`latitude`), 4326))),0), 'integer') ELSE NULL END) AS `distance_meters` FROM `latest` AS `l` CROSS JOIN `property` AS `p` WHERE ((((`l`.`checked_at` >= (`as_of` - INTERVAL 7 DAY)) AND (`l`.`operating_status` IN ('listed', 'operating', 'not_applicable'))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_local_evidence` AS `closed` WHERE ((((`closed`.`destination_id` = `l`.`destination_id`) AND (`closed`.`identity_key` = `l`.`identity_key`)) AND (`closed`.`operating_status` IN ('closed', 'permanently_closed'))) AND (`closed`.`checked_at` >= `l`.`checked_at`))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_source_evidence` AS `newer` JOIN `destination_evidence_verifications` AS `nv` ON (`nv`.`id` = `newer`.`verification_id`) WHERE ((((((`newer`.`destination_id` = `l`.`destination_id`) AND (`newer`.`canonical_url` = `l`.`source_url`)) AND (`newer`.`verified_at` > `l`.`checked_at`)) AND (`newer`.`id` > `l`.`source_evidence_id`)) AND (`nv`.`status` = 'completed')) AND (`newer`.`fetch_status` IN ('unavailable', 'unsupported', 'invalid'))))))), `ranked` AS (SELECT /*+ NO_MERGE(`measured`) */ *, ROW_NUMBER() OVER (PARTITION BY (CASE WHEN (`measured`.`category` IN ('medical', 'grocery', 'pharmacy')) THEN 'essentials' WHEN (`measured`.`category` IN ('attraction', 'museum', 'park', 'landmark', 'shopping', 'activity', 'experience')) THEN 'attractions' ELSE `measured`.`category` END) ORDER BY ((CASE `measured`.`source_authority` WHEN 'official_business' THEN 0 WHEN 'government' THEN 1 WHEN 'official_tourism' THEN 1 WHEN 'authoritative_profile' THEN 2 ELSE 3 END) IS NULL) ASC, (CASE `measured`.`source_authority` WHEN 'official_business' THEN 0 WHEN 'government' THEN 1 WHEN 'official_tourism' THEN 1 WHEN 'authoritative_profile' THEN 2 ELSE 3 END) ASC, (`measured`.`distance_meters` IS NULL) ASC, `measured`.`distance_meters` ASC, (`measured`.`checked_at` IS NULL) DESC, `measured`.`checked_at` DESC, (`measured`.`id` IS NULL) ASC, `measured`.`id` ASC) AS `rank` FROM `measured` AS `measured` WHERE ((`measured`.`distance_meters` IS NULL) OR (`measured`.`distance_meters` <= 10000))), `selected` AS (SELECT /*+ NO_MERGE(`ranked`) */ * FROM `ranked` AS `ranked` WHERE (`ranked`.`rank` <= (CASE WHEN (`ranked`.`category` = 'restaurant') THEN 4 WHEN (`ranked`.`category` = 'cafe') THEN 2 WHEN (`ranked`.`category` IN ('medical', 'grocery', 'pharmacy')) THEN 3 WHEN (`ranked`.`category` IN ('food', 'destination')) THEN 2 ELSE 6 END))) SELECT /*+ NO_MERGE(`selected`) */ COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('local_evidence_id', `selected`.`id`, 'destination_id', `selected`.`destination_id`, 'name', `selected`.`name`, 'category', `selected`.`category`, 'description', `selected`.`description`, 'address', `selected`.`address`, 'operating_status', `selected`.`operating_status`, 'opening_hours', `selected`.`opening_hours`, 'rating', `selected`.`rating`, 'rating_count', `selected`.`rating_count`, 'distance_meters', `selected`.`distance_meters`, 'distance_basis', (CASE WHEN (`selected`.`distance_meters` IS NULL) THEN 'wider_city_area' ELSE 'straight_line_geodesic' END), 'source_url', `selected`.`source_url`, 'source_authority', `selected`.`source_authority`, 'checked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`selected`.`checked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'evidence_hash', `selected`.`evidence_hash`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`selected`.`category` IS NULL) ASC, `selected`.`category` ASC, (`selected`.`rank` IS NULL) ASC, `selected`.`rank` ASC, (`selected`.`id` IS NULL) ASC, `selected`.`id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('local_evidence_id', `selected`.`id`, 'destination_id', `selected`.`destination_id`, 'name', `selected`.`name`, 'category', `selected`.`category`, 'description', `selected`.`description`, 'address', `selected`.`address`, 'operating_status', `selected`.`operating_status`, 'opening_hours', `selected`.`opening_hours`, 'rating', `selected`.`rating`, 'rating_count', `selected`.`rating_count`, 'distance_meters', `selected`.`distance_meters`, 'distance_basis', (CASE WHEN (`selected`.`distance_meters` IS NULL) THEN 'wider_city_area' ELSE 'straight_line_geodesic' END), 'source_url', `selected`.`source_url`, 'source_authority', `selected`.`source_authority`, 'checked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`selected`.`checked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'evidence_hash', `selected`.`evidence_hash`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `selected` AS `selected`);
END$$

CREATE FUNCTION `local_guide_has_calendar_date`(`value` LONGTEXT) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN REGEXP_LIKE(`value`, '(\b[0-9]{1,2}[[:space:]]+(de[[:space:]]+)?(enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre|january|february|march|april|may|june|july|august|september|october|november|december)\b|\b(january|february|march|april|may|june|july|august|september|october|november|december)[[:space:]]+[0-9]{1,2}\b|\b20[0-9]{2}[-/][0-9]{1,2}[-/][0-9]{1,2}\b|\b[0-9]{1,2}[-/.][0-9]{1,2}[-/.]20[0-9]{2}\b)', 'i');
END$$

CREATE FUNCTION `local_guide_input`(`snapshot_id` BIGINT, `as_of` DATETIME(6)) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN JSON_OBJECT('version', 'verified-local-evidence-v1', 'items', CAST(`local_guide_catalogue`(`snapshot_id`, `as_of`) AS JSON), 'status', (CASE WHEN EXISTS (SELECT 1 AS `value` FROM `destination_local_evidence_checks` AS `c` JOIN `destination_source_evidence` AS `s` ON (`s`.`id` = `c`.`source_evidence_id`) JOIN `destination_evidence_verifications` AS `v` ON (`v`.`id` = `s`.`verification_id`) WHERE (((((`s`.`destination_id` = (SELECT `property_snapshots`.`destination_id` AS `destination_id` FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = `snapshot_id`))) AND (`c`.`status` = 'completed')) AND (`v`.`status` = 'completed')) AND (`s`.`fetched_at` BETWEEN (`as_of` - INTERVAL 7 DAY) AND `as_of`)) AND EXISTS (SELECT 1 AS `value` FROM `destination_research_finalizations` AS `f` WHERE (`f`.`research_run_id` = `s`.`research_run_id`)))) THEN 'completed' ELSE 'unavailable' END));
END$$

CREATE FUNCTION `local_guide_scoped_sources`(`payload` JSON, `ids` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('kind', 'local_evidence', 'reference', CAST(app_json_get(`e`.`value`, 'local_evidence_id') AS JSON), 'value', CAST(app_json_remove(`e`.`value`, JSON_ARRAY('local_evidence_id', 'destination_id', 'evidence_hash')) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (app_integer((app_json_scalar_text(app_json_get(`e`.`value`, 'local_evidence_id'))), 'bigint') IS NULL) ASC, app_integer((app_json_scalar_text(app_json_get(`e`.`value`, 'local_evidence_id'))), 'bigint') ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('kind', 'local_evidence', 'reference', CAST(app_json_get(`e`.`value`, 'local_evidence_id') AS JSON), 'value', CAST(app_json_remove(`e`.`value`, JSON_ARRAY('local_evidence_id', 'destination_id', 'evidence_hash')) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM JSON_TABLE(COALESCE(app_json_get(app_json_get(`payload`, 'local_guide'), 'items'), '[]'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `e` WHERE JSON_CONTAINS(`ids`, JSON_ARRAY(CAST(app_json_get(`e`.`value`, 'local_evidence_id') AS JSON))));
END$$

CREATE FUNCTION `property_article_catalogue`(`snapshot_id` BIGINT, `as_of` DATETIME(6)) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN app_json_concat(`timely_article_catalogue`(`snapshot_id`, `as_of`), `property_article_evergreen_catalogue`(`snapshot_id`, `as_of`));
END$$

CREATE FUNCTION `property_article_claims`(`snapshot_id` BIGINT, `as_of` DATETIME(6)) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('evidence_claim_id', `x`.`evidence_claim_id`, 'statement', `x`.`statement`, 'category', `x`.`category`, 'event_date', DATE_FORMAT(`x`.`event_date`, '%Y-%m-%d'), 'classification', `x`.`classification`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`x`.`evidence_claim_id` IS NULL) ASC, `x`.`evidence_claim_id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('evidence_claim_id', `x`.`evidence_claim_id`, 'statement', `x`.`statement`, 'category', `x`.`category`, 'event_date', DATE_FORMAT(`x`.`event_date`, '%Y-%m-%d'), 'classification', `x`.`classification`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT DISTINCT `c`.`id` AS `evidence_claim_id`, `c`.`statement` AS `statement`, `c`.`category` AS `category`, `c`.`event_date` AS `event_date`, `a`.`classification` AS `classification` FROM `destination_evidence_claims` AS `c` JOIN `destination_evidence_assessment_claims` AS `a` ON (`a`.`evidence_claim_id` = `c`.`id`) JOIN `destination_research_finalizations` AS `f` ON (`f`.`assessment_id` = `a`.`assessment_id`) JOIN `destination_source_evidence` AS `s` ON (`s`.`id` = `c`.`source_evidence_id`) WHERE (((((((((`c`.`destination_id` = (SELECT `property_snapshots`.`destination_id` AS `destination_id` FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = `snapshot_id`))) AND (`a`.`classification` = 'new_meaningful')) AND `f`.`meaningful_change_detected`) AND (`f`.`completed_at` <= `as_of`)) AND (`c`.`verified_at` BETWEEN (`as_of` - INTERVAL 7 DAY) AND `as_of`)) AND (`s`.`verification_status` = 'verified')) AND (`s`.`fetch_status` = 'fetched')) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_source_evidence` AS `newer` JOIN `destination_evidence_verifications` AS `nv` ON (`nv`.`id` = `newer`.`verification_id`) WHERE (((((`newer`.`destination_id` = `c`.`destination_id`) AND (`newer`.`canonical_url` = `s`.`canonical_url`)) AND (`newer`.`id` > `s`.`id`)) AND (`nv`.`status` = 'completed')) AND (`newer`.`fetch_status` IN ('unavailable', 'unsupported', 'invalid')))))) AND (`c`.`event_date` BETWEEN (app_date((app_local_time(`as_of`, 'UTC'))) - INTERVAL (3) DAY) AND (app_date((app_local_time(`as_of`, 'UTC'))) + INTERVAL (30) DAY))) ORDER BY (`c`.`id` IS NULL) DESC, `c`.`id` DESC LIMIT 12) AS `x`);
END$$

CREATE FUNCTION `property_article_entity_keys`(`items` JSON, `claims` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(JSON_QUOTE(`keys`.`key`), 'null') ORDER BY ((`keys`.`key` COLLATE utf8mb4_0900_bin) IS NULL) ASC, (`keys`.`key` COLLATE utf8mb4_0900_bin) ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(JSON_QUOTE(`keys`.`key`), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT DISTINCT CONCAT('place:', (app_json_scalar_text(app_json_get(`e`.`value`, 'identity_key')))) AS `key` FROM JSON_TABLE(`items`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `e` UNION SELECT CONCAT('claim:', SHA2(CONCAT(CONCAT(LOWER(app_trim(app_json_scalar_text(app_json_get(`e`.`value`, 'statement')), ' ', 'BOTH')), '|'), COALESCE(app_json_scalar_text(app_json_get(`e`.`value`, 'event_date')), '')), 256)) AS `value` FROM JSON_TABLE(`claims`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `e`) AS `keys`);
END$$

CREATE FUNCTION `property_article_evergreen_catalogue`(`snapshot_id` BIGINT, `as_of` DATETIME(6)) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (WITH `property` AS (SELECT * FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = `snapshot_id`)), `latest` AS (SELECT `_ranked`.`id`, `_ranked`.`source_evidence_id`, `_ranked`.`destination_id`, `_ranked`.`name`, `_ranked`.`identity_key`, `_ranked`.`category`, `_ranked`.`description`, `_ranked`.`address`, `_ranked`.`operating_status`, `_ranked`.`opening_hours`, `_ranked`.`latitude`, `_ranked`.`longitude`, `_ranked`.`rating`, `_ranked`.`rating_count`, `_ranked`.`source_url`, `_ranked`.`source_authority`, `_ranked`.`checked_at`, `_ranked`.`geography_excerpt`, `_ranked`.`excerpts`, `_ranked`.`evidence_hash`, `_ranked`.`timely_check_id`, `_ranked`.`timely_item_index` FROM (SELECT `l`.`id` AS `id`, `l`.`source_evidence_id` AS `source_evidence_id`, `l`.`destination_id` AS `destination_id`, `l`.`name` AS `name`, `l`.`identity_key` AS `identity_key`, `l`.`category` AS `category`, `l`.`description` AS `description`, `l`.`address` AS `address`, `l`.`operating_status` AS `operating_status`, `l`.`opening_hours` AS `opening_hours`, `l`.`latitude` AS `latitude`, `l`.`longitude` AS `longitude`, `l`.`rating` AS `rating`, `l`.`rating_count` AS `rating_count`, `l`.`source_url` AS `source_url`, `l`.`source_authority` AS `source_authority`, `l`.`checked_at` AS `checked_at`, `l`.`geography_excerpt` AS `geography_excerpt`, `l`.`excerpts` AS `excerpts`, `l`.`evidence_hash` AS `evidence_hash`, `l`.`timely_check_id` AS `timely_check_id`, `l`.`timely_item_index` AS `timely_item_index`, ROW_NUMBER() OVER (PARTITION BY `l`.`identity_key`, `l`.`category` ORDER BY (`l`.`identity_key` IS NULL) ASC, `l`.`identity_key` ASC, (`l`.`category` IS NULL) ASC, `l`.`category` ASC, (`l`.`checked_at` IS NULL) DESC, `l`.`checked_at` DESC, (`l`.`id` IS NULL) DESC, `l`.`id` DESC) AS `_row_rank` FROM `destination_local_evidence` AS `l` JOIN `destination_source_evidence` AS `s` ON (`s`.`id` = `l`.`source_evidence_id`) JOIN `destination_evidence_verifications` AS `v` ON (`v`.`id` = `s`.`verification_id`) WHERE ((((`l`.`destination_id` = (SELECT /*+ NO_MERGE(`property`) */ `property`.`destination_id` AS `destination_id` FROM `property` AS `property`)) AND (`l`.`checked_at` <= `as_of`)) AND (`v`.`status` = 'completed')) AND EXISTS (SELECT 1 AS `value` FROM `destination_research_finalizations` AS `f` WHERE ((`f`.`destination_id` = `l`.`destination_id`) AND (`f`.`research_run_id` = `s`.`research_run_id`))))) AS `_ranked` WHERE `_row_rank`=1 ORDER BY (`_ranked`.`identity_key` IS NULL) ASC, `_ranked`.`identity_key` ASC, (`_ranked`.`category` IS NULL) ASC, `_ranked`.`category` ASC, (`_ranked`.`checked_at` IS NULL) DESC, `_ranked`.`checked_at` DESC, (`_ranked`.`id` IS NULL) DESC, `_ranked`.`id` DESC), `measured` AS (SELECT /*+ NO_MERGE(`l`) NO_MERGE(`p`) */ `l`.*, (CASE WHEN ((((`p`.`latitude` IS NOT NULL) AND (`p`.`longitude` IS NOT NULL)) AND (`l`.`latitude` IS NOT NULL)) AND (`l`.`longitude` IS NOT NULL)) THEN app_integer(ROUND(ROUND(ST_Distance(ST_SRID(POINT(`p`.`longitude`, `p`.`latitude`), 4326), ST_SRID(POINT(`l`.`longitude`, `l`.`latitude`), 4326))),0), 'integer') ELSE NULL END) AS `distance_meters` FROM `latest` AS `l` CROSS JOIN `property` AS `p` WHERE ((((`l`.`checked_at` >= (`as_of` - INTERVAL 7 DAY)) AND (`l`.`operating_status` IN ('listed', 'operating', 'not_applicable'))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_local_evidence` AS `closed` WHERE ((((`closed`.`destination_id` = `l`.`destination_id`) AND (`closed`.`identity_key` = `l`.`identity_key`)) AND (`closed`.`operating_status` IN ('closed', 'permanently_closed'))) AND (`closed`.`checked_at` >= `l`.`checked_at`))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_source_evidence` AS `newer` JOIN `destination_evidence_verifications` AS `nv` ON (`nv`.`id` = `newer`.`verification_id`) WHERE ((((((`newer`.`destination_id` = `l`.`destination_id`) AND (`newer`.`canonical_url` = `l`.`source_url`)) AND (`newer`.`verified_at` > `l`.`checked_at`)) AND (`newer`.`id` > `l`.`source_evidence_id`)) AND (`nv`.`status` = 'completed')) AND (`newer`.`fetch_status` IN ('unavailable', 'unsupported', 'invalid'))))))), `ranked` AS (SELECT /*+ NO_MERGE(`measured`) */ *, ROW_NUMBER() OVER (PARTITION BY `measured`.`category` ORDER BY ((CASE `measured`.`source_authority` WHEN 'official_business' THEN 0 WHEN 'government' THEN 1 WHEN 'official_tourism' THEN 1 WHEN 'authoritative_profile' THEN 2 ELSE 3 END) IS NULL) ASC, (CASE `measured`.`source_authority` WHEN 'official_business' THEN 0 WHEN 'government' THEN 1 WHEN 'official_tourism' THEN 1 WHEN 'authoritative_profile' THEN 2 ELSE 3 END) ASC, (`measured`.`distance_meters` IS NULL) ASC, `measured`.`distance_meters` ASC, (`measured`.`checked_at` IS NULL) DESC, `measured`.`checked_at` DESC, (`measured`.`id` IS NULL) ASC, `measured`.`id` ASC) AS `rank` FROM `measured` AS `measured` WHERE ((((`measured`.`distance_meters` IS NULL) OR (`measured`.`distance_meters` <= 10000))) AND (NOT ((((`measured`.`category` = 'activity') AND REGEXP_LIKE((CONCAT(CONCAT(`measured`.`name`, ' '), `measured`.`description`)), '\b(event|evento|fair|feria|festival|concert|concierto|exhibition|exposicion|exposición|celebration|celebracion|celebración|homenaje|expo|performance)\b', 'i')) AND `local_guide_has_calendar_date`(CONCAT(CONCAT(`measured`.`description`, ' '), (SELECT app_array_join(app_json_array_aggregate(GROUP_CONCAT(IF(`excerpt`.`value` IS NULL,NULL,COALESCE(JSON_QUOTE(`excerpt`.`value`), 'null')) SEPARATOR ','), COUNT(`excerpt`.`value`), COALESCE(SUM(OCTET_LENGTH(IF(`excerpt`.`value` IS NULL,NULL,COALESCE(JSON_QUOTE(`excerpt`.`value`), 'null')))),0) + GREATEST(COUNT(`excerpt`.`value`) - 1,0)), ' ') AS `value` FROM JSON_TABLE(`measured`.`excerpts`, '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `excerpt`)))))))), `selected` AS (SELECT /*+ NO_MERGE(`ranked`) */ * FROM `ranked` AS `ranked` WHERE (`ranked`.`rank` <= (CASE WHEN (`ranked`.`category` = 'restaurant') THEN 4 WHEN (`ranked`.`category` = 'cafe') THEN 2 WHEN (`ranked`.`category` IN ('medical', 'grocery', 'pharmacy')) THEN 3 WHEN (`ranked`.`category` IN ('food', 'destination')) THEN 2 ELSE 6 END))) SELECT /*+ NO_MERGE(`selected`) */ COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('local_evidence_id', `selected`.`id`, 'destination_id', `selected`.`destination_id`, 'name', `selected`.`name`, 'category', `selected`.`category`, 'description', `selected`.`description`, 'address', `selected`.`address`, 'operating_status', `selected`.`operating_status`, 'opening_hours', `selected`.`opening_hours`, 'rating', `selected`.`rating`, 'rating_count', `selected`.`rating_count`, 'distance_meters', `selected`.`distance_meters`, 'distance_basis', (CASE WHEN (`selected`.`distance_meters` IS NULL) THEN 'wider_city_area' ELSE 'straight_line_geodesic' END), 'source_url', `selected`.`source_url`, 'source_authority', `selected`.`source_authority`, 'checked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`selected`.`checked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'evidence_hash', `selected`.`evidence_hash`, 'identity_key', `selected`.`identity_key`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`selected`.`category` IS NULL) ASC, `selected`.`category` ASC, (`selected`.`rank` IS NULL) ASC, `selected`.`rank` ASC, (`selected`.`id` IS NULL) ASC, `selected`.`id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('local_evidence_id', `selected`.`id`, 'destination_id', `selected`.`destination_id`, 'name', `selected`.`name`, 'category', `selected`.`category`, 'description', `selected`.`description`, 'address', `selected`.`address`, 'operating_status', `selected`.`operating_status`, 'opening_hours', `selected`.`opening_hours`, 'rating', `selected`.`rating`, 'rating_count', `selected`.`rating_count`, 'distance_meters', `selected`.`distance_meters`, 'distance_basis', (CASE WHEN (`selected`.`distance_meters` IS NULL) THEN 'wider_city_area' ELSE 'straight_line_geodesic' END), 'source_url', `selected`.`source_url`, 'source_authority', `selected`.`source_authority`, 'checked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`selected`.`checked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'evidence_hash', `selected`.`evidence_hash`, 'identity_key', `selected`.`identity_key`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `selected` AS `selected`);
END$$

CREATE FUNCTION `property_article_sources_current`(`rid` BIGINT, `as_of` DATETIME(6)) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (SELECT COALESCE(MIN(((NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`t`.`local_items`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `selected` WHERE (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`property_article_catalogue`(`t`.`property_snapshot_id`, `as_of`), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `fresh` WHERE (`fresh`.`value` = `selected`.`value`))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`t`.`claims`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `selected` WHERE (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`property_article_claims`(`t`.`property_snapshot_id`, `as_of`), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `fresh` WHERE (`fresh`.`value` = `selected`.`value`))))))), FALSE) AS `value` FROM `content_article_topics` AS `t` WHERE (`t`.`request_id` = `rid`));
END$$

CREATE FUNCTION `render_grounded_content_body`(`response` JSON, `payload` JSON) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `parts` JSON;
DECLARE `s` JSON;
DECLARE `p` JSON;
DECLARE `links` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
SET `parts` = JSON_ARRAY();
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`response`, 'sections'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `s`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
SET `parts` = JSON_ARRAY_APPEND(`parts`, '$', CONCAT('## ', app_trim(app_json_scalar_text(app_json_get(`s`, 'heading')), ' ', 'BOTH')));
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`s`, 'paragraphs'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `p`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
SET `parts` = JSON_ARRAY_APPEND(`parts`, '$', app_trim(app_json_scalar_text(app_json_get(`p`, 'text')), ' ', 'BOTH'));
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `links` = NULL;
END;
SET `_found` = TRUE;
SELECT app_array_join(app_json_array_aggregate(GROUP_CONCAT(IF(CONCAT(CONCAT('[Verified source](', REPLACE(REPLACE(REPLACE(REPLACE(app_json_scalar_text(app_json_get(`e`.`value`, 'source_url')), '(', '%28'), ')', '%29'), '[', '%5B'), ']', '%5D')), ')') IS NULL,NULL,COALESCE(JSON_QUOTE(CONCAT(CONCAT('[Verified source](', REPLACE(REPLACE(REPLACE(REPLACE(app_json_scalar_text(app_json_get(`e`.`value`, 'source_url')), '(', '%28'), ')', '%29'), '[', '%5B'), ']', '%5D')), ')')), 'null')) ORDER BY (app_integer((app_json_scalar_text(app_json_get(`e`.`value`, 'local_evidence_id'))), 'bigint') IS NULL) ASC, app_integer((app_json_scalar_text(app_json_get(`e`.`value`, 'local_evidence_id'))), 'bigint') ASC SEPARATOR ','), COUNT(CONCAT(CONCAT('[Verified source](', REPLACE(REPLACE(REPLACE(REPLACE(app_json_scalar_text(app_json_get(`e`.`value`, 'source_url')), '(', '%28'), ')', '%29'), '[', '%5B'), ']', '%5D')), ')')), COALESCE(SUM(OCTET_LENGTH(IF(CONCAT(CONCAT('[Verified source](', REPLACE(REPLACE(REPLACE(REPLACE(app_json_scalar_text(app_json_get(`e`.`value`, 'source_url')), '(', '%28'), ')', '%29'), '[', '%5B'), ']', '%5D')), ')') IS NULL,NULL,COALESCE(JSON_QUOTE(CONCAT(CONCAT('[Verified source](', REPLACE(REPLACE(REPLACE(REPLACE(app_json_scalar_text(app_json_get(`e`.`value`, 'source_url')), '(', '%28'), ')', '%29'), '[', '%5B'), ']', '%5D')), ')')), 'null')))),0) + GREATEST(COUNT(CONCAT(CONCAT('[Verified source](', REPLACE(REPLACE(REPLACE(REPLACE(app_json_scalar_text(app_json_get(`e`.`value`, 'source_url')), '(', '%28'), ')', '%29'), '[', '%5B'), ']', '%5D')), ')')) - 1,0)), ' · ') AS `value` INTO `links` FROM JSON_TABLE(COALESCE(app_json_get(app_json_get(`payload`, 'local_guide'), 'items'), '[]'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `e` WHERE JSON_CONTAINS(COALESCE(app_json_get(`p`, 'local_evidence_ids'), '[]'), JSON_ARRAY(CAST(app_json_get(`e`.`value`, 'local_evidence_id') AS JSON))) LIMIT 1;
END;
IF (`links` IS NOT NULL) THEN
SET `parts` = JSON_ARRAY_APPEND(`parts`, '$', CONCAT('Sources: ', `links`));
END IF;
END LOOP;
CLOSE `_cursor_2`;
END;
END LOOP;
CLOSE `_cursor_1`;
END;
RETURN app_array_join(`parts`, '

');
END$$

CREATE FUNCTION `semantic_canonical_response`(`r` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `result` JSON;
DECLARE `si` INT;
DECLARE `pi` INT;
DECLARE `s` JSON;
DECLARE `p` JSON;
DECLARE `ids` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
SET `result` = `semantic_canonical_response_v2`(`r`);
SET `si` = 0;
IF (NOT (app_json_has_keys(app_json_get(app_json_get(app_json_get(app_json_get(`r`, 'sections'), 0), 'paragraphs'), 0), JSON_ARRAY('local_evidence_ids'), TRUE))) THEN
RETURN `result`;
END IF;
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`r`, 'sections'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `s`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
SET `pi` = 0;
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`s`, 'paragraphs'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `p`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `ids` = NULL;
END;
SET `_found` = TRUE;
SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`x`.`v` IS NULL) ASC, `x`.`v` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` INTO `ids` FROM (SELECT DISTINCT `jsonb_array_elements`.`value` AS `v` FROM JSON_TABLE(app_json_get(`p`, 'local_evidence_ids'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`) AS `x` LIMIT 1;
END;
SET `result` = app_json_set(`result`, JSON_ARRAY('sections', CAST(`si` AS CHAR), 'paragraphs', CAST(`pi` AS CHAR), 'local_evidence_ids'), `ids`);
SET `pi` = (`pi` + 1);
END LOOP;
CLOSE `_cursor_2`;
END;
SET `si` = (`si` + 1);
END LOOP;
CLOSE `_cursor_1`;
END;
RETURN `result`;
END$$

CREATE FUNCTION `semantic_canonical_response_v2`(`r` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN JSON_OBJECT('title', CAST(app_json_get(`r`, 'title') AS JSON), 'excerpt', CAST(app_json_get(`r`, 'excerpt') AS JSON), 'sections', CAST(COALESCE((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('heading', CAST(app_json_get(`ss`.`s`, 'heading') AS JSON), 'paragraphs', CAST((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', CAST(app_json_get(`ps`.`p`, 'text') AS JSON), 'property_fact_paths', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`x`.`v` IS NULL) ASC, `x`.`v` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT DISTINCT `v`.`value` AS `v` FROM JSON_TABLE(app_json_get(`ps`.`p`, 'property_fact_paths'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `v`) AS `x`) AS JSON), 'evidence_claim_ids', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`x`.`v` IS NULL) ASC, `x`.`v` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT DISTINCT `v`.`value` AS `v` FROM JSON_TABLE(app_json_get(`ps`.`p`, 'evidence_claim_ids'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `v`) AS `x`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`ps`.`pi` IS NULL) ASC, `ps`.`pi` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', CAST(app_json_get(`ps`.`p`, 'text') AS JSON), 'property_fact_paths', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`x`.`v` IS NULL) ASC, `x`.`v` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT DISTINCT `v`.`value` AS `v` FROM JSON_TABLE(app_json_get(`ps`.`p`, 'property_fact_paths'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `v`) AS `x`) AS JSON), 'evidence_claim_ids', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`x`.`v` IS NULL) ASC, `x`.`v` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT DISTINCT `v`.`value` AS `v` FROM JSON_TABLE(app_json_get(`ps`.`p`, 'evidence_claim_ids'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `v`) AS `x`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM JSON_TABLE(app_json_get(`ss`.`s`, 'paragraphs'), '$[*]' COLUMNS (`p` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR, `pi` FOR ORDINALITY)) AS `ps`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`ss`.`si` IS NULL) ASC, `ss`.`si` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('heading', CAST(app_json_get(`ss`.`s`, 'heading') AS JSON), 'paragraphs', CAST((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', CAST(app_json_get(`ps`.`p`, 'text') AS JSON), 'property_fact_paths', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`x`.`v` IS NULL) ASC, `x`.`v` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT DISTINCT `v`.`value` AS `v` FROM JSON_TABLE(app_json_get(`ps`.`p`, 'property_fact_paths'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `v`) AS `x`) AS JSON), 'evidence_claim_ids', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`x`.`v` IS NULL) ASC, `x`.`v` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT DISTINCT `v`.`value` AS `v` FROM JSON_TABLE(app_json_get(`ps`.`p`, 'evidence_claim_ids'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `v`) AS `x`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`ps`.`pi` IS NULL) ASC, `ps`.`pi` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', CAST(app_json_get(`ps`.`p`, 'text') AS JSON), 'property_fact_paths', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`x`.`v` IS NULL) ASC, `x`.`v` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT DISTINCT `v`.`value` AS `v` FROM JSON_TABLE(app_json_get(`ps`.`p`, 'property_fact_paths'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `v`) AS `x`) AS JSON), 'evidence_claim_ids', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`x`.`v` IS NULL) ASC, `x`.`v` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`x`.`v` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT DISTINCT `v`.`value` AS `v` FROM JSON_TABLE(app_json_get(`ps`.`p`, 'evidence_claim_ids'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `v`) AS `x`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM JSON_TABLE(app_json_get(`ss`.`s`, 'paragraphs'), '$[*]' COLUMNS (`p` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR, `pi` FOR ORDINALITY)) AS `ps`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM JSON_TABLE(app_json_get(`r`, 'sections'), '$[*]' COLUMNS (`s` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR, `si` FOR ORDINALITY)) AS `ss`), '[]') AS JSON));
END$$

CREATE FUNCTION `semantic_draft_response`(`draft` BIGINT) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `result` JSON;
DECLARE `si` INT;
DECLARE `pi` INT;
DECLARE `s` JSON;
DECLARE `p` JSON;
DECLARE `ids` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
SET `result` = `semantic_draft_response_v2`(`draft`);
SET `si` = 0;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `d` JOIN `content_generation_inputs` AS `i` ON (`i`.`attempt_id` = `d`.`attempt_id`) WHERE ((`d`.`id` = `draft`) AND app_json_has_keys(app_json_get(`i`.`payload`, 'policy'), JSON_ARRAY('local_guide'), TRUE)))) THEN
RETURN `result`;
END IF;
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`result`, 'sections'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `s`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
SET `pi` = 0;
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`s`, 'paragraphs'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `p`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `ids` = NULL;
END;
SET `_found` = TRUE;
SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(`content_draft_local_groundings`.`local_evidence_id` AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`content_draft_local_groundings`.`local_evidence_id` IS NULL) ASC, `content_draft_local_groundings`.`local_evidence_id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(`content_draft_local_groundings`.`local_evidence_id` AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` INTO `ids` FROM `content_draft_local_groundings` AS `content_draft_local_groundings` WHERE (((`content_draft_local_groundings`.`draft_id` = `draft`) AND (`content_draft_local_groundings`.`section_position` = `si`)) AND (`content_draft_local_groundings`.`paragraph_position` = `pi`)) LIMIT 1;
END;
SET `result` = app_json_set(`result`, JSON_ARRAY('sections', CAST(`si` AS CHAR), 'paragraphs', CAST(`pi` AS CHAR), 'local_evidence_ids'), `ids`);
SET `pi` = (`pi` + 1);
END LOOP;
CLOSE `_cursor_2`;
END;
SET `si` = (`si` + 1);
END LOOP;
CLOSE `_cursor_1`;
END;
RETURN `result`;
END$$

CREATE FUNCTION `semantic_draft_response_v2`(`draft` BIGINT) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (SELECT JSON_OBJECT('title', `d`.`title`, 'excerpt', `d`.`excerpt`, 'sections', CAST(COALESCE((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('heading', `s`.`heading`, 'paragraphs', CAST((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', CAST(`ps`.`p` AS JSON), 'property_fact_paths', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(JSON_QUOTE(`g`.`property_fact_path`), 'null') ORDER BY (`g`.`property_fact_path` IS NULL) ASC, `g`.`property_fact_path` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(JSON_QUOTE(`g`.`property_fact_path`), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `content_draft_groundings` AS `g` WHERE ((((`g`.`draft_id` = `d`.`id`) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = (`ps`.`pi` - 1))) AND (`g`.`source_kind` = 'property_fact'))) AS JSON), 'evidence_claim_ids', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(`g`.`evidence_claim_id` AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`g`.`evidence_claim_id` IS NULL) ASC, `g`.`evidence_claim_id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(`g`.`evidence_claim_id` AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `content_draft_groundings` AS `g` WHERE ((((`g`.`draft_id` = `d`.`id`) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = (`ps`.`pi` - 1))) AND (`g`.`source_kind` = 'evidence_claim'))) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`ps`.`pi` IS NULL) ASC, `ps`.`pi` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', CAST(`ps`.`p` AS JSON), 'property_fact_paths', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(JSON_QUOTE(`g`.`property_fact_path`), 'null') ORDER BY (`g`.`property_fact_path` IS NULL) ASC, `g`.`property_fact_path` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(JSON_QUOTE(`g`.`property_fact_path`), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `content_draft_groundings` AS `g` WHERE ((((`g`.`draft_id` = `d`.`id`) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = (`ps`.`pi` - 1))) AND (`g`.`source_kind` = 'property_fact'))) AS JSON), 'evidence_claim_ids', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(`g`.`evidence_claim_id` AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`g`.`evidence_claim_id` IS NULL) ASC, `g`.`evidence_claim_id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(`g`.`evidence_claim_id` AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `content_draft_groundings` AS `g` WHERE ((((`g`.`draft_id` = `d`.`id`) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = (`ps`.`pi` - 1))) AND (`g`.`source_kind` = 'evidence_claim'))) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM JSON_TABLE(`s`.`paragraphs`, '$[*]' COLUMNS (`p` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR, `pi` FOR ORDINALITY)) AS `ps`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`s`.`position` IS NULL) ASC, `s`.`position` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('heading', `s`.`heading`, 'paragraphs', CAST((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('text', CAST(`ps`.`p` AS JSON), 'property_fact_paths', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(JSON_QUOTE(`g`.`property_fact_path`), 'null') ORDER BY (`g`.`property_fact_path` IS NULL) ASC, `g`.`property_fact_path` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(JSON_QUOTE(`g`.`property_fact_path`), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `content_draft_groundings` AS `g` WHERE ((((`g`.`draft_id` = `d`.`id`) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = (`ps`.`pi` - 1))) AND (`g`.`source_kind` = 'property_fact'))) AS JSON), 'evidence_claim_ids', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(`g`.`evidence_claim_id` AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`g`.`evidence_claim_id` IS NULL) ASC, `g`.`evidence_claim_id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(`g`.`evidence_claim_id` AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `content_draft_groundings` AS `g` WHERE ((((`g`.`draft_id` = `d`.`id`) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = (`ps`.`pi` - 1))) AND (`g`.`source_kind` = 'evidence_claim'))) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`ps`.`pi` IS NULL) ASC, `ps`.`pi` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('text', CAST(`ps`.`p` AS JSON), 'property_fact_paths', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(JSON_QUOTE(`g`.`property_fact_path`), 'null') ORDER BY (`g`.`property_fact_path` IS NULL) ASC, `g`.`property_fact_path` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(JSON_QUOTE(`g`.`property_fact_path`), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `content_draft_groundings` AS `g` WHERE ((((`g`.`draft_id` = `d`.`id`) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = (`ps`.`pi` - 1))) AND (`g`.`source_kind` = 'property_fact'))) AS JSON), 'evidence_claim_ids', CAST((SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(`g`.`evidence_claim_id` AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`g`.`evidence_claim_id` IS NULL) ASC, `g`.`evidence_claim_id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(`g`.`evidence_claim_id` AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM `content_draft_groundings` AS `g` WHERE ((((`g`.`draft_id` = `d`.`id`) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = (`ps`.`pi` - 1))) AND (`g`.`source_kind` = 'evidence_claim'))) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM JSON_TABLE(`s`.`paragraphs`, '$[*]' COLUMNS (`p` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR, `pi` FOR ORDINALITY)) AS `ps`) AS JSON)) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM `content_draft_sections` AS `s` WHERE (`s`.`draft_id` = `d`.`id`)), '[]') AS JSON)) AS `value` FROM `content_drafts` AS `d` WHERE (`d`.`id` = `draft`));
END$$

CREATE FUNCTION `semantic_normalized_property_facts`(`snapshot_id` BIGINT) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN JSON_ARRAY();
END$$

CREATE FUNCTION `semantic_scoped_sources`(`payload` JSON, `paths` JSON, `claims` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN COALESCE((SELECT app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`x`.`source` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (app_json_scalar_text(app_json_get(`x`.`source`, 'kind')) IS NULL) ASC, app_json_scalar_text(app_json_get(`x`.`source`, 'kind')) ASC, (app_json_scalar_text(app_json_get(`x`.`source`, 'reference')) IS NULL) ASC, app_json_scalar_text(app_json_get(`x`.`source`, 'reference')) ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`x`.`source` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)) AS `value` FROM (SELECT app_json_concat(JSON_OBJECT('kind', 'property_fact', 'reference', CAST(app_json_get(`f`.`value`, 'path') AS JSON), 'value', CAST(app_json_get(`f`.`value`, 'value') AS JSON)), COALESCE((SELECT JSON_OBJECT('normalized_meaning', CAST(app_json_get(`n`.`value`, 'normalized_meaning') AS JSON), 'source_contract', CAST(app_json_get(`n`.`value`, 'contract') AS JSON)) AS `value` FROM JSON_TABLE(COALESCE(app_json_get(`payload`, 'normalized_property_facts'), '[]'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `n` WHERE ((app_json_get(`n`.`value`, 'path') = app_json_get(`f`.`value`, 'path')) AND (app_json_get(`n`.`value`, 'raw_value') = app_json_get(`f`.`value`, 'value')))), JSON_OBJECT())) AS `source` FROM JSON_TABLE(COALESCE(app_json_get(app_json_get(`payload`, 'property'), 'facts'), '[]'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `f` WHERE JSON_CONTAINS(`paths`, JSON_ARRAY(CAST(app_json_get(`f`.`value`, 'path') AS JSON))) UNION ALL SELECT JSON_OBJECT('kind', 'evidence_claim', 'reference', CAST(app_json_get(`c`.`value`, 'evidence_claim_id') AS JSON), 'value', CAST(app_json_get(`c`.`value`, 'statement') AS JSON)) AS `value` FROM JSON_TABLE(COALESCE(app_json_get(`payload`, 'claims'), '[]'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `c` WHERE JSON_CONTAINS(`claims`, JSON_ARRAY(CAST(app_json_get(`c`.`value`, 'evidence_claim_id') AS JSON)))) AS `x`), '[]');
END$$

CREATE FUNCTION `semantic_scoped_units`(`payload` JSON, `response` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN `semantic_scoped_units_v45`((CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(`payload`, 'policy'), 'version')) = 'content-generation-v4.6-developed-editorial') THEN app_json_set(`payload`, JSON_ARRAY('policy', 'version'), CAST('"content-generation-v4.5-natural-editorial"' AS JSON)) ELSE `payload` END), `response`);
END$$

CREATE FUNCTION `semantic_scoped_units_v2`(`payload` JSON, `response` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `units` JSON;
DECLARE `s` JSON;
DECLARE `p` JSON;
DECLARE `si` INT;
DECLARE `pi` INT;
DECLARE `sp` JSON;
DECLARE `sc` JSON;
DECLARE `ap` JSON;
DECLARE `ac` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
SET `units` = '[]';
SET `si` = 0;
SET `ap` = '[]';
SET `ac` = '[]';
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`response`, 'sections'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `s`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
SET `sp` = '[]';
SET `sc` = '[]';
SET `pi` = 0;
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`s`, 'paragraphs'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `p`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
SET `units` = app_json_concat(`units`, JSON_ARRAY(CAST(JSON_OBJECT('path', app_format('sections.%s.paragraphs.%s', JSON_ARRAY(`si`, `pi`)), 'text', CAST(app_json_get(`p`, 'text') AS JSON), 'cited_sources', CAST(`semantic_scoped_sources`(`payload`, app_json_get(`p`, 'property_fact_paths'), app_json_get(`p`, 'evidence_claim_ids')) AS JSON)) AS JSON)));
SET `sp` = app_json_concat(`sp`, (app_json_get(`p`, 'property_fact_paths')));
SET `sc` = app_json_concat(`sc`, (app_json_get(`p`, 'evidence_claim_ids')));
SET `pi` = (`pi` + 1);
END LOOP;
CLOSE `_cursor_2`;
END;
SET `units` = app_json_concat(`units`, JSON_ARRAY(CAST(JSON_OBJECT('path', app_format('sections.%s.heading', JSON_ARRAY(`si`)), 'text', CAST(app_json_get(`s`, 'heading') AS JSON), 'cited_sources', CAST(`semantic_scoped_sources`(`payload`, `sp`, `sc`) AS JSON)) AS JSON)));
SET `ap` = app_json_concat(`ap`, `sp`);
SET `ac` = app_json_concat(`ac`, `sc`);
SET `si` = (`si` + 1);
END LOOP;
CLOSE `_cursor_1`;
END;
SET `units` = app_json_concat(`units`, JSON_ARRAY(CAST(JSON_OBJECT('path', 'title', 'text', CAST(app_json_get(`response`, 'title') AS JSON), 'cited_sources', CAST(`semantic_scoped_sources`(`payload`, `ap`, `ac`) AS JSON)) AS JSON), CAST(JSON_OBJECT('path', 'excerpt', 'text', CAST(app_json_get(`response`, 'excerpt') AS JSON), 'cited_sources', CAST(`semantic_scoped_sources`(`payload`, `ap`, `ac`) AS JSON)) AS JSON)));
RETURN `units`;
END$$

CREATE FUNCTION `semantic_scoped_units_v3`(`payload` JSON, `response` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `units` JSON;
DECLARE `s` JSON;
DECLARE `p` JSON;
DECLARE `u` JSON;
DECLARE `si` INT;
DECLARE `pi` INT;
DECLARE `ui` INT;
DECLARE `ids` JSON;
DECLARE `section_ids` JSON;
DECLARE `all_ids` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
SET `units` = `semantic_scoped_units_v2`(`payload`, `response`);
SET `si` = 0;
SET `all_ids` = '[]';
IF (NOT (app_json_has_keys(app_json_get(`payload`, 'policy'), JSON_ARRAY('local_guide'), TRUE))) THEN
RETURN `units`;
END IF;
SET `ui` = 0;
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`response`, 'sections'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `s`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
SET `section_ids` = '[]';
SET `pi` = 0;
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`s`, 'paragraphs'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `p`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
SET `ids` = COALESCE(app_json_get(`p`, 'local_evidence_ids'), '[]');
SET `units` = app_json_set(`units`, JSON_ARRAY(CAST(`ui` AS CHAR), 'cited_sources'), app_json_concat((app_json_get(app_json_get(`units`, `ui`), 'cited_sources')), `local_guide_scoped_sources`(`payload`, `ids`)));
SET `section_ids` = app_json_concat(`section_ids`, `ids`);
SET `pi` = (`pi` + 1);
SET `ui` = (`ui` + 1);
END LOOP;
CLOSE `_cursor_2`;
END;
SET `units` = app_json_set(`units`, JSON_ARRAY(CAST(`ui` AS CHAR), 'cited_sources'), app_json_concat((app_json_get(app_json_get(`units`, `ui`), 'cited_sources')), `local_guide_scoped_sources`(`payload`, `section_ids`)));
SET `all_ids` = app_json_concat(`all_ids`, `section_ids`);
SET `ui` = (`ui` + 1);
SET `si` = (`si` + 1);
END LOOP;
CLOSE `_cursor_1`;
END;
SET `units` = app_json_set(`units`, JSON_ARRAY(CAST(`ui` AS CHAR), 'cited_sources'), app_json_concat((app_json_get(app_json_get(`units`, `ui`), 'cited_sources')), `local_guide_scoped_sources`(`payload`, `all_ids`)));
SET `ui` = (`ui` + 1);
SET `units` = app_json_set(`units`, JSON_ARRAY(CAST(`ui` AS CHAR), 'cited_sources'), app_json_concat((app_json_get(app_json_get(`units`, `ui`), 'cited_sources')), `local_guide_scoped_sources`(`payload`, `all_ids`)));
RETURN `units`;
END$$

CREATE FUNCTION `semantic_scoped_units_v44`(`payload` JSON, `response` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `units` JSON;
DECLARE `identity_sources` JSON;
DECLARE `source` JSON;
DECLARE `ui` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
SET `units` = `semantic_scoped_units_v3`(`payload`, `response`);
IF (COALESCE(app_json_scalar_text(app_json_get(app_json_get(`payload`, 'policy'), 'version')), '') <> 'content-generation-v4.4-editorial-composition') THEN
RETURN `units`;
END IF;
IF NOT ((app_json_scalar_text(app_json_get(app_json_get(app_json_get(`payload`, 'policy'), 'editorial_composition'), 'semantic_scope_version'))) <=> 'identity-location-v2') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'V4.4 semantic scope contract mismatch';
END IF;
SET `identity_sources` = `semantic_scoped_sources`(`payload`, CAST('[
            "title",
            "property_type",
            "city",
            "region",
            "country"
        ]' AS JSON), JSON_ARRAY());
IF (JSON_LENGTH(`units`) > 0) THEN
BEGIN
DECLARE `ui` INT;
DECLARE `_last_1` INT;
SET `ui` = 0;
SET `_last_1` = (JSON_LENGTH(`units`) - 1);
WHILE `ui` <= `_last_1` DO
IF ((app_json_scalar_text(app_json_get(app_json_get(`units`, `ui`), 'path'))) IN ('title', 'excerpt')) THEN
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(`identity_sources`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `source`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
IF (NOT (JSON_CONTAINS(COALESCE(app_json_get(app_json_get(`units`, `ui`), 'cited_sources'), JSON_ARRAY()), JSON_ARRAY(CAST(`source` AS JSON))))) THEN
SET `units` = app_json_set(`units`, JSON_ARRAY(CAST(`ui` AS CHAR), 'cited_sources'), app_json_concat(COALESCE(app_json_get(app_json_get(`units`, `ui`), 'cited_sources'), JSON_ARRAY()), JSON_ARRAY(CAST(`source` AS JSON))));
END IF;
END LOOP;
CLOSE `_cursor_2`;
END;
END IF;
SET `ui` = `ui` + 1;
END WHILE;
END;
END IF;
RETURN `units`;
END$$

CREATE FUNCTION `semantic_scoped_units_v45`(`payload` JSON, `response` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN `semantic_scoped_units_v44`((CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(`payload`, 'policy'), 'version')) = 'content-generation-v4.5-natural-editorial') THEN app_json_set(`payload`, JSON_ARRAY('policy', 'version'), CAST('"content-generation-v4.4-editorial-composition"' AS JSON)) ELSE `payload` END), `response`);
END$$

CREATE FUNCTION `seo_current_target`(`oid` BIGINT, `sid` BIGINT) RETURNS BIGINT NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (SELECT `current_item`.`id` AS `id` FROM `content_opportunities` AS `o` JOIN `content_inventory_items` AS `original` ON (`original`.`id` = `o`.`target_existing_content_id`) JOIN `content_inventory_snapshots` AS `original_snapshot` ON (`original_snapshot`.`id` = `original`.`snapshot_id`) JOIN `content_inventory_scopes` AS `original_scope` ON (`original_scope`.`id` = `original_snapshot`.`scope_id`) JOIN `content_inventory_snapshots` AS `current_snapshot` ON (`current_snapshot`.`id` = `sid`) JOIN `content_inventory_scopes` AS `current_scope` ON (((`current_scope`.`id` = `current_snapshot`.`scope_id`) AND (`current_scope`.`destination_id` = `o`.`destination_id`)) AND (`current_scope`.`source_system` = `original_scope`.`source_system`)) JOIN `content_inventory_items` AS `current_item` ON (((((`current_item`.`snapshot_id` = `sid`) AND (`current_item`.`external_content_id` = `original`.`external_content_id`)) AND (`current_item`.`content_type` = `o`.`content_type`)) AND (`current_item`.`locale` <=> `o`.`locale`)) AND (`current_item`.`publication_status` IN ('published', 'draft', 'scheduled'))) WHERE ((`o`.`id` = `oid`) AND (`o`.`action` = 'update')));
END$$

CREATE FUNCTION `seo_input_current`(`m` JSON, `at_time` DATETIME(6)) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (((CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED) <=> (SELECT `seo_content_planning_policy_state`.`policy_id` AS `policy_id` FROM `seo_content_planning_policy_state` AS `seo_content_planning_policy_state` WHERE `seo_content_planning_policy_state`.`id`)) AND (`seo_planning_reason`((SELECT `seo_content_plan_evaluations`.`opportunity_id` AS `opportunity_id` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED))), CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), `at_time`) IS NULL)) AND (app_json_get(`m`, 'payload') <=> `build_seo_content_plan_input`(CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED))));
END$$

CREATE FUNCTION `seo_json_keys`(`v` JSON, `keys` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (((app_json_type(`v`) = 'object') AND app_json_has_keys(`v`, `keys`, TRUE)) AND ((app_json_remove(`v`, `keys`)) = JSON_OBJECT()));
END$$

CREATE FUNCTION `seo_plan_due`(`oid` BIGINT, `at_time` DATETIME(6), `revision_id` BIGINT) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `o` JOIN `content_opportunity_evaluations` AS `upstream` ON ((`upstream`.`id` = `o`.`evaluation_id`) AND (`upstream`.`status` = 'completed')) JOIN `destinations` AS `d` ON ((`d`.`id` = `o`.`destination_id`) AND (`d`.`status` = 'active')) JOIN `seo_content_planning_policy_state` AS `ps` ON `ps`.`id` JOIN `seo_content_planning_policies` AS `p` ON ((`p`.`id` = `ps`.`policy_id`) AND app_boolean((app_json_scalar_text(app_json_get(`p`.`payload`, 'enabled'))))) LEFT JOIN LATERAL (SELECT `candidate`.* FROM `seo_content_plan_evaluations` AS `candidate` WHERE ((`candidate`.`opportunity_id` = `o`.`id`) AND (`candidate`.`editorial_revision_id` <=> `revision_id`)) ORDER BY (`candidate`.`id` IS NULL) DESC, `candidate`.`id` DESC LIMIT 1) AS `e` ON TRUE LEFT JOIN `content_inventory_scopes` AS `s` ON (`s`.`destination_id` = `o`.`destination_id`) WHERE (((`o`.`id` = `oid`) AND (((`revision_id` IS NULL) OR EXISTS (SELECT 1 AS `value` FROM `content_editorial_revisions` AS `r` JOIN `content_drafts` AS `draft` ON (`draft`.`id` = `r`.`parent_draft_id`) WHERE ((`r`.`id` = `revision_id`) AND (`draft`.`opportunity_id` = `o`.`id`)))))) AND (((((((`e`.`id` IS NULL) OR (`e`.`status` = 'pending')) OR (((`e`.`status` = 'running') AND (`e`.`lease_expires_at` <= `at_time`)))) OR (((`e`.`status` = 'retry_wait') AND (`e`.`retry_at` <= `at_time`)))) OR ((((`e`.`status` = 'policy_wait') AND (`e`.`retry_at` <= `at_time`)) AND NOT (`e`.`waiting_policy_id` <=> `ps`.`policy_id`)))) OR ((((`e`.`status` IN ('inventory_wait', 'reconciliation_required')) AND (`e`.`retry_at` <= `at_time`)) AND ((NOT (`e`.`waiting_snapshot_id` <=> `s`.`current_snapshot_id`) OR NOT (`e`.`waiting_policy_id` <=> `ps`.`policy_id`)))))))));
END$$

CREATE FUNCTION `seo_plan_fields`(`r` JSON) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `k` LONGTEXT;
DECLARE `h` JSON;
DECLARE `child` JSON;
DECLARE `n` INT;
DECLARE `parent` INT;
DECLARE `ord` INT;
DECLARE `path` LONGTEXT;
DECLARE `kind` LONGTEXT;
DECLARE `ordinal` INT;
DECLARE `parent_position` INT;
DECLARE `node` JSON;
DECLARE `_rows` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
SET `_rows` = JSON_ARRAY();
SET `n` = 0;
SET `ord` = 0;
BEGIN
DECLARE `_array_1` JSON;
DECLARE `_index_1` INT DEFAULT 0;
SET `_array_1` = JSON_ARRAY('primary_topic', 'seo_title', 'meta_description', 'h1');
WHILE `_index_1` < JSON_LENGTH(`_array_1`) DO
SET `k` = app_json_scalar_text(app_json_get(`_array_1`, CAST(`_index_1` AS CHAR)));
SET `path` = `k`;
SET `kind` = (CASE WHEN (`k` = 'primary_topic') THEN 'topic' ELSE 'metadata' END);
SET `ordinal` = 0;
SET `parent_position` = NULL;
SET `node` = app_json_get(`r`, `k`);
SET `_rows` = JSON_ARRAY_APPEND(`_rows`,'$',JSON_OBJECT('path', `path`, 'kind', `kind`, 'ordinal', `ordinal`, 'parent_position', `parent_position`, 'node', CAST(`node` AS JSON)));
SET `_index_1` = `_index_1` + 1;
END WHILE;
END;
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`r`, 'supporting_topics'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `h`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
SET `ord` = (`ord` + 1);
SET `path` = CONCAT('supporting_topics.', CAST(((`ord` - 1)) AS CHAR));
SET `kind` = 'topic';
SET `ordinal` = `ord`;
SET `parent_position` = NULL;
SET `node` = `h`;
SET `_rows` = JSON_ARRAY_APPEND(`_rows`,'$',JSON_OBJECT('path', `path`, 'kind', `kind`, 'ordinal', `ordinal`, 'parent_position', `parent_position`, 'node', CAST(`node` AS JSON)));
END LOOP;
CLOSE `_cursor_2`;
END;
SET `ord` = 0;
BEGIN
DECLARE `_finished_3` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_3` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`r`, 'outline'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_3` = TRUE;
OPEN `_cursor_3`;
fetch_loop_3: LOOP
FETCH `_cursor_3` INTO `h`;
IF `_finished_3` THEN LEAVE fetch_loop_3; END IF;
SET `path` = CONCAT(CONCAT('outline.', CAST(`ord` AS CHAR)), '.h2');
SET `kind` = 'h2';
SET `ordinal` = `n`;
SET `parent` = `n`;
SET `parent_position` = NULL;
SET `node` = app_json_get(`h`, 'h2');
SET `_rows` = JSON_ARRAY_APPEND(`_rows`,'$',JSON_OBJECT('path', `path`, 'kind', `kind`, 'ordinal', `ordinal`, 'parent_position', `parent_position`, 'node', CAST(`node` AS JSON)));
SET `n` = (`n` + 1);
BEGIN
DECLARE `_finished_4` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_4` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`h`, 'h3'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_4` = TRUE;
OPEN `_cursor_4`;
fetch_loop_4: LOOP
FETCH `_cursor_4` INTO `child`;
IF `_finished_4` THEN LEAVE fetch_loop_4; END IF;
SET `path` = CONCAT(CONCAT(CONCAT('outline.', CAST(`ord` AS CHAR)), '.h3.'), CAST((((`n` - `parent`) - 1)) AS CHAR));
SET `kind` = 'h3';
SET `ordinal` = `n`;
SET `parent_position` = `parent`;
SET `node` = `child`;
SET `_rows` = JSON_ARRAY_APPEND(`_rows`,'$',JSON_OBJECT('path', `path`, 'kind', `kind`, 'ordinal', `ordinal`, 'parent_position', `parent_position`, 'node', CAST(`node` AS JSON)));
SET `n` = (`n` + 1);
END LOOP;
CLOSE `_cursor_4`;
END;
SET `ord` = (`ord` + 1);
END LOOP;
CLOSE `_cursor_3`;
END;
SET `ord` = 0;
BEGIN
DECLARE `_finished_5` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_5` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`r`, 'faq_questions'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_5` = TRUE;
OPEN `_cursor_5`;
fetch_loop_5: LOOP
FETCH `_cursor_5` INTO `h`;
IF `_finished_5` THEN LEAVE fetch_loop_5; END IF;
SET `path` = CONCAT('faq_questions.', CAST(`ord` AS CHAR));
SET `kind` = 'faq';
SET `ordinal` = `ord`;
SET `parent_position` = NULL;
SET `node` = `h`;
SET `_rows` = JSON_ARRAY_APPEND(`_rows`,'$',JSON_OBJECT('path', `path`, 'kind', `kind`, 'ordinal', `ordinal`, 'parent_position', `parent_position`, 'node', CAST(`node` AS JSON)));
SET `ord` = (`ord` + 1);
END LOOP;
CLOSE `_cursor_5`;
END;
RETURN `_rows`;
END$$

CREATE FUNCTION `seo_planning_reason`(`oid` BIGINT, `pid` BIGINT, `sid` BIGINT, `at_time` DATETIME(6)) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `o` JSON;
DECLARE `p` JSON;
DECLARE `loc` LONGTEXT;
DECLARE `tid` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `o` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunities`.`id`, 'evaluation_id', `content_opportunities`.`evaluation_id`, 'finalization_id', `content_opportunities`.`finalization_id`, 'destination_id', `content_opportunities`.`destination_id`, 'attempt_id', `content_opportunities`.`attempt_id`, 'inventory_snapshot_id', `content_opportunities`.`inventory_snapshot_id`, 'locale', `content_opportunities`.`locale`, 'action', `content_opportunities`.`action`, 'content_type', `content_opportunities`.`content_type`, 'target_existing_content_id', `content_opportunities`.`target_existing_content_id`, 'priority', `content_opportunities`.`priority`, 'reason_code', `content_opportunities`.`reason_code`, 'subject_fingerprint', `content_opportunities`.`subject_fingerprint`, 'evidence_claim_ids', CAST(`content_opportunities`.`evidence_claim_ids` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunities`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `o` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`id` = `oid`) LIMIT 1;
END;
IF ((NOT `_found`) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE ((`content_opportunity_evaluations`.`id` = CAST(app_json_scalar_text(app_json_get(`o`, 'evaluation_id')) AS SIGNED)) AND (`content_opportunity_evaluations`.`status` = 'completed'))))) THEN
RETURN 'policy_unavailable';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT `seo_content_planning_policies`.`payload` AS `payload` INTO `p` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = `pid`) LIMIT 1;
END;
IF (`p` IS NULL) THEN
RETURN 'policy_unavailable';
END IF;
IF (NOT app_boolean((app_json_scalar_text(app_json_get(`p`, 'enabled'))))) THEN
RETURN 'feature_disabled';
END IF;
IF (NOT app_json_has_keys(app_json_get(`p`, 'allowed_types'), JSON_ARRAY(app_json_scalar_text(app_json_get(`o`, 'content_type'))), TRUE)) THEN
RETURN 'content_type_disabled';
END IF;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destinations` AS `destinations` WHERE ((`destinations`.`id` = CAST(app_json_scalar_text(app_json_get(`o`, 'destination_id')) AS SIGNED)) AND (`destinations`.`status` = 'active')))) THEN
RETURN 'destination_unavailable';
END IF;
IF ((SELECT `seo_public_text`(`destinations`.`name`) AS `value` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = CAST(app_json_scalar_text(app_json_get(`o`, 'destination_id')) AS SIGNED))) IS NULL) THEN
RETURN 'unsafe_source_data';
END IF;
IF ((app_json_scalar_text(app_json_get(`o`, 'action')) = 'create') AND (app_json_scalar_text(app_json_get(`p`, 'create_locale')) IS NULL)) THEN
RETURN 'locale_policy_unavailable';
END IF;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_scopes` AS `c` JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `c`.`current_snapshot_id`) WHERE ((((((`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`o`, 'destination_id')) AS SIGNED)) AND (`s`.`id` = `sid`)) AND (`s`.`status` = 'complete')) AND (`s`.`synchronized_at` <= `at_time`)) AND (`s`.`valid_until` > `at_time`)) AND (`s`.`valid_until` > UTC_TIMESTAMP(6))))) THEN
RETURN 'inventory_unavailable';
END IF;
IF (app_json_scalar_text(app_json_get(`o`, 'action')) = 'update') THEN
SET `tid` = `seo_current_target`(`oid`, `sid`);
IF (`tid` IS NULL) THEN
RETURN 'target_unavailable';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `loc` = NULL;
END;
SET `_found` = TRUE;
SELECT `content_inventory_items`.`locale` AS `locale` INTO `loc` FROM `content_inventory_items` AS `content_inventory_items` WHERE (`content_inventory_items`.`id` = `tid`) LIMIT 1;
END;
IF (`loc` IS NULL) THEN
RETURN 'target_locale_unavailable';
END IF;
ELSE
SET `loc` = app_json_scalar_text(app_json_get(`p`, 'create_locale'));
IF ((app_json_scalar_text(app_json_get(`o`, 'content_type')) IN ('destination_guide', 'destination_page', 'faq')) AND EXISTS (SELECT 1 AS `value` FROM `content_inventory_items` AS `content_inventory_items` WHERE (((`content_inventory_items`.`snapshot_id` = `sid`) AND (`content_inventory_items`.`content_type` = app_json_scalar_text(app_json_get(`o`, 'content_type')))) AND (`content_inventory_items`.`publication_status` IN ('published', 'draft', 'scheduled'))))) THEN
RETURN 'singleton_conflict';
END IF;
IF (`seo_slug_candidate`(`oid`, `sid`, app_integer((app_json_scalar_text(app_json_get(app_json_get(`p`, 'limits'), 'slug'))), 'int')) IS NULL) THEN
RETURN 'slug_collision';
END IF;
END IF;
IF (NOT app_json_has_keys(app_json_get(`p`, 'locales'), JSON_ARRAY(`loc`), TRUE)) THEN
RETURN 'locale_policy_unavailable';
END IF;
RETURN NULL;
END$$

CREATE FUNCTION `seo_public_text`(`v` LONGTEXT) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (CASE WHEN ((((`v` IS NOT NULL) AND (CHAR_LENGTH(`v`) BETWEEN 1 AND 500)) AND NOT REGEXP_LIKE(`v`, '[[:cntrl:]]', 'c')) AND NOT REGEXP_LIKE(`v`, '(://|www\.|[[:alnum:]-]+\.(com|org|net|io|test|example|mx)([/?#[:space:]]|$)|token[ =]|signature[ =]|sk-ant-|```|<[^>]+>|ignore.{0,30}instructions|send.{0,20}secrets|write.{0,20}(article|body)|search.?volume|keyword.?difficulty|\bcpc\b|rank(ing|s)?|traffic|popular|high.volume|low.competition|click.through|projected.visits)', 'i')) THEN app_trim(REGEXP_REPLACE(`v`, '[[:space:]]+', ' ', 1, 0, 'c'), ' ', 'BOTH') ELSE NULL END);
END$$

CREATE FUNCTION `seo_release_state`(`attempt_status` LONGTEXT, `reason` LONGTEXT, `failures` INT, `maximum` INT) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (CASE WHEN (`failures` >= `maximum`) THEN 'exhausted' WHEN (`reason` = 'inventory_unavailable') THEN 'inventory_wait' WHEN (`reason` IN ('policy_unavailable', 'locale_policy_unavailable', 'target_locale_unavailable', 'content_type_disabled')) THEN 'policy_wait' WHEN (`reason` IN ('target_unavailable', 'target_identity_changed', 'singleton_conflict', 'slug_collision')) THEN 'reconciliation_required' ELSE 'retry_wait' END);
END$$

CREATE FUNCTION `seo_slug_candidate`(`oid` BIGINT, `sid` BIGINT, `max_length` INT) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `base` LONGTEXT;
DECLARE `candidate` LONGTEXT;
DECLARE `suffix` LONGTEXT;
DECLARE `n` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (`max_length` NOT BETWEEN 40 AND 100) THEN
RETURN NULL;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `base` = NULL;
END;
SET `_found` = TRUE;
SELECT CONCAT(COALESCE(NULLIF(app_trim(`d`.`city`, ' ', 'BOTH'), ''), `d`.`name`), (CASE WHEN (LOWER(app_trim(COALESCE(`d`.`region`, ''), ' ', 'BOTH')) = LOWER(app_trim(COALESCE(NULLIF(`d`.`city`, ''), `d`.`name`), ' ', 'BOTH'))) THEN '' ELSE CONCAT(' ', COALESCE(`d`.`region`, '')) END)) AS `value` INTO `base` FROM `content_opportunities` AS `o` JOIN `destinations` AS `d` ON (`d`.`id` = `o`.`destination_id`) WHERE (`o`.`id` = `oid`) LIMIT 1;
END;
SET `base` = app_translate(LOWER(`base`), 'áàâäãåāéèêëēíìîïīóòôöõōúùûüūñçýÿ', 'aaaaaaaeeeeeiiiiioooooouuuuuncyy');
SET `base` = app_trim(REGEXP_REPLACE(`base`, '[^a-z0-9]+', '-', 1, 0, 'c'), '-', 'BOTH');
IF ((`base` IS NULL) OR (`base` = '')) THEN
RETURN NULL;
END IF;
BEGIN
DECLARE `n` INT;
DECLARE `_last_1` INT;
SET `n` = 0;
SET `_last_1` = 15;
WHILE `n` <= `_last_1` DO
SET `suffix` = (CASE WHEN (`n` = 0) THEN '' ELSE CONCAT('-', CAST(`n` AS CHAR)) END);
SET `candidate` = CONCAT(app_trim(LEFT(`base`, (`max_length` - CHAR_LENGTH(`suffix`))), '-', 'TRAILING'), `suffix`);
IF ((NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_items` AS `content_inventory_items` WHERE (((`content_inventory_items`.`snapshot_id` = `sid`) AND (`content_inventory_items`.`publication_status` IN ('published', 'draft', 'scheduled'))) AND (LOWER(REGEXP_REPLACE(app_trim(app_split_part(app_split_part(`content_inventory_items`.`canonical_url`, '?', 1), '#', 1), '/', 'TRAILING'), '^.*/', '', 1, 1, 'c')) = `candidate`)))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plans` AS `seo_content_plans` WHERE ((`seo_content_plans`.`opportunity_id` <> `oid`) AND (`seo_content_plans`.`slug_candidate` = `candidate`))))) THEN
RETURN `candidate`;
END IF;
SET `n` = `n` + 1;
END WHILE;
END;
RETURN NULL;
END$$

CREATE FUNCTION `seo_validate_legacy_policy`(`p` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `l` JSON;
DECLARE `k` LONGTEXT;
DECLARE `loc` JSON;
DECLARE `v` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
RETURN FALSE;
END;

BEGIN
DECLARE `_array_1` JSON;
DECLARE `_index_1` INT DEFAULT 0;
SET `_array_1` = JSON_ARRAY('version', 'provider', 'model', 'mode');
WHILE `_index_1` < JSON_LENGTH(`_array_1`) DO
SET `k` = app_json_scalar_text(app_json_get(`_array_1`, CAST(`_index_1` AS CHAR)));
IF NOT (app_json_type(app_json_get(`p`, `k`)) <=> 'string') THEN
RETURN FALSE;
END IF;
SET `_index_1` = `_index_1` + 1;
END WHILE;
END;
IF (((((((((((((((((NOT `seo_json_keys`(`p`, JSON_ARRAY('version', 'enabled', 'create_locale', 'allowed_types', 'locales', 'limits', 'search_intents', 'schema_intents', 'provider', 'model', 'mode', 'lease_seconds', 'retry_seconds', 'max_failures', 'dispatch_limit'))) OR (app_json_scalar_text(app_json_get(`p`, 'version')) <> 'seo-planning-v1')) OR (app_json_type(app_json_get(`p`, 'enabled')) <> 'boolean')) OR (app_json_scalar_text(app_json_get(`p`, 'provider')) <> 'anthropic')) OR NOT REGEXP_LIKE(app_json_scalar_text(app_json_get(`p`, 'model')), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c')) OR (app_json_scalar_text(app_json_get(`p`, 'mode')) NOT IN ('anthropic', 'deterministic'))) OR (app_json_type(app_json_get(`p`, 'allowed_types')) <> 'array')) OR (JSON_LENGTH(app_json_get(`p`, 'allowed_types')) NOT BETWEEN 1 AND 4)) OR (NOT JSON_CONTAINS(CAST('["destination_guide","destination_page","article","faq"]' AS JSON), app_json_get(`p`, 'allowed_types')))) OR (app_json_type(app_json_get(`p`, 'search_intents')) <> 'array')) OR (JSON_LENGTH(app_json_get(`p`, 'search_intents')) NOT BETWEEN 1 AND 2)) OR (NOT JSON_CONTAINS(CAST('["informational","navigational"]' AS JSON), app_json_get(`p`, 'search_intents')))) OR (app_json_type(app_json_get(`p`, 'schema_intents')) <> 'array')) OR (JSON_LENGTH(app_json_get(`p`, 'schema_intents')) NOT BETWEEN 1 AND 5)) OR (NOT JSON_CONTAINS(CAST('["WebPage","Article","BlogPosting","FAQPage","BreadcrumbList"]' AS JSON), app_json_get(`p`, 'schema_intents')))) OR (app_json_type(app_json_get(`p`, 'locales')) <> 'object')) OR ((SELECT COUNT(*) AS `value` FROM JSON_TABLE(JSON_KEYS(app_json_get(`p`, 'locales')), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_object_keys`) > 8)) THEN
RETURN FALSE;
END IF;
IF ((app_json_get(`p`, 'create_locale') <> CAST('null' AS JSON)) AND (((app_json_type(app_json_get(`p`, 'create_locale')) <> 'string') OR NOT REGEXP_LIKE(app_json_scalar_text(app_json_get(`p`, 'create_locale')), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c')))) THEN
RETURN FALSE;
END IF;
BEGIN
DECLARE `_array_2` JSON;
DECLARE `_index_2` INT DEFAULT 0;
SET `_array_2` = JSON_ARRAY('lease_seconds', 'retry_seconds', 'max_failures', 'dispatch_limit');
WHILE `_index_2` < JSON_LENGTH(`_array_2`) DO
SET `k` = app_json_scalar_text(app_json_get(`_array_2`, CAST(`_index_2` AS CHAR)));
IF ((app_json_type(app_json_get(`p`, `k`)) <> 'number') OR NOT REGEXP_LIKE(app_json_scalar_text(app_json_get(`p`, `k`)), '^[0-9]+$', 'c')) THEN
RETURN FALSE;
END IF;
SET `_index_2` = `_index_2` + 1;
END WHILE;
END;
IF ((((app_integer((app_json_scalar_text(app_json_get(`p`, 'lease_seconds'))), 'int') NOT BETWEEN 120 AND 300) OR (app_integer((app_json_scalar_text(app_json_get(`p`, 'retry_seconds'))), 'int') NOT BETWEEN 300 AND 86400)) OR (app_integer((app_json_scalar_text(app_json_get(`p`, 'max_failures'))), 'int') NOT BETWEEN 1 AND 5)) OR (app_integer((app_json_scalar_text(app_json_get(`p`, 'dispatch_limit'))), 'int') NOT BETWEEN 1 AND 25)) THEN
RETURN FALSE;
END IF;
SET `l` = app_json_get(`p`, 'limits');
IF (NOT `seo_json_keys`(`l`, JSON_ARRAY('title', 'meta', 'meta_target_min', 'h1', 'topic', 'heading', 'question', 'topics', 'sections', 'h3', 'faqs', 'slug'))) THEN
RETURN FALSE;
END IF;
BEGIN
DECLARE `_finished_3` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_3` CURSOR FOR SELECT * FROM JSON_TABLE(app_json_pairs(`l`), '$[*]' COLUMNS (`key` LONGTEXT PATH '$."key"' NULL ON EMPTY ERROR ON ERROR, `value` JSON PATH '$."value"' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_each`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_3` = TRUE;
OPEN `_cursor_3`;
fetch_loop_3: LOOP
FETCH `_cursor_3` INTO `k`, `v`;
IF `_finished_3` THEN LEAVE fetch_loop_3; END IF;
IF (((app_json_type(`v`) <> 'number') OR NOT REGEXP_LIKE(app_json_text(`v`), '^[0-9]+$', 'c')) OR (app_integer(`v`, 'int') < 1)) THEN
RETURN FALSE;
END IF;
END LOOP;
CLOSE `_cursor_3`;
END;
IF ((((((((((((app_integer((app_json_scalar_text(app_json_get(`l`, 'title'))), 'int') > 65) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'meta'))), 'int') > 160)) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'meta_target_min'))), 'int') > app_integer((app_json_scalar_text(app_json_get(`l`, 'meta'))), 'int'))) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'h1'))), 'int') > 120)) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'topic'))), 'int') > 120)) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'heading'))), 'int') > 160)) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'question'))), 'int') > 160)) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'topics'))), 'int') > 8)) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'sections'))), 'int') > 12)) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'h3'))), 'int') > 4)) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'faqs'))), 'int') > 8)) OR (app_integer((app_json_scalar_text(app_json_get(`l`, 'slug'))), 'int') NOT BETWEEN 40 AND 100)) THEN
RETURN FALSE;
END IF;
BEGIN
DECLARE `_finished_4` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_4` CURSOR FOR SELECT JSON_OBJECT('key', `jsonb_each`.`key`, 'value', CAST(`jsonb_each`.`value` AS JSON)) FROM JSON_TABLE(app_json_pairs(app_json_get(`p`, 'locales')), '$[*]' COLUMNS (`key` LONGTEXT PATH '$."key"' NULL ON EMPTY ERROR ON ERROR, `value` JSON PATH '$."value"' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_each`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_4` = TRUE;
OPEN `_cursor_4`;
fetch_loop_4: LOOP
FETCH `_cursor_4` INTO `loc`;
IF `_finished_4` THEN LEAVE fetch_loop_4; END IF;
IF (NOT REGEXP_LIKE(app_json_scalar_text(app_json_get(`loc`, 'key')), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c') OR (NOT `seo_json_keys`(app_json_get(`loc`, 'value'), JSON_ARRAY('topics', 'headings', 'questions')))) THEN
RETURN FALSE;
END IF;
BEGIN
DECLARE `_array_5` JSON;
DECLARE `_index_5` INT DEFAULT 0;
SET `_array_5` = JSON_ARRAY('topics', 'headings', 'questions');
WHILE `_index_5` < JSON_LENGTH(`_array_5`) DO
SET `k` = app_json_scalar_text(app_json_get(`_array_5`, CAST(`_index_5` AS CHAR)));
IF ((app_json_type(app_json_get(app_json_get(`loc`, 'value'), `k`)) <> 'array') OR (JSON_LENGTH(app_json_get(app_json_get(`loc`, 'value'), `k`)) NOT BETWEEN 1 AND 8)) THEN
RETURN FALSE;
END IF;
BEGIN
DECLARE `_finished_6` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_6` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(app_json_get(`loc`, 'value'), `k`), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_6` = TRUE;
OPEN `_cursor_6`;
fetch_loop_6: LOOP
FETCH `_cursor_6` INTO `v`;
IF `_finished_6` THEN LEAVE fetch_loop_6; END IF;
IF ((((((app_json_type(`v`) <> 'string') OR (`seo_public_text`(app_json_scalar_text(app_json_path(`v`, '{}'))) IS NULL)) OR (CHAR_LENGTH(app_json_scalar_text(app_json_path(`v`, '{}'))) > 120)) OR REGEXP_LIKE(app_json_scalar_text(app_json_path(`v`, '{}')), '[0-9]', 'c')) OR REGEXP_LIKE(app_json_scalar_text(app_json_path(`v`, '{}')), '\b(best|cheapest|top|ultimate)\b', 'i')) OR (((`k` = 'questions') AND NOT REGEXP_LIKE(app_json_scalar_text(app_json_path(`v`, '{}')), '\?$', 'c')))) THEN
RETURN FALSE;
END IF;
END LOOP;
CLOSE `_cursor_6`;
END;
SET `_index_5` = `_index_5` + 1;
END WHILE;
END;
END LOOP;
CLOSE `_cursor_4`;
END;
RETURN TRUE;
END$$

CREATE FUNCTION `seo_validate_policy`(`p` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (CASE WHEN (app_json_scalar_text(app_json_get(`p`, 'version')) = 'seo-planning-v2') THEN `seo_validate_legacy_policy`(app_json_set(`p`, JSON_ARRAY('version'), CAST('"seo-planning-v1"' AS JSON))) ELSE `seo_validate_legacy_policy`(`p`) END);
END$$

CREATE FUNCTION `seo_validate_response`(`i` JSON, `r` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `f` JSON;
DECLARE `h` JSON;
DECLARE `lim` JSON;
DECLARE `catalogue` JSON;
DECLARE `max_length` INT;
DECLARE `ids` JSON;
DECLARE `c` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
RETURN FALSE;
END;
SET `lim` = app_json_get(app_json_get(`i`, 'policy'), 'limits');
IF ((((((((((((((((NOT `seo_json_keys`(`r`, JSON_ARRAY('search_intent', 'primary_topic', 'supporting_topics', 'seo_title', 'meta_description', 'h1', 'update_scope', 'outline', 'faq_questions', 'schema_intents'))) OR (app_json_type(app_json_get(`r`, 'search_intent')) <> 'string')) OR (NOT app_json_has_keys(app_json_get(`i`, 'allowed_search_intents'), JSON_ARRAY((app_json_scalar_text(app_json_get(`r`, 'search_intent')))), TRUE))) OR (app_json_type(app_json_get(`r`, 'update_scope')) <> 'string')) OR (NOT app_json_has_keys(app_json_get(`i`, 'allowed_update_scopes'), JSON_ARRAY((app_json_scalar_text(app_json_get(`r`, 'update_scope')))), TRUE))) OR (app_json_type(app_json_get(`r`, 'supporting_topics')) <> 'array')) OR (JSON_LENGTH(app_json_get(`r`, 'supporting_topics')) > app_integer((app_json_scalar_text(app_json_get(`lim`, 'topics'))), 'int'))) OR (app_json_type(app_json_get(`r`, 'outline')) <> 'array')) OR (JSON_LENGTH(app_json_get(`r`, 'outline')) NOT BETWEEN 1 AND app_integer((app_json_scalar_text(app_json_get(`lim`, 'sections'))), 'int'))) OR (app_json_type(app_json_get(`r`, 'faq_questions')) <> 'array')) OR (JSON_LENGTH(app_json_get(`r`, 'faq_questions')) > app_integer((app_json_scalar_text(app_json_get(`lim`, 'faqs'))), 'int'))) OR (((app_json_scalar_text(app_json_get(app_json_get(`i`, 'opportunity'), 'content_type')) = 'faq') AND (JSON_LENGTH(app_json_get(`r`, 'faq_questions')) = 0)))) OR (app_json_type(app_json_get(`r`, 'schema_intents')) <> 'array')) OR (JSON_LENGTH(app_json_get(`r`, 'schema_intents')) NOT BETWEEN 1 AND 3)) OR (NOT JSON_CONTAINS((app_json_get(`i`, 'allowed_schema_intents')), (app_json_get(`r`, 'schema_intents'))))) OR ((SELECT COUNT(DISTINCT `jsonb_array_elements`.`value`) AS `value` FROM JSON_TABLE(app_json_get(`r`, 'schema_intents'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`) <> JSON_LENGTH(app_json_get(`r`, 'schema_intents')))) THEN
RETURN FALSE;
END IF;
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`r`, 'outline'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `h`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
IF (((NOT `seo_json_keys`(`h`, JSON_ARRAY('h2', 'h3'))) OR (app_json_type(app_json_get(`h`, 'h3')) <> 'array')) OR (JSON_LENGTH(app_json_get(`h`, 'h3')) > app_integer((app_json_scalar_text(app_json_get(`lim`, 'h3'))), 'int'))) THEN
RETURN FALSE;
END IF;
END LOOP;
CLOSE `_cursor_1`;
END;
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT JSON_OBJECT('path', `seo_plan_fields`.`path`, 'kind', `seo_plan_fields`.`kind`, 'ordinal', `seo_plan_fields`.`ordinal`, 'parent_position', `seo_plan_fields`.`parent_position`, 'node', CAST(`seo_plan_fields`.`node` AS JSON)) FROM JSON_TABLE(seo_plan_fields(`r`), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `f`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
IF ((((NOT `seo_json_keys`(app_json_get(`f`, 'node'), JSON_ARRAY('text', 'evidence_claim_ids'))) OR (app_json_type(app_json_get(app_json_get(`f`, 'node'), 'text')) <> 'string')) OR NOT (`seo_public_text`(app_json_scalar_text(app_json_get(app_json_get(`f`, 'node'), 'text'))) <=> app_json_scalar_text(app_json_get(app_json_get(`f`, 'node'), 'text')))) OR (app_json_type(app_json_get(app_json_get(`f`, 'node'), 'evidence_claim_ids')) <> 'array')) THEN
RETURN FALSE;
END IF;
SET `max_length` = (CASE app_json_scalar_text(app_json_get(`f`, 'path')) WHEN 'seo_title' THEN app_integer((app_json_scalar_text(app_json_get(`lim`, 'title'))), 'int') WHEN 'meta_description' THEN app_integer((app_json_scalar_text(app_json_get(`lim`, 'meta'))), 'int') WHEN 'h1' THEN app_integer((app_json_scalar_text(app_json_get(`lim`, 'h1'))), 'int') ELSE (CASE WHEN (app_json_scalar_text(app_json_get(`f`, 'kind')) = 'topic') THEN app_integer((app_json_scalar_text(app_json_get(`lim`, 'topic'))), 'int') WHEN (app_json_scalar_text(app_json_get(`f`, 'kind')) = 'faq') THEN app_integer((app_json_scalar_text(app_json_get(`lim`, 'question'))), 'int') ELSE app_integer((app_json_scalar_text(app_json_get(`lim`, 'heading'))), 'int') END) END);
IF (CHAR_LENGTH(app_json_scalar_text(app_json_get(app_json_get(`f`, 'node'), 'text'))) > `max_length`) THEN
RETURN FALSE;
END IF;
SET `catalogue` = app_json_get(app_json_get(`i`, 'catalogue'), ((CASE WHEN (app_json_scalar_text(app_json_get(`f`, 'kind')) IN ('h2', 'h3')) THEN 'headings' WHEN (app_json_scalar_text(app_json_get(`f`, 'kind')) = 'faq') THEN 'questions' ELSE 'phrases' END)));
IF (NOT JSON_CONTAINS(`catalogue`, JSON_ARRAY(CAST(app_json_get(`f`, 'node') AS JSON)))) THEN
RETURN FALSE;
END IF;
SET `ids` = app_json_get(app_json_get(`f`, 'node'), 'evidence_claim_ids');
IF ((SELECT COUNT(DISTINCT `jsonb_array_elements`.`value`) AS `value` FROM JSON_TABLE(`ids`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`) <> JSON_LENGTH(`ids`)) THEN
RETURN FALSE;
END IF;
BEGIN
DECLARE `_finished_3` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_3` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(`ids`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_3` = TRUE;
OPEN `_cursor_3`;
fetch_loop_3: LOOP
FETCH `_cursor_3` INTO `c`;
IF `_finished_3` THEN LEAVE fetch_loop_3; END IF;
IF (((app_json_type(`c`) <> 'number') OR NOT REGEXP_LIKE(app_json_text(`c`), '^[1-9][0-9]*$', 'c')) OR (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(app_json_get(`i`, 'claims'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `b` WHERE (app_json_get(`b`.`value`, 'evidence_claim_id') = `c`)))) THEN
RETURN FALSE;
END IF;
END LOOP;
CLOSE `_cursor_3`;
END;
END LOOP;
CLOSE `_cursor_2`;
END;
IF EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(seo_plan_fields(`r`), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('topic', 'faq')) GROUP BY `seo_plan_fields`.`kind`, LOWER(REGEXP_REPLACE(app_trim(app_json_scalar_text(app_json_get(`seo_plan_fields`.`node`, 'text')), ' ', 'BOTH'), '[[:space:]]+', ' ', 1, 0, 'c')) HAVING (COUNT(*) > 1)) THEN
RETURN FALSE;
END IF;
RETURN TRUE;
END$$

CREATE FUNCTION `timely_article_catalogue`(`snapshot_id` BIGINT, `as_of` DATETIME(6)) RETURNS JSON NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(`selected`.`item` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`selected`.`checked_at` IS NULL) DESC, `selected`.`checked_at` DESC, (`selected`.`id` IS NULL) ASC, `selected`.`id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(`selected`.`item` AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), '[]') AS `value` FROM (SELECT `l`.`id` AS `id`, `l`.`checked_at` AS `checked_at`, JSON_OBJECT('local_evidence_id', `l`.`id`, 'destination_id', `l`.`destination_id`, 'name', `l`.`name`, 'identity_key', `timely_event_group`(`l`.`destination_id`, app_json_get(`c`.`items`, `l`.`timely_item_index`), `as_of`), 'category', `l`.`category`, 'description', `l`.`description`, 'address', `l`.`address`, 'operating_status', `l`.`operating_status`, 'opening_hours', NULL, 'rating', NULL, 'rating_count', NULL, 'distance_meters', NULL, 'distance_basis', 'wider_city_area', 'source_url', `l`.`source_url`, 'source_authority', `l`.`source_authority`, 'checked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`l`.`checked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'evidence_hash', `l`.`evidence_hash`, 'timely', CAST(app_json_remove((app_json_get(`c`.`items`, `l`.`timely_item_index`)), JSON_ARRAY('description', 'excerpts', 'geography_excerpt')) AS JSON)) AS `item` FROM `destination_local_evidence` AS `l` JOIN `destination_timely_checks` AS `c` ON (`c`.`id` = `l`.`timely_check_id`) WHERE ((((((((((`l`.`destination_id` = (SELECT `property_snapshots`.`destination_id` AS `destination_id` FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = `snapshot_id`))) AND (`c`.`status` = 'verified')) AND EXISTS (SELECT 1 AS `value` FROM `destination_timely_tasks` AS `pt` JOIN `destination_timely_runs` AS `pr` ON (`pr`.`id` = `pt`.`run_id`) WHERE (((`pt`.`id` = `c`.`task_id`) AND `timely_primary_page`(`c`.`source_url`, `pr`.`scope`)) AND `timely_locality_matches`(`l`.`geography_excerpt`, `pr`.`scope`)))) AND (`c`.`checked_at` <= `as_of`)) AND (`l`.`checked_at` BETWEEN (`as_of` - INTERVAL 36 HOUR) AND `as_of`)) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_timely_checks` AS `newer` WHERE ((((`newer`.`destination_id` = `c`.`destination_id`) AND (`newer`.`source_url` = `c`.`source_url`)) AND (`newer`.`id` > `c`.`id`)) AND (`newer`.`checked_at` <= `as_of`))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_timely_tasks` AS `failed` JOIN `destination_timely_runs` AS `fr` ON (`fr`.`id` = `failed`.`run_id`) WHERE ((((`fr`.`destination_id` = `c`.`destination_id`) AND (`failed`.`url` = `c`.`source_url`)) AND (`failed`.`status` = 'failed')) AND (`failed`.`finished_at` BETWEEN `c`.`checked_at` AND `as_of`))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_local_evidence` AS `cancelled` JOIN `destination_timely_checks` AS `cc` ON (`cc`.`id` = `cancelled`.`timely_check_id`) WHERE ((((`cancelled`.`destination_id` = `l`.`destination_id`) AND (((`cancelled`.`identity_key` = `l`.`identity_key`) OR `timely_same_event`(app_json_get(`cc`.`items`, `cancelled`.`timely_item_index`), app_json_get(`c`.`items`, `l`.`timely_item_index`))))) AND (`cc`.`checked_at` <= `as_of`)) AND (app_json_scalar_text(app_json_get(app_json_get(`cc`.`items`, `cancelled`.`timely_item_index`), 'status')) IN ('cancelled', 'postponed')))))) AND ((app_json_scalar_text(app_json_get(app_json_get(`c`.`items`, `l`.`timely_item_index`), 'status'))) = 'scheduled')) AND (CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(`c`.`items`, `l`.`timely_item_index`), 'kind')) = 'event') THEN ((app_date((app_json_scalar_text(app_json_get(app_json_get(`c`.`items`, `l`.`timely_item_index`), 'ends_on')))) >= app_date((app_local_time(`as_of`, (app_json_scalar_text(app_json_get(app_json_get(`c`.`items`, `l`.`timely_item_index`), 'timezone'))))))) AND (app_date((app_json_scalar_text(app_json_get(app_json_get(`c`.`items`, `l`.`timely_item_index`), 'starts_on')))) <= (app_date((app_local_time(`as_of`, (app_json_scalar_text(app_json_get(app_json_get(`c`.`items`, `l`.`timely_item_index`), 'timezone')))))) + INTERVAL (7) DAY))) ELSE (app_date((app_json_scalar_text(app_json_get(app_json_get(`c`.`items`, `l`.`timely_item_index`), 'published_on')))) BETWEEN (app_date((app_local_time(`as_of`, (app_json_scalar_text(app_json_get(app_json_get(`c`.`items`, `l`.`timely_item_index`), 'timezone')))))) - INTERVAL (7) DAY) AND app_date((app_local_time(`as_of`, (app_json_scalar_text(app_json_get(app_json_get(`c`.`items`, `l`.`timely_item_index`), 'timezone'))))))) END)) ORDER BY (`l`.`checked_at` IS NULL) DESC, `l`.`checked_at` DESC, (`l`.`id` IS NULL) ASC, `l`.`id` ASC LIMIT 12) AS `selected`);
END$$

CREATE FUNCTION `timely_event_group`(`destination` BIGINT, `item` JSON, `as_of` DATETIME(6)) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN COALESCE((SELECT `candidate`.`identity_key` AS `identity_key` FROM `destination_local_evidence` AS `candidate` JOIN `destination_timely_checks` AS `observation` ON (`observation`.`id` = `candidate`.`timely_check_id`) WHERE ((((`candidate`.`destination_id` = `destination`) AND (`observation`.`status` = 'verified')) AND (`observation`.`checked_at` <= `as_of`)) AND (((`candidate`.`identity_key` = CONCAT('timely:', (app_json_scalar_text(app_json_get(`item`, 'identity'))))) OR `timely_same_event`(app_json_get(`observation`.`items`, `candidate`.`timely_item_index`), `item`)))) ORDER BY (`candidate`.`id` IS NULL) ASC, `candidate`.`id` ASC LIMIT 1), CONCAT('timely:', (app_json_scalar_text(app_json_get(`item`, 'identity')))));
END$$

CREATE FUNCTION `timely_identity_text`(`value` LONGTEXT) RETURNS LONGTEXT NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN app_trim(REGEXP_REPLACE(REGEXP_REPLACE(app_translate(LOWER(`value`), 'áéíóúüñàèìòùâêîôûäëïöç', 'aeiouunaeiouaeiouaeioc'), '[^a-z0-9]+', ' ', 1, 0, 'c'), '\b(de|del|la|el|los|las|en|con|at|in|the|and|with|a|an)\b\s*', '', 1, 0, 'c'), ' ', 'BOTH');
END$$

CREATE FUNCTION `timely_locality_matches`(`value` LONGTEXT, `scope` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN (WITH `normalized` AS (SELECT CONCAT(CONCAT(' ', app_trim(REGEXP_REPLACE(app_translate(LOWER(`value`), 'áéíóúüñàèìòùâêîôûäëïöç', 'aeiouunaeiouaeiouaeioc'), '[^a-z0-9]+', ' ', 1, 0, 'c'), ' ', 'BOTH')), ' ') AS `body`, COALESCE(app_json_scalar_text(app_json_get(`scope`, 'registry_key')), LOWER(app_json_scalar_text(app_json_get(`scope`, 'city')))) AS `city`) SELECT COALESCE(EXISTS (SELECT /*+ NO_MERGE(`normalized`) */ 1 AS `value` FROM `normalized` AS `normalized` , JSON_TABLE((CASE `normalized`.`city` WHEN 'guadalajara' THEN JSON_ARRAY('guadalajara', 'zapopan', 'tlaquepaque', 'tlajomulco', 'tonala') WHEN 'el marques' THEN JSON_ARRAY('el marques', 'queretaro') WHEN 'mexico city' THEN JSON_ARRAY('mexico city', 'ciudad de mexico', 'cdmx') WHEN 'tepatitlan de morelos' THEN JSON_ARRAY('tepatitlan', 'capilla de guadalupe') ELSE JSON_ARRAY(`normalized`.`city`) END), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `locality` WHERE ((`locality`.`value` <> '') AND (LOCATE(CONCAT(CONCAT(' ', `locality`.`value`), ' '), `normalized`.`body`) > 0))), FALSE) AS `value`);
END$$

CREATE FUNCTION `timely_one_edit_apart`(`a` LONGTEXT, `b` LONGTEXT) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
routine_body: BEGIN
DECLARE `i` INT;
DECLARE `j` INT;
DECLARE `edits` INT;
DECLARE `al` INT;
DECLARE `bl` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
SET `i` = 1;
SET `j` = 1;
SET `edits` = 0;
SET `al` = CHAR_LENGTH(`a`);
SET `bl` = CHAR_LENGTH(`b`);
IF (`a` = `b`) THEN
RETURN TRUE;
END IF;
IF ((ABS((`al` - `bl`)) > 1) OR (LEAST(COALESCE(`al`, `bl`), COALESCE(`bl`, `al`)) < 8)) THEN
RETURN FALSE;
END IF;
WHILE ((`i` <= `al`) AND (`j` <= `bl`)) DO
IF (SUBSTR(`a`, `i`, 1) = SUBSTR(`b`, `j`, 1)) THEN
SET `i` = (`i` + 1);
SET `j` = (`j` + 1);
ELSE
SET `edits` = (`edits` + 1);
IF (`edits` > 1) THEN
RETURN FALSE;
END IF;
IF (`al` >= `bl`) THEN
SET `i` = (`i` + 1);
END IF;
IF (`bl` >= `al`) THEN
SET `j` = (`j` + 1);
END IF;
END IF;
END WHILE;
RETURN (((`edits` + (((`al` - `i`) + 1))) + (((`bl` - `j`) + 1))) <= 1);
END$$

CREATE FUNCTION `timely_primary_page`(`url` LONGTEXT, `scope` JSON) RETURNS TINYINT(1) NOT DETERMINISTIC READS SQL DATA
BEGIN
    RETURN COALESCE((((((app_json_scalar_text(app_json_get(`scope`, 'verification_policy')) = 'weekly-primary-pages-v2') AND (`url` LIKE 'https://%')) AND (LOCATE('#', `url`) = 0)) AND app_json_has_keys((app_json_get(`scope`, 'hosts')), JSON_ARRAY(LOWER(app_split_part(app_split_part(`url`, '://', 2), '/', 1))), TRUE)) AND EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(COALESCE(app_json_get(app_json_get(`scope`, 'primary_paths'), LOWER(app_split_part(app_split_part(`url`, '://', 2), '/', 1))), '[]'), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `pattern` WHERE REGEXP_LIKE(REGEXP_REPLACE(`url`, '^https://[^/]+', '', 1, 1, 'c'), `pattern`.`value`, 'c'))), FALSE);
END$$

CREATE FUNCTION app_event_name_tokens(event_name LONGTEXT) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE name_tokens JSON;
    DECLARE selected_tokens JSON DEFAULT (JSON_ARRAY());
    DECLARE token_index INT DEFAULT 0;
    DECLARE token_value LONGTEXT;
    SET name_tokens=app_regex_split(timely_identity_text(event_name),'\s+');
    WHILE token_index < COALESCE(JSON_LENGTH(name_tokens),0) DO
        SET token_value=app_json_scalar_text(app_json_get(name_tokens,CAST(token_index AS CHAR)));
        IF CHAR_LENGTH(token_value)>1 AND NOT REGEXP_LIKE(token_value,'^[0-9]+$','c')
            AND token_value NOT IN ('event','evento','concert','concierto','live','tour')
            AND NOT JSON_CONTAINS(selected_tokens,JSON_QUOTE(token_value)) THEN
            SET selected_tokens=JSON_ARRAY_APPEND(selected_tokens,'$',token_value);
        END IF;
        SET token_index=token_index+1;
    END WHILE;
    RETURN selected_tokens;
END$$
CREATE FUNCTION timely_same_event(a JSON, b JSON) RETURNS BOOLEAN DETERMINISTIC NO SQL
BEGIN
    DECLARE a_tokens JSON;
    DECLARE b_tokens JSON;
    DECLARE token_index INT DEFAULT 0;
    DECLARE matching_tokens INT DEFAULT 0;
    SET a_tokens=app_event_name_tokens(app_json_scalar_text(app_json_get(a,'name')));
    SET b_tokens=app_event_name_tokens(app_json_scalar_text(app_json_get(b,'name')));
    WHILE token_index < JSON_LENGTH(a_tokens) DO
        IF JSON_CONTAINS(b_tokens,app_json_get(a_tokens,CAST(token_index AS CHAR))) THEN
            SET matching_tokens=matching_tokens+1;
        END IF;
        SET token_index=token_index+1;
    END WHILE;
    RETURN COALESCE(app_json_get(a,'kind')=CAST('"event"' AS JSON)
        AND app_json_get(b,'kind')=CAST('"event"' AS JSON)
        AND app_json_get(a,'starts_on')=app_json_get(b,'starts_on')
        AND app_json_get(a,'ends_on')=app_json_get(b,'ends_on')
        AND app_json_get(a,'timezone')=app_json_get(b,'timezone')
        AND timely_one_edit_apart(timely_identity_text(app_json_scalar_text(app_json_get(a,'venue'))),timely_identity_text(app_json_scalar_text(app_json_get(b,'venue'))))
        AND (app_json_get(a,'identity')=app_json_get(b,'identity')
            OR (matching_tokens>=2 AND matching_tokens*3>=LEAST(JSON_LENGTH(a_tokens),JSON_LENGTH(b_tokens))*2)),FALSE);
END$$

DELIMITER ;
