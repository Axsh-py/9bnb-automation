DELIMITER $$
CREATE TRIGGER `article_editorial_request_guard_insert` BEFORE INSERT ON `content_article_editorial_requests` FOR EACH ROW
guard_body: BEGIN
DECLARE `parent` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `parent` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `parent` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = NEW.`parent_evaluation_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((app_json_scalar_text(app_json_get(`parent`, 'status')) <> 'completed') OR (CAST(app_json_scalar_text(app_json_get(`parent`, 'editorial_request_id')) AS SIGNED) IS NOT NULL)) OR (CAST(app_json_scalar_text(app_json_get(`parent`, 'finalization_id')) AS SIGNED) <> NEW.`finalization_id`)) OR (CAST(app_json_scalar_text(app_json_get(`parent`, 'destination_id')) AS SIGNED) <> NEW.`destination_id`)) OR (NEW.`created_at` < app_timestamp(app_json_scalar_text(app_json_get(`parent`, 'completed_at'))))) OR (NOT `content_finalization_processable`(NEW.`finalization_id`))) OR EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `content_opportunities` WHERE ((`content_opportunities`.`finalization_id` = NEW.`finalization_id`) AND (`content_opportunities`.`content_type` = 'article')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article intent requires completed general evaluation without an article';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `article_editorial_request_immutable_delete` BEFORE DELETE ON `content_article_editorial_requests` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `article_editorial_request_immutable_update` BEFORE UPDATE ON `content_article_editorial_requests` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `article_topics_immutable_delete` BEFORE DELETE ON `content_article_topics` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `article_topics_immutable_update` BEFORE UPDATE ON `content_article_topics` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `automatic_property_context_guard_insert` BEFORE INSERT ON `content_property_draft_contexts` FOR EACH ROW
guard_body: BEGIN
DECLARE `r` JSON;
DECLARE `p` JSON;
DECLARE `previous_request` JSON;
DECLARE `expected_parent` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_requests`.`id`, 'request_kind', `content_generation_requests`.`request_kind`, 'destination_id', `content_generation_requests`.`destination_id`, 'property_snapshot_id', `content_generation_requests`.`property_snapshot_id`, 'property_source_system', `content_generation_requests`.`property_source_system`, 'property_source_id', `content_generation_requests`.`property_source_id`, 'opportunity_id', `content_generation_requests`.`opportunity_id`, 'target_content_id', `content_generation_requests`.`target_content_id`, 'locale', `content_generation_requests`.`locale`, 'action', `content_generation_requests`.`action`, 'content_type', `content_generation_requests`.`content_type`, 'generation_mode', `content_generation_requests`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `content_generation_requests`.`editorial_revision_id`, 'property_review_event_id', `content_generation_requests`.`property_review_event_id`) INTO `r` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = NEW.`request_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `property_snapshots`.`id`, 'public_id', `property_snapshots`.`public_id`, 'destination_id', `property_snapshots`.`destination_id`, 'source_system', `property_snapshots`.`source_system`, 'source_property_id', `property_snapshots`.`source_property_id`, 'source_property_slug', `property_snapshots`.`source_property_slug`, 'source_property_url', `property_snapshots`.`source_property_url`, 'title', `property_snapshots`.`title`, 'description', `property_snapshots`.`description`, 'property_type', `property_snapshots`.`property_type`, 'listing_type', `property_snapshots`.`listing_type`, 'property_status', `property_snapshots`.`property_status`, 'address', `property_snapshots`.`address`, 'city', `property_snapshots`.`city`, 'region', `property_snapshots`.`region`, 'country', `property_snapshots`.`country`, 'country_code', `property_snapshots`.`country_code`, 'bedrooms', `property_snapshots`.`bedrooms`, 'bathrooms', `property_snapshots`.`bathrooms`, 'guest_capacity', `property_snapshots`.`guest_capacity`, 'currency', `property_snapshots`.`currency`, 'nightly_price', `property_snapshots`.`nightly_price`, 'latitude', `property_snapshots`.`latitude`, 'longitude', `property_snapshots`.`longitude`, 'amenities', CAST(`property_snapshots`.`amenities` AS JSON), 'features', CAST(`property_snapshots`.`features` AS JSON), 'images', CAST(`property_snapshots`.`images` AS JSON), 'raw_source_payload', CAST(`property_snapshots`.`raw_source_payload` AS JSON), 'snapshot_hash', `property_snapshots`.`snapshot_hash`, 'is_current', CAST(IF(`property_snapshots`.`is_current` IS NULL, 'null', IF(`property_snapshots`.`is_current`, 'true', 'false')) AS JSON), 'source_updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`source_updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'snapshot_captured_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`snapshot_captured_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'updated_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'location', app_geography_text(`property_snapshots`.`location`)) INTO `p` FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = CAST(app_json_scalar_text(app_json_get(`r`, 'property_snapshot_id')) AS SIGNED)) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((((app_json_scalar_text(app_json_get(`r`, 'request_kind')) <> 'property') OR (app_json_scalar_text(app_json_get(`r`, 'locale')) <> 'en')) OR (NOT app_json_boolean(app_json_get(`p`, 'is_current')))) OR NOT (app_json_scalar_text(app_json_get(`p`, 'property_status')) <=> 'listed')) OR NOT (NEW.`facts_hash` <=> `automation_property_facts_hash`(CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED)))) OR NOT (NEW.`seo` <=> `automation_property_seo`(CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED)))) OR EXISTS (SELECT 1 AS `value` FROM `content_generation_evaluations` AS `content_generation_evaluations` WHERE (`content_generation_evaluations`.`request_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED)))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destinations` AS `destinations` WHERE ((`destinations`.`id` = CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED)) AND (`destinations`.`status` = 'active'))))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_finalizations` AS `destination_research_finalizations` WHERE ((`destination_research_finalizations`.`id` = NEW.`research_finalization_id`) AND (`destination_research_finalizations`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'automatic property context requires current listed facts, completed research and exact SEO';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected_parent` = NULL;
END;
SET `_found` = TRUE;
SELECT MAX(`d`.`id`) AS `value` INTO `expected_parent` FROM `content_drafts` AS `d` JOIN `content_generation_requests` AS `prior` ON (`prior`.`id` = `d`.`request_id`) WHERE ((`prior`.`property_source_system` = app_json_scalar_text(app_json_get(`r`, 'property_source_system'))) AND (`prior`.`property_source_id` = app_json_scalar_text(app_json_get(`r`, 'property_source_id')))) LIMIT 1;
END;
IF NOT (NEW.`parent_draft_id` <=> `expected_parent`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'automatic property context must preserve the latest prior draft';
END IF;
IF (NEW.`parent_draft_id` IS NOT NULL) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `previous_request` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `prior_request`.`id`, 'request_kind', `prior_request`.`request_kind`, 'destination_id', `prior_request`.`destination_id`, 'property_snapshot_id', `prior_request`.`property_snapshot_id`, 'property_source_system', `prior_request`.`property_source_system`, 'property_source_id', `prior_request`.`property_source_id`, 'opportunity_id', `prior_request`.`opportunity_id`, 'target_content_id', `prior_request`.`target_content_id`, 'locale', `prior_request`.`locale`, 'action', `prior_request`.`action`, 'content_type', `prior_request`.`content_type`, 'generation_mode', `prior_request`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`prior_request`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `prior_request`.`editorial_revision_id`, 'property_review_event_id', `prior_request`.`property_review_event_id`) INTO `previous_request` FROM `content_drafts` AS `d` JOIN `content_generation_requests` AS `prior_request` ON (`prior_request`.`id` = `d`.`request_id`) WHERE (`d`.`id` = NEW.`parent_draft_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((app_json_scalar_text(app_json_get(`previous_request`, 'request_kind')) <> 'property') OR (app_json_scalar_text(app_json_get(`previous_request`, 'property_source_system')) <> app_json_scalar_text(app_json_get(`r`, 'property_source_system')))) OR (app_json_scalar_text(app_json_get(`previous_request`, 'property_source_id')) <> app_json_scalar_text(app_json_get(`r`, 'property_source_id')))) OR (CAST(app_json_scalar_text(app_json_get(`previous_request`, 'id')) AS SIGNED) >= CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) OR (((`automation_property_facts_hash`(CAST(app_json_scalar_text(app_json_get(`previous_request`, 'property_snapshot_id')) AS SIGNED)) = NEW.`facts_hash`) AND (CAST(app_json_scalar_text(app_json_get(`r`, 'property_review_event_id')) AS SIGNED) IS NULL)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'automatic property revision must preserve its exact source and change supported facts';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `automatic_property_context_immutable_delete` BEFORE DELETE ON `content_property_draft_contexts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `automatic_property_context_immutable_update` BEFORE UPDATE ON `content_property_draft_contexts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `automatic_property_draft_guard_insert` BEFORE INSERT ON `content_drafts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (EXISTS (SELECT 1 AS `value` FROM `content_property_draft_contexts` AS `content_property_draft_contexts` WHERE (`content_property_draft_contexts`.`request_id` = NEW.`request_id`)) AND (NOT EXISTS (SELECT 1 AS `value` FROM `property_snapshots` AS `p` JOIN `destinations` AS `d` ON (`d`.`id` = `p`.`destination_id`) WHERE ((((`p`.`id` = NEW.`property_snapshot_id`) AND `p`.`is_current`) AND (`p`.`property_status` = 'listed')) AND (`d`.`status` = 'active'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'automatic property draft requires a current listed property and active destination';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `automatic_property_input_guard_insert` BEFORE INSERT ON `content_generation_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `c` JSON;
DECLARE `r` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `c` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('request_id', `content_property_draft_contexts`.`request_id`, 'research_finalization_id', `content_property_draft_contexts`.`research_finalization_id`, 'parent_draft_id', `content_property_draft_contexts`.`parent_draft_id`, 'facts_hash', `content_property_draft_contexts`.`facts_hash`, 'seo', CAST(`content_property_draft_contexts`.`seo` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_property_draft_contexts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `c` FROM `content_property_draft_contexts` AS `content_property_draft_contexts` WHERE (`content_property_draft_contexts`.`request_id` = NEW.`request_id`) LIMIT 1;
END;
IF (NOT `_found`) THEN
LEAVE guard_body;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_requests`.`id`, 'request_kind', `content_generation_requests`.`request_kind`, 'destination_id', `content_generation_requests`.`destination_id`, 'property_snapshot_id', `content_generation_requests`.`property_snapshot_id`, 'property_source_system', `content_generation_requests`.`property_source_system`, 'property_source_id', `content_generation_requests`.`property_source_id`, 'opportunity_id', `content_generation_requests`.`opportunity_id`, 'target_content_id', `content_generation_requests`.`target_content_id`, 'locale', `content_generation_requests`.`locale`, 'action', `content_generation_requests`.`action`, 'content_type', `content_generation_requests`.`content_type`, 'generation_mode', `content_generation_requests`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `content_generation_requests`.`editorial_revision_id`, 'property_review_event_id', `content_generation_requests`.`property_review_event_id`) INTO `r` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = NEW.`request_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((NOT (app_json_get(NEW.`payload`, 'property') <=> `generation_property_payload`(CAST(app_json_scalar_text(app_json_get(`r`, 'property_snapshot_id')) AS SIGNED))) OR NOT (app_json_get(NEW.`payload`, 'property_editorial') <=> JSON_OBJECT('seo', CAST(app_json_get(`c`, 'seo') AS JSON), 'parent_draft_id', CAST(app_json_scalar_text(app_json_get(`c`, 'parent_draft_id')) AS SIGNED), 'facts_hash', app_json_scalar_text(app_json_get(`c`, 'facts_hash'))))) OR NOT (app_integer((app_json_scalar_text(app_json_get(NEW.`payload`, 'request_id'))), 'bigint') <=> CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) OR NOT (app_json_scalar_text(app_json_get(NEW.`payload`, 'request_kind')) <=> 'property')) OR NOT (app_json_scalar_text(app_json_get(NEW.`payload`, 'locale')) <=> app_json_scalar_text(app_json_get(`r`, 'locale')))) OR NOT (app_integer((app_json_scalar_text(app_json_get(app_json_get(NEW.`payload`, 'destination'), 'id'))), 'bigint') <=> CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'automatic property input must preserve frozen facts and editorial context';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `bind_recovered_research_run_insert` BEFORE INSERT ON `destination_research_runs` FOR EACH ROW
guard_body: BEGIN
DECLARE `recovery` JSON;
DECLARE `s` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `s` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_states`.`id`, 'destination_id', `destination_research_states`.`destination_id`, 'status', `destination_research_states`.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', `destination_research_states`.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', `destination_research_states`.`fallback_status`, 'failure_count', `destination_research_states`.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', `destination_research_states`.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', `destination_research_states`.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', `destination_research_states`.`assessment_verification_id`, 'fallback_execution_id', `destination_research_states`.`fallback_execution_id`) INTO `s` FROM `destination_research_states` AS `destination_research_states` WHERE (`destination_research_states`.`destination_id` = NEW.`destination_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `recovery` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `e`.`id`, 'verification_id', `e`.`verification_id`, 'discovery_id', `e`.`discovery_id`, 'destination_id', `e`.`destination_id`, 'research_run_id', `e`.`research_run_id`, 'reason_code', `e`.`reason_code`, 'requested_by', `e`.`requested_by`, 'state_before', CAST(`e`.`state_before` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`e`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `recovery` FROM `destination_evidence_recoveries` AS `e` WHERE ((`e`.`destination_id` = NEW.`destination_id`) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_runs` AS `used` WHERE (`used`.`evidence_recovery_id` = `e`.`id`)))) ORDER BY (`e`.`id` IS NULL) DESC, `e`.`id` DESC LIMIT 1;
END;
IF `_found` THEN
IF ((((((app_json_scalar_text(app_json_get(`s`, 'status')) <> 'deferred') OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`s`, 'retry_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`recovery`, 'created_at'))))) OR (NEW.`started_at` < app_timestamp(app_json_scalar_text(app_json_get(`recovery`, 'created_at'))))) OR (NEW.`status` <> 'running')) OR (NEW.`research_mode` <> 'retry')) OR (((NEW.`evidence_recovery_id` IS NOT NULL) AND (NEW.`evidence_recovery_id` <> CAST(app_json_scalar_text(app_json_get(`recovery`, 'id')) AS SIGNED))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'fresh research must consume the exact pending recovery';
END IF;
SET `NEW`.`evidence_recovery_id` = CAST(app_json_scalar_text(app_json_get(`recovery`, 'id')) AS SIGNED);
ELSEIF (NEW.`evidence_recovery_id` IS NOT NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'research recovery cannot be reused or fabricated';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `bind_recovered_research_run_update` BEFORE UPDATE ON `destination_research_runs` FOR EACH ROW
guard_body: BEGIN
DECLARE `recovery` JSON;
DECLARE `s` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF NOT (NEW.`evidence_recovery_id` <=> OLD.`evidence_recovery_id`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'research recovery lineage is immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_article_option_advice_guard_insert` BEFORE INSERT ON `content_article_option_advice` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((SELECT COUNT(*) AS `value` FROM `content_article_option_advice` AS `content_article_option_advice` WHERE (`content_article_option_advice`.`day_id` = NEW.`day_id`)) >= 2) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'at most two advice requests per daily article day';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_article_option_advice_guard_delete` BEFORE DELETE ON `content_article_option_advice` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article option advice history cannot be deleted';
END$$

CREATE TRIGGER `content_article_option_advice_guard_update` BEFORE UPDATE ON `content_article_option_advice` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((((((OLD.`status` IN ('ready', 'failed')) OR (NEW.`day_id` <> OLD.`day_id`)) OR (NEW.`fingerprint` <> OLD.`fingerprint`)) OR (NEW.`model_name` <> OLD.`model_name`)) OR (NEW.`created_at` <> OLD.`created_at`)) OR (NEW.`attempts` < OLD.`attempts`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'finished advice and advice identity are immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_article_option_guard_insert` BEFORE INSERT ON `content_article_options` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((NEW.`status` = 'chosen') AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_article_days` AS `d` JOIN `content_article_topics` AS `t` ON ((`t`.`request_id` = `d`.`request_id`) AND (`t`.`day_id` = `d`.`id`)) WHERE (((`d`.`id` = NEW.`day_id`) AND (`d`.`request_id` = NEW.`request_id`)) AND (`t`.`topic_key` = NEW.`topic_key`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'a chosen option must bind its exact daily reservation and topic';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_article_option_guard_delete` BEFORE DELETE ON `content_article_options` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article option history cannot be deleted';
END$$

CREATE TRIGGER `content_article_option_guard_update` BEFORE UPDATE ON `content_article_options` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((((((OLD.`status` IN ('chosen', 'not_chosen')) OR (NEW.`day_id` <> OLD.`day_id`)) OR (NEW.`topic_key` <> OLD.`topic_key`)) OR (NEW.`theme` <> OLD.`theme`)) OR (NEW.`created_at` <> OLD.`created_at`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'decided article options and option identity are immutable';
END IF;
IF ((NEW.`status` = 'chosen') AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_article_days` AS `d` JOIN `content_article_topics` AS `t` ON ((`t`.`request_id` = `d`.`request_id`) AND (`t`.`day_id` = `d`.`id`)) WHERE (((`d`.`id` = NEW.`day_id`) AND (`d`.`request_id` = NEW.`request_id`)) AND (`t`.`topic_key` = NEW.`topic_key`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'a chosen option must bind its exact daily reservation and topic';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_article_review_guard_insert` BEFORE INSERT ON `content_article_reviews` FOR EACH ROW
guard_body: BEGIN
DECLARE `account` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `d` JOIN `content_article_topics` AS `t` ON (`t`.`request_id` = `d`.`request_id`) WHERE ((`d`.`id` = NEW.`draft_id`) AND (`d`.`publication_status` = 'not_published')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article review requires an unpublished daily topic draft';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `content_studio_access_grants` AS `content_studio_access_grants` WHERE ((((((`content_studio_access_grants`.`id` = NEW.`grant_id`) AND `content_studio_access_grants`.`can_review`) AND (`content_studio_access_grants`.`revoked_at` IS NULL)) AND (`content_studio_access_grants`.`created_at` <= NEW.`created_at`)) AND (`content_studio_access_grants`.`expires_at` > NEW.`created_at`)) AND (`content_studio_access_grants`.`expires_at` > UTC_TIMESTAMP(6))) LIMIT 1 FOR UPDATE;
END;
IF (NOT `_found`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article review requires a current authorized access grant';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `account` = NULL;
END;
SET `_found` = TRUE;
SELECT `content_studio_account_grants`.`account_id` AS `account_id` INTO `account` FROM `content_studio_account_grants` AS `content_studio_account_grants` WHERE (`content_studio_account_grants`.`grant_id` = NEW.`grant_id`) LIMIT 1;
END;
IF (`account` IS NOT NULL) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `content_studio_accounts` AS `content_studio_accounts` WHERE (((`content_studio_accounts`.`id` = `account`) AND `content_studio_accounts`.`can_review`) AND (`content_studio_accounts`.`revoked_at` IS NULL)) LIMIT 1 FOR UPDATE;
END;
IF (NOT `_found`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'studio account review access is unavailable';
END IF;
END IF;
IF ((NEW.`action` = 'changes_requested') AND (CHAR_LENGTH(app_trim(NEW.`notes`, ' ', 'BOTH')) < 3)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial feedback is required';
END IF;
IF ((NEW.`action` = 'approved') AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `d` JOIN `content_semantic_candidates` AS `c` ON ((`c`.`attempt_id` = `d`.`attempt_id`) AND (`c`.`purpose` = 'generation')) JOIN `content_semantic_decisions` AS `s` ON (`s`.`candidate_id` = `c`.`id`) WHERE ((`d`.`id` = NEW.`draft_id`) AND (`s`.`verdict` = 'passed'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'approval requires a draft generated with semantic grounding';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_article_review_guard_delete` BEFORE DELETE ON `content_article_reviews` FOR EACH ROW
guard_body: BEGIN
DECLARE `account` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article review history is immutable';
END$$

CREATE TRIGGER `content_article_review_guard_update` BEFORE UPDATE ON `content_article_reviews` FOR EACH ROW
guard_body: BEGIN
DECLARE `account` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article review history is immutable';
END$$

CREATE TRIGGER `content_draft_grounding_guard_insert` BEFORE INSERT ON `content_draft_groundings` FOR EACH ROW
guard_body: BEGIN
DECLARE `d` JSON;
DECLARE `r` JSON;
DECLARE `i` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `d` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_drafts`.`id`, 'request_id', `content_drafts`.`request_id`, 'evaluation_id', `content_drafts`.`evaluation_id`, 'attempt_id', `content_drafts`.`attempt_id`, 'destination_id', `content_drafts`.`destination_id`, 'property_snapshot_id', `content_drafts`.`property_snapshot_id`, 'opportunity_id', `content_drafts`.`opportunity_id`, 'target_content_id', `content_drafts`.`target_content_id`, 'locale', `content_drafts`.`locale`, 'action', `content_drafts`.`action`, 'content_type', `content_drafts`.`content_type`, 'generation_mode', `content_drafts`.`generation_mode`, 'title', `content_drafts`.`title`, 'excerpt', `content_drafts`.`excerpt`, 'body_markdown', `content_drafts`.`body_markdown`, 'body_hash', `content_drafts`.`body_hash`, 'word_count', `content_drafts`.`word_count`, 'max_prior_similarity', `content_drafts`.`max_prior_similarity`, 'provider', `content_drafts`.`provider`, 'model_name', `content_drafts`.`model_name`, 'review_status', `content_drafts`.`review_status`, 'publication_status', `content_drafts`.`publication_status`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_drafts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `d` FROM `content_drafts` AS `content_drafts` WHERE (`content_drafts`.`id` = NEW.`draft_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_requests`.`id`, 'request_kind', `content_generation_requests`.`request_kind`, 'destination_id', `content_generation_requests`.`destination_id`, 'property_snapshot_id', `content_generation_requests`.`property_snapshot_id`, 'property_source_system', `content_generation_requests`.`property_source_system`, 'property_source_id', `content_generation_requests`.`property_source_id`, 'opportunity_id', `content_generation_requests`.`opportunity_id`, 'target_content_id', `content_generation_requests`.`target_content_id`, 'locale', `content_generation_requests`.`locale`, 'action', `content_generation_requests`.`action`, 'content_type', `content_generation_requests`.`content_type`, 'generation_mode', `content_generation_requests`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `content_generation_requests`.`editorial_revision_id`, 'property_review_event_id', `content_generation_requests`.`property_review_event_id`) INTO `r` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = CAST(app_json_scalar_text(app_json_get(`d`, 'request_id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `i` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_generation_inputs`.`attempt_id`, 'evaluation_id', `content_generation_inputs`.`evaluation_id`, 'request_id', `content_generation_inputs`.`request_id`, 'input_token', `content_generation_inputs`.`input_token`, 'policy_id', `content_generation_inputs`.`policy_id`, 'property_snapshot_id', `content_generation_inputs`.`property_snapshot_id`, 'opportunity_id', `content_generation_inputs`.`opportunity_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_generation_inputs`.`payload` AS JSON), 'input_hash', `content_generation_inputs`.`input_hash`) INTO `i` FROM `content_generation_inputs` AS `content_generation_inputs` WHERE (`content_generation_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`d`, 'attempt_id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (NEW.`source_kind` = 'evidence_claim') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(app_json_get(app_json_get(`i`, 'payload'), 'claims'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `v` WHERE (app_integer((app_json_scalar_text(app_json_get(`v`.`value`, 'evidence_claim_id'))), 'bigint') = NEW.`evidence_claim_id`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'draft evidence is outside frozen generation input';
END IF;
IF (app_json_scalar_text(app_json_get(`r`, 'request_kind')) = 'opportunity') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE ((`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'opportunity_id')) AS SIGNED)) AND (`content_opportunity_evidence`.`evidence_claim_id` = NEW.`evidence_claim_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'draft evidence is outside exact content opportunity';
END IF;
ELSEIF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_claims` AS `c` JOIN `destination_evidence_assessment_claims` AS `a` ON (`a`.`evidence_claim_id` = `c`.`id`) JOIN `destination_evidence_assessments` AS `x` ON ((`x`.`id` = `a`.`assessment_id`) AND (`x`.`status` = 'completed')) WHERE (((`c`.`id` = NEW.`evidence_claim_id`) AND (`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED))) AND (`a`.`classification` IN ('baseline_fact', 'new_nonmeaningful', 'new_meaningful'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'property article evidence must be verified non-repeat destination evidence';
END IF;
ELSE
IF (((((app_json_scalar_text(app_json_get(`r`, 'request_kind')) NOT IN ('property', 'property_topic')) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_contexts` AS `content_generation_contexts` WHERE ((`content_generation_contexts`.`request_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED)) AND (`content_generation_contexts`.`property_snapshot_id` IS NOT NULL)))))) OR NOT REGEXP_LIKE(NEW.`property_fact_path`, '^(title|description|property_type|listing_type|bedrooms|bathrooms|guest_capacity|city|region|country|nightly_price|currency|amenities\.[0-9]+|features\.[0-9]+)$', 'c')) OR (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(app_json_get(app_json_get(app_json_get(`i`, 'payload'), 'property'), 'facts'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `f` WHERE (app_json_scalar_text(app_json_get(`f`.`value`, 'path')) = NEW.`property_fact_path`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid property fact grounding';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_draft_grounding_immutable_delete` BEFORE DELETE ON `content_draft_groundings` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_draft_grounding_immutable_update` BEFORE UPDATE ON `content_draft_groundings` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_draft_immutable_delete` BEFORE DELETE ON `content_drafts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_draft_immutable_update` BEFORE UPDATE ON `content_drafts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_draft_insert_guard_insert` BEFORE INSERT ON `content_drafts` FOR EACH ROW
guard_body: BEGIN
DECLARE `r` JSON;
DECLARE `e` JSON;
DECLARE `i` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_requests`.`id`, 'request_kind', `content_generation_requests`.`request_kind`, 'destination_id', `content_generation_requests`.`destination_id`, 'property_snapshot_id', `content_generation_requests`.`property_snapshot_id`, 'property_source_system', `content_generation_requests`.`property_source_system`, 'property_source_id', `content_generation_requests`.`property_source_id`, 'opportunity_id', `content_generation_requests`.`opportunity_id`, 'target_content_id', `content_generation_requests`.`target_content_id`, 'locale', `content_generation_requests`.`locale`, 'action', `content_generation_requests`.`action`, 'content_type', `content_generation_requests`.`content_type`, 'generation_mode', `content_generation_requests`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `content_generation_requests`.`editorial_revision_id`, 'property_review_event_id', `content_generation_requests`.`property_review_event_id`) INTO `r` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = NEW.`request_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_evaluations`.`id`, 'request_id', `content_generation_evaluations`.`request_id`, 'destination_id', `content_generation_evaluations`.`destination_id`, 'status', `content_generation_evaluations`.`status`, 'ownership_token', `content_generation_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_generation_evaluations`.`attempt_count`, 'failure_count', `content_generation_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_generation_evaluations`.`reason_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `e` FROM `content_generation_evaluations` AS `content_generation_evaluations` WHERE (`content_generation_evaluations`.`id` = NEW.`evaluation_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `i` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_generation_inputs`.`attempt_id`, 'evaluation_id', `content_generation_inputs`.`evaluation_id`, 'request_id', `content_generation_inputs`.`request_id`, 'input_token', `content_generation_inputs`.`input_token`, 'policy_id', `content_generation_inputs`.`policy_id`, 'property_snapshot_id', `content_generation_inputs`.`property_snapshot_id`, 'opportunity_id', `content_generation_inputs`.`opportunity_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_generation_inputs`.`payload` AS JSON), 'input_hash', `content_generation_inputs`.`input_hash`) INTO `i` FROM `content_generation_inputs` AS `content_generation_inputs` WHERE (`content_generation_inputs`.`attempt_id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((((((((((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (CAST(app_json_scalar_text(app_json_get(`e`, 'request_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`i`, 'evaluation_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`i`, 'request_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) OR (NEW.`destination_id` <> CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED))) OR NOT (NEW.`property_snapshot_id` <=> CAST(app_json_scalar_text(app_json_get(`r`, 'property_snapshot_id')) AS SIGNED))) OR NOT (NEW.`opportunity_id` <=> CAST(app_json_scalar_text(app_json_get(`r`, 'opportunity_id')) AS SIGNED))) OR NOT (NEW.`target_content_id` <=> CAST(app_json_scalar_text(app_json_get(`r`, 'target_content_id')) AS SIGNED))) OR (NEW.`locale` <> app_json_scalar_text(app_json_get(`r`, 'locale')))) OR (NEW.`action` <> app_json_scalar_text(app_json_get(`r`, 'action')))) OR (NEW.`content_type` <> app_json_scalar_text(app_json_get(`r`, 'content_type')))) OR (NEW.`generation_mode` <> app_json_scalar_text(app_json_get(`r`, 'generation_mode')))) OR (NEW.`review_status` <> 'needs_review')) OR (NEW.`publication_status` <> 'not_published')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'draft must preserve exact generation request and remain unpublished';
END IF;
IF ((app_json_scalar_text(app_json_get(`r`, 'request_kind')) IN ('property', 'property_topic')) AND (NOT EXISTS (SELECT 1 AS `value` FROM `property_snapshots` AS `p` WHERE ((`p`.`id` = CAST(app_json_scalar_text(app_json_get(`r`, 'property_snapshot_id')) AS SIGNED)) AND `p`.`is_current`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'stale property output cannot become a draft';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_draft_link_intent_guard_insert` BEFORE INSERT ON `content_draft_link_intents` FOR EACH ROW
guard_body: BEGIN
DECLARE `d` JSON;
DECLARE `r` JSON;
DECLARE `p` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `d` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_drafts`.`id`, 'request_id', `content_drafts`.`request_id`, 'evaluation_id', `content_drafts`.`evaluation_id`, 'attempt_id', `content_drafts`.`attempt_id`, 'destination_id', `content_drafts`.`destination_id`, 'property_snapshot_id', `content_drafts`.`property_snapshot_id`, 'opportunity_id', `content_drafts`.`opportunity_id`, 'target_content_id', `content_drafts`.`target_content_id`, 'locale', `content_drafts`.`locale`, 'action', `content_drafts`.`action`, 'content_type', `content_drafts`.`content_type`, 'generation_mode', `content_drafts`.`generation_mode`, 'title', `content_drafts`.`title`, 'excerpt', `content_drafts`.`excerpt`, 'body_markdown', `content_drafts`.`body_markdown`, 'body_hash', `content_drafts`.`body_hash`, 'word_count', `content_drafts`.`word_count`, 'max_prior_similarity', `content_drafts`.`max_prior_similarity`, 'provider', `content_drafts`.`provider`, 'model_name', `content_drafts`.`model_name`, 'review_status', `content_drafts`.`review_status`, 'publication_status', `content_drafts`.`publication_status`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_drafts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `d` FROM `content_drafts` AS `content_drafts` WHERE (`content_drafts`.`id` = NEW.`draft_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_requests`.`id`, 'request_kind', `content_generation_requests`.`request_kind`, 'destination_id', `content_generation_requests`.`destination_id`, 'property_snapshot_id', `content_generation_requests`.`property_snapshot_id`, 'property_source_system', `content_generation_requests`.`property_source_system`, 'property_source_id', `content_generation_requests`.`property_source_id`, 'opportunity_id', `content_generation_requests`.`opportunity_id`, 'target_content_id', `content_generation_requests`.`target_content_id`, 'locale', `content_generation_requests`.`locale`, 'action', `content_generation_requests`.`action`, 'content_type', `content_generation_requests`.`content_type`, 'generation_mode', `content_generation_requests`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `content_generation_requests`.`editorial_revision_id`, 'property_review_event_id', `content_generation_requests`.`property_review_event_id`) INTO `r` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = CAST(app_json_scalar_text(app_json_get(`d`, 'request_id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (NEW.`target_kind` = 'origin_property') THEN
IF (((app_json_scalar_text(app_json_get(`r`, 'request_kind')) NOT IN ('property', 'property_topic')) OR (NEW.`property_snapshot_id` <> CAST(app_json_scalar_text(app_json_get(`r`, 'property_snapshot_id')) AS SIGNED))) OR (NEW.`relation_reason` <> 'origin_listing')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'origin property link must bind exact article property';
END IF;
ELSEIF (NEW.`target_kind` = 'related_property') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `property_snapshots`.`id`, 'public_id', `property_snapshots`.`public_id`, 'destination_id', `property_snapshots`.`destination_id`, 'source_system', `property_snapshots`.`source_system`, 'source_property_id', `property_snapshots`.`source_property_id`, 'source_property_slug', `property_snapshots`.`source_property_slug`, 'source_property_url', `property_snapshots`.`source_property_url`, 'title', `property_snapshots`.`title`, 'description', `property_snapshots`.`description`, 'property_type', `property_snapshots`.`property_type`, 'listing_type', `property_snapshots`.`listing_type`, 'property_status', `property_snapshots`.`property_status`, 'address', `property_snapshots`.`address`, 'city', `property_snapshots`.`city`, 'region', `property_snapshots`.`region`, 'country', `property_snapshots`.`country`, 'country_code', `property_snapshots`.`country_code`, 'bedrooms', `property_snapshots`.`bedrooms`, 'bathrooms', `property_snapshots`.`bathrooms`, 'guest_capacity', `property_snapshots`.`guest_capacity`, 'currency', `property_snapshots`.`currency`, 'nightly_price', `property_snapshots`.`nightly_price`, 'latitude', `property_snapshots`.`latitude`, 'longitude', `property_snapshots`.`longitude`, 'amenities', CAST(`property_snapshots`.`amenities` AS JSON), 'features', CAST(`property_snapshots`.`features` AS JSON), 'images', CAST(`property_snapshots`.`images` AS JSON), 'raw_source_payload', CAST(`property_snapshots`.`raw_source_payload` AS JSON), 'snapshot_hash', `property_snapshots`.`snapshot_hash`, 'is_current', CAST(IF(`property_snapshots`.`is_current` IS NULL, 'null', IF(`property_snapshots`.`is_current`, 'true', 'false')) AS JSON), 'source_updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`source_updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'snapshot_captured_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`snapshot_captured_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'updated_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'location', app_geography_text(`property_snapshots`.`location`)) INTO `p` FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = NEW.`property_snapshot_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((NOT app_json_boolean(app_json_get(`p`, 'is_current'))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'destination_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED) = COALESCE(CAST(app_json_scalar_text(app_json_get(`r`, 'property_snapshot_id')) AS SIGNED), (- 1)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'related property link must remain inside current destination inventory';
END IF;
ELSE
IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_items` AS `i` JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `i`.`snapshot_id`) JOIN `content_inventory_scopes` AS `c` ON (`c`.`current_snapshot_id` = `s`.`id`) WHERE (((`i`.`id` = NEW.`inventory_item_id`) AND (`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED))) AND (`i`.`publication_status` <> 'deleted')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'destination content link must target current authoritative inventory';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_draft_link_intent_immutable_delete` BEFORE DELETE ON `content_draft_link_intents` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_draft_link_intent_immutable_update` BEFORE UPDATE ON `content_draft_link_intents` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_draft_section_immutable_delete` BEFORE DELETE ON `content_draft_sections` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_draft_section_immutable_update` BEFORE UPDATE ON `content_draft_sections` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_editorial_revision_guard_insert` BEFORE INSERT ON `content_editorial_revisions` FOR EACH ROW
guard_body: BEGIN
DECLARE `parent` JSON;
DECLARE `previous_revision` JSON;
DECLARE `expected_revision` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `parent` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_drafts`.`id`, 'request_id', `content_drafts`.`request_id`, 'evaluation_id', `content_drafts`.`evaluation_id`, 'attempt_id', `content_drafts`.`attempt_id`, 'destination_id', `content_drafts`.`destination_id`, 'property_snapshot_id', `content_drafts`.`property_snapshot_id`, 'opportunity_id', `content_drafts`.`opportunity_id`, 'target_content_id', `content_drafts`.`target_content_id`, 'locale', `content_drafts`.`locale`, 'action', `content_drafts`.`action`, 'content_type', `content_drafts`.`content_type`, 'generation_mode', `content_drafts`.`generation_mode`, 'title', `content_drafts`.`title`, 'excerpt', `content_drafts`.`excerpt`, 'body_markdown', `content_drafts`.`body_markdown`, 'body_hash', `content_drafts`.`body_hash`, 'word_count', `content_drafts`.`word_count`, 'max_prior_similarity', `content_drafts`.`max_prior_similarity`, 'provider', `content_drafts`.`provider`, 'model_name', `content_drafts`.`model_name`, 'review_status', `content_drafts`.`review_status`, 'publication_status', `content_drafts`.`publication_status`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_drafts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `parent` FROM `content_drafts` AS `content_drafts` WHERE (`content_drafts`.`id` = NEW.`parent_draft_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = CAST(app_json_scalar_text(app_json_get(`parent`, 'destination_id')) AS SIGNED)) LIMIT 1 FOR UPDATE;
END;
IF (((((((CAST(app_json_scalar_text(app_json_get(`parent`, 'opportunity_id')) AS SIGNED) IS NULL) OR (app_json_scalar_text(app_json_get(`parent`, 'publication_status')) <> 'not_published')) OR (app_json_scalar_text(app_json_get(`parent`, 'review_status')) <> 'needs_review')) OR (NEW.`created_at` < app_timestamp(app_json_scalar_text(app_json_get(`parent`, 'created_at'))))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_evaluations` AS `content_generation_evaluations` WHERE ((`content_generation_evaluations`.`id` = CAST(app_json_scalar_text(app_json_get(`parent`, 'evaluation_id')) AS SIGNED)) AND (`content_generation_evaluations`.`status` = 'completed'))))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_contexts` AS `content_generation_contexts` WHERE (`content_generation_contexts`.`request_id` = CAST(app_json_scalar_text(app_json_get(`parent`, 'request_id')) AS SIGNED))))) OR EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `content_drafts` WHERE ((`content_drafts`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`parent`, 'opportunity_id')) AS SIGNED)) AND (`content_drafts`.`id` > CAST(app_json_scalar_text(app_json_get(`parent`, 'id')) AS SIGNED))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'revision requires the latest completed unpublished planned draft';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected_revision` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(MAX(`content_editorial_revisions`.`revision_number`), 0) + 1) AS `value` INTO `expected_revision` FROM `content_editorial_revisions` AS `content_editorial_revisions` WHERE (`content_editorial_revisions`.`parent_draft_id` = NEW.`parent_draft_id`) LIMIT 1;
END;
IF (NEW.`revision_number` <> `expected_revision`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial revision number must be the next sequential version';
END IF;
IF (NEW.`revision_number` > 1) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `previous_revision` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_editorial_revisions`.`id`, 'parent_draft_id', `content_editorial_revisions`.`parent_draft_id`, 'reason_code', `content_editorial_revisions`.`reason_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_editorial_revisions`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'revision_number', `content_editorial_revisions`.`revision_number`) INTO `previous_revision` FROM `content_editorial_revisions` AS `content_editorial_revisions` WHERE ((`content_editorial_revisions`.`parent_draft_id` = NEW.`parent_draft_id`) AND (`content_editorial_revisions`.`revision_number` = (NEW.`revision_number` - 1)));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_requests` AS `r` JOIN `content_generation_evaluations` AS `e` ON (`e`.`request_id` = `r`.`id`) WHERE (((`r`.`editorial_revision_id` = CAST(app_json_scalar_text(app_json_get(`previous_revision`, 'id')) AS SIGNED)) AND (`e`.`status` = 'exhausted')) AND (`e`.`reason_code` = 'thin_content')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new editorial revision requires prior thin-content generation exhaustion';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_editorial_revision_immutable_delete` BEFORE DELETE ON `content_editorial_revisions` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_editorial_revision_immutable_update` BEFORE UPDATE ON `content_editorial_revisions` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_freshness_immutable_delete` BEFORE DELETE ON `content_property_freshness_events` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_freshness_immutable_update` BEFORE UPDATE ON `content_property_freshness_events` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_generation_attempt_guard_insert` BEFORE INSERT ON `content_generation_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_evaluations`.`id`, 'request_id', `content_generation_evaluations`.`request_id`, 'destination_id', `content_generation_evaluations`.`destination_id`, 'status', `content_generation_evaluations`.`status`, 'ownership_token', `content_generation_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_generation_evaluations`.`attempt_count`, 'failure_count', `content_generation_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_generation_evaluations`.`reason_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `e` FROM `content_generation_evaluations` AS `content_generation_evaluations` WHERE (`content_generation_evaluations`.`id` = NEW.`evaluation_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((((NEW.`status` <> 'running') OR (NEW.`completed_at` IS NOT NULL)) OR (NEW.`executing_at` IS NOT NULL)) OR (NEW.`input_token` IS NOT NULL)) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`e`, 'ownership_token')) <=> NEW.`ownership_token`)) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> NEW.`attempt_number`)) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))) <=> NEW.`claimed_at`)) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <=> NEW.`lease_expires_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation attempt must bind the exact owned evaluation';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_generation_attempt_guard_delete` BEFORE DELETE ON `content_generation_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'content generation attempt audit cannot be deleted';
END$$

CREATE TRIGGER `content_generation_attempt_guard_update` BEFORE UPDATE ON `content_generation_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_evaluations`.`id`, 'request_id', `content_generation_evaluations`.`request_id`, 'destination_id', `content_generation_evaluations`.`destination_id`, 'status', `content_generation_evaluations`.`status`, 'ownership_token', `content_generation_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_generation_evaluations`.`attempt_count`, 'failure_count', `content_generation_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_generation_evaluations`.`reason_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `e` FROM `content_generation_evaluations` AS `content_generation_evaluations` WHERE (`content_generation_evaluations`.`id` = NEW.`evaluation_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (OLD.`status` <> 'running') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'terminal generation attempt is immutable';
END IF;
IF NOT (ROW(NEW.`evaluation_id`, NEW.`ownership_token`, NEW.`attempt_number`, NEW.`claimed_at`, NEW.`lease_expires_at`) <=> ROW(OLD.`evaluation_id`, OLD.`ownership_token`, OLD.`attempt_number`, OLD.`claimed_at`, OLD.`lease_expires_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation attempt identity is immutable';
END IF;
IF (NEW.`status` = 'running') THEN
IF (((OLD.`executing_at` IS NOT NULL) OR (NEW.`executing_at` IS NULL)) OR (NEW.`input_token` IS NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation attempt can begin execution once';
END IF;
ELSE
IF ((NEW.`completed_at` IS NULL) OR (NEW.`completed_at` < COALESCE(OLD.`executing_at`, OLD.`claimed_at`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'terminal generation attempt requires completion time';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_generation_context_guard_insert` BEFORE INSERT ON `content_generation_contexts` FOR EACH ROW
guard_body: BEGIN
DECLARE `r` JSON;
DECLARE `s` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_requests`.`id`, 'request_kind', `content_generation_requests`.`request_kind`, 'destination_id', `content_generation_requests`.`destination_id`, 'property_snapshot_id', `content_generation_requests`.`property_snapshot_id`, 'property_source_system', `content_generation_requests`.`property_source_system`, 'property_source_id', `content_generation_requests`.`property_source_id`, 'opportunity_id', `content_generation_requests`.`opportunity_id`, 'target_content_id', `content_generation_requests`.`target_content_id`, 'locale', `content_generation_requests`.`locale`, 'action', `content_generation_requests`.`action`, 'content_type', `content_generation_requests`.`content_type`, 'generation_mode', `content_generation_requests`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `content_generation_requests`.`editorial_revision_id`, 'property_review_event_id', `content_generation_requests`.`property_review_event_id`) INTO `r` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = NEW.`request_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `s` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `s` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = NEW.`seo_plan_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((((app_json_scalar_text(app_json_get(`r`, 'request_kind')) <> 'opportunity') OR (CAST(app_json_scalar_text(app_json_get(`r`, 'opportunity_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`s`, 'opportunity_id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`s`, 'destination_id')) AS SIGNED))) OR (app_json_scalar_text(app_json_get(`r`, 'locale')) <> app_json_scalar_text(app_json_get(`s`, 'locale')))) OR (app_json_scalar_text(app_json_get(`r`, 'action')) <> app_json_scalar_text(app_json_get(`s`, 'action')))) OR (app_json_scalar_text(app_json_get(`r`, 'content_type')) <> app_json_scalar_text(app_json_get(`s`, 'content_type')))) OR NOT (CAST(app_json_scalar_text(app_json_get(`r`, 'target_content_id')) AS SIGNED) <=> CAST(app_json_scalar_text(app_json_get(`s`, 'target_content_id')) AS SIGNED))) OR EXISTS (SELECT 1 AS `value` FROM `content_generation_evaluations` AS `content_generation_evaluations` WHERE (`content_generation_evaluations`.`request_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED)))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE ((`seo_content_plan_evaluations`.`id` = CAST(app_json_scalar_text(app_json_get(`s`, 'evaluation_id')) AS SIGNED)) AND (`seo_content_plan_evaluations`.`status` = 'completed'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation context must bind an exact completed plan before evaluation';
END IF;
IF (NEW.`property_snapshot_id` IS NOT NULL) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `property_snapshots` AS `property_snapshots` WHERE (((`property_snapshots`.`id` = NEW.`property_snapshot_id`) AND (`property_snapshots`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED))) AND `property_snapshots`.`is_current`) LIMIT 1 FOR UPDATE;
END;
IF (NOT `_found`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation context property must be current and in the exact destination';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_generation_context_immutable_delete` BEFORE DELETE ON `content_generation_contexts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_generation_context_immutable_update` BEFORE UPDATE ON `content_generation_contexts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_generation_evaluation_guard_insert` BEFORE INSERT ON `content_generation_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((NEW.`status` <> 'pending') OR (NEW.`attempt_count` <> 0)) OR (NEW.`failure_count` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation evaluation must start pending';
END IF;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_requests` AS `r` WHERE ((`r`.`id` = NEW.`request_id`) AND (`r`.`destination_id` = NEW.`destination_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation evaluation request mismatch';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_generation_evaluation_guard_delete` BEFORE DELETE ON `content_generation_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'content generation evaluation audit cannot be deleted';
END$$

CREATE TRIGGER `content_generation_evaluation_guard_update` BEFORE UPDATE ON `content_generation_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (OLD.`status` IN ('completed', 'stale', 'exhausted')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'terminal generation evaluation is immutable';
END IF;
IF NOT (ROW(NEW.`request_id`, NEW.`destination_id`, NEW.`created_at`) <=> ROW(OLD.`request_id`, OLD.`destination_id`, OLD.`created_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation evaluation identity is immutable';
END IF;
IF ((((NEW.`attempt_count` < OLD.`attempt_count`) OR (NEW.`attempt_count` > (OLD.`attempt_count` + 1))) OR (NEW.`failure_count` < OLD.`failure_count`)) OR (NEW.`failure_count` > (OLD.`failure_count` + 1))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation accounting must be monotonic';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_generation_input_hash_insert` BEFORE INSERT ON `content_generation_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `NEW`.`input_hash` = SHA2(app_json_text(NEW.`payload`), 256);
LEAVE guard_body;
END$$

CREATE TRIGGER `content_generation_input_immutable_delete` BEFORE DELETE ON `content_generation_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_generation_input_immutable_update` BEFORE UPDATE ON `content_generation_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_generation_input_insert_guard_insert` BEFORE INSERT ON `content_generation_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `a` JSON;
DECLARE `e` JSON;
DECLARE `r` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_attempts`.`id`, 'evaluation_id', `content_generation_attempts`.`evaluation_id`, 'ownership_token', `content_generation_attempts`.`ownership_token`, 'attempt_number', `content_generation_attempts`.`attempt_number`, 'status', `content_generation_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_generation_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_generation_attempts`.`reason_code`) INTO `a` FROM `content_generation_attempts` AS `content_generation_attempts` WHERE (`content_generation_attempts`.`id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_evaluations`.`id`, 'request_id', `content_generation_evaluations`.`request_id`, 'destination_id', `content_generation_evaluations`.`destination_id`, 'status', `content_generation_evaluations`.`status`, 'ownership_token', `content_generation_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_generation_evaluations`.`attempt_count`, 'failure_count', `content_generation_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_generation_evaluations`.`reason_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `e` FROM `content_generation_evaluations` AS `content_generation_evaluations` WHERE (`content_generation_evaluations`.`id` = NEW.`evaluation_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_requests`.`id`, 'request_kind', `content_generation_requests`.`request_kind`, 'destination_id', `content_generation_requests`.`destination_id`, 'property_snapshot_id', `content_generation_requests`.`property_snapshot_id`, 'property_source_system', `content_generation_requests`.`property_source_system`, 'property_source_id', `content_generation_requests`.`property_source_id`, 'opportunity_id', `content_generation_requests`.`opportunity_id`, 'target_content_id', `content_generation_requests`.`target_content_id`, 'locale', `content_generation_requests`.`locale`, 'action', `content_generation_requests`.`action`, 'content_type', `content_generation_requests`.`content_type`, 'generation_mode', `content_generation_requests`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `content_generation_requests`.`editorial_revision_id`, 'property_review_event_id', `content_generation_requests`.`property_review_event_id`) INTO `r` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = NEW.`request_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((((CAST(app_json_scalar_text(app_json_get(`a`, 'evaluation_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED)) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'request_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NULL)) OR NOT (app_json_scalar_text(app_json_get(`a`, 'input_token')) <=> NEW.`input_token`)) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (NEW.`property_snapshot_id` <=> CAST(app_json_scalar_text(app_json_get(`r`, 'property_snapshot_id')) AS SIGNED))) OR NOT (NEW.`opportunity_id` <=> CAST(app_json_scalar_text(app_json_get(`r`, 'opportunity_id')) AS SIGNED))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input must freeze exact owned source identities';
END IF;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_policy_state` AS `s` WHERE (`s`.`singleton` AND (`s`.`policy_id` = NEW.`policy_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input requires active immutable policy';
END IF;
IF ((app_json_scalar_text(app_json_get(`r`, 'request_kind')) IN ('property', 'property_topic')) AND (NOT EXISTS (SELECT 1 AS `value` FROM `property_snapshots` AS `p` WHERE ((`p`.`id` = CAST(app_json_scalar_text(app_json_get(`r`, 'property_snapshot_id')) AS SIGNED)) AND `p`.`is_current`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input cannot freeze a stale property snapshot';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_generation_policy_immutable_delete` BEFORE DELETE ON `content_generation_policies` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_generation_policy_immutable_update` BEFORE UPDATE ON `content_generation_policies` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_generation_policy_state_guard_insert` BEFORE INSERT ON `content_generation_policy_state` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT (NEW.`singleton` <=> TRUE) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_policies` AS `content_generation_policies` WHERE (`content_generation_policies`.`id` = NEW.`policy_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid content generation policy activation';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_generation_policy_state_guard_delete` BEFORE DELETE ON `content_generation_policy_state` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'active content generation policy cannot be deleted';
END$$

CREATE TRIGGER `content_generation_policy_state_guard_update` BEFORE UPDATE ON `content_generation_policy_state` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT (NEW.`singleton` <=> TRUE) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_policies` AS `content_generation_policies` WHERE (`content_generation_policies`.`id` = NEW.`policy_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid content generation policy activation';
END IF;
IF (NEW.`policy_id` = OLD.`policy_id`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'policy activation must advance to a distinct immutable policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_generation_request_guard_insert` BEFORE INSERT ON `content_generation_requests` FOR EACH ROW
guard_body: BEGIN
DECLARE `p` JSON;
DECLARE `o` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`request_kind` = 'property') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `property_snapshots`.`id`, 'public_id', `property_snapshots`.`public_id`, 'destination_id', `property_snapshots`.`destination_id`, 'source_system', `property_snapshots`.`source_system`, 'source_property_id', `property_snapshots`.`source_property_id`, 'source_property_slug', `property_snapshots`.`source_property_slug`, 'source_property_url', `property_snapshots`.`source_property_url`, 'title', `property_snapshots`.`title`, 'description', `property_snapshots`.`description`, 'property_type', `property_snapshots`.`property_type`, 'listing_type', `property_snapshots`.`listing_type`, 'property_status', `property_snapshots`.`property_status`, 'address', `property_snapshots`.`address`, 'city', `property_snapshots`.`city`, 'region', `property_snapshots`.`region`, 'country', `property_snapshots`.`country`, 'country_code', `property_snapshots`.`country_code`, 'bedrooms', `property_snapshots`.`bedrooms`, 'bathrooms', `property_snapshots`.`bathrooms`, 'guest_capacity', `property_snapshots`.`guest_capacity`, 'currency', `property_snapshots`.`currency`, 'nightly_price', `property_snapshots`.`nightly_price`, 'latitude', `property_snapshots`.`latitude`, 'longitude', `property_snapshots`.`longitude`, 'amenities', CAST(`property_snapshots`.`amenities` AS JSON), 'features', CAST(`property_snapshots`.`features` AS JSON), 'images', CAST(`property_snapshots`.`images` AS JSON), 'raw_source_payload', CAST(`property_snapshots`.`raw_source_payload` AS JSON), 'snapshot_hash', `property_snapshots`.`snapshot_hash`, 'is_current', CAST(IF(`property_snapshots`.`is_current` IS NULL, 'null', IF(`property_snapshots`.`is_current`, 'true', 'false')) AS JSON), 'source_updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`source_updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'snapshot_captured_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`snapshot_captured_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'updated_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'location', app_geography_text(`property_snapshots`.`location`)) INTO `p` FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = NEW.`property_snapshot_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((NOT (CAST(app_json_scalar_text(app_json_get(`p`, 'destination_id')) AS SIGNED) <=> NEW.`destination_id`) OR NOT (app_json_scalar_text(app_json_get(`p`, 'source_system')) <=> NEW.`property_source_system`)) OR NOT (app_json_scalar_text(app_json_get(`p`, 'source_property_id')) <=> NEW.`property_source_id`)) OR (NOT app_json_boolean(app_json_get(`p`, 'is_current')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'property generation request must bind the exact current property snapshot';
END IF;
IF (NEW.`opportunity_id` IS NOT NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'property generation does not borrow destination opportunity identity';
END IF;
ELSEIF (NEW.`request_kind` = 'property_topic') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `property_snapshots`.`id`, 'public_id', `property_snapshots`.`public_id`, 'destination_id', `property_snapshots`.`destination_id`, 'source_system', `property_snapshots`.`source_system`, 'source_property_id', `property_snapshots`.`source_property_id`, 'source_property_slug', `property_snapshots`.`source_property_slug`, 'source_property_url', `property_snapshots`.`source_property_url`, 'title', `property_snapshots`.`title`, 'description', `property_snapshots`.`description`, 'property_type', `property_snapshots`.`property_type`, 'listing_type', `property_snapshots`.`listing_type`, 'property_status', `property_snapshots`.`property_status`, 'address', `property_snapshots`.`address`, 'city', `property_snapshots`.`city`, 'region', `property_snapshots`.`region`, 'country', `property_snapshots`.`country`, 'country_code', `property_snapshots`.`country_code`, 'bedrooms', `property_snapshots`.`bedrooms`, 'bathrooms', `property_snapshots`.`bathrooms`, 'guest_capacity', `property_snapshots`.`guest_capacity`, 'currency', `property_snapshots`.`currency`, 'nightly_price', `property_snapshots`.`nightly_price`, 'latitude', `property_snapshots`.`latitude`, 'longitude', `property_snapshots`.`longitude`, 'amenities', CAST(`property_snapshots`.`amenities` AS JSON), 'features', CAST(`property_snapshots`.`features` AS JSON), 'images', CAST(`property_snapshots`.`images` AS JSON), 'raw_source_payload', CAST(`property_snapshots`.`raw_source_payload` AS JSON), 'snapshot_hash', `property_snapshots`.`snapshot_hash`, 'is_current', CAST(IF(`property_snapshots`.`is_current` IS NULL, 'null', IF(`property_snapshots`.`is_current`, 'true', 'false')) AS JSON), 'source_updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`source_updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'snapshot_captured_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`snapshot_captured_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'updated_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'location', app_geography_text(`property_snapshots`.`location`)) INTO `p` FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = NEW.`property_snapshot_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((NOT (CAST(app_json_scalar_text(app_json_get(`p`, 'destination_id')) AS SIGNED) <=> NEW.`destination_id`) OR (NOT app_json_boolean(app_json_get(`p`, 'is_current')))) OR (app_json_scalar_text(app_json_get(`p`, 'property_status')) <> 'listed')) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destinations` AS `destinations` WHERE ((`destinations`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'destination_id')) AS SIGNED)) AND (`destinations`.`status` = 'active'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'daily article requires a current listed property';
END IF;
ELSE
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `o` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunities`.`id`, 'evaluation_id', `content_opportunities`.`evaluation_id`, 'finalization_id', `content_opportunities`.`finalization_id`, 'destination_id', `content_opportunities`.`destination_id`, 'attempt_id', `content_opportunities`.`attempt_id`, 'inventory_snapshot_id', `content_opportunities`.`inventory_snapshot_id`, 'locale', `content_opportunities`.`locale`, 'action', `content_opportunities`.`action`, 'content_type', `content_opportunities`.`content_type`, 'target_existing_content_id', `content_opportunities`.`target_existing_content_id`, 'priority', `content_opportunities`.`priority`, 'reason_code', `content_opportunities`.`reason_code`, 'subject_fingerprint', `content_opportunities`.`subject_fingerprint`, 'evidence_claim_ids', CAST(`content_opportunities`.`evidence_claim_ids` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunities`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `o` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`id` = NEW.`opportunity_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`o`, 'destination_id')) AS SIGNED) <> NEW.`destination_id`) OR (app_json_scalar_text(app_json_get(`o`, 'action')) <> NEW.`action`)) OR (app_json_scalar_text(app_json_get(`o`, 'content_type')) <> NEW.`content_type`)) OR NOT (CAST(app_json_scalar_text(app_json_get(`o`, 'target_existing_content_id')) AS SIGNED) <=> NEW.`target_content_id`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity generation request changed immutable upstream intent';
END IF;
IF (((NEW.`property_snapshot_id` IS NOT NULL) OR (NEW.`property_source_system` IS NOT NULL)) OR (NEW.`property_source_id` IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity generation cannot impersonate a property request';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_generation_request_guard_delete` BEFORE DELETE ON `content_generation_requests` FOR EACH ROW
guard_body: BEGIN
DECLARE `p` JSON;
DECLARE `o` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'content generation request is immutable';
END$$

CREATE TRIGGER `content_generation_request_guard_update` BEFORE UPDATE ON `content_generation_requests` FOR EACH ROW
guard_body: BEGIN
DECLARE `p` JSON;
DECLARE `o` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'content generation request is immutable';
END$$

CREATE TRIGGER `content_review_event_guard_insert` BEFORE INSERT ON `content_draft_review_events` FOR EACH ROW
guard_body: BEGIN
DECLARE `d` JSON;
DECLARE `p` JSON;
DECLARE `latest` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `d` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_drafts`.`id`, 'request_id', `content_drafts`.`request_id`, 'evaluation_id', `content_drafts`.`evaluation_id`, 'attempt_id', `content_drafts`.`attempt_id`, 'destination_id', `content_drafts`.`destination_id`, 'property_snapshot_id', `content_drafts`.`property_snapshot_id`, 'opportunity_id', `content_drafts`.`opportunity_id`, 'target_content_id', `content_drafts`.`target_content_id`, 'locale', `content_drafts`.`locale`, 'action', `content_drafts`.`action`, 'content_type', `content_drafts`.`content_type`, 'generation_mode', `content_drafts`.`generation_mode`, 'title', `content_drafts`.`title`, 'excerpt', `content_drafts`.`excerpt`, 'body_markdown', `content_drafts`.`body_markdown`, 'body_hash', `content_drafts`.`body_hash`, 'word_count', `content_drafts`.`word_count`, 'max_prior_similarity', `content_drafts`.`max_prior_similarity`, 'provider', `content_drafts`.`provider`, 'model_name', `content_drafts`.`model_name`, 'review_status', `content_drafts`.`review_status`, 'publication_status', `content_drafts`.`publication_status`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_drafts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `d` FROM `content_drafts` AS `content_drafts` WHERE (`content_drafts`.`id` = NEW.`draft_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE ((`destinations`.`id` = CAST(app_json_scalar_text(app_json_get(`d`, 'destination_id')) AS SIGNED)) AND (`destinations`.`status` = 'active')) LIMIT 1 FOR UPDATE;
END;
IF (NOT `_found`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'review requires an active destination';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `property_snapshots`.`id`, 'public_id', `property_snapshots`.`public_id`, 'destination_id', `property_snapshots`.`destination_id`, 'source_system', `property_snapshots`.`source_system`, 'source_property_id', `property_snapshots`.`source_property_id`, 'source_property_slug', `property_snapshots`.`source_property_slug`, 'source_property_url', `property_snapshots`.`source_property_url`, 'title', `property_snapshots`.`title`, 'description', `property_snapshots`.`description`, 'property_type', `property_snapshots`.`property_type`, 'listing_type', `property_snapshots`.`listing_type`, 'property_status', `property_snapshots`.`property_status`, 'address', `property_snapshots`.`address`, 'city', `property_snapshots`.`city`, 'region', `property_snapshots`.`region`, 'country', `property_snapshots`.`country`, 'country_code', `property_snapshots`.`country_code`, 'bedrooms', `property_snapshots`.`bedrooms`, 'bathrooms', `property_snapshots`.`bathrooms`, 'guest_capacity', `property_snapshots`.`guest_capacity`, 'currency', `property_snapshots`.`currency`, 'nightly_price', `property_snapshots`.`nightly_price`, 'latitude', `property_snapshots`.`latitude`, 'longitude', `property_snapshots`.`longitude`, 'amenities', CAST(`property_snapshots`.`amenities` AS JSON), 'features', CAST(`property_snapshots`.`features` AS JSON), 'images', CAST(`property_snapshots`.`images` AS JSON), 'raw_source_payload', CAST(`property_snapshots`.`raw_source_payload` AS JSON), 'snapshot_hash', `property_snapshots`.`snapshot_hash`, 'is_current', CAST(IF(`property_snapshots`.`is_current` IS NULL, 'null', IF(`property_snapshots`.`is_current`, 'true', 'false')) AS JSON), 'source_updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`source_updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'snapshot_captured_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`snapshot_captured_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'updated_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'location', app_geography_text(`property_snapshots`.`location`)) INTO `p` FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = NEW.`property_snapshot_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `content_studio_access_grants` AS `content_studio_access_grants` WHERE ((((((`content_studio_access_grants`.`id` = NEW.`grant_id`) AND `content_studio_access_grants`.`can_review`) AND (`content_studio_access_grants`.`revoked_at` IS NULL)) AND (`content_studio_access_grants`.`created_at` <= NEW.`created_at`)) AND (`content_studio_access_grants`.`expires_at` > NEW.`created_at`)) AND (`content_studio_access_grants`.`expires_at` > UTC_TIMESTAMP(6))) LIMIT 1 FOR UPDATE;
END;
IF (NOT `_found`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'review requires a current authorized access grant';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `latest` = NULL;
END;
SET `_found` = TRUE;
SELECT MAX(`cd`.`id`) AS `value` INTO `latest` FROM `content_drafts` AS `cd` JOIN `content_generation_requests` AS `r` ON (`r`.`id` = `cd`.`request_id`) WHERE ((`r`.`property_source_system` = app_json_scalar_text(app_json_get(`p`, 'source_system'))) AND (`r`.`property_source_id` = app_json_scalar_text(app_json_get(`p`, 'source_property_id')))) LIMIT 1;
END;
IF ((((((((NOT app_json_boolean(app_json_get(`p`, 'is_current'))) OR NOT (app_json_scalar_text(app_json_get(`p`, 'property_status')) <=> 'listed')) OR NOT (`latest` <=> CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED))) OR (app_json_scalar_text(app_json_get(`d`, 'publication_status')) <> 'not_published')) OR (CAST(app_json_scalar_text(app_json_get(`d`, 'property_snapshot_id')) AS SIGNED) IS NULL)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_property_draft_contexts` AS `content_property_draft_contexts` WHERE (`content_property_draft_contexts`.`request_id` = CAST(app_json_scalar_text(app_json_get(`d`, 'request_id')) AS SIGNED))))) OR NOT (`automation_property_facts_hash`(CAST(app_json_scalar_text(app_json_get(`d`, 'property_snapshot_id')) AS SIGNED)) <=> `automation_property_facts_hash`(CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED)))) OR (NEW.`created_at` < app_timestamp(app_json_scalar_text(app_json_get(`d`, 'created_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'review requires the latest unpublished draft with current property facts';
END IF;
IF ((NEW.`action` IN ('changes_requested', 'regenerate')) AND (CHAR_LENGTH(app_trim(NEW.`notes`, ' ', 'BOTH')) < 3)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial feedback is required';
END IF;
IF ((NEW.`action` IN ('approved', 'regenerate')) AND EXISTS (SELECT 1 AS `value` FROM `content_generation_requests` AS `r` LEFT JOIN `content_generation_evaluations` AS `e` ON (`e`.`request_id` = `r`.`id`) WHERE ((((`r`.`property_source_system` = app_json_scalar_text(app_json_get(`p`, 'source_system'))) AND (`r`.`property_source_id` = app_json_scalar_text(app_json_get(`p`, 'source_property_id')))) AND (`r`.`id` > CAST(app_json_scalar_text(app_json_get(`d`, 'request_id')) AS SIGNED))) AND (((`e`.`id` IS NULL) OR (`e`.`status` IN ('pending', 'running', 'retry_wait'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'a newer generation is already processing';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `content_review_immutable_delete` BEFORE DELETE ON `content_draft_review_events` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_review_immutable_update` BEFORE UPDATE ON `content_draft_review_events` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `content_studio_grant_guard_delete` BEFORE DELETE ON `content_studio_access_grants` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'access grant audit cannot be deleted';
END$$

CREATE TRIGGER `content_studio_grant_guard_update` BEFORE UPDATE ON `content_studio_access_grants` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'reviewer', NEW.`reviewer`, 'can_review', CAST(IF(NEW.`can_review` IS NULL, 'null', IF(NEW.`can_review`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'revoked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`revoked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')), JSON_ARRAY('revoked_at'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'reviewer', OLD.`reviewer`, 'can_review', CAST(IF(OLD.`can_review` IS NULL, 'null', IF(OLD.`can_review`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'revoked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`revoked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')), JSON_ARRAY('revoked_at')))) OR (OLD.`revoked_at` IS NOT NULL)) OR (NEW.`revoked_at` IS NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'access grant identity is immutable; only revocation is allowed';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `destination_region_assignments_immutable_delete` BEFORE DELETE ON `destination_region_assignments` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `destination_region_assignments_immutable_update` BEFORE UPDATE ON `destination_region_assignments` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `draft_local_grounding_guard_insert` BEFORE INSERT ON `content_draft_local_groundings` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `d` JOIN `content_generation_inputs` AS `i` ON (`i`.`attempt_id` = `d`.`attempt_id`) CROSS JOIN JSON_TABLE(app_json_get(app_json_get(`i`.`payload`, 'local_guide'), 'items'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `e` WHERE (((`d`.`id` = NEW.`draft_id`) AND (app_integer((app_json_scalar_text(app_json_get(`e`.`value`, 'local_evidence_id'))), 'bigint') = NEW.`local_evidence_id`)) AND (app_integer((app_json_scalar_text(app_json_get(`e`.`value`, 'destination_id'))), 'bigint') = `d`.`destination_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'local citation is outside the frozen property evidence';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `draft_local_groundings_closed_insert` BEFORE INSERT ON `content_draft_local_groundings` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `d` JOIN `content_generation_evaluations` AS `e` ON (`e`.`id` = `d`.`evaluation_id`) WHERE (((`d`.`id` = NEW.`draft_id`) AND (`e`.`status` = 'running')) AND (`e`.`lease_expires_at` > UTC_TIMESTAMP(6))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'terminal draft content and citations cannot be extended';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `draft_local_groundings_immutable_delete` BEFORE DELETE ON `content_draft_local_groundings` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `draft_local_groundings_immutable_update` BEFORE UPDATE ON `content_draft_local_groundings` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `editorial_opportunity_evaluation_guard_insert` BEFORE INSERT ON `content_opportunity_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `request` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`editorial_request_id` IS NOT NULL) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `request` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_article_editorial_requests`.`id`, 'parent_evaluation_id', `content_article_editorial_requests`.`parent_evaluation_id`, 'finalization_id', `content_article_editorial_requests`.`finalization_id`, 'destination_id', `content_article_editorial_requests`.`destination_id`, 'requested_content_type', `content_article_editorial_requests`.`requested_content_type`, 'requested_action', `content_article_editorial_requests`.`requested_action`, 'reason_code', `content_article_editorial_requests`.`reason_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_article_editorial_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `request` FROM `content_article_editorial_requests` AS `content_article_editorial_requests` WHERE (`content_article_editorial_requests`.`id` = NEW.`editorial_request_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((NEW.`finalization_id` <> CAST(app_json_scalar_text(app_json_get(`request`, 'finalization_id')) AS SIGNED)) OR (NEW.`destination_id` <> CAST(app_json_scalar_text(app_json_get(`request`, 'destination_id')) AS SIGNED))) OR (NEW.`created_at` < app_timestamp(app_json_scalar_text(app_json_get(`request`, 'created_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial evaluation must match exact intent';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `editorial_opportunity_scope_guard_insert` BEFORE INSERT ON `content_opportunities` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (EXISTS (SELECT 1 AS `value` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE ((`content_opportunity_evaluations`.`id` = NEW.`evaluation_id`) AND (`content_opportunity_evaluations`.`editorial_request_id` IS NOT NULL))) AND (((((NEW.`content_type` <> 'article') OR (NEW.`action` <> 'create')) OR (NEW.`target_existing_content_id` IS NOT NULL)) OR EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`evaluation_id` = NEW.`evaluation_id`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial intent permits at most one article create';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `editorial_revision_context_guard_insert` BEFORE INSERT ON `content_generation_contexts` FOR EACH ROW
guard_body: BEGIN
DECLARE `revision_id` BIGINT;
DECLARE `plan_revision_id` BIGINT;
DECLARE `parent_property_id` BIGINT;
DECLARE `parent_locale` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `revision_id` = NULL;
END;
SET `_found` = TRUE;
SELECT `content_generation_requests`.`editorial_revision_id` AS `editorial_revision_id` INTO `revision_id` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = NEW.`request_id`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plan_revision_id` = NULL;
END;
SET `_found` = TRUE;
SELECT `e`.`editorial_revision_id` AS `editorial_revision_id` INTO `plan_revision_id` FROM `seo_content_plans` AS `p` JOIN `seo_content_plan_evaluations` AS `e` ON (`e`.`id` = `p`.`evaluation_id`) WHERE (`p`.`id` = NEW.`seo_plan_id`) LIMIT 1;
END;
IF NOT (`revision_id` <=> `plan_revision_id`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation must bind its exact revision SEO plan';
END IF;
IF (`revision_id` IS NOT NULL) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `parent_property_id` = NULL;
SET `parent_locale` = NULL;
END;
SET `_found` = TRUE;
SELECT `c`.`property_snapshot_id` AS `property_snapshot_id`, `d`.`locale` AS `locale` INTO `parent_property_id`, `parent_locale` FROM `content_editorial_revisions` AS `r` JOIN `content_drafts` AS `d` ON (`d`.`id` = `r`.`parent_draft_id`) JOIN `content_generation_contexts` AS `c` ON (`c`.`request_id` = `d`.`request_id`) WHERE (`r`.`id` = `revision_id`) LIMIT 1;
END;
IF (NOT (NEW.`property_snapshot_id` <=> `parent_property_id`) OR NOT ((SELECT `seo_content_plans`.`locale` AS `locale` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = NEW.`seo_plan_id`)) <=> `parent_locale`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'revision must preserve exact property context and locale';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `editorial_writing_policy_guard_insert` BEFORE INSERT ON `content_generation_policies` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT (NEW.`version` <=> app_json_scalar_text(app_json_get(NEW.`policy`, 'version'))) OR (NOT `editorial_writing_policy_valid`(NEW.`policy`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial writing requires its exact versioned prompt and existing grounding policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `evidence_recovery_apply_insert` AFTER INSERT ON `destination_evidence_recoveries` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

UPDATE `destination_research_discoveries` SET `verification_pending` = FALSE WHERE (`id` = NEW.`discovery_id`);
UPDATE `destination_research_states` SET `status` = 'deferred', `retry_at` = NEW.`created_at`, `fallback_execution_id` = NULL, `fallback_status` = 'not_evaluated', `updated_at` = NEW.`created_at` WHERE (`destination_id` = NEW.`destination_id`);
LEAVE guard_body;
END$$

CREATE TRIGGER `evidence_recovery_guard_insert` BEFORE INSERT ON `destination_evidence_recoveries` FOR EACH ROW
guard_body: BEGIN
DECLARE `s` JSON;
DECLARE `d` JSON;
DECLARE `v` JSON;
DECLARE `r` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `s` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_states`.`id`, 'destination_id', `destination_research_states`.`destination_id`, 'status', `destination_research_states`.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', `destination_research_states`.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', `destination_research_states`.`fallback_status`, 'failure_count', `destination_research_states`.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', `destination_research_states`.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', `destination_research_states`.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', `destination_research_states`.`assessment_verification_id`, 'fallback_execution_id', `destination_research_states`.`fallback_execution_id`) INTO `s` FROM `destination_research_states` AS `destination_research_states` WHERE (`destination_research_states`.`destination_id` = NEW.`destination_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `d` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_discoveries`.`id`, 'research_run_id', `destination_research_discoveries`.`research_run_id`, 'destination_id', `destination_research_discoveries`.`destination_id`, 'provider', `destination_research_discoveries`.`provider`, 'phase', `destination_research_discoveries`.`phase`, 'discovered_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_discoveries`.`discovered_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'candidate_count', `destination_research_discoveries`.`candidate_count`, 'candidates', CAST(`destination_research_discoveries`.`candidates` AS JSON), 'provider_metadata', CAST(`destination_research_discoveries`.`provider_metadata` AS JSON), 'verification_pending', CAST(IF(`destination_research_discoveries`.`verification_pending` IS NULL, 'null', IF(`destination_research_discoveries`.`verification_pending`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_discoveries`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_execution_id', `destination_research_discoveries`.`fallback_execution_id`, 'fallback_ownership_token', `destination_research_discoveries`.`fallback_ownership_token`) INTO `d` FROM `destination_research_discoveries` AS `destination_research_discoveries` WHERE (`destination_research_discoveries`.`id` = NEW.`discovery_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `v` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_verifications`.`id`, 'discovery_id', `destination_evidence_verifications`.`discovery_id`, 'destination_id', `destination_evidence_verifications`.`destination_id`, 'research_run_id', `destination_evidence_verifications`.`research_run_id`, 'geography_context', CAST(`destination_evidence_verifications`.`geography_context` AS JSON), 'status', `destination_evidence_verifications`.`status`, 'ownership_token', `destination_evidence_verifications`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_verifications`.`failure_count`, 'claim_count', `destination_evidence_verifications`.`claim_count`, 'error_code', `destination_evidence_verifications`.`error_code`, 'verified_source_count', `destination_evidence_verifications`.`verified_source_count`, 'rejected_source_count', `destination_evidence_verifications`.`rejected_source_count`, 'verified_claim_count', `destination_evidence_verifications`.`verified_claim_count`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `v` FROM `destination_evidence_verifications` AS `destination_evidence_verifications` WHERE (`destination_evidence_verifications`.`id` = NEW.`verification_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_runs`.`id`, 'destination_id', `destination_research_runs`.`destination_id`, 'run_token', `destination_research_runs`.`run_token`, 'status', `destination_research_runs`.`status`, 'research_mode', `destination_research_runs`.`research_mode`, 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'primary_usable_evidence_count', `destination_research_runs`.`primary_usable_evidence_count`, 'primary_provider', `destination_research_runs`.`primary_provider`, 'fallback_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`fallback_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`fallback_window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`fallback_window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_provider', `destination_research_runs`.`fallback_provider`, 'usable_evidence_count', `destination_research_runs`.`usable_evidence_count`, 'meaningful_change_detected', CAST(IF(`destination_research_runs`.`meaningful_change_detected` IS NULL, 'null', IF(`destination_research_runs`.`meaningful_change_detected`, 'true', 'false')) AS JSON), 'evidence_references', CAST(`destination_research_runs`.`evidence_references` AS JSON), 'failure_code', `destination_research_runs`.`failure_code`, 'failure_message', `destination_research_runs`.`failure_message`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'research_scope', `destination_research_runs`.`research_scope`, 'superseded_by_discovery_id', `destination_research_runs`.`superseded_by_discovery_id`, 'superseded_from_status', `destination_research_runs`.`superseded_from_status`, 'superseded_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`superseded_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'evidence_recovery_id', `destination_research_runs`.`evidence_recovery_id`) INTO `r` FROM `destination_research_runs` AS `destination_research_runs` WHERE (`destination_research_runs`.`id` = NEW.`research_run_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((((((((((((((((app_json_scalar_text(app_json_get(`v`, 'status')) <> 'exhausted') OR (NOT `evidence_failure_recoverable`(app_json_scalar_text(app_json_get(`v`, 'error_code'))))) OR NOT (NEW.`reason_code` <=> app_json_scalar_text(app_json_get(`v`, 'error_code')))) OR (CAST(app_json_scalar_text(app_json_get(`v`, 'discovery_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`v`, 'destination_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`s`, 'destination_id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`v`, 'research_run_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`d`, 'destination_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`s`, 'destination_id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`d`, 'research_run_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) OR (NOT app_json_boolean(app_json_get(`d`, 'verification_pending')))) OR (app_json_scalar_text(app_json_get(`s`, 'status')) <> 'awaiting_verification')) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`s`, 'started_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`r`, 'started_at'))))) OR NOT (CAST(app_json_scalar_text(app_json_get(`s`, 'fallback_execution_id')) AS SIGNED) <=> CAST(app_json_scalar_text(app_json_get(`d`, 'fallback_execution_id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`s`, 'assessment_verification_id')) AS SIGNED) IS NOT NULL)) OR (app_json_scalar_text(app_json_get(`s`, 'run_token')) IS NOT NULL)) OR (app_timestamp(app_json_scalar_text(app_json_get(`s`, 'lease_expires_at'))) IS NOT NULL)) OR (app_json_scalar_text(app_json_get(`r`, 'status')) <> 'awaiting_verification')) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destinations` AS `destinations` WHERE (((`destinations`.`id` = CAST(app_json_scalar_text(app_json_get(`s`, 'destination_id')) AS SIGNED)) AND (`destinations`.`status` = 'active')) AND (`destinations`.`country_code` = 'MX'))))) OR EXISTS (SELECT 1 AS `value` FROM `destination_research_runs` AS `destination_research_runs` WHERE ((`destination_research_runs`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`s`, 'destination_id')) AS SIGNED)) AND (`destination_research_runs`.`id` > CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))))) OR EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `destination_research_discoveries` WHERE (((`destination_research_discoveries`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`s`, 'destination_id')) AS SIGNED)) AND `destination_research_discoveries`.`verification_pending`) AND (`destination_research_discoveries`.`id` <> CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED))))) OR EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `destination_evidence_verification_attempts` WHERE ((`destination_evidence_verification_attempts`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`v`, 'id')) AS SIGNED)) AND (`destination_evidence_verification_attempts`.`status` = 'running')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'recovery requires the current exhausted transient evidence verification';
END IF;
SET `NEW`.`state_before` = JSON_OBJECT('id', CAST(app_json_scalar_text(app_json_get(`s`, 'id')) AS SIGNED), 'destination_id', CAST(app_json_scalar_text(app_json_get(`s`, 'destination_id')) AS SIGNED), 'status', app_json_scalar_text(app_json_get(`s`, 'status')), 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'initial_researched_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'last_researched_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'next_research_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'last_meaningful_change_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'started_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', app_json_scalar_text(app_json_get(`s`, 'run_token')), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'lease_expires_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'window_started_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'window_ended_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', app_json_scalar_text(app_json_get(`s`, 'fallback_status')), 'failure_count', CAST(app_json_scalar_text(app_json_get(`s`, 'failure_count')) AS SIGNED), 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'failed_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'retry_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', app_json_scalar_text(app_json_get(`s`, 'failure_code')), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'created_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'updated_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', CAST(app_json_scalar_text(app_json_get(`s`, 'consecutive_unsuccessful_cycles')) AS SIGNED), 'assessment_verification_id', CAST(app_json_scalar_text(app_json_get(`s`, 'assessment_verification_id')) AS SIGNED), 'fallback_execution_id', CAST(app_json_scalar_text(app_json_get(`s`, 'fallback_execution_id')) AS SIGNED));
IF ((NEW.`created_at` < app_timestamp(app_json_scalar_text(app_json_get(`v`, 'updated_at')))) OR (NEW.`created_at` < app_timestamp(app_json_scalar_text(app_json_get(`r`, 'started_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'recovery cannot precede exhausted evidence';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `evidence_recovery_immutable_delete` BEFORE DELETE ON `destination_evidence_recoveries` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `evidence_recovery_immutable_update` BEFORE UPDATE ON `destination_evidence_recoveries` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `generation_editorial_revision_binding_insert` BEFORE INSERT ON `content_generation_requests` FOR EACH ROW
guard_body: BEGIN
DECLARE `parent` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`editorial_revision_id` IS NOT NULL) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `parent` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `d`.`id`, 'request_id', `d`.`request_id`, 'evaluation_id', `d`.`evaluation_id`, 'attempt_id', `d`.`attempt_id`, 'destination_id', `d`.`destination_id`, 'property_snapshot_id', `d`.`property_snapshot_id`, 'opportunity_id', `d`.`opportunity_id`, 'target_content_id', `d`.`target_content_id`, 'locale', `d`.`locale`, 'action', `d`.`action`, 'content_type', `d`.`content_type`, 'generation_mode', `d`.`generation_mode`, 'title', `d`.`title`, 'excerpt', `d`.`excerpt`, 'body_markdown', `d`.`body_markdown`, 'body_hash', `d`.`body_hash`, 'word_count', `d`.`word_count`, 'max_prior_similarity', `d`.`max_prior_similarity`, 'provider', `d`.`provider`, 'model_name', `d`.`model_name`, 'review_status', `d`.`review_status`, 'publication_status', `d`.`publication_status`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`d`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `parent` FROM `content_editorial_revisions` AS `r` JOIN `content_drafts` AS `d` ON (`d`.`id` = `r`.`parent_draft_id`) WHERE (`r`.`id` = NEW.`editorial_revision_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((NEW.`destination_id` <> CAST(app_json_scalar_text(app_json_get(`parent`, 'destination_id')) AS SIGNED)) OR NOT (NEW.`opportunity_id` <=> CAST(app_json_scalar_text(app_json_get(`parent`, 'opportunity_id')) AS SIGNED))) OR (NEW.`created_at` < (SELECT `content_editorial_revisions`.`created_at` AS `created_at` FROM `content_editorial_revisions` AS `content_editorial_revisions` WHERE (`content_editorial_revisions`.`id` = NEW.`editorial_revision_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'revision cannot change the parent opportunity or destination';
END IF;
IF (((((NEW.`request_kind` <> 'opportunity') OR (NEW.`locale` <> app_json_scalar_text(app_json_get(`parent`, 'locale')))) OR (NEW.`action` <> app_json_scalar_text(app_json_get(`parent`, 'action')))) OR (NEW.`content_type` <> app_json_scalar_text(app_json_get(`parent`, 'content_type')))) OR NOT (NEW.`target_content_id` <=> CAST(app_json_scalar_text(app_json_get(`parent`, 'target_content_id')) AS SIGNED))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'revision cannot change draft intent or locale';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `inventory_item_immutable_delete` BEFORE DELETE ON `content_inventory_items` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `inventory_item_immutable_update` BEFORE UPDATE ON `content_inventory_items` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `inventory_item_insert_insert` BEFORE INSERT ON `content_inventory_items` FOR EACH ROW
guard_body: BEGIN
DECLARE `s` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `s` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_inventory_snapshots`.`id`, 'scope_id', `content_inventory_snapshots`.`scope_id`, 'source_version', `content_inventory_snapshots`.`source_version`, 'status', `content_inventory_snapshots`.`status`, 'synchronized_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_inventory_snapshots`.`synchronized_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'valid_until', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_inventory_snapshots`.`valid_until`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'item_count', `content_inventory_snapshots`.`item_count`, 'fingerprint', `content_inventory_snapshots`.`fingerprint`) INTO `s` FROM `content_inventory_snapshots` AS `content_inventory_snapshots` WHERE (`content_inventory_snapshots`.`id` = NEW.`snapshot_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((app_json_scalar_text(app_json_get(`s`, 'status')) <> 'building') OR (NEW.`source_updated_at` > app_timestamp(app_json_scalar_text(app_json_get(`s`, 'synchronized_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'inventory snapshot is sealed or item time invalid';
END IF;
SET `NEW`.`metadata_fingerprint` = `content_inventory_item_fingerprint`(NEW.`external_content_id`, NEW.`content_type`, NEW.`canonical_url`, NEW.`title`, NEW.`locale`, NEW.`publication_status`, NEW.`source_updated_at`);
LEAVE guard_body;
END$$

CREATE TRIGGER `inventory_scope_delete_delete` BEFORE DELETE ON `content_inventory_scopes` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `inventory_scope_write_insert` BEFORE INSERT ON `content_inventory_scopes` FOR EACH ROW
guard_body: BEGIN
DECLARE `s` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
IF (NEW.`current_snapshot_id` IS NOT NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new inventory scope must be unknown';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `inventory_scope_write_update` BEFORE UPDATE ON `content_inventory_scopes` FOR EACH ROW
guard_body: BEGIN
DECLARE `s` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
IF ((NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'destination_id', NEW.`destination_id`, 'source_system', NEW.`source_system`, 'locale', NEW.`locale`, 'current_snapshot_id', NEW.`current_snapshot_id`), JSON_ARRAY('current_snapshot_id'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'destination_id', OLD.`destination_id`, 'source_system', OLD.`source_system`, 'locale', OLD.`locale`, 'current_snapshot_id', OLD.`current_snapshot_id`), JSON_ARRAY('current_snapshot_id')))) OR (NEW.`current_snapshot_id` IS NULL)) OR (NEW.`current_snapshot_id` <= COALESCE(OLD.`current_snapshot_id`, 0))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'inventory scope identity or version regression';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `s` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_inventory_snapshots`.`id`, 'scope_id', `content_inventory_snapshots`.`scope_id`, 'source_version', `content_inventory_snapshots`.`source_version`, 'status', `content_inventory_snapshots`.`status`, 'synchronized_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_inventory_snapshots`.`synchronized_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'valid_until', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_inventory_snapshots`.`valid_until`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'item_count', `content_inventory_snapshots`.`item_count`, 'fingerprint', `content_inventory_snapshots`.`fingerprint`) INTO `s` FROM `content_inventory_snapshots` AS `content_inventory_snapshots` WHERE ((`content_inventory_snapshots`.`id` = NEW.`current_snapshot_id`) AND (`content_inventory_snapshots`.`scope_id` = NEW.`id`));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((app_json_scalar_text(app_json_get(`s`, 'status')) <> 'complete') OR EXISTS (SELECT 1 AS `value` FROM `content_inventory_snapshots` AS `p` WHERE ((`p`.`id` = OLD.`current_snapshot_id`) AND (`p`.`synchronized_at` >= app_timestamp(app_json_scalar_text(app_json_get(`s`, 'synchronized_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'inventory pointer requires newer complete snapshot';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `inventory_snapshot_delete_delete` BEFORE DELETE ON `content_inventory_snapshots` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `inventory_snapshot_write_insert` BEFORE INSERT ON `content_inventory_snapshots` FOR EACH ROW
guard_body: BEGIN
DECLARE `n` INT;
DECLARE `h` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((NEW.`status` <> 'building') OR (NEW.`item_count` IS NOT NULL)) OR (NEW.`fingerprint` IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'snapshot must be built atomically';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `content_inventory_scopes` AS `content_inventory_scopes` WHERE (`content_inventory_scopes`.`id` = NEW.`scope_id`) LIMIT 1 FOR UPDATE;
END;
LEAVE guard_body;
END$$

CREATE TRIGGER `inventory_snapshot_write_update` BEFORE UPDATE ON `content_inventory_snapshots` FOR EACH ROW
guard_body: BEGIN
DECLARE `n` INT;
DECLARE `h` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((OLD.`status` <> 'building') OR (NEW.`status` <> 'complete')) OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'scope_id', NEW.`scope_id`, 'source_version', NEW.`source_version`, 'status', NEW.`status`, 'synchronized_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`synchronized_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'valid_until', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`valid_until`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'item_count', NEW.`item_count`, 'fingerprint', NEW.`fingerprint`), JSON_ARRAY('status', 'item_count', 'fingerprint'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'scope_id', OLD.`scope_id`, 'source_version', OLD.`source_version`, 'status', OLD.`status`, 'synchronized_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`synchronized_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'valid_until', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`valid_until`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'item_count', OLD.`item_count`, 'fingerprint', OLD.`fingerprint`), JSON_ARRAY('status', 'item_count', 'fingerprint'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable inventory snapshot';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `h` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, SHA2(app_json_text(COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_ARRAY(`content_inventory_items`.`external_content_id`, `content_inventory_items`.`metadata_fingerprint`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`content_inventory_items`.`external_content_id` IS NULL) ASC, `content_inventory_items`.`external_content_id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_ARRAY(`content_inventory_items`.`external_content_id`, `content_inventory_items`.`metadata_fingerprint`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY())), 256) AS `value` INTO `n`, `h` FROM `content_inventory_items` AS `content_inventory_items` WHERE (`content_inventory_items`.`snapshot_id` = NEW.`id`) LIMIT 1;
END;
SET `NEW`.`item_count` = `n`;
SET `NEW`.`fingerprint` = `h`;
LEAVE guard_body;
END$$

CREATE TRIGGER `local_checks_immutable_delete` BEFORE DELETE ON `destination_local_evidence_checks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `local_checks_immutable_update` BEFORE UPDATE ON `destination_local_evidence_checks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `local_evidence_immutable_delete` BEFORE DELETE ON `destination_local_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `local_evidence_immutable_update` BEFORE UPDATE ON `destination_local_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `local_guide_input_guard_insert` BEFORE INSERT ON `content_generation_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `expected` JSON;
DECLARE `snapshot_id` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF app_json_has_keys(app_json_get(NEW.`payload`, 'policy'), JSON_ARRAY('local_guide'), TRUE) THEN
IF ((((COALESCE(app_json_scalar_text(app_json_get(app_json_get(NEW.`payload`, 'policy'), 'version')), '') NOT IN ('content-generation-v3-local-guide', 'content-generation-v4-editorial-experience', 'content-generation-v4.1-editorial-experience', 'content-generation-v4.2-editorial-composition', 'content-generation-v4.3-editorial-composition', 'content-generation-v4.4-editorial-composition', 'content-generation-v4.5-natural-editorial', 'content-generation-v4.6-developed-editorial')) OR (NOT `editorial_writing_policy_valid`(app_json_get(NEW.`payload`, 'policy')))) OR NOT (app_json_scalar_text(app_json_get(app_json_get(app_json_get(NEW.`payload`, 'policy'), 'local_guide'), 'version')) <=> 'verified-local-evidence-v1')) OR NOT (app_json_scalar_text(app_json_get(app_json_get(app_json_get(NEW.`payload`, 'policy'), 'semantic_grounding'), 'version')) <=> 'closed-world-local-guide-v1')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'local guide requires its exact immutable generation and semantic policy';
END IF;
SET `snapshot_id` = (CASE WHEN (app_json_scalar_text(app_json_get(NEW.`payload`, 'request_kind')) = 'property') THEN NEW.`property_snapshot_id` ELSE NULL END);
IF (app_json_scalar_text(app_json_get(NEW.`payload`, 'request_kind')) = 'property_topic') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('version', 'verified-local-evidence-v1', 'items', CAST(`t`.`local_items` AS JSON), 'status', 'completed') AS `value` INTO `expected` FROM `content_article_topics` AS `t` WHERE (`t`.`request_id` = NEW.`request_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
ELSE
SET `expected` = `local_guide_input`(`snapshot_id`, NEW.`frozen_at`);
END IF;
IF NOT (app_json_get(NEW.`payload`, 'local_guide') <=> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'local guide must match fresh finalized evidence and exact property distance';
END IF;
ELSEIF app_json_has_keys(NEW.`payload`, JSON_ARRAY('local_guide'), TRUE) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'local evidence requires a versioned guide policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `local_guide_upgrade_guard_insert` BEFORE INSERT ON `content_local_guide_upgrades` FOR EACH ROW
guard_body: BEGIN
DECLARE `p` JSON;
DECLARE `d` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `property_snapshots`.`id`, 'public_id', `property_snapshots`.`public_id`, 'destination_id', `property_snapshots`.`destination_id`, 'source_system', `property_snapshots`.`source_system`, 'source_property_id', `property_snapshots`.`source_property_id`, 'source_property_slug', `property_snapshots`.`source_property_slug`, 'source_property_url', `property_snapshots`.`source_property_url`, 'title', `property_snapshots`.`title`, 'description', `property_snapshots`.`description`, 'property_type', `property_snapshots`.`property_type`, 'listing_type', `property_snapshots`.`listing_type`, 'property_status', `property_snapshots`.`property_status`, 'address', `property_snapshots`.`address`, 'city', `property_snapshots`.`city`, 'region', `property_snapshots`.`region`, 'country', `property_snapshots`.`country`, 'country_code', `property_snapshots`.`country_code`, 'bedrooms', `property_snapshots`.`bedrooms`, 'bathrooms', `property_snapshots`.`bathrooms`, 'guest_capacity', `property_snapshots`.`guest_capacity`, 'currency', `property_snapshots`.`currency`, 'nightly_price', `property_snapshots`.`nightly_price`, 'latitude', `property_snapshots`.`latitude`, 'longitude', `property_snapshots`.`longitude`, 'amenities', CAST(`property_snapshots`.`amenities` AS JSON), 'features', CAST(`property_snapshots`.`features` AS JSON), 'images', CAST(`property_snapshots`.`images` AS JSON), 'raw_source_payload', CAST(`property_snapshots`.`raw_source_payload` AS JSON), 'snapshot_hash', `property_snapshots`.`snapshot_hash`, 'is_current', CAST(IF(`property_snapshots`.`is_current` IS NULL, 'null', IF(`property_snapshots`.`is_current`, 'true', 'false')) AS JSON), 'source_updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`source_updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'snapshot_captured_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`snapshot_captured_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'updated_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'location', app_geography_text(`property_snapshots`.`location`)) INTO `p` FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = NEW.`property_snapshot_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `d` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_drafts`.`id`, 'request_id', `content_drafts`.`request_id`, 'evaluation_id', `content_drafts`.`evaluation_id`, 'attempt_id', `content_drafts`.`attempt_id`, 'destination_id', `content_drafts`.`destination_id`, 'property_snapshot_id', `content_drafts`.`property_snapshot_id`, 'opportunity_id', `content_drafts`.`opportunity_id`, 'target_content_id', `content_drafts`.`target_content_id`, 'locale', `content_drafts`.`locale`, 'action', `content_drafts`.`action`, 'content_type', `content_drafts`.`content_type`, 'generation_mode', `content_drafts`.`generation_mode`, 'title', `content_drafts`.`title`, 'excerpt', `content_drafts`.`excerpt`, 'body_markdown', `content_drafts`.`body_markdown`, 'body_hash', `content_drafts`.`body_hash`, 'word_count', `content_drafts`.`word_count`, 'max_prior_similarity', `content_drafts`.`max_prior_similarity`, 'provider', `content_drafts`.`provider`, 'model_name', `content_drafts`.`model_name`, 'review_status', `content_drafts`.`review_status`, 'publication_status', `content_drafts`.`publication_status`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_drafts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `d` FROM `content_drafts` AS `content_drafts` WHERE (`content_drafts`.`id` = NEW.`parent_draft_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((((NOT app_json_boolean(app_json_get(`p`, 'is_current'))) OR (app_json_scalar_text(app_json_get(`p`, 'property_status')) <> 'listed')) OR (NEW.`destination_id` <> CAST(app_json_scalar_text(app_json_get(`p`, 'destination_id')) AS SIGNED))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destinations` AS `destinations` WHERE ((`destinations`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'destination_id')) AS SIGNED)) AND (`destinations`.`status` = 'active'))))) OR (app_json_scalar_text(app_json_get(`d`, 'publication_status')) <> 'not_published')) OR NOT (`automation_property_facts_hash`(CAST(app_json_scalar_text(app_json_get(`d`, 'property_snapshot_id')) AS SIGNED)) <=> `automation_property_facts_hash`(CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED)))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_policy_state` AS `s` JOIN `content_generation_policies` AS `pol` ON (`pol`.`id` = `s`.`policy_id`) WHERE ((`s`.`policy_id` = NEW.`policy_id`) AND (`pol`.`version` IN ('content-generation-v3-local-guide', 'content-generation-v4-editorial-experience', 'content-generation-v4.1-editorial-experience', 'content-generation-v4.2-editorial-composition', 'content-generation-v4.3-editorial-composition', 'content-generation-v4.4-editorial-composition', 'content-generation-v4.5-natural-editorial', 'content-generation-v4.6-developed-editorial')))))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_requests` AS `r` JOIN `content_property_draft_contexts` AS `c` ON (`c`.`request_id` = `r`.`id`) WHERE (((`r`.`id` = CAST(app_json_scalar_text(app_json_get(`d`, 'request_id')) AS SIGNED)) AND (`r`.`property_source_system` = app_json_scalar_text(app_json_get(`p`, 'source_system')))) AND (`r`.`property_source_id` = app_json_scalar_text(app_json_get(`p`, 'source_property_id'))))))) OR NOT (CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED) <=> (SELECT MAX(`cd`.`id`) AS `value` FROM `content_drafts` AS `cd` JOIN `content_generation_requests` AS `r` ON (`r`.`id` = `cd`.`request_id`) WHERE ((`r`.`property_source_system` = app_json_scalar_text(app_json_get(`p`, 'source_system'))) AND (`r`.`property_source_id` = app_json_scalar_text(app_json_get(`p`, 'source_property_id'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'local guide upgrade requires latest unpublished current property and active V3 policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `local_guide_upgrade_result_guard_insert` BEFORE INSERT ON `content_local_guide_upgrade_results` FOR EACH ROW
guard_body: BEGIN
DECLARE `u` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `u` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_local_guide_upgrades`.`id`, 'property_snapshot_id', `content_local_guide_upgrades`.`property_snapshot_id`, 'destination_id', `content_local_guide_upgrades`.`destination_id`, 'parent_draft_id', `content_local_guide_upgrades`.`parent_draft_id`, 'policy_id', `content_local_guide_upgrades`.`policy_id`, 'idempotency_key', `content_local_guide_upgrades`.`idempotency_key`, 'requested_by', `content_local_guide_upgrades`.`requested_by`, 'requested_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_local_guide_upgrades`.`requested_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_after', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_local_guide_upgrades`.`fallback_after`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `u` FROM `content_local_guide_upgrades` AS `content_local_guide_upgrades` WHERE (`content_local_guide_upgrades`.`id` = NEW.`upgrade_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (NEW.`completed_at` < app_timestamp(app_json_scalar_text(app_json_get(`u`, 'requested_at')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid upgrade completion time';
END IF;
IF ((NEW.`status` = 'requested') AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_requests` AS `r` JOIN `content_draft_review_events` AS `e` ON (`e`.`id` = `r`.`property_review_event_id`) JOIN `content_property_draft_contexts` AS `c` ON (`c`.`request_id` = `r`.`id`) WHERE (((((`r`.`id` = NEW.`request_id`) AND (`r`.`property_snapshot_id` = CAST(app_json_scalar_text(app_json_get(`u`, 'property_snapshot_id')) AS SIGNED))) AND (`e`.`idempotency_key` = app_json_scalar_text(app_json_get(`u`, 'idempotency_key')))) AND (`e`.`action` = 'regenerate')) AND (`c`.`parent_draft_id` = `e`.`draft_id`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'upgrade must bind its exact authorized regeneration request';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `local_guide_upgrade_results_immutable_delete` BEFORE DELETE ON `content_local_guide_upgrade_results` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `local_guide_upgrade_results_immutable_update` BEFORE UPDATE ON `content_local_guide_upgrade_results` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `local_guide_upgrades_immutable_delete` BEFORE DELETE ON `content_local_guide_upgrades` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `local_guide_upgrades_immutable_update` BEFORE UPDATE ON `content_local_guide_upgrades` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `local_research_demand_guard_insert` BEFORE INSERT ON `content_local_research_demands` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `property_snapshots` AS `property_snapshots` WHERE ((((`property_snapshots`.`id` = NEW.`property_snapshot_id`) AND (`property_snapshots`.`destination_id` = NEW.`destination_id`)) AND `property_snapshots`.`is_current`) AND (`property_snapshots`.`property_status` = 'listed')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'local research demand requires current listed property';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `local_research_demand_immutable_delete` BEFORE DELETE ON `content_local_research_demands` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `local_research_demand_immutable_update` BEFORE UPDATE ON `content_local_research_demands` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `local_source_check_guard_insert` BEFORE INSERT ON `destination_local_evidence_checks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_source_evidence` AS `s` JOIN `destination_evidence_verifications` AS `v` ON (`v`.`id` = `s`.`verification_id`) JOIN `destination_evidence_verification_attempts` AS `a` ON (`a`.`id` = `s`.`attempt_id`) WHERE (((((`s`.`id` = NEW.`source_evidence_id`) AND (`v`.`status` = 'running')) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = `v`.`ownership_token`)) AND (`v`.`lease_expires_at` > UTC_TIMESTAMP(6))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'local source check requires the owned verification checkpoint';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `local_source_item_guard_insert` BEFORE INSERT ON `destination_local_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `s` JSON;
DECLARE `v` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`timely_check_id` IS NOT NULL) THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_timely_checks` AS `c` JOIN `destination_timely_tasks` AS `t` ON (`t`.`id` = `c`.`task_id`) CROSS JOIN LATERAL (SELECT app_json_get(`c`.`items`, NEW.`timely_item_index`) AS `item`) AS `x` WHERE ((((((((((((((((((((((`c`.`id` = NEW.`timely_check_id`) AND (`c`.`status` = 'verified')) AND (`c`.`destination_id` = NEW.`destination_id`)) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = `c`.`ownership_token`)) AND (`t`.`lease_expires_at` > UTC_TIMESTAMP(6))) AND (NEW.`source_url` = `c`.`source_url`)) AND (NEW.`source_authority` = `c`.`source_authority`)) AND (NEW.`checked_at` = `c`.`fetched_at`)) AND (NEW.`name` = app_json_scalar_text(app_json_get(`x`.`item`, 'name')))) AND (NEW.`identity_key` = CONCAT('timely:', (app_json_scalar_text(app_json_get(`x`.`item`, 'identity')))))) AND (NEW.`description` = app_json_scalar_text(app_json_get(`x`.`item`, 'description')))) AND (NEW.`address` <=> app_json_scalar_text(app_json_get(`x`.`item`, 'venue')))) AND (NEW.`category` = (CASE WHEN (app_json_scalar_text(app_json_get(`x`.`item`, 'kind')) = 'event') THEN 'activity' ELSE 'destination' END))) AND (NEW.`geography_excerpt` = app_json_scalar_text(app_json_get(`x`.`item`, 'geography_excerpt')))) AND (NEW.`excerpts` = app_json_get(`x`.`item`, 'excerpts'))) AND (NEW.`operating_status` = (CASE WHEN (app_json_scalar_text(app_json_get(`x`.`item`, 'kind')) = 'event') THEN 'listed' ELSE 'not_applicable' END))) AND (NEW.`latitude` IS NULL)) AND (NEW.`longitude` IS NULL)) AND (NEW.`rating` IS NULL)) AND (NEW.`rating_count` IS NULL)) AND (NEW.`opening_hours` IS NULL)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'timely local evidence must exactly match independently verified source facts';
END IF;
SET `NEW`.`evidence_hash` = SHA2(app_json_text((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'source_evidence_id', NEW.`source_evidence_id`, 'destination_id', NEW.`destination_id`, 'name', NEW.`name`, 'identity_key', NEW.`identity_key`, 'category', NEW.`category`, 'description', NEW.`description`, 'address', NEW.`address`, 'operating_status', NEW.`operating_status`, 'opening_hours', NEW.`opening_hours`, 'latitude', NEW.`latitude`, 'longitude', NEW.`longitude`, 'rating', NEW.`rating`, 'rating_count', NEW.`rating_count`, 'source_url', NEW.`source_url`, 'source_authority', NEW.`source_authority`, 'checked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`checked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'geography_excerpt', NEW.`geography_excerpt`, 'excerpts', CAST(NEW.`excerpts` AS JSON), 'evidence_hash', NEW.`evidence_hash`, 'timely_check_id', NEW.`timely_check_id`, 'timely_item_index', NEW.`timely_item_index`), JSON_ARRAY('id', 'evidence_hash')))), 256);
LEAVE guard_body;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `s` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_source_evidence`.`id`, 'verification_id', `destination_source_evidence`.`verification_id`, 'discovery_id', `destination_source_evidence`.`discovery_id`, 'destination_id', `destination_source_evidence`.`destination_id`, 'research_run_id', `destination_source_evidence`.`research_run_id`, 'attempt_id', `destination_source_evidence`.`attempt_id`, 'ownership_token', `destination_source_evidence`.`ownership_token`, 'candidate_index', `destination_source_evidence`.`candidate_index`, 'canonical_url', `destination_source_evidence`.`canonical_url`, 'url_hash', `destination_source_evidence`.`url_hash`, 'content_fingerprint', `destination_source_evidence`.`content_fingerprint`, 'site_name', `destination_source_evidence`.`site_name`, 'source_title', `destination_source_evidence`.`source_title`, 'publisher', `destination_source_evidence`.`publisher`, 'representation', `destination_source_evidence`.`representation`, 'fetch_status', `destination_source_evidence`.`fetch_status`, 'fetched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_source_evidence`.`fetched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'verified_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_source_evidence`.`verified_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'published_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_source_evidence`.`published_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'source_updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_source_evidence`.`source_updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'publication_support', `destination_source_evidence`.`publication_support`, 'update_support', `destination_source_evidence`.`update_support`, 'geography_status', `destination_source_evidence`.`geography_status`, 'geography_support', `destination_source_evidence`.`geography_support`, 'window_status', `destination_source_evidence`.`window_status`, 'verification_status', `destination_source_evidence`.`verification_status`, 'rejection_reason', `destination_source_evidence`.`rejection_reason`, 'verifier_version', `destination_source_evidence`.`verifier_version`) INTO `s` FROM `destination_source_evidence` AS `destination_source_evidence` WHERE (`destination_source_evidence`.`id` = NEW.`source_evidence_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `v` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_verifications`.`id`, 'discovery_id', `destination_evidence_verifications`.`discovery_id`, 'destination_id', `destination_evidence_verifications`.`destination_id`, 'research_run_id', `destination_evidence_verifications`.`research_run_id`, 'geography_context', CAST(`destination_evidence_verifications`.`geography_context` AS JSON), 'status', `destination_evidence_verifications`.`status`, 'ownership_token', `destination_evidence_verifications`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_verifications`.`failure_count`, 'claim_count', `destination_evidence_verifications`.`claim_count`, 'error_code', `destination_evidence_verifications`.`error_code`, 'verified_source_count', `destination_evidence_verifications`.`verified_source_count`, 'rejected_source_count', `destination_evidence_verifications`.`rejected_source_count`, 'verified_claim_count', `destination_evidence_verifications`.`verified_claim_count`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `v` FROM `destination_evidence_verifications` AS `destination_evidence_verifications` WHERE (`destination_evidence_verifications`.`id` = CAST(app_json_scalar_text(app_json_get(`s`, 'verification_id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((((((((app_json_scalar_text(app_json_get(`v`, 'status')) <> 'running') OR (app_timestamp(app_json_scalar_text(app_json_get(`v`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) OR NOT (app_json_scalar_text(app_json_get(`s`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`v`, 'ownership_token')))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `destination_evidence_verification_attempts` WHERE ((`destination_evidence_verification_attempts`.`id` = CAST(app_json_scalar_text(app_json_get(`s`, 'attempt_id')) AS SIGNED)) AND (`destination_evidence_verification_attempts`.`status` = 'running'))))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_local_evidence_checks` AS `destination_local_evidence_checks` WHERE ((`destination_local_evidence_checks`.`source_evidence_id` = CAST(app_json_scalar_text(app_json_get(`s`, 'id')) AS SIGNED)) AND (`destination_local_evidence_checks`.`status` = 'completed'))))) OR (app_json_scalar_text(app_json_get(`s`, 'fetch_status')) <> 'fetched')) OR (app_json_scalar_text(app_json_get(`s`, 'content_fingerprint')) IS NULL)) OR (app_timestamp(app_json_scalar_text(app_json_get(`s`, 'fetched_at'))) IS NULL)) OR (NEW.`destination_id` <> CAST(app_json_scalar_text(app_json_get(`s`, 'destination_id')) AS SIGNED))) OR (NEW.`source_url` <> app_json_scalar_text(app_json_get(`s`, 'canonical_url')))) OR NOT (NEW.`checked_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`s`, 'fetched_at'))))) OR (NEW.`checked_at` > app_timestamp(app_json_scalar_text(app_json_get(`s`, 'verified_at'))))) OR (NEW.`checked_at` < (app_timestamp(app_json_scalar_text(app_json_get(`s`, 'verified_at'))) - INTERVAL 7 DAY))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'local item requires exact fetched source, destination, freshness and live ownership';
END IF;
SET `NEW`.`evidence_hash` = SHA2(app_json_text((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'source_evidence_id', NEW.`source_evidence_id`, 'destination_id', NEW.`destination_id`, 'name', NEW.`name`, 'identity_key', NEW.`identity_key`, 'category', NEW.`category`, 'description', NEW.`description`, 'address', NEW.`address`, 'operating_status', NEW.`operating_status`, 'opening_hours', NEW.`opening_hours`, 'latitude', NEW.`latitude`, 'longitude', NEW.`longitude`, 'rating', NEW.`rating`, 'rating_count', NEW.`rating_count`, 'source_url', NEW.`source_url`, 'source_authority', NEW.`source_authority`, 'checked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`checked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'geography_excerpt', NEW.`geography_excerpt`, 'excerpts', CAST(NEW.`excerpts` AS JSON), 'evidence_hash', NEW.`evidence_hash`, 'timely_check_id', NEW.`timely_check_id`, 'timely_item_index', NEW.`timely_item_index`), JSON_ARRAY('id', 'evidence_hash')))), 256);
LEAVE guard_body;
END$$

CREATE TRIGGER `opportunity_attempt_delete_delete` BEFORE DELETE ON `content_opportunity_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `opportunity_attempt_guard_insert` BEFORE INSERT ON `content_opportunity_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = NEW.`evaluation_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (app_json_scalar_text(app_json_get(`e`, 'ownership_token')) <> NEW.`ownership_token`)) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> NEW.`attempt_number`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))) <> NEW.`claimed_at`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <> NEW.`lease_expires_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'attempt requires exact owner';
END IF;
IF ((NEW.`status` <> 'running') OR (NEW.`executing_at` IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'attempt must start unexecuted';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `opportunity_attempt_guard_update` BEFORE UPDATE ON `content_opportunity_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (OLD.`status` <> 'running') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable terminal attempt';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = NEW.`evaluation_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (app_json_scalar_text(app_json_get(`e`, 'ownership_token')) <> NEW.`ownership_token`)) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> NEW.`attempt_number`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))) <> NEW.`claimed_at`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <> NEW.`lease_expires_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'attempt requires exact owner';
END IF;
IF ((OLD.`status` <> 'running') OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'evaluation_id', NEW.`evaluation_id`, 'ownership_token', NEW.`ownership_token`, 'attempt_number', NEW.`attempt_number`, 'status', NEW.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', NEW.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', NEW.`reason_code`), JSON_ARRAY('status', 'executing_at', 'input_token', 'completed_at', 'reason_code'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'evaluation_id', OLD.`evaluation_id`, 'ownership_token', OLD.`ownership_token`, 'attempt_number', OLD.`attempt_number`, 'status', OLD.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', OLD.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', OLD.`reason_code`), JSON_ARRAY('status', 'executing_at', 'input_token', 'completed_at', 'reason_code'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable terminal attempt';
END IF;
IF (NEW.`status` = 'running') THEN
IF ((((OLD.`executing_at` IS NOT NULL) OR (NEW.`executing_at` IS NULL)) OR (NEW.`executing_at` <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'one-shot attempt start';
END IF;
ELSE
IF ((((NOT (NEW.`executing_at` <=> OLD.`executing_at`) OR NOT (NEW.`input_token` <=> OLD.`input_token`)) OR (((NEW.`status` = 'expired') AND (((NEW.`completed_at` < app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at')))) OR (NEW.`reason_code` <> 'lease_expired')))))) OR (((NEW.`status` <> 'expired') AND (((app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6)) OR (NEW.`completed_at` >= app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((NEW.`status` = 'completed') AND (NEW.`executing_at` IS NULL)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid attempt terminal transition';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `opportunity_evaluation_delete_delete` BEFORE DELETE ON `content_opportunity_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `opportunity_evaluation_guard_insert` BEFORE INSERT ON `content_opportunity_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `f` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `f` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_finalizations`.`id`, 'destination_id', `destination_research_finalizations`.`destination_id`, 'research_run_id', `destination_research_finalizations`.`research_run_id`, 'assessment_id', `destination_research_finalizations`.`assessment_id`, 'verification_id', `destination_research_finalizations`.`verification_id`, 'fallback_execution_id', `destination_research_finalizations`.`fallback_execution_id`, 'status', `destination_research_finalizations`.`status`, 'usable_evidence_count', `destination_research_finalizations`.`usable_evidence_count`, 'meaningful_change_detected', CAST(IF(`destination_research_finalizations`.`meaningful_change_detected` IS NULL, 'null', IF(`destination_research_finalizations`.`meaningful_change_detected`, 'true', 'false')) AS JSON), 'evidence_references', CAST(`destination_research_finalizations`.`evidence_references` AS JSON), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_finalizations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_finalizations`.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_finalizations`.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_finalizations`.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `f` FROM `destination_research_finalizations` AS `destination_research_finalizations` WHERE (`destination_research_finalizations`.`id` = NEW.`finalization_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((CAST(app_json_scalar_text(app_json_get(`f`, 'assessment_id')) AS SIGNED) <> NEW.`assessment_id`) OR (CAST(app_json_scalar_text(app_json_get(`f`, 'destination_id')) AS SIGNED) <> NEW.`destination_id`)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessments` AS `a` WHERE ((`a`.`id` = CAST(app_json_scalar_text(app_json_get(`f`, 'assessment_id')) AS SIGNED)) AND (`a`.`status` = 'completed'))))) OR (NEW.`status` <> 'pending')) OR (NEW.`attempt_count` <> 0)) OR (NEW.`failure_count` <> 0)) OR (NEW.`reason_code` IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'evaluation requires exact completed finalization';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `opportunity_evaluation_guard_update` BEFORE UPDATE ON `content_opportunity_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `f` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
IF ((OLD.`status` IN ('completed', 'exhausted')) OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'finalization_id', NEW.`finalization_id`, 'assessment_id', NEW.`assessment_id`, 'destination_id', NEW.`destination_id`, 'status', NEW.`status`, 'ownership_token', NEW.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', NEW.`attempt_count`, 'failure_count', NEW.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', NEW.`reason_code`, 'outcome', NEW.`outcome`, 'opportunity_count', NEW.`opportunity_count`, 'policy_version', NEW.`policy_version`, 'provider', NEW.`provider`, 'model_name', NEW.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', NEW.`editorial_request_id`), JSON_ARRAY('status', 'ownership_token', 'claimed_at', 'lease_expires_at', 'executing_at', 'attempt_count', 'failure_count', 'retry_at', 'completed_at', 'reason_code', 'outcome', 'opportunity_count', 'policy_version', 'provider', 'model_name'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'finalization_id', OLD.`finalization_id`, 'assessment_id', OLD.`assessment_id`, 'destination_id', OLD.`destination_id`, 'status', OLD.`status`, 'ownership_token', OLD.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', OLD.`attempt_count`, 'failure_count', OLD.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', OLD.`reason_code`, 'outcome', OLD.`outcome`, 'opportunity_count', OLD.`opportunity_count`, 'policy_version', OLD.`policy_version`, 'provider', OLD.`provider`, 'model_name', OLD.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', OLD.`editorial_request_id`), JSON_ARRAY('status', 'ownership_token', 'claimed_at', 'lease_expires_at', 'executing_at', 'attempt_count', 'failure_count', 'retry_at', 'completed_at', 'reason_code', 'outcome', 'opportunity_count', 'policy_version', 'provider', 'model_name'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable evaluation identity or terminal audit';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `f` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_finalizations`.`id`, 'destination_id', `destination_research_finalizations`.`destination_id`, 'research_run_id', `destination_research_finalizations`.`research_run_id`, 'assessment_id', `destination_research_finalizations`.`assessment_id`, 'verification_id', `destination_research_finalizations`.`verification_id`, 'fallback_execution_id', `destination_research_finalizations`.`fallback_execution_id`, 'status', `destination_research_finalizations`.`status`, 'usable_evidence_count', `destination_research_finalizations`.`usable_evidence_count`, 'meaningful_change_detected', CAST(IF(`destination_research_finalizations`.`meaningful_change_detected` IS NULL, 'null', IF(`destination_research_finalizations`.`meaningful_change_detected`, 'true', 'false')) AS JSON), 'evidence_references', CAST(`destination_research_finalizations`.`evidence_references` AS JSON), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_finalizations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_finalizations`.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_finalizations`.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_finalizations`.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `f` FROM `destination_research_finalizations` AS `destination_research_finalizations` WHERE (`destination_research_finalizations`.`id` = NEW.`finalization_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((NEW.`claimed_at` < app_timestamp(app_json_scalar_text(app_json_get(`f`, 'completed_at')))) OR (NEW.`completed_at` < app_timestamp(app_json_scalar_text(app_json_get(`f`, 'completed_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity predates its finalization';
END IF;
IF (NEW.`status` = 'running') THEN
IF (OLD.`status` = 'running') THEN
IF ((((OLD.`executing_at` IS NOT NULL) OR (NEW.`executing_at` IS NULL)) OR (OLD.`lease_expires_at` <= UTC_TIMESTAMP(6))) OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'finalization_id', NEW.`finalization_id`, 'assessment_id', NEW.`assessment_id`, 'destination_id', NEW.`destination_id`, 'status', NEW.`status`, 'ownership_token', NEW.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', NEW.`attempt_count`, 'failure_count', NEW.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', NEW.`reason_code`, 'outcome', NEW.`outcome`, 'opportunity_count', NEW.`opportunity_count`, 'policy_version', NEW.`policy_version`, 'provider', NEW.`provider`, 'model_name', NEW.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', NEW.`editorial_request_id`), JSON_ARRAY('executing_at'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'finalization_id', OLD.`finalization_id`, 'assessment_id', OLD.`assessment_id`, 'destination_id', OLD.`destination_id`, 'status', OLD.`status`, 'ownership_token', OLD.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', OLD.`attempt_count`, 'failure_count', OLD.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', OLD.`reason_code`, 'outcome', OLD.`outcome`, 'opportunity_count', OLD.`opportunity_count`, 'policy_version', OLD.`policy_version`, 'provider', OLD.`provider`, 'model_name', OLD.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', OLD.`editorial_request_id`), JSON_ARRAY('executing_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'one-shot exact execution';
END IF;
ELSEIF (OLD.`status` IN ('pending', 'retry_wait', 'inventory_wait')) THEN
IF ((((((((((((NEW.`attempt_count` <> (OLD.`attempt_count` + 1)) OR (NEW.`failure_count` <> OLD.`failure_count`)) OR (NEW.`executing_at` IS NOT NULL)) OR (NEW.`reason_code` IS NOT NULL)) OR (NEW.`claimed_at` < OLD.`retry_at`)) OR (NEW.`lease_expires_at` <= UTC_TIMESTAMP(6))) OR (NEW.`lease_expires_at` > (NEW.`claimed_at` + INTERVAL 5 MINUTE))) OR (NOT `content_finalization_processable`(NEW.`finalization_id`))) OR EXISTS (SELECT 1 AS `value` FROM `destination_research_runs` AS `destination_research_runs` WHERE (`destination_research_runs`.`run_token` = NEW.`ownership_token`))) OR EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `destination_evidence_assessment_attempts` WHERE (`destination_evidence_assessment_attempts`.`ownership_token` = NEW.`ownership_token`))) OR EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `destination_evidence_verification_attempts` WHERE (`destination_evidence_verification_attempts`.`ownership_token` = NEW.`ownership_token`))) OR EXISTS (SELECT 1 AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE (`destination_research_fallback_attempts`.`ownership_token` = NEW.`ownership_token`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid independent opportunity claim';
END IF;
ELSE
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid opportunity transition';
END IF;
ELSEIF ((((OLD.`status` <> 'running') OR (NEW.`status` NOT IN ('completed', 'retry_wait', 'inventory_wait', 'exhausted'))) OR (NEW.`attempt_count` <> OLD.`attempt_count`)) OR (NEW.`failure_count` NOT BETWEEN OLD.`failure_count` AND (OLD.`failure_count` + 1))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid opportunity release';
END IF;
IF (NEW.`status` = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `content_inventory_scopes` AS `content_inventory_scopes` WHERE (`content_inventory_scopes`.`destination_id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
END IF;
IF ((NEW.`status` = 'completed') AND ((((((OLD.`lease_expires_at` <= UTC_TIMESTAMP(6)) OR (OLD.`executing_at` IS NULL)) OR (NEW.`completed_at` >= OLD.`lease_expires_at`)) OR (NEW.`completed_at` < OLD.`executing_at`)) OR (NOT `content_finalization_processable`(NEW.`finalization_id`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'stale opportunity completion';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `opportunity_evidence_guard_insert` BEFORE INSERT ON `content_opportunity_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `o` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `o` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunities`.`id`, 'evaluation_id', `content_opportunities`.`evaluation_id`, 'finalization_id', `content_opportunities`.`finalization_id`, 'destination_id', `content_opportunities`.`destination_id`, 'attempt_id', `content_opportunities`.`attempt_id`, 'inventory_snapshot_id', `content_opportunities`.`inventory_snapshot_id`, 'locale', `content_opportunities`.`locale`, 'action', `content_opportunities`.`action`, 'content_type', `content_opportunities`.`content_type`, 'target_existing_content_id', `content_opportunities`.`target_existing_content_id`, 'priority', `content_opportunities`.`priority`, 'reason_code', `content_opportunities`.`reason_code`, 'subject_fingerprint', `content_opportunities`.`subject_fingerprint`, 'evidence_claim_ids', CAST(`content_opportunities`.`evidence_claim_ids` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunities`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `o` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`id` = NEW.`opportunity_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((NOT JSON_CONTAINS(app_json_get(`o`, 'evidence_claim_ids'), JSON_ARRAY(NEW.`evidence_claim_id`))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_claims` AS `a` JOIN `content_opportunity_evaluations` AS `e` ON (`e`.`assessment_id` = `a`.`assessment_id`) JOIN `content_opportunity_attempts` AS `t` ON (`t`.`id` = CAST(app_json_scalar_text(app_json_get(`o`, 'attempt_id')) AS SIGNED)) WHERE ((((((((`e`.`id` = CAST(app_json_scalar_text(app_json_get(`o`, 'evaluation_id')) AS SIGNED)) AND (`e`.`status` = 'running')) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = `e`.`ownership_token`)) AND (`e`.`lease_expires_at` > UTC_TIMESTAMP(6))) AND (`a`.`id` = NEW.`assessment_decision_id`)) AND (`a`.`evidence_claim_id` = NEW.`evidence_claim_id`)) AND (`a`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`o`, 'destination_id')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'unbound opportunity evidence';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `opportunity_evidence_immutable_delete` BEFORE DELETE ON `content_opportunity_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `opportunity_evidence_immutable_update` BEFORE UPDATE ON `content_opportunity_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `opportunity_immutable_delete` BEFORE DELETE ON `content_opportunities` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `opportunity_immutable_update` BEFORE UPDATE ON `content_opportunities` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `opportunity_input_guard_insert` BEFORE INSERT ON `content_opportunity_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `expected` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = NEW.`evaluation_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_attempts`.`id`, 'evaluation_id', `content_opportunity_attempts`.`evaluation_id`, 'ownership_token', `content_opportunity_attempts`.`ownership_token`, 'attempt_number', `content_opportunity_attempts`.`attempt_number`, 'status', `content_opportunity_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_opportunity_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_attempts`.`reason_code`) INTO `a` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE (`content_opportunity_attempts`.`id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((((((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR (CAST(app_json_scalar_text(app_json_get(`a`, 'attempt_number')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) OR NOT (app_json_scalar_text(app_json_get(`a`, 'input_token')) <=> NEW.`input_token`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NULL)) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <> NEW.`frozen_at`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))) <> NEW.`frozen_at`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) OR (NOT `content_finalization_processable`(CAST(app_json_scalar_text(app_json_get(`e`, 'finalization_id')) AS SIGNED)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'input requires exact live execution';
END IF;
SET `expected` = `build_content_opportunity_input`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), NEW.`inventory_snapshot_id`, NEW.`frozen_at`);
SET `NEW`.`input_hash` = SHA2(app_json_text(NEW.`payload`), 256);
IF (NOT (NEW.`payload` <=> `expected`) OR (JSON_LENGTH(app_json_get(`expected`, 'claims')) > 100)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'input must match bounded persisted truth';
END IF;
IF ((JSON_LENGTH(app_json_get(`expected`, 'claims')) > 0) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_scopes` AS `c` JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `c`.`current_snapshot_id`) WHERE ((((((`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'destination_id')) AS SIGNED)) AND (`s`.`id` = NEW.`inventory_snapshot_id`)) AND (`s`.`status` = 'complete')) AND (`s`.`synchronized_at` <= NEW.`frozen_at`)) AND (`s`.`valid_until` > NEW.`frozen_at`)) AND (`s`.`valid_until` > UTC_TIMESTAMP(6)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'eligible evidence requires current authoritative inventory';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `opportunity_input_immutable_delete` BEFORE DELETE ON `content_opportunity_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `opportunity_input_immutable_update` BEFORE UPDATE ON `content_opportunity_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `opportunity_row_guard_insert` BEFORE INSERT ON `content_opportunities` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `m` JSON;
DECLARE `c` JSON;
DECLARE `n` INT;
DECLARE `meaningful` TINYINT(1);
DECLARE `baseline` TINYINT(1);
DECLARE `urgent_allowed` TINYINT(1);
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
SET `meaningful` = FALSE;
SET `urgent_allowed` = FALSE;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `content_inventory_scopes` AS `content_inventory_scopes` WHERE (`content_inventory_scopes`.`destination_id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = NEW.`evaluation_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_attempts`.`id`, 'evaluation_id', `content_opportunity_attempts`.`evaluation_id`, 'ownership_token', `content_opportunity_attempts`.`ownership_token`, 'attempt_number', `content_opportunity_attempts`.`attempt_number`, 'status', `content_opportunity_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_opportunity_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_attempts`.`reason_code`) INTO `a` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE (`content_opportunity_attempts`.`id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_opportunity_inputs`.`attempt_id`, 'evaluation_id', `content_opportunity_inputs`.`evaluation_id`, 'input_token', `content_opportunity_inputs`.`input_token`, 'inventory_snapshot_id', `content_opportunity_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_opportunity_inputs`.`payload` AS JSON), 'input_hash', `content_opportunity_inputs`.`input_hash`) INTO `m` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE (`content_opportunity_inputs`.`attempt_id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((((((((((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR (CAST(app_json_scalar_text(app_json_get(`a`, 'attempt_number')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) OR (app_json_scalar_text(app_json_get(`a`, 'input_token')) <> app_json_scalar_text(app_json_get(`m`, 'input_token')))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NULL)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) OR (NEW.`created_at` >= app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))) OR (NEW.`created_at` < app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))))) OR (NOT `content_finalization_processable`(CAST(app_json_scalar_text(app_json_get(`e`, 'finalization_id')) AS SIGNED)))) OR NOT (CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED) <=> NEW.`inventory_snapshot_id`)) OR NOT (NEW.`locale` <=> ((CASE WHEN (NEW.`action` = 'update') THEN (SELECT app_json_scalar_text(app_json_get(`x`.`value`, 'locale')) AS `value` FROM JSON_TABLE(app_json_get(app_json_get(`m`, 'payload'), 'candidates'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `x` WHERE (app_integer((app_json_scalar_text(app_json_get(`x`.`value`, 'id'))), 'bigint') = NEW.`target_existing_content_id`)) ELSE NULL END)))) OR NOT (app_json_get(`m`, 'payload') <=> `build_content_opportunity_input`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at')))))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_scopes` AS `s` JOIN `content_inventory_snapshots` AS `v` ON (`v`.`id` = `s`.`current_snapshot_id`) WHERE (((((`s`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'destination_id')) AS SIGNED)) AND (`v`.`id` = CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED))) AND (`v`.`valid_until` > UTC_TIMESTAMP(6))) AND (`v`.`valid_until` > NEW.`created_at`)) AND (`v`.`status` = 'complete'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'stale or mismatched opportunity input';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(DISTINCT `jsonb_array_elements`.`value`) AS `value` INTO `n` FROM JSON_TABLE(NEW.`evidence_claim_ids`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements` LIMIT 1;
END;
IF (`n` <> JSON_LENGTH(NEW.`evidence_claim_ids`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'duplicate evidence';
END IF;
SET `baseline` = ((app_json_scalar_text(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'finalization'), 'research_scope'))) = 'baseline');
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(NEW.`evidence_claim_ids`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `c`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
IF (((app_json_type(`c`) <> 'number') OR NOT REGEXP_LIKE(app_json_text(`c`), '^[1-9][0-9]*$', 'c')) OR (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(app_json_get(app_json_get(`m`, 'payload'), 'claims'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `x` WHERE (app_integer((app_json_scalar_text(app_json_get(`x`.`value`, 'evidence_claim_id'))), 'bigint') = app_integer(app_json_text(`c`), 'bigint'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'evidence outside exact eligible manifest';
END IF;
END LOOP;
CLOSE `_cursor_1`;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `meaningful` = NULL;
SET `urgent_allowed` = NULL;
END;
SET `_found` = TRUE;
SELECT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(app_json_get(app_json_get(`m`, 'payload'), 'claims'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `x` WHERE (JSON_CONTAINS(NEW.`evidence_claim_ids`, JSON_ARRAY(app_integer((app_json_scalar_text(app_json_get(`x`.`value`, 'evidence_claim_id'))), 'bigint'))) AND (app_json_scalar_text(app_json_get(`x`.`value`, 'classification')) = 'new_meaningful'))) AS `value`, EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(app_json_get(app_json_get(`m`, 'payload'), 'claims'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `x` WHERE (((JSON_CONTAINS(NEW.`evidence_claim_ids`, JSON_ARRAY(app_integer((app_json_scalar_text(app_json_get(`x`.`value`, 'evidence_claim_id'))), 'bigint'))) AND (app_json_scalar_text(app_json_get(`x`.`value`, 'classification')) = 'new_meaningful')) AND (app_json_scalar_text(app_json_get(`x`.`value`, 'category')) IN ('access_update', 'operating_change'))) AND (app_date((app_json_scalar_text(app_json_get(`x`.`value`, 'event_date')))) BETWEEN (app_date((app_local_time(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), 'UTC'))) - INTERVAL (1) DAY) AND (app_date((app_local_time(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), 'UTC'))) + INTERVAL (3) DAY)))) AS `value` INTO `meaningful`, `urgent_allowed` LIMIT 1;
END;
IF ((((NEW.`priority` = 'urgent') AND (NOT `urgent_allowed`)) OR ((NEW.`priority` = 'high') AND (NOT `meaningful`))) OR ((((NOT `baseline`) AND (NOT `meaningful`)) AND (NEW.`priority` <> 'low')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'unsupported content priority';
END IF;
IF (NEW.`action` = 'update') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(app_json_get(app_json_get(`m`, 'payload'), 'candidates'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `x` WHERE ((app_integer((app_json_scalar_text(app_json_get(`x`.`value`, 'id'))), 'bigint') = NEW.`target_existing_content_id`) AND (app_json_scalar_text(app_json_get(`x`.`value`, 'content_type')) = NEW.`content_type`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'update target outside exact type candidates';
END IF;
IF ((NOT `meaningful`) AND (NEW.`content_type` = 'article')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article requires meaningful evidence';
END IF;
ELSE
IF ((app_json_has_keys(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'policy'), 'create_blocked_types'), JSON_ARRAY(NEW.`content_type`), TRUE) OR ((`baseline` AND (NEW.`content_type` NOT IN ('destination_guide', 'destination_page', 'article'))))) OR (((NOT `baseline`) AND (NOT `meaningful`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'create conflicts with inventory or evidence policy';
END IF;
END IF;
IF ((((NEW.`reason_code` <> `content_opportunity_reason`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), NEW.`action`, NEW.`evidence_claim_ids`)) OR (NEW.`subject_fingerprint` <> `content_opportunity_fingerprint`(NEW.`destination_id`, NEW.`locale`, NEW.`content_type`, NEW.`action`, NEW.`target_existing_content_id`, NEW.`evidence_claim_ids`))) OR EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `o` WHERE (((`o`.`evaluation_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED)) AND (`o`.`content_type` = NEW.`content_type`)) AND (((NEW.`content_type` IN ('destination_guide', 'destination_page', 'faq')) OR ((((NEW.`action` = 'update') AND (`o`.`action` = 'update')) AND (`o`.`target_existing_content_id` = NEW.`target_existing_content_id`)))))))) OR ((SELECT COUNT(*) AS `value` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`evaluation_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED))) >= 4)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid reason, fingerprint, duplicate or excessive opportunity';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `planned_content_draft_guard_insert` BEFORE INSERT ON `content_drafts` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `i` JSON;
DECLARE `c` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_evaluations`.`id`, 'request_id', `content_generation_evaluations`.`request_id`, 'destination_id', `content_generation_evaluations`.`destination_id`, 'status', `content_generation_evaluations`.`status`, 'ownership_token', `content_generation_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_generation_evaluations`.`attempt_count`, 'failure_count', `content_generation_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_generation_evaluations`.`reason_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `e` FROM `content_generation_evaluations` AS `content_generation_evaluations` WHERE (`content_generation_evaluations`.`id` = NEW.`evaluation_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `i` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_generation_inputs`.`attempt_id`, 'evaluation_id', `content_generation_inputs`.`evaluation_id`, 'request_id', `content_generation_inputs`.`request_id`, 'input_token', `content_generation_inputs`.`input_token`, 'policy_id', `content_generation_inputs`.`policy_id`, 'property_snapshot_id', `content_generation_inputs`.`property_snapshot_id`, 'opportunity_id', `content_generation_inputs`.`opportunity_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_generation_inputs`.`payload` AS JSON), 'input_hash', `content_generation_inputs`.`input_hash`) INTO `i` FROM `content_generation_inputs` AS `content_generation_inputs` WHERE (`content_generation_inputs`.`attempt_id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_attempts` AS `a` WHERE ((((`a`.`id` = NEW.`attempt_id`) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) AND (`a`.`input_token` = app_json_scalar_text(app_json_get(`i`, 'input_token'))))))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_policy_state` AS `content_generation_policy_state` WHERE (`content_generation_policy_state`.`policy_id` = CAST(app_json_scalar_text(app_json_get(`i`, 'policy_id')) AS SIGNED))))) OR NOT (NEW.`provider` <=> app_json_scalar_text(app_json_get(app_json_get(app_json_get(`i`, 'payload'), 'policy'), 'provider')))) OR NOT (NEW.`model_name` <=> app_json_scalar_text(app_json_get(app_json_get(app_json_get(`i`, 'payload'), 'policy'), 'model')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'draft requires the live owned attempt and exact active provider policy';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `c` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('request_id', `content_generation_contexts`.`request_id`, 'seo_plan_id', `content_generation_contexts`.`seo_plan_id`, 'property_snapshot_id', `content_generation_contexts`.`property_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_contexts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `c` FROM `content_generation_contexts` AS `content_generation_contexts` WHERE (`content_generation_contexts`.`request_id` = NEW.`request_id`) LIMIT 1;
END;
IF (`_found` AND (CAST(app_json_scalar_text(app_json_get(`c`, 'property_snapshot_id')) AS SIGNED) IS NOT NULL)) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `property_snapshots` AS `property_snapshots` WHERE (((`property_snapshots`.`id` = CAST(app_json_scalar_text(app_json_get(`c`, 'property_snapshot_id')) AS SIGNED)) AND (`property_snapshots`.`destination_id` = NEW.`destination_id`)) AND `property_snapshots`.`is_current`) LIMIT 1 FOR UPDATE;
END;
IF (NOT `_found`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'stale context property cannot become a draft';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `planned_generation_input_guard_insert` BEFORE INSERT ON `content_generation_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `r` JSON;
DECLARE `c` JSON;
DECLARE `s` JSON;
DECLARE `e` JSON;
DECLARE `expected` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_requests`.`id`, 'request_kind', `content_generation_requests`.`request_kind`, 'destination_id', `content_generation_requests`.`destination_id`, 'property_snapshot_id', `content_generation_requests`.`property_snapshot_id`, 'property_source_system', `content_generation_requests`.`property_source_system`, 'property_source_id', `content_generation_requests`.`property_source_id`, 'opportunity_id', `content_generation_requests`.`opportunity_id`, 'target_content_id', `content_generation_requests`.`target_content_id`, 'locale', `content_generation_requests`.`locale`, 'action', `content_generation_requests`.`action`, 'content_type', `content_generation_requests`.`content_type`, 'generation_mode', `content_generation_requests`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `content_generation_requests`.`editorial_revision_id`, 'property_review_event_id', `content_generation_requests`.`property_review_event_id`) INTO `r` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = NEW.`request_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_evaluations`.`id`, 'request_id', `content_generation_evaluations`.`request_id`, 'destination_id', `content_generation_evaluations`.`destination_id`, 'status', `content_generation_evaluations`.`status`, 'ownership_token', `content_generation_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_generation_evaluations`.`attempt_count`, 'failure_count', `content_generation_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_generation_evaluations`.`reason_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `e` FROM `content_generation_evaluations` AS `content_generation_evaluations` WHERE (`content_generation_evaluations`.`id` = NEW.`evaluation_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input requires live ownership';
END IF;
IF ((NOT (app_json_get(NEW.`payload`, 'policy') <=> (SELECT `content_generation_policies`.`policy` AS `policy` FROM `content_generation_policies` AS `content_generation_policies` WHERE (`content_generation_policies`.`id` = NEW.`policy_id`))) OR NOT (app_integer((app_json_scalar_text(app_json_get(NEW.`payload`, 'policy_id'))), 'bigint') <=> NEW.`policy_id`)) OR NOT (app_json_scalar_text(app_json_get(NEW.`payload`, 'policy_fingerprint')) <=> (SELECT `content_generation_policies`.`fingerprint` AS `fingerprint` FROM `content_generation_policies` AS `content_generation_policies` WHERE (`content_generation_policies`.`id` = NEW.`policy_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input changed immutable policy';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `c` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('request_id', `content_generation_contexts`.`request_id`, 'seo_plan_id', `content_generation_contexts`.`seo_plan_id`, 'property_snapshot_id', `content_generation_contexts`.`property_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_contexts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `c` FROM `content_generation_contexts` AS `content_generation_contexts` WHERE (`content_generation_contexts`.`request_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED)) LIMIT 1;
END;
IF `_found` THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `s` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `s` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = CAST(app_json_scalar_text(app_json_get(`c`, 'seo_plan_id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
SET `expected` = JSON_OBJECT('id', CAST(app_json_scalar_text(app_json_get(`s`, 'id')) AS SIGNED), 'response_hash', app_json_scalar_text(app_json_get(`s`, 'response_hash')), 'slug', app_json_scalar_text(app_json_get(`s`, 'slug_candidate')), 'response', CAST(app_json_get(`s`, 'response') AS JSON));
IF (((NOT (app_json_get(NEW.`payload`, 'seo_plan') <=> `expected`) OR NOT (app_integer((app_json_scalar_text(app_json_get(app_json_get(NEW.`payload`, 'opportunity'), 'id'))), 'bigint') <=> CAST(app_json_scalar_text(app_json_get(`r`, 'opportunity_id')) AS SIGNED))) OR NOT (app_json_scalar_text(app_json_get(NEW.`payload`, 'locale')) <=> app_json_scalar_text(app_json_get(`r`, 'locale')))) OR NOT (app_integer((app_json_scalar_text(app_json_get(app_json_get(NEW.`payload`, 'destination'), 'id'))), 'bigint') <=> CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input changed exact SEO context';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `o`.`id`, 'action', `o`.`action`, 'content_type', `o`.`content_type`, 'target_existing_content_id', `o`.`target_existing_content_id`, 'priority', `o`.`priority`, 'reason_code', `o`.`reason_code`, 'subject_fingerprint', `o`.`subject_fingerprint`) AS `value` INTO `expected` FROM `content_opportunities` AS `o` WHERE (`o`.`id` = CAST(app_json_scalar_text(app_json_get(`r`, 'opportunity_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((NOT (app_json_get(NEW.`payload`, 'opportunity') <=> `expected`) OR NOT (app_json_scalar_text(app_json_get(NEW.`payload`, 'action')) <=> app_json_scalar_text(app_json_get(`r`, 'action')))) OR NOT (app_json_scalar_text(app_json_get(NEW.`payload`, 'content_type')) <=> app_json_scalar_text(app_json_get(`r`, 'content_type')))) OR NOT (app_json_scalar_text(app_json_get(NEW.`payload`, 'generation_mode')) <=> app_json_scalar_text(app_json_get(`r`, 'generation_mode')))) OR NOT (app_integer((app_json_scalar_text(app_json_get(NEW.`payload`, 'request_id'))), 'bigint') <=> CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) OR NOT (app_json_scalar_text(app_json_get(NEW.`payload`, 'request_kind')) <=> app_json_scalar_text(app_json_get(`r`, 'request_kind')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input changed immutable opportunity intent';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `d`.`id`, 'name', `d`.`name`, 'location_type', `d`.`location_type`, 'city', `d`.`city`, 'region', `d`.`region`, 'country', `d`.`country`, 'country_code', `d`.`country_code`) AS `value` INTO `expected` FROM `destinations` AS `d` WHERE (`d`.`id` = CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED)) LIMIT 1;
END;
IF NOT (app_json_get(NEW.`payload`, 'destination') <=> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input changed destination metadata';
END IF;
IF (CAST(app_json_scalar_text(app_json_get(`c`, 'property_snapshot_id')) AS SIGNED) IS NOT NULL) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `property_snapshots` AS `property_snapshots` WHERE (((`property_snapshots`.`id` = CAST(app_json_scalar_text(app_json_get(`c`, 'property_snapshot_id')) AS SIGNED)) AND (`property_snapshots`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED))) AND `property_snapshots`.`is_current`) LIMIT 1 FOR UPDATE;
END;
IF ((NOT `_found`) OR NOT (app_json_get(NEW.`payload`, 'property') <=> `generation_property_payload`(CAST(app_json_scalar_text(app_json_get(`c`, 'property_snapshot_id')) AS SIGNED)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input changed or outlived property facts';
END IF;
ELSEIF NOT (app_json_get(NEW.`payload`, 'property') <=> CAST('null' AS JSON)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input has an unbound property';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(CAST(CAST(JSON_OBJECT('evidence_claim_id', `v`.`id`, 'statement', `v`.`statement`, 'category', `v`.`category`, 'event_date', DATE_FORMAT(`v`.`event_date`, '%Y-%m-%d'), 'classification', `a`.`classification`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null') ORDER BY (`v`.`id` IS NULL) ASC, `v`.`id` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(CAST(CAST(JSON_OBJECT('evidence_claim_id', `v`.`id`, 'statement', `v`.`statement`, 'category', `v`.`category`, 'event_date', DATE_FORMAT(`v`.`event_date`, '%Y-%m-%d'), 'classification', `a`.`classification`) AS JSON) AS CHAR CHARACTER SET utf8mb4), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY()) AS `value` INTO `expected` FROM `content_opportunity_evidence` AS `oe` JOIN `destination_evidence_claims` AS `v` ON (`v`.`id` = `oe`.`evidence_claim_id`) JOIN `destination_evidence_assessment_claims` AS `a` ON (`a`.`id` = `oe`.`assessment_decision_id`) WHERE (`oe`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'opportunity_id')) AS SIGNED)) LIMIT 1;
END;
IF NOT (app_json_get(NEW.`payload`, 'claims') <=> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation input changed exact opportunity claims';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_article_day_guard_insert` BEFORE INSERT ON `content_article_days` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((NOT EXISTS (SELECT 1 AS `value` FROM `property_snapshots` AS `p` WHERE (((`p`.`id` = NEW.`property_snapshot_id`) AND (`p`.`source_system` = NEW.`source_system`)) AND (`p`.`source_property_id` = NEW.`source_property_id`)))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `app_time_zones` AS `app_time_zones` WHERE (`app_time_zones`.`name` = NEW.`timezone`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid daily article property or timezone';
END IF;
IF ((NEW.`request_id` IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_article_topics` AS `t` WHERE ((`t`.`request_id` = NEW.`request_id`) AND (`t`.`day_id` = NEW.`id`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'daily article request requires its exact topic';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_article_day_guard_delete` BEFORE DELETE ON `content_article_days` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'daily article history cannot be deleted';
END$$

CREATE TRIGGER `property_article_day_guard_update` BEFORE UPDATE ON `content_article_days` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((((((OLD.`request_id` IS NOT NULL) OR (NEW.`source_system` <> OLD.`source_system`)) OR (NEW.`source_property_id` <> OLD.`source_property_id`)) OR (NEW.`scheduled_date` <> OLD.`scheduled_date`)) OR (NEW.`timezone` <> OLD.`timezone`)) OR (NEW.`created_at` <> OLD.`created_at`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'daily article identity and dispatched reservations are immutable';
END IF;
IF ((NOT EXISTS (SELECT 1 AS `value` FROM `property_snapshots` AS `p` WHERE (((`p`.`id` = NEW.`property_snapshot_id`) AND (`p`.`source_system` = NEW.`source_system`)) AND (`p`.`source_property_id` = NEW.`source_property_id`)))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `app_time_zones` AS `app_time_zones` WHERE (`app_time_zones`.`name` = NEW.`timezone`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid daily article property or timezone';
END IF;
IF ((NEW.`request_id` IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_article_topics` AS `t` WHERE ((`t`.`request_id` = NEW.`request_id`) AND (`t`.`day_id` = NEW.`id`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'daily article request requires its exact topic';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_article_draft_guard_insert` BEFORE INSERT ON `content_drafts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (EXISTS (SELECT 1 AS `value` FROM `content_article_topics` AS `content_article_topics` WHERE (`content_article_topics`.`request_id` = NEW.`request_id`)) AND (((NOT EXISTS (SELECT 1 AS `value` FROM `property_snapshots` AS `p` JOIN `destinations` AS `d` ON (`d`.`id` = `p`.`destination_id`) WHERE ((((`p`.`id` = NEW.`property_snapshot_id`) AND `p`.`is_current`) AND (`p`.`property_status` = 'listed')) AND (`d`.`status` = 'active')))) OR (NOT `property_article_sources_current`(NEW.`request_id`, NEW.`created_at`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'daily article requires current property and still-fresh exact sources';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_article_input_guard_insert` BEFORE INSERT ON `content_generation_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `t` JSON;
DECLARE `r` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_requests`.`id`, 'request_kind', `content_generation_requests`.`request_kind`, 'destination_id', `content_generation_requests`.`destination_id`, 'property_snapshot_id', `content_generation_requests`.`property_snapshot_id`, 'property_source_system', `content_generation_requests`.`property_source_system`, 'property_source_id', `content_generation_requests`.`property_source_id`, 'opportunity_id', `content_generation_requests`.`opportunity_id`, 'target_content_id', `content_generation_requests`.`target_content_id`, 'locale', `content_generation_requests`.`locale`, 'action', `content_generation_requests`.`action`, 'content_type', `content_generation_requests`.`content_type`, 'generation_mode', `content_generation_requests`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `content_generation_requests`.`editorial_revision_id`, 'property_review_event_id', `content_generation_requests`.`property_review_event_id`) INTO `r` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = NEW.`request_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (app_json_scalar_text(app_json_get(`r`, 'request_kind')) <> 'property_topic') THEN
IF app_json_has_keys(NEW.`payload`, JSON_ARRAY('article_topic'), TRUE) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article topic requires its own request kind';
END IF;
LEAVE guard_body;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `t` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('request_id', `content_article_topics`.`request_id`, 'day_id', `content_article_topics`.`day_id`, 'property_snapshot_id', `content_article_topics`.`property_snapshot_id`, 'destination_id', `content_article_topics`.`destination_id`, 'source_system', `content_article_topics`.`source_system`, 'source_property_id', `content_article_topics`.`source_property_id`, 'topic_key', `content_article_topics`.`topic_key`, 'theme', `content_article_topics`.`theme`, 'brief', CAST(`content_article_topics`.`brief` AS JSON), 'local_items', CAST(`content_article_topics`.`local_items` AS JSON), 'claims', CAST(`content_article_topics`.`claims` AS JSON), 'entity_keys', CAST(`content_article_topics`.`entity_keys` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_article_topics`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `t` FROM `content_article_topics` AS `content_article_topics` WHERE (`content_article_topics`.`request_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((((NOT (app_json_get(NEW.`payload`, 'article_topic') <=> app_json_get(`t`, 'brief')) OR NOT (app_json_get(NEW.`payload`, 'property') <=> `generation_property_payload`(CAST(app_json_scalar_text(app_json_get(`t`, 'property_snapshot_id')) AS SIGNED)))) OR NOT (app_json_get(NEW.`payload`, 'claims') <=> app_json_get(`t`, 'claims'))) OR NOT (app_json_scalar_text(app_json_get(NEW.`payload`, 'request_kind')) <=> 'property_topic')) OR NOT (app_integer((app_json_scalar_text(app_json_get(NEW.`payload`, 'request_id'))), 'bigint') <=> CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) OR NOT (app_json_scalar_text(app_json_get(NEW.`payload`, 'locale')) <=> app_json_scalar_text(app_json_get(`r`, 'locale')))) OR NOT (app_integer((app_json_scalar_text(app_json_get(app_json_get(NEW.`payload`, 'destination'), 'id'))), 'bigint') <=> CAST(app_json_scalar_text(app_json_get(`t`, 'destination_id')) AS SIGNED))) OR (NOT (app_json_has_keys(app_json_get(NEW.`payload`, 'policy'), JSON_ARRAY('local_guide'), TRUE)))) OR (NOT `property_article_sources_current`(CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED), NEW.`frozen_at`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'daily article input must preserve exact topic, property, fresh sources and policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_article_topic_guard_insert` BEFORE INSERT ON `content_article_topics` FOR EACH ROW
guard_body: BEGIN
DECLARE `r` JSON;
DECLARE `p` JSON;
DECLARE `day` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_requests`.`id`, 'request_kind', `content_generation_requests`.`request_kind`, 'destination_id', `content_generation_requests`.`destination_id`, 'property_snapshot_id', `content_generation_requests`.`property_snapshot_id`, 'property_source_system', `content_generation_requests`.`property_source_system`, 'property_source_id', `content_generation_requests`.`property_source_id`, 'opportunity_id', `content_generation_requests`.`opportunity_id`, 'target_content_id', `content_generation_requests`.`target_content_id`, 'locale', `content_generation_requests`.`locale`, 'action', `content_generation_requests`.`action`, 'content_type', `content_generation_requests`.`content_type`, 'generation_mode', `content_generation_requests`.`generation_mode`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_requests`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `content_generation_requests`.`editorial_revision_id`, 'property_review_event_id', `content_generation_requests`.`property_review_event_id`) INTO `r` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = NEW.`request_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `property_snapshots`.`id`, 'public_id', `property_snapshots`.`public_id`, 'destination_id', `property_snapshots`.`destination_id`, 'source_system', `property_snapshots`.`source_system`, 'source_property_id', `property_snapshots`.`source_property_id`, 'source_property_slug', `property_snapshots`.`source_property_slug`, 'source_property_url', `property_snapshots`.`source_property_url`, 'title', `property_snapshots`.`title`, 'description', `property_snapshots`.`description`, 'property_type', `property_snapshots`.`property_type`, 'listing_type', `property_snapshots`.`listing_type`, 'property_status', `property_snapshots`.`property_status`, 'address', `property_snapshots`.`address`, 'city', `property_snapshots`.`city`, 'region', `property_snapshots`.`region`, 'country', `property_snapshots`.`country`, 'country_code', `property_snapshots`.`country_code`, 'bedrooms', `property_snapshots`.`bedrooms`, 'bathrooms', `property_snapshots`.`bathrooms`, 'guest_capacity', `property_snapshots`.`guest_capacity`, 'currency', `property_snapshots`.`currency`, 'nightly_price', `property_snapshots`.`nightly_price`, 'latitude', `property_snapshots`.`latitude`, 'longitude', `property_snapshots`.`longitude`, 'amenities', CAST(`property_snapshots`.`amenities` AS JSON), 'features', CAST(`property_snapshots`.`features` AS JSON), 'images', CAST(`property_snapshots`.`images` AS JSON), 'raw_source_payload', CAST(`property_snapshots`.`raw_source_payload` AS JSON), 'snapshot_hash', `property_snapshots`.`snapshot_hash`, 'is_current', CAST(IF(`property_snapshots`.`is_current` IS NULL, 'null', IF(`property_snapshots`.`is_current`, 'true', 'false')) AS JSON), 'source_updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`source_updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'snapshot_captured_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`snapshot_captured_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'updated_at', TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`property_snapshots`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), 'location', app_geography_text(`property_snapshots`.`location`)) INTO `p` FROM `property_snapshots` AS `property_snapshots` WHERE (`property_snapshots`.`id` = NEW.`property_snapshot_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `day` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_article_days`.`id`, 'property_snapshot_id', `content_article_days`.`property_snapshot_id`, 'source_system', `content_article_days`.`source_system`, 'source_property_id', `content_article_days`.`source_property_id`, 'scheduled_date', DATE_FORMAT(`content_article_days`.`scheduled_date`, '%Y-%m-%d'), 'timezone', `content_article_days`.`timezone`, 'status', `content_article_days`.`status`, 'reason', `content_article_days`.`reason`, 'checked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_article_days`.`checked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_check_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_article_days`.`next_check_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'request_id', `content_article_days`.`request_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_article_days`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `day` FROM `content_article_days` AS `content_article_days` WHERE (`content_article_days`.`id` = NEW.`day_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((((((((((((((app_json_scalar_text(app_json_get(`r`, 'request_kind')) <> 'property_topic') OR (CAST(app_json_scalar_text(app_json_get(`r`, 'property_snapshot_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`r`, 'destination_id')) AS SIGNED) <> NEW.`destination_id`)) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'destination_id')) AS SIGNED) <> NEW.`destination_id`)) OR (app_json_scalar_text(app_json_get(`p`, 'source_system')) <> NEW.`source_system`)) OR (app_json_scalar_text(app_json_get(`p`, 'source_property_id')) <> NEW.`source_property_id`)) OR (app_json_scalar_text(app_json_get(`day`, 'source_system')) <> app_json_scalar_text(app_json_get(`p`, 'source_system')))) OR (app_json_scalar_text(app_json_get(`day`, 'source_property_id')) <> app_json_scalar_text(app_json_get(`p`, 'source_property_id')))) OR (CAST(app_json_scalar_text(app_json_get(`day`, 'request_id')) AS SIGNED) IS NOT NULL)) OR (NOT app_json_boolean(app_json_get(`p`, 'is_current')))) OR (app_json_scalar_text(app_json_get(`p`, 'property_status')) <> 'listed')) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destinations` AS `destinations` WHERE ((`destinations`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'destination_id')) AS SIGNED)) AND (`destinations`.`status` = 'active'))))) OR (app_date((app_local_time(NEW.`created_at`, app_json_scalar_text(app_json_get(`day`, 'timezone'))))) <> app_date(app_json_scalar_text(app_json_get(`day`, 'scheduled_date'))))) OR NOT (app_json_scalar_text(app_json_get(NEW.`brief`, 'version')) <=> 'property-article-v1')) OR NOT (app_json_scalar_text(app_json_get(NEW.`brief`, 'theme')) <=> NEW.`theme`)) OR NOT (app_json_scalar_text(app_json_get(NEW.`brief`, 'topic_key')) <=> NEW.`topic_key`)) OR NOT (NEW.`entity_keys` <=> `property_article_entity_keys`(NEW.`local_items`, NEW.`claims`))) OR NOT (NEW.`topic_key` <=> SHA2(CONCAT(CONCAT(CONCAT(CONCAT(CAST(NEW.`destination_id` AS CHAR), '|'), NEW.`theme`), '|'), (SELECT app_array_join(app_json_array_aggregate(GROUP_CONCAT(IF(`key`.`value` IS NULL,NULL,COALESCE(JSON_QUOTE(`key`.`value`), 'null')) ORDER BY ((`key`.`value` COLLATE utf8mb4_0900_bin) IS NULL) ASC, (`key`.`value` COLLATE utf8mb4_0900_bin) ASC SEPARATOR ','), COUNT(`key`.`value`), COALESCE(SUM(OCTET_LENGTH(IF(`key`.`value` IS NULL,NULL,COALESCE(JSON_QUOTE(`key`.`value`), 'null')))),0) + GREATEST(COUNT(`key`.`value`) - 1,0)), '|') AS `value` FROM JSON_TABLE(NEW.`entity_keys`, '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `key`)), 256))) OR NOT (NEW.`created_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`r`, 'created_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article topic must bind the exact current property and daily reservation';
END IF;
IF (EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(NEW.`local_items`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `item` WHERE (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`property_article_catalogue`(CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED), NEW.`created_at`), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `fresh` WHERE (`fresh`.`value` = `item`.`value`)))) OR EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(NEW.`claims`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `item` WHERE (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`property_article_claims`(CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED), NEW.`created_at`), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `fresh` WHERE (`fresh`.`value` = `item`.`value`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'article topic evidence must be fresh finalized exact destination evidence';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_ingestion_event_immutable_delete` BEFORE DELETE ON `property_ingestion_events` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('DELETE' IN ('UPDATE', 'DELETE')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Property ingestion event history is immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_ingestion_event_immutable_update` BEFORE UPDATE ON `property_ingestion_events` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('UPDATE' IN ('UPDATE', 'DELETE')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Property ingestion event history is immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_location_resolution_immutable_delete` BEFORE DELETE ON `property_location_resolutions` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('DELETE' IN ('UPDATE', 'DELETE')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Property location resolution history is immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_location_resolution_immutable_update` BEFORE UPDATE ON `property_location_resolutions` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('UPDATE' IN ('UPDATE', 'DELETE')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Property location resolution history is immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_review_feedback_guard_insert` BEFORE INSERT ON `content_generation_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `feedback` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `feedback` = NULL;
END;
SET `_found` = TRUE;
SELECT `e`.`notes` AS `notes` INTO `feedback` FROM `content_generation_requests` AS `r` JOIN `content_draft_review_events` AS `e` ON (`e`.`id` = `r`.`property_review_event_id`) WHERE (`r`.`id` = NEW.`request_id`) LIMIT 1;
END;
IF NOT ((app_json_scalar_text(app_json_get(NEW.`payload`, 'editorial_feedback'))) <=> `feedback`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation feedback must match the immutable authorized review';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `property_review_request_guard_insert` BEFORE INSERT ON `content_generation_requests` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `parent` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`property_review_event_id` IS NULL) THEN
LEAVE guard_body;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_draft_review_events`.`id`, 'draft_id', `content_draft_review_events`.`draft_id`, 'property_snapshot_id', `content_draft_review_events`.`property_snapshot_id`, 'grant_id', `content_draft_review_events`.`grant_id`, 'action', `content_draft_review_events`.`action`, 'notes', `content_draft_review_events`.`notes`, 'idempotency_key', `content_draft_review_events`.`idempotency_key`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_draft_review_events`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `e` FROM `content_draft_review_events` AS `content_draft_review_events` WHERE (`content_draft_review_events`.`id` = NEW.`property_review_event_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `parent` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_drafts`.`id`, 'request_id', `content_drafts`.`request_id`, 'evaluation_id', `content_drafts`.`evaluation_id`, 'attempt_id', `content_drafts`.`attempt_id`, 'destination_id', `content_drafts`.`destination_id`, 'property_snapshot_id', `content_drafts`.`property_snapshot_id`, 'opportunity_id', `content_drafts`.`opportunity_id`, 'target_content_id', `content_drafts`.`target_content_id`, 'locale', `content_drafts`.`locale`, 'action', `content_drafts`.`action`, 'content_type', `content_drafts`.`content_type`, 'generation_mode', `content_drafts`.`generation_mode`, 'title', `content_drafts`.`title`, 'excerpt', `content_drafts`.`excerpt`, 'body_markdown', `content_drafts`.`body_markdown`, 'body_hash', `content_drafts`.`body_hash`, 'word_count', `content_drafts`.`word_count`, 'max_prior_similarity', `content_drafts`.`max_prior_similarity`, 'provider', `content_drafts`.`provider`, 'model_name', `content_drafts`.`model_name`, 'review_status', `content_drafts`.`review_status`, 'publication_status', `content_drafts`.`publication_status`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_drafts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `parent` FROM `content_drafts` AS `content_drafts` WHERE (`content_drafts`.`id` = CAST(app_json_scalar_text(app_json_get(`e`, 'draft_id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((app_json_scalar_text(app_json_get(`e`, 'action')) <> 'regenerate') OR (NEW.`request_kind` <> 'property')) OR (NEW.`property_snapshot_id` <> CAST(app_json_scalar_text(app_json_get(`e`, 'property_snapshot_id')) AS SIGNED))) OR (NEW.`locale` <> app_json_scalar_text(app_json_get(`parent`, 'locale')))) OR (NEW.`editorial_revision_id` IS NOT NULL)) OR (NEW.`created_at` < app_timestamp(app_json_scalar_text(app_json_get(`e`, 'created_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial generation must preserve its exact authorized review event';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_assessed_research_finalization_insert` BEFORE INSERT ON `destination_research_finalizations` FOR EACH ROW
guard_body: BEGIN
DECLARE `a` JSON;
DECLARE `s` JSON;
DECLARE `r` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `s` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_states`.`id`, 'destination_id', `destination_research_states`.`destination_id`, 'status', `destination_research_states`.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', `destination_research_states`.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', `destination_research_states`.`fallback_status`, 'failure_count', `destination_research_states`.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', `destination_research_states`.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_states`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', `destination_research_states`.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', `destination_research_states`.`assessment_verification_id`, 'fallback_execution_id', `destination_research_states`.`fallback_execution_id`) INTO `s` FROM `destination_research_states` AS `destination_research_states` WHERE (`destination_research_states`.`destination_id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_assessments`.`id`, 'verification_id', `destination_evidence_assessments`.`verification_id`, 'destination_id', `destination_evidence_assessments`.`destination_id`, 'discovery_id', `destination_evidence_assessments`.`discovery_id`, 'research_run_id', `destination_evidence_assessments`.`research_run_id`, 'phase', `destination_evidence_assessments`.`phase`, 'status', `destination_evidence_assessments`.`status`, 'ownership_token', `destination_evidence_assessments`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_assessments`.`failure_count`, 'attempt_count', `destination_evidence_assessments`.`attempt_count`, 'verified_claim_count', `destination_evidence_assessments`.`verified_claim_count`, 'distinct_claim_count', `destination_evidence_assessments`.`distinct_claim_count`, 'exact_repeat_claim_count', `destination_evidence_assessments`.`exact_repeat_claim_count`, 'semantic_repeat_claim_count', `destination_evidence_assessments`.`semantic_repeat_claim_count`, 'baseline_claim_count', `destination_evidence_assessments`.`baseline_claim_count`, 'new_nonmeaningful_claim_count', `destination_evidence_assessments`.`new_nonmeaningful_claim_count`, 'new_meaningful_claim_count', `destination_evidence_assessments`.`new_meaningful_claim_count`, 'usable_evidence_count', `destination_evidence_assessments`.`usable_evidence_count`, 'meaningful_change_detected', CAST(IF(`destination_evidence_assessments`.`meaningful_change_detected` IS NULL, 'null', IF(`destination_evidence_assessments`.`meaningful_change_detected`, 'true', 'false')) AS JSON), 'outcome', `destination_evidence_assessments`.`outcome`, 'evidence_references', CAST(`destination_evidence_assessments`.`evidence_references` AS JSON), 'assessor_version', `destination_evidence_assessments`.`assessor_version`, 'model_provider', `destination_evidence_assessments`.`model_provider`, 'model_name', `destination_evidence_assessments`.`model_name`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `a` FROM `destination_evidence_assessments` AS `destination_evidence_assessments` WHERE (`destination_evidence_assessments`.`id` = NEW.`assessment_id`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `r` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_runs`.`id`, 'destination_id', `destination_research_runs`.`destination_id`, 'run_token', `destination_research_runs`.`run_token`, 'status', `destination_research_runs`.`status`, 'research_mode', `destination_research_runs`.`research_mode`, 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'primary_usable_evidence_count', `destination_research_runs`.`primary_usable_evidence_count`, 'primary_provider', `destination_research_runs`.`primary_provider`, 'fallback_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`fallback_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`fallback_window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`fallback_window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_provider', `destination_research_runs`.`fallback_provider`, 'usable_evidence_count', `destination_research_runs`.`usable_evidence_count`, 'meaningful_change_detected', CAST(IF(`destination_research_runs`.`meaningful_change_detected` IS NULL, 'null', IF(`destination_research_runs`.`meaningful_change_detected`, 'true', 'false')) AS JSON), 'evidence_references', CAST(`destination_research_runs`.`evidence_references` AS JSON), 'failure_code', `destination_research_runs`.`failure_code`, 'failure_message', `destination_research_runs`.`failure_message`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'research_scope', `destination_research_runs`.`research_scope`, 'superseded_by_discovery_id', `destination_research_runs`.`superseded_by_discovery_id`, 'superseded_from_status', `destination_research_runs`.`superseded_from_status`, 'superseded_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_runs`.`superseded_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'evidence_recovery_id', `destination_research_runs`.`evidence_recovery_id`) INTO `r` FROM `destination_research_runs` AS `destination_research_runs` WHERE (`destination_research_runs`.`id` = NEW.`research_run_id`) LIMIT 1;
END;
IF ((((((((((((((((CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED) IS NULL) OR (CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED) IS NULL)) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (CAST(app_json_scalar_text(app_json_get(`a`, 'destination_id')) AS SIGNED) <> NEW.`destination_id`)) OR (CAST(app_json_scalar_text(app_json_get(`a`, 'research_run_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) OR (CAST(app_json_scalar_text(app_json_get(`a`, 'verification_id')) AS SIGNED) <> NEW.`verification_id`)) OR (app_json_scalar_text(app_json_get(`s`, 'status')) <> 'awaiting_assessment')) OR (CAST(app_json_scalar_text(app_json_get(`s`, 'assessment_verification_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'verification_id')) AS SIGNED))) OR (app_timestamp(app_json_scalar_text(app_json_get(`s`, 'started_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`r`, 'started_at'))))) OR NOT (NEW.`fallback_execution_id` <=> CAST(app_json_scalar_text(app_json_get(`s`, 'fallback_execution_id')) AS SIGNED))) OR (NEW.`usable_evidence_count` <> CAST(app_json_scalar_text(app_json_get(`a`, 'usable_evidence_count')) AS SIGNED))) OR (NEW.`meaningful_change_detected` <> app_json_boolean(app_json_get(`a`, 'meaningful_change_detected')))) OR NOT (NEW.`evidence_references` <=> app_json_get(`a`, 'evidence_references'))) OR (NEW.`completed_at` < app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))))) OR NOT (NEW.`initial_researched_at` <=> COALESCE(app_timestamp(app_json_scalar_text(app_json_get(`s`, 'initial_researched_at'))), NEW.`completed_at`))) OR NOT (NEW.`last_meaningful_change_at` <=> ((CASE WHEN app_json_boolean(app_json_get(`a`, 'meaningful_change_detected')) THEN NEW.`completed_at` ELSE app_timestamp(app_json_scalar_text(app_json_get(`s`, 'last_meaningful_change_at'))) END)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Finalization requires exact current completed assessment-derived result';
END IF;
IF (app_json_scalar_text(app_json_get(`a`, 'phase')) = 'primary') THEN
IF (((NEW.`fallback_execution_id` IS NOT NULL) OR EXISTS (SELECT 1 AS `value` FROM `destination_research_fallbacks` AS `destination_research_fallbacks` WHERE (`destination_research_fallbacks`.`research_run_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED)))) OR ((((app_json_scalar_text(app_json_get(`r`, 'research_scope')) = 'recent_changes') AND (CAST(app_json_scalar_text(app_json_get(`a`, 'usable_evidence_count')) AS SIGNED) = 0)) AND (app_timestamp(app_json_scalar_text(app_json_get(`s`, 'initial_researched_at'))) <= (app_timestamp(app_json_scalar_text(app_json_get(`r`, 'started_at'))) - INTERVAL 7 DAY))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Eligible primary assessment must complete controlled fallback before finalization';
END IF;
ELSEIF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_fallbacks` AS `f` JOIN `destination_research_discoveries` AS `d` ON (`d`.`fallback_execution_id` = `f`.`id`) WHERE ((((`f`.`id` = NEW.`fallback_execution_id`) AND (`f`.`status` = 'completed')) AND (`f`.`research_run_id` = CAST(app_json_scalar_text(app_json_get(`r`, 'id')) AS SIGNED))) AND (`d`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'discovery_id')) AS SIGNED))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback finalization requires its exact assessed fallback discovery';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_assessed_research_finalization_delete` BEFORE DELETE ON `destination_research_finalizations` FOR EACH ROW
guard_body: BEGIN
DECLARE `a` JSON;
DECLARE `s` JSON;
DECLARE `r` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research finalization audit is immutable';
END$$

CREATE TRIGGER `protect_assessed_research_finalization_update` BEFORE UPDATE ON `destination_research_finalizations` FOR EACH ROW
guard_body: BEGIN
DECLARE `a` JSON;
DECLARE `s` JSON;
DECLARE `r` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research finalization audit is immutable';
END$$

CREATE TRIGGER `protect_assessment_completion_input_update` BEFORE UPDATE ON `destination_evidence_assessments` FOR EACH ROW
guard_body: BEGIN
DECLARE `expected_references` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`status` = 'completed') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `t` JOIN `destination_evidence_assessment_inputs` AS `i` ON ((`i`.`attempt_id` = `t`.`id`) AND (`i`.`input_token` = `t`.`input_token`)) WHERE (((((`t`.`assessment_id` = NEW.`id`) AND (`t`.`ownership_token` = OLD.`ownership_token`)) AND (`t`.`attempt_number` = NEW.`attempt_count`)) AND (`t`.`status` = 'completed')) AND (`i`.`assessor_version` = NEW.`assessor_version`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment completion requires immutable exact input and completed attempt';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected_references` = NULL;
END;
SET `_found` = TRUE;
SELECT COALESCE(app_json_array_aggregate(GROUP_CONCAT(COALESCE(JSON_QUOTE(`refs`.`canonical_url`), 'null') ORDER BY (`refs`.`canonical_url` IS NULL) ASC, `refs`.`canonical_url` ASC SEPARATOR ','), COUNT(*), COALESCE(SUM(OCTET_LENGTH(COALESCE(JSON_QUOTE(`refs`.`canonical_url`), 'null'))),0) + GREATEST(COUNT(*) - 1,0)), JSON_ARRAY()) AS `value` INTO `expected_references` FROM (SELECT DISTINCT `s`.`canonical_url` AS `canonical_url` FROM `destination_source_evidence` AS `s` JOIN `destination_evidence_claims` AS `c` ON (`c`.`source_evidence_id` = `s`.`id`) WHERE ((`c`.`verification_id` = NEW.`verification_id`) AND (`s`.`verification_status` = 'verified')) ORDER BY (`s`.`canonical_url` IS NULL) ASC, `s`.`canonical_url` ASC LIMIT 100) AS `refs` LIMIT 1;
END;
IF NOT (NEW.`evidence_references` <=> `expected_references`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment references must derive from exact verified source evidence';
END IF;
IF ((NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_claims` AS `destination_evidence_assessment_claims` WHERE ((`destination_evidence_assessment_claims`.`assessment_id` = NEW.`id`) AND (`destination_evidence_assessment_claims`.`decision_method` = 'model_assisted')))) AND (((NEW.`model_provider` IS NOT NULL) OR (NEW.`model_name` IS NOT NULL)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Deterministic assessment cannot claim model provenance';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_assessment_decision_input_insert` BEFORE INSERT ON `destination_evidence_assessment_claims` FOR EACH ROW
guard_body: BEGIN
DECLARE `allowed` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `allowed` = NULL;
END;
SET `_found` = TRUE;
SELECT `destination_evidence_assessment_inputs`.`allowed_prior_ids` AS `allowed_prior_ids` INTO `allowed` FROM `destination_evidence_assessment_inputs` AS `destination_evidence_assessment_inputs` WHERE (`destination_evidence_assessment_inputs`.`attempt_id` = NEW.`attempt_id`) LIMIT 1;
END;
IF (`allowed` IS NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment decision requires bound input manifest';
END IF;
IF NOT (NEW.`reason_code` <=> ((CASE NEW.`classification` WHEN 'baseline_fact' THEN 'baseline_scope' WHEN 'exact_repeat' THEN 'exact_prior_hash' WHEN 'semantic_repeat' THEN 'semantic_prior_match' WHEN 'new_nonmeaningful' THEN 'new_low_materiality' WHEN 'new_meaningful' THEN 'new_material_change' END))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment reason must follow controlled classification';
END IF;
IF ((NEW.`decision_method` = 'model_assisted') AND (((NOT (app_json_has_keys(`allowed`, JSON_ARRAY(CAST(NEW.`evidence_claim_id` AS CHAR)), TRUE))) OR (((NEW.`classification` = 'semantic_repeat') AND (NOT COALESCE(JSON_CONTAINS((app_json_get(`allowed`, CAST(NEW.`evidence_claim_id` AS CHAR))), JSON_ARRAY(NEW.`matched_prior_claim_id`)), FALSE))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Model decision must use its exact supplied current and prior IDs';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_assessment_input_identity_insert` BEFORE INSERT ON `destination_evidence_assessment_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`input_token` IS NOT NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Input identity binds at execution start';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_assessment_input_identity_update` BEFORE UPDATE ON `destination_evidence_assessment_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF NOT (OLD.`input_token` <=> NEW.`input_token`) THEN
IF (((((OLD.`input_token` IS NOT NULL) OR (OLD.`executing_at` IS NOT NULL)) OR (NEW.`executing_at` IS NULL)) OR (NEW.`status` <> 'running')) OR (NEW.`input_token` IS NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment input identity is immutable';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_assessment_input_manifest_insert` BEFORE INSERT ON `destination_evidence_assessment_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `current_id` LONGTEXT;
DECLARE `prior_ids` JSON;
DECLARE `prior_id` JSON;
DECLARE `a` JSON;
DECLARE `v` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `t` JOIN `destination_evidence_assessments` AS `active` ON (`active`.`id` = `t`.`assessment_id`) JOIN `destination_research_states` AS `s` ON (`s`.`destination_id` = `active`.`destination_id`) WHERE ((((((((((`t`.`id` = NEW.`attempt_id`) AND (`t`.`input_token` = NEW.`input_token`)) AND (`t`.`status` = 'running')) AND (`active`.`status` = 'running')) AND (`active`.`ownership_token` = `t`.`ownership_token`)) AND (`active`.`executing_at` IS NOT NULL)) AND (`t`.`executing_at` IS NOT NULL)) AND (`active`.`lease_expires_at` > UTC_TIMESTAMP(6))) AND (`s`.`status` = 'awaiting_assessment')) AND (`s`.`assessment_verification_id` = `active`.`verification_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment manifest requires exact current execution';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `parent`.`id`, 'verification_id', `parent`.`verification_id`, 'destination_id', `parent`.`destination_id`, 'discovery_id', `parent`.`discovery_id`, 'research_run_id', `parent`.`research_run_id`, 'phase', `parent`.`phase`, 'status', `parent`.`status`, 'ownership_token', `parent`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`parent`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`parent`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`parent`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`parent`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `parent`.`failure_count`, 'attempt_count', `parent`.`attempt_count`, 'verified_claim_count', `parent`.`verified_claim_count`, 'distinct_claim_count', `parent`.`distinct_claim_count`, 'exact_repeat_claim_count', `parent`.`exact_repeat_claim_count`, 'semantic_repeat_claim_count', `parent`.`semantic_repeat_claim_count`, 'baseline_claim_count', `parent`.`baseline_claim_count`, 'new_nonmeaningful_claim_count', `parent`.`new_nonmeaningful_claim_count`, 'new_meaningful_claim_count', `parent`.`new_meaningful_claim_count`, 'usable_evidence_count', `parent`.`usable_evidence_count`, 'meaningful_change_detected', CAST(IF(`parent`.`meaningful_change_detected` IS NULL, 'null', IF(`parent`.`meaningful_change_detected`, 'true', 'false')) AS JSON), 'outcome', `parent`.`outcome`, 'evidence_references', CAST(`parent`.`evidence_references` AS JSON), 'assessor_version', `parent`.`assessor_version`, 'model_provider', `parent`.`model_provider`, 'model_name', `parent`.`model_name`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`parent`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`parent`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`parent`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `a` FROM `destination_evidence_assessments` AS `parent` JOIN `destination_evidence_assessment_attempts` AS `t` ON (`t`.`assessment_id` = `parent`.`id`) WHERE (`t`.`id` = NEW.`attempt_id`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `v` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_verifications`.`id`, 'discovery_id', `destination_evidence_verifications`.`discovery_id`, 'destination_id', `destination_evidence_verifications`.`destination_id`, 'research_run_id', `destination_evidence_verifications`.`research_run_id`, 'geography_context', CAST(`destination_evidence_verifications`.`geography_context` AS JSON), 'status', `destination_evidence_verifications`.`status`, 'ownership_token', `destination_evidence_verifications`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_verifications`.`failure_count`, 'claim_count', `destination_evidence_verifications`.`claim_count`, 'error_code', `destination_evidence_verifications`.`error_code`, 'verified_source_count', `destination_evidence_verifications`.`verified_source_count`, 'rejected_source_count', `destination_evidence_verifications`.`rejected_source_count`, 'verified_claim_count', `destination_evidence_verifications`.`verified_claim_count`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `v` FROM `destination_evidence_verifications` AS `destination_evidence_verifications` WHERE (`destination_evidence_verifications`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'verification_id')) AS SIGNED)) LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM JSON_TABLE(JSON_KEYS(NEW.`allowed_prior_ids`), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_object_keys`) > 100) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment current inputs must remain bounded';
END IF;
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT * FROM JSON_TABLE(app_json_pairs(NEW.`allowed_prior_ids`), '$[*]' COLUMNS (`key` LONGTEXT PATH '$."key"' NULL ON EMPTY ERROR ON ERROR, `value` JSON PATH '$."value"' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_each`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `current_id`, `prior_ids`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
IF (NOT REGEXP_LIKE(`current_id`, '^[1-9][0-9]{0,17}$', 'c') OR (app_json_type(`prior_ids`) <> 'array')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid assessment input identifiers';
END IF;
IF ((JSON_LENGTH(`prior_ids`) > 12) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_claims` AS `c` WHERE (((`c`.`id` = app_integer(`current_id`, 'bigint')) AND (`c`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'verification_id')) AS SIGNED))) AND (`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'destination_id')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment input must be bounded exact verified current evidence';
END IF;
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT * FROM JSON_TABLE(`prior_ids`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `prior_id`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
IF (((app_json_type(`prior_id`) <> 'number') OR NOT REGEXP_LIKE(app_json_text(`prior_id`), '^[1-9][0-9]{0,17}$', 'c')) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_claims` AS `p` JOIN `destination_evidence_verifications` AS `pv` ON (`pv`.`id` = `p`.`verification_id`) WHERE (((((`p`.`id` = app_integer(app_json_text(`prior_id`), 'bigint')) AND (`p`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'destination_id')) AS SIGNED))) AND (`pv`.`status` = 'completed')) AND (ROW(`pv`.`completed_at`, `pv`.`id`) < ROW(app_timestamp(app_json_scalar_text(app_json_get(`v`, 'completed_at'))), CAST(app_json_scalar_text(app_json_get(`v`, 'id')) AS SIGNED)))) AND (`p`.`claim_hash` <> (SELECT `destination_evidence_claims`.`claim_hash` AS `claim_hash` FROM `destination_evidence_claims` AS `destination_evidence_claims` WHERE (`destination_evidence_claims`.`id` = app_integer(`current_id`, 'bigint')))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment prior input must be exact earlier verified same-destination different-hash evidence';
END IF;
END LOOP;
CLOSE `_cursor_2`;
END;
END LOOP;
CLOSE `_cursor_1`;
END;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_assessment_input_manifest_delete` BEFORE DELETE ON `destination_evidence_assessment_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `current_id` LONGTEXT;
DECLARE `prior_ids` JSON;
DECLARE `prior_id` JSON;
DECLARE `a` JSON;
DECLARE `v` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment input manifest is immutable';
END$$

CREATE TRIGGER `protect_assessment_input_manifest_update` BEFORE UPDATE ON `destination_evidence_assessment_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `current_id` LONGTEXT;
DECLARE `prior_ids` JSON;
DECLARE `prior_id` JSON;
DECLARE `a` JSON;
DECLARE `v` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment input manifest is immutable';
END$$

CREATE TRIGGER `protect_destination_evidence_assessment_insert` BEFORE INSERT ON `destination_evidence_assessments` FOR EACH ROW
guard_body: BEGIN
DECLARE `research_scope` varchar ( 30 );
DECLARE `stored_phase` varchar ( 20 );
DECLARE `expected_verified_claims` INT;
DECLARE `expected_distinct_claims` INT;
DECLARE `assessed_distinct_claims` INT;
DECLARE `assessed_supporting_claims` INT;
DECLARE `exact_count` INT;
DECLARE `semantic_count` INT;
DECLARE `baseline_count` INT;
DECLARE `new_nonmeaningful_count` INT;
DECLARE `new_meaningful_count` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((((NEW.`status` <> 'pending') OR (NEW.`failure_count` <> 0)) OR (NEW.`attempt_count` <> 0)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verifications` AS `v` JOIN `destination_research_discoveries` AS `d` ON (((`d`.`id` = `v`.`discovery_id`) AND (`d`.`destination_id` = `v`.`destination_id`)) AND (`d`.`research_run_id` = `v`.`research_run_id`)) JOIN `destination_research_runs` AS `r` ON ((`r`.`id` = `v`.`research_run_id`) AND (`r`.`destination_id` = `v`.`destination_id`)) JOIN `destination_research_states` AS `s` ON (`s`.`destination_id` = `v`.`destination_id`) WHERE ((((((((((`v`.`id` = NEW.`verification_id`) AND (`v`.`destination_id` = NEW.`destination_id`)) AND (`v`.`status` = 'completed')) AND (`d`.`id` = NEW.`discovery_id`)) AND (`d`.`verification_pending` = FALSE)) AND (`d`.`phase` = NEW.`phase`)) AND (`r`.`id` = NEW.`research_run_id`)) AND (`r`.`status` = 'awaiting_verification')) AND (`s`.`status` = 'awaiting_assessment')) AND (`s`.`assessment_verification_id` = `v`.`id`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment requires the exact completed assessment handoff';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_destination_evidence_assessment_delete` BEFORE DELETE ON `destination_evidence_assessments` FOR EACH ROW
guard_body: BEGIN
DECLARE `research_scope` varchar ( 30 );
DECLARE `stored_phase` varchar ( 20 );
DECLARE `expected_verified_claims` INT;
DECLARE `expected_distinct_claims` INT;
DECLARE `assessed_distinct_claims` INT;
DECLARE `assessed_supporting_claims` INT;
DECLARE `exact_count` INT;
DECLARE `semantic_count` INT;
DECLARE `baseline_count` INT;
DECLARE `new_nonmeaningful_count` INT;
DECLARE `new_meaningful_count` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment audit cannot be deleted';
END$$

CREATE TRIGGER `protect_destination_evidence_assessment_update` BEFORE UPDATE ON `destination_evidence_assessments` FOR EACH ROW
guard_body: BEGIN
DECLARE `research_scope` varchar ( 30 );
DECLARE `stored_phase` varchar ( 20 );
DECLARE `expected_verified_claims` INT;
DECLARE `expected_distinct_claims` INT;
DECLARE `assessed_distinct_claims` INT;
DECLARE `assessed_supporting_claims` INT;
DECLARE `exact_count` INT;
DECLARE `semantic_count` INT;
DECLARE `baseline_count` INT;
DECLARE `new_nonmeaningful_count` INT;
DECLARE `new_meaningful_count` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (OLD.`status` IN ('completed', 'exhausted')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Terminal evidence assessment is immutable';
END IF;
IF NOT (ROW(NEW.`verification_id`, NEW.`destination_id`, NEW.`discovery_id`, NEW.`research_run_id`, NEW.`phase`, NEW.`created_at`) <=> ROW(OLD.`verification_id`, OLD.`destination_id`, OLD.`discovery_id`, OLD.`research_run_id`, OLD.`phase`, OLD.`created_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment origin is immutable';
END IF;
IF ((((NEW.`failure_count` < OLD.`failure_count`) OR (NEW.`failure_count` > (OLD.`failure_count` + 1))) OR (NEW.`attempt_count` < OLD.`attempt_count`)) OR (NEW.`attempt_count` > (OLD.`attempt_count` + 1))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment accounting must be monotonic';
END IF;
IF ((NEW.`status` = 'running') AND (OLD.`status` <> 'running')) THEN
IF (((((((((((OLD.`status` NOT IN ('pending', 'retry_wait')) OR (NEW.`attempt_count` <> (OLD.`attempt_count` + 1))) OR (NEW.`failure_count` <> OLD.`failure_count`)) OR (NEW.`ownership_token` IS NULL)) OR (NEW.`claimed_at` IS NULL)) OR (NEW.`lease_expires_at` IS NULL)) OR (NEW.`lease_expires_at` <= NEW.`claimed_at`)) OR (NEW.`executing_at` IS NOT NULL)) OR (NEW.`retry_at` IS NOT NULL)) OR (NEW.`completed_at` IS NOT NULL)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `s` JOIN `destination_evidence_verifications` AS `v` ON ((`v`.`id` = `s`.`assessment_verification_id`) AND (`v`.`destination_id` = `s`.`destination_id`)) JOIN `destination_research_discoveries` AS `d` ON (((`d`.`id` = `v`.`discovery_id`) AND (`d`.`destination_id` = `v`.`destination_id`)) AND (`d`.`research_run_id` = `v`.`research_run_id`)) WHERE (((((((`s`.`destination_id` = NEW.`destination_id`) AND (`s`.`status` = 'awaiting_assessment')) AND (`v`.`id` = NEW.`verification_id`)) AND (`v`.`status` = 'completed')) AND (`d`.`id` = NEW.`discovery_id`)) AND (`d`.`verification_pending` = FALSE)) AND (`v`.`research_run_id` = NEW.`research_run_id`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid evidence assessment claim';
END IF;
LEAVE guard_body;
END IF;
IF ((OLD.`status` = 'running') AND (NEW.`status` = 'running')) THEN
IF (((((((((NOT (NEW.`ownership_token` <=> OLD.`ownership_token`) OR NOT (NEW.`claimed_at` <=> OLD.`claimed_at`)) OR NOT (NEW.`lease_expires_at` <=> OLD.`lease_expires_at`)) OR (NEW.`failure_count` <> OLD.`failure_count`)) OR (NEW.`attempt_count` <> OLD.`attempt_count`)) OR NOT (NEW.`retry_at` <=> OLD.`retry_at`)) OR NOT (NEW.`completed_at` <=> OLD.`completed_at`)) OR (OLD.`executing_at` IS NOT NULL)) OR (NEW.`executing_at` IS NULL)) OR (OLD.`lease_expires_at` <= UTC_TIMESTAMP(6))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment ownership cannot be replaced or restarted';
END IF;
LEAVE guard_body;
END IF;
IF ((OLD.`status` = 'running') AND (NEW.`status` IN ('retry_wait', 'exhausted'))) THEN
IF ((((((((NEW.`failure_count` <> (OLD.`failure_count` + 1)) OR (NEW.`attempt_count` <> OLD.`attempt_count`)) OR (NEW.`ownership_token` IS NOT NULL)) OR (NEW.`claimed_at` IS NOT NULL)) OR (NEW.`lease_expires_at` IS NOT NULL)) OR (NEW.`executing_at` IS NOT NULL)) OR (((NEW.`status` = 'retry_wait') AND ((((NEW.`retry_at` IS NULL) OR (NEW.`completed_at` IS NOT NULL)) OR (NEW.`failure_count` >= 3)))))) OR (((NEW.`status` = 'exhausted') AND ((((NEW.`retry_at` IS NOT NULL) OR (NEW.`completed_at` IS NULL)) OR (NEW.`failure_count` <> 3)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid evidence assessment failure transition';
END IF;
LEAVE guard_body;
END IF;
IF ((OLD.`status` = 'running') AND (NEW.`status` = 'completed')) THEN
IF ((((((((((OLD.`executing_at` IS NULL) OR (OLD.`lease_expires_at` <= UTC_TIMESTAMP(6))) OR (NEW.`failure_count` <> OLD.`failure_count`)) OR (NEW.`attempt_count` <> OLD.`attempt_count`)) OR (NEW.`ownership_token` IS NOT NULL)) OR (NEW.`claimed_at` IS NOT NULL)) OR (NEW.`lease_expires_at` IS NOT NULL)) OR (NEW.`executing_at` IS NOT NULL)) OR (NEW.`retry_at` IS NOT NULL)) OR (NEW.`completed_at` IS NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment completion requires live exact ownership';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `research_scope` = NULL;
SET `stored_phase` = NULL;
SET `expected_verified_claims` = NULL;
END;
SET `_found` = TRUE;
SELECT `r`.`research_scope` AS `research_scope`, `d`.`phase` AS `phase`, `v`.`verified_claim_count` AS `verified_claim_count` INTO `research_scope`, `stored_phase`, `expected_verified_claims` FROM `destination_evidence_verifications` AS `v` JOIN `destination_research_discoveries` AS `d` ON (((`d`.`id` = `v`.`discovery_id`) AND (`d`.`destination_id` = `v`.`destination_id`)) AND (`d`.`research_run_id` = `v`.`research_run_id`)) JOIN `destination_research_runs` AS `r` ON ((`r`.`id` = `v`.`research_run_id`) AND (`r`.`destination_id` = `v`.`destination_id`)) JOIN `destination_research_states` AS `s` ON (`s`.`destination_id` = `v`.`destination_id`) WHERE (((((((((`v`.`id` = NEW.`verification_id`) AND (`v`.`destination_id` = NEW.`destination_id`)) AND (`v`.`status` = 'completed')) AND (`d`.`id` = NEW.`discovery_id`)) AND (`d`.`verification_pending` = FALSE)) AND (`r`.`id` = NEW.`research_run_id`)) AND (`r`.`status` = 'awaiting_verification')) AND (`s`.`status` = 'awaiting_assessment')) AND (`s`.`assessment_verification_id` = `v`.`id`)) LIMIT 1;
END;
IF ((`research_scope` IS NULL) OR NOT (`stored_phase` <=> NEW.`phase`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment completion lost its exact handoff';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected_distinct_claims` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(DISTINCT `destination_evidence_claims`.`claim_hash`) AS `value` INTO `expected_distinct_claims` FROM `destination_evidence_claims` AS `destination_evidence_claims` WHERE (`destination_evidence_claims`.`verification_id` = NEW.`verification_id`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `assessed_distinct_claims` = NULL;
SET `assessed_supporting_claims` = NULL;
SET `exact_count` = NULL;
SET `semantic_count` = NULL;
SET `baseline_count` = NULL;
SET `new_nonmeaningful_count` = NULL;
SET `new_meaningful_count` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COALESCE(SUM(`destination_evidence_assessment_claims`.`supporting_claim_count`), 0) AS `value`, COUNT(CASE WHEN (`destination_evidence_assessment_claims`.`classification` = 'exact_repeat') THEN 1 END) AS `value`, COUNT(CASE WHEN (`destination_evidence_assessment_claims`.`classification` = 'semantic_repeat') THEN 1 END) AS `value`, COUNT(CASE WHEN (`destination_evidence_assessment_claims`.`classification` = 'baseline_fact') THEN 1 END) AS `value`, COUNT(CASE WHEN (`destination_evidence_assessment_claims`.`classification` = 'new_nonmeaningful') THEN 1 END) AS `value`, COUNT(CASE WHEN (`destination_evidence_assessment_claims`.`classification` = 'new_meaningful') THEN 1 END) AS `value` INTO `assessed_distinct_claims`, `assessed_supporting_claims`, `exact_count`, `semantic_count`, `baseline_count`, `new_nonmeaningful_count`, `new_meaningful_count` FROM `destination_evidence_assessment_claims` AS `destination_evidence_assessment_claims` WHERE (`destination_evidence_assessment_claims`.`assessment_id` = NEW.`id`) LIMIT 1;
END;
IF ((((((((NOT (NEW.`verified_claim_count` <=> `expected_verified_claims`) OR NOT (NEW.`distinct_claim_count` <=> `expected_distinct_claims`)) OR NOT (`assessed_distinct_claims` <=> `expected_distinct_claims`)) OR NOT (`assessed_supporting_claims` <=> `expected_verified_claims`)) OR NOT (NEW.`exact_repeat_claim_count` <=> `exact_count`)) OR NOT (NEW.`semantic_repeat_claim_count` <=> `semantic_count`)) OR NOT (NEW.`baseline_claim_count` <=> `baseline_count`)) OR NOT (NEW.`new_nonmeaningful_claim_count` <=> `new_nonmeaningful_count`)) OR NOT (NEW.`new_meaningful_claim_count` <=> `new_meaningful_count`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment completion requires complete exact claim accounting';
END IF;
IF (`research_scope` = 'baseline') THEN
IF ((((((((NEW.`phase` <> 'primary') OR (NEW.`outcome` <> 'baseline_complete')) OR NEW.`meaningful_change_detected`) OR (`exact_count` <> 0)) OR (`semantic_count` <> 0)) OR (`new_nonmeaningful_count` <> 0)) OR (`new_meaningful_count` <> 0)) OR (`baseline_count` <> `expected_distinct_claims`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Baseline assessment must remain baseline evidence';
END IF;
ELSEIF (`research_scope` = 'recent_changes') THEN
IF (`baseline_count` <> 0) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Recent assessment cannot classify baseline facts';
END IF;
IF (`new_meaningful_count` > 0) THEN
IF ((NEW.`outcome` <> 'meaningful_change') OR (NOT NEW.`meaningful_change_detected`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Meaningful assessment outcome must be evidence derived';
END IF;
ELSEIF ((`new_nonmeaningful_count` > 0)) THEN
IF ((NEW.`outcome` <> 'no_meaningful_change') OR NEW.`meaningful_change_detected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Nonmeaningful new evidence cannot claim a meaningful change';
END IF;
ELSE
IF ((NEW.`outcome` <> 'no_usable_evidence') OR NEW.`meaningful_change_detected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Repeat-only evidence must remain no usable evidence';
END IF;
END IF;
ELSE
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown assessment research scope';
END IF;
IF (EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_claims` AS `destination_evidence_assessment_claims` WHERE ((`destination_evidence_assessment_claims`.`assessment_id` = NEW.`id`) AND (`destination_evidence_assessment_claims`.`decision_method` = 'model_assisted'))) AND (((NEW.`model_provider` IS NULL) OR (NEW.`model_name` IS NULL)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Model-assisted assessment requires model provenance';
END IF;
LEAVE guard_body;
END IF;
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid evidence assessment transition';
END$$

CREATE TRIGGER `protect_destination_evidence_assessment_attempt_insert` BEFORE INSERT ON `destination_evidence_assessment_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((NEW.`status` <> 'running') OR (NEW.`executing_at` IS NOT NULL)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessments` AS `a` WHERE ((((((`a`.`id` = NEW.`assessment_id`) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = NEW.`ownership_token`)) AND (`a`.`attempt_count` = NEW.`attempt_number`)) AND (`a`.`claimed_at` = NEW.`claimed_at`)) AND (`a`.`lease_expires_at` = NEW.`lease_expires_at`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment attempt requires exact ownership';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_destination_evidence_assessment_attempt_delete` BEFORE DELETE ON `destination_evidence_assessment_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment attempt audit cannot be deleted';
END$$

CREATE TRIGGER `protect_destination_evidence_assessment_attempt_update` BEFORE UPDATE ON `destination_evidence_assessment_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (OLD.`status` <> 'running') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Terminal evidence assessment attempt is immutable';
END IF;
IF NOT (ROW(NEW.`assessment_id`, NEW.`ownership_token`, NEW.`attempt_number`, NEW.`claimed_at`, NEW.`lease_expires_at`, NEW.`created_at`) <=> ROW(OLD.`assessment_id`, OLD.`ownership_token`, OLD.`attempt_number`, OLD.`claimed_at`, OLD.`lease_expires_at`, OLD.`created_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment attempt provenance is immutable';
END IF;
IF (NEW.`status` = 'running') THEN
IF ((((OLD.`executing_at` IS NOT NULL) OR (NEW.`executing_at` IS NULL)) OR (NEW.`completed_at` IS NOT NULL)) OR (NEW.`failure_code` IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment attempt cannot restart execution';
END IF;
LEAVE guard_body;
END IF;
IF ((NEW.`status` NOT IN ('completed', 'failed', 'expired')) OR (NEW.`completed_at` IS NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid evidence assessment attempt transition';
END IF;
IF ((OLD.`executing_at` IS NOT NULL) AND NOT (NEW.`executing_at` <=> OLD.`executing_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence assessment attempt execution start is immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_destination_evidence_assessment_claim_insert` BEFORE INSERT ON `destination_evidence_assessment_claims` FOR EACH ROW
guard_body: BEGIN
DECLARE `current_claim` JSON;
DECLARE `current_verification` JSON;
DECLARE `research_scope` varchar ( 30 );
DECLARE `representative_id` BIGINT;
DECLARE `exact_support_count` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessments` AS `a` JOIN `destination_evidence_assessment_attempts` AS `t` ON (((`t`.`assessment_id` = `a`.`id`) AND (`t`.`ownership_token` = `a`.`ownership_token`)) AND (`t`.`attempt_number` = `a`.`attempt_count`)) WHERE ((((((((((`a`.`id` = NEW.`assessment_id`) AND (`a`.`verification_id` = NEW.`verification_id`)) AND (`a`.`destination_id` = NEW.`destination_id`)) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = NEW.`ownership_token`)) AND (`a`.`executing_at` IS NOT NULL)) AND (`a`.`lease_expires_at` > UTC_TIMESTAMP(6))) AND (`t`.`id` = NEW.`attempt_id`)) AND (`t`.`status` = 'running')) AND (`t`.`executing_at` IS NOT NULL)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment decision requires active exact ownership';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `current_claim` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_claims`.`id`, 'source_evidence_id', `destination_evidence_claims`.`source_evidence_id`, 'verification_id', `destination_evidence_claims`.`verification_id`, 'destination_id', `destination_evidence_claims`.`destination_id`, 'statement', `destination_evidence_claims`.`statement`, 'category', `destination_evidence_claims`.`category`, 'claim_hash', `destination_evidence_claims`.`claim_hash`, 'support_extract', `destination_evidence_claims`.`support_extract`, 'support_reference', `destination_evidence_claims`.`support_reference`, 'event_date', DATE_FORMAT(`destination_evidence_claims`.`event_date`, '%Y-%m-%d'), 'verified_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_claims`.`verified_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'verification_status', `destination_evidence_claims`.`verification_status`) INTO `current_claim` FROM `destination_evidence_claims` AS `destination_evidence_claims` WHERE (((`destination_evidence_claims`.`id` = NEW.`evidence_claim_id`) AND (`destination_evidence_claims`.`verification_id` = NEW.`verification_id`)) AND (`destination_evidence_claims`.`destination_id` = NEW.`destination_id`)) LIMIT 1;
END;
IF (((CAST(app_json_scalar_text(app_json_get(`current_claim`, 'id')) AS SIGNED) IS NULL) OR NOT (app_json_scalar_text(app_json_get(`current_claim`, 'claim_hash')) <=> NEW.`claim_hash`)) OR NOT (app_json_scalar_text(app_json_get(`current_claim`, 'category')) <=> NEW.`category`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment decision must reference its exact verified claim';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `representative_id` = NULL;
SET `exact_support_count` = NULL;
END;
SET `_found` = TRUE;
SELECT MIN(`destination_evidence_claims`.`id`) AS `value`, COUNT(*) AS `value` INTO `representative_id`, `exact_support_count` FROM `destination_evidence_claims` AS `destination_evidence_claims` WHERE (((`destination_evidence_claims`.`verification_id` = NEW.`verification_id`) AND (`destination_evidence_claims`.`destination_id` = NEW.`destination_id`)) AND (`destination_evidence_claims`.`claim_hash` = NEW.`claim_hash`)) LIMIT 1;
END;
IF ((NEW.`evidence_claim_id` <> `representative_id`) OR (NEW.`supporting_claim_count` <> `exact_support_count`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment claim representative and support count must be deterministic';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `current_verification` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_verifications`.`id`, 'discovery_id', `destination_evidence_verifications`.`discovery_id`, 'destination_id', `destination_evidence_verifications`.`destination_id`, 'research_run_id', `destination_evidence_verifications`.`research_run_id`, 'geography_context', CAST(`destination_evidence_verifications`.`geography_context` AS JSON), 'status', `destination_evidence_verifications`.`status`, 'ownership_token', `destination_evidence_verifications`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_verifications`.`failure_count`, 'claim_count', `destination_evidence_verifications`.`claim_count`, 'error_code', `destination_evidence_verifications`.`error_code`, 'verified_source_count', `destination_evidence_verifications`.`verified_source_count`, 'rejected_source_count', `destination_evidence_verifications`.`rejected_source_count`, 'verified_claim_count', `destination_evidence_verifications`.`verified_claim_count`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `current_verification` FROM `destination_evidence_verifications` AS `destination_evidence_verifications` WHERE (((`destination_evidence_verifications`.`id` = NEW.`verification_id`) AND (`destination_evidence_verifications`.`destination_id` = NEW.`destination_id`)) AND (`destination_evidence_verifications`.`status` = 'completed')) LIMIT 1;
END;
IF (CAST(app_json_scalar_text(app_json_get(`current_verification`, 'id')) AS SIGNED) IS NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment requires finalized verified evidence';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `research_scope` = NULL;
END;
SET `_found` = TRUE;
SELECT `r`.`research_scope` AS `research_scope` INTO `research_scope` FROM `destination_research_runs` AS `r` JOIN `destination_evidence_assessments` AS `a` ON ((`a`.`research_run_id` = `r`.`id`) AND (`a`.`destination_id` = `r`.`destination_id`)) WHERE (`a`.`id` = NEW.`assessment_id`) LIMIT 1;
END;
IF (`research_scope` = 'baseline') THEN
IF (((NEW.`classification` <> 'baseline_fact') OR (NEW.`decision_method` <> 'baseline_policy')) OR (NEW.`matched_prior_claim_id` IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Baseline evidence must remain baseline evidence';
END IF;
LEAVE guard_body;
END IF;
IF (`research_scope` <> 'recent_changes') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown assessment research scope';
END IF;
IF (NEW.`classification` = 'baseline_fact') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Recent evidence cannot be classified as baseline';
END IF;
IF (NEW.`classification` = 'exact_repeat') THEN
IF (((NEW.`matched_prior_claim_id` IS NULL) OR (NEW.`decision_method` <> 'exact_hash')) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_claims` AS `previous_claim` JOIN `destination_evidence_verifications` AS `previous_verification` ON (`previous_verification`.`id` = `previous_claim`.`verification_id`) WHERE ((((((`previous_claim`.`id` = NEW.`matched_prior_claim_id`) AND (`previous_claim`.`destination_id` = NEW.`destination_id`)) AND (`previous_claim`.`claim_hash` = NEW.`claim_hash`)) AND (`previous_verification`.`status` = 'completed')) AND (`previous_verification`.`id` <> NEW.`verification_id`)) AND (((`previous_verification`.`completed_at` < app_timestamp(app_json_scalar_text(app_json_get(`current_verification`, 'completed_at')))) OR (((`previous_verification`.`completed_at` = app_timestamp(app_json_scalar_text(app_json_get(`current_verification`, 'completed_at')))) AND (`previous_verification`.`id` < CAST(app_json_scalar_text(app_json_get(`current_verification`, 'id')) AS SIGNED)))))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Exact repeat requires exact prior finalized evidence';
END IF;
LEAVE guard_body;
END IF;
IF EXISTS (SELECT 1 AS `value` FROM `destination_evidence_claims` AS `previous_claim` JOIN `destination_evidence_verifications` AS `previous_verification` ON (`previous_verification`.`id` = `previous_claim`.`verification_id`) WHERE (((((`previous_claim`.`destination_id` = NEW.`destination_id`) AND (`previous_claim`.`claim_hash` = NEW.`claim_hash`)) AND (`previous_verification`.`status` = 'completed')) AND (`previous_verification`.`id` <> NEW.`verification_id`)) AND (((`previous_verification`.`completed_at` < app_timestamp(app_json_scalar_text(app_json_get(`current_verification`, 'completed_at')))) OR (((`previous_verification`.`completed_at` = app_timestamp(app_json_scalar_text(app_json_get(`current_verification`, 'completed_at')))) AND (`previous_verification`.`id` < CAST(app_json_scalar_text(app_json_get(`current_verification`, 'id')) AS SIGNED)))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Exact historical evidence cannot be classified as new';
END IF;
IF (NEW.`classification` = 'semantic_repeat') THEN
IF (((NEW.`matched_prior_claim_id` IS NULL) OR (NEW.`decision_method` <> 'model_assisted')) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_claims` AS `previous_claim` JOIN `destination_evidence_verifications` AS `previous_verification` ON (`previous_verification`.`id` = `previous_claim`.`verification_id`) WHERE ((((((`previous_claim`.`id` = NEW.`matched_prior_claim_id`) AND (`previous_claim`.`destination_id` = NEW.`destination_id`)) AND (`previous_claim`.`claim_hash` <> NEW.`claim_hash`)) AND (`previous_verification`.`status` = 'completed')) AND (`previous_verification`.`id` <> NEW.`verification_id`)) AND (((`previous_verification`.`completed_at` < app_timestamp(app_json_scalar_text(app_json_get(`current_verification`, 'completed_at')))) OR (((`previous_verification`.`completed_at` = app_timestamp(app_json_scalar_text(app_json_get(`current_verification`, 'completed_at')))) AND (`previous_verification`.`id` < CAST(app_json_scalar_text(app_json_get(`current_verification`, 'id')) AS SIGNED)))))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Semantic repeat requires bounded prior finalized evidence';
END IF;
LEAVE guard_body;
END IF;
IF (NEW.`classification` IN ('new_nonmeaningful', 'new_meaningful')) THEN
IF ((NEW.`decision_method` <> 'model_assisted') OR (NEW.`matched_prior_claim_id` IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'New evidence classification requires model-assisted current evidence';
END IF;
LEAVE guard_body;
END IF;
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid evidence assessment classification';
END$$

CREATE TRIGGER `protect_destination_evidence_assessment_claim_delete` BEFORE DELETE ON `destination_evidence_assessment_claims` FOR EACH ROW
guard_body: BEGIN
DECLARE `current_claim` JSON;
DECLARE `current_verification` JSON;
DECLARE `research_scope` varchar ( 30 );
DECLARE `representative_id` BIGINT;
DECLARE `exact_support_count` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Persisted evidence assessment decisions are immutable';
END$$

CREATE TRIGGER `protect_destination_evidence_assessment_claim_update` BEFORE UPDATE ON `destination_evidence_assessment_claims` FOR EACH ROW
guard_body: BEGIN
DECLARE `current_claim` JSON;
DECLARE `current_verification` JSON;
DECLARE `research_scope` varchar ( 30 );
DECLARE `representative_id` BIGINT;
DECLARE `exact_support_count` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Persisted evidence assessment decisions are immutable';
END$$

CREATE TRIGGER `protect_destination_research_claim_during_verification_insert` BEFORE INSERT ON `destination_research_runs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT `destination_research_states`.`id` AS `id` INTO `_discard` FROM `destination_research_states` AS `destination_research_states` WHERE (`destination_research_states`.`destination_id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
IF EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `destination_research_states` WHERE ((`destination_research_states`.`destination_id` = NEW.`destination_id`) AND (`destination_research_states`.`fallback_execution_id` IS NOT NULL))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unresolved fallback prevents a new research cycle';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT `destination_research_states`.`id` AS `id` INTO `_discard` FROM `destination_research_states` AS `destination_research_states` WHERE (`destination_research_states`.`destination_id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
IF (EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `destination_research_discoveries` WHERE ((`destination_research_discoveries`.`destination_id` = NEW.`destination_id`) AND `destination_research_discoveries`.`verification_pending`)) OR EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `destination_research_states` WHERE ((`destination_research_states`.`destination_id` = NEW.`destination_id`) AND (`destination_research_states`.`status` IN ('awaiting_verification', 'awaiting_assessment'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Verification waiting prevents a new source-discovery run';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_destination_research_discovery_insert` BEFORE INSERT ON `destination_research_discoveries` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`fallback_execution_id` IS NOT NULL) THEN
IF (((NEW.`phase` <> 'fallback') OR (NOT NEW.`verification_pending`)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_fallbacks` AS `f` JOIN `destination_research_fallback_attempts` AS `t` ON ((`t`.`fallback_id` = `f`.`id`) AND (`t`.`ownership_token` = `f`.`ownership_token`)) JOIN `destination_research_states` AS `s` ON (`s`.`destination_id` = `f`.`destination_id`) JOIN `destination_research_runs` AS `r` ON (`r`.`id` = `f`.`research_run_id`) WHERE (((((((((((((((`f`.`id` = NEW.`fallback_execution_id`) AND (`f`.`destination_id` = NEW.`destination_id`)) AND (`f`.`research_run_id` = NEW.`research_run_id`)) AND (`s`.`status` = 'awaiting_fallback')) AND (`s`.`fallback_execution_id` = `f`.`id`)) AND (`s`.`started_at` = `r`.`started_at`)) AND (`f`.`status` = 'running')) AND (`f`.`executing_at` IS NOT NULL)) AND (`f`.`lease_expires_at` > UTC_TIMESTAMP(6))) AND (NEW.`fallback_ownership_token` = `f`.`ownership_token`)) AND (`t`.`status` = 'running')) AND (`t`.`executing_at` = `f`.`executing_at`)) AND (`t`.`attempt_number` = `f`.`attempt_count`)) AND (NEW.`discovered_at` >= `f`.`executing_at`)) AND (`r`.`status` = 'awaiting_verification'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback discovery requires exact live independent authorization';
END IF;
LEAVE guard_body;
END IF;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_runs` AS `destination_research_runs` WHERE ((`destination_research_runs`.`id` = NEW.`research_run_id`) AND (`destination_research_runs`.`destination_id` = NEW.`destination_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research discovery must match its run destination';
END IF;
IF ((NOT NEW.`verification_pending`) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `s` JOIN `destination_research_runs` AS `r` ON (`r`.`run_token` = `s`.`run_token`) WHERE (((((((`s`.`destination_id` = NEW.`destination_id`) AND (`r`.`id` = NEW.`research_run_id`)) AND (`s`.`status` = 'running')) AND (`r`.`status` = 'running')) AND (`r`.`executing_at` IS NOT NULL)) AND (`s`.`lease_expires_at` > UTC_TIMESTAMP(6))) AND (((((NEW.`phase` = 'primary') AND (`r`.`fallback_started_at` IS NULL))) OR (((NEW.`phase` = 'fallback') AND (`r`.`fallback_started_at` IS NOT NULL))))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research discovery requires active execution ownership';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_destination_research_discovery_delete` BEFORE DELETE ON `destination_research_discoveries` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research discovery provenance cannot be deleted';
END$$

CREATE TRIGGER `protect_destination_research_discovery_update` BEFORE UPDATE ON `destination_research_discoveries` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((OLD.`verification_pending` AND (NOT NEW.`verification_pending`)) AND EXISTS (SELECT 1 AS `value` FROM `destination_evidence_recoveries` AS `e` JOIN `destination_research_states` AS `s` ON (`s`.`destination_id` = `e`.`destination_id`) WHERE (((((`e`.`discovery_id` = OLD.`id`) AND (`e`.`destination_id` = OLD.`destination_id`)) AND (`e`.`research_run_id` = OLD.`research_run_id`)) AND (`s`.`status` = 'awaiting_verification')) AND (`e`.`state_before` = JSON_OBJECT('id', `s`.`id`, 'destination_id', `s`.`destination_id`, 'status', `s`.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', `s`.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', `s`.`fallback_status`, 'failure_count', `s`.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', `s`.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', `s`.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', `s`.`assessment_verification_id`, 'fallback_execution_id', `s`.`fallback_execution_id`))))) THEN
IF NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'research_run_id', NEW.`research_run_id`, 'destination_id', NEW.`destination_id`, 'provider', NEW.`provider`, 'phase', NEW.`phase`, 'discovered_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`discovered_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'candidate_count', NEW.`candidate_count`, 'candidates', CAST(NEW.`candidates` AS JSON), 'provider_metadata', CAST(NEW.`provider_metadata` AS JSON), 'verification_pending', CAST(IF(NEW.`verification_pending` IS NULL, 'null', IF(NEW.`verification_pending`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_execution_id', NEW.`fallback_execution_id`, 'fallback_ownership_token', NEW.`fallback_ownership_token`), JSON_ARRAY('verification_pending'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'research_run_id', OLD.`research_run_id`, 'destination_id', OLD.`destination_id`, 'provider', OLD.`provider`, 'phase', OLD.`phase`, 'discovered_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`discovered_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'candidate_count', OLD.`candidate_count`, 'candidates', CAST(OLD.`candidates` AS JSON), 'provider_metadata', CAST(OLD.`provider_metadata` AS JSON), 'verification_pending', CAST(IF(OLD.`verification_pending` IS NULL, 'null', IF(OLD.`verification_pending`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_execution_id', OLD.`fallback_execution_id`, 'fallback_ownership_token', OLD.`fallback_ownership_token`), JSON_ARRAY('verification_pending')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'evidence recovery may only retire operational pending';
END IF;
LEAVE guard_body;
END IF;
IF NOT (ROW(NEW.`fallback_execution_id`, NEW.`fallback_ownership_token`) <=> ROW(OLD.`fallback_execution_id`, OLD.`fallback_ownership_token`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback discovery provenance is immutable';
END IF;
IF NOT (ROW(NEW.`research_run_id`, NEW.`destination_id`, NEW.`provider`, NEW.`phase`, NEW.`discovered_at`, NEW.`candidate_count`, NEW.`candidates`, NEW.`provider_metadata`, NEW.`created_at`) <=> ROW(OLD.`research_run_id`, OLD.`destination_id`, OLD.`provider`, OLD.`phase`, OLD.`discovered_at`, OLD.`candidate_count`, OLD.`candidates`, OLD.`provider_metadata`, OLD.`created_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research discovery provenance is immutable';
END IF;
IF (NOT OLD.`verification_pending`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research discovery acknowledgement is final';
END IF;
IF (NOT NEW.`verification_pending`) THEN
IF ((NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `s` JOIN `destination_evidence_verifications` AS `v` ON ((`v`.`id` = `s`.`assessment_verification_id`) AND (`v`.`destination_id` = `s`.`destination_id`)) WHERE ((((((`s`.`destination_id` = NEW.`destination_id`) AND (`s`.`status` = 'awaiting_assessment')) AND (`v`.`discovery_id` = NEW.`id`)) AND (`v`.`destination_id` = NEW.`destination_id`)) AND (`v`.`research_run_id` = NEW.`research_run_id`)) AND (`v`.`status` = 'completed')))) OR EXISTS (SELECT 1 AS `value` FROM `destination_research_runs` AS `r` WHERE (((`r`.`id` = NEW.`research_run_id`) AND (`r`.`destination_id` = NEW.`destination_id`)) AND (`r`.`status` = 'running')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research discovery must be handed off before acknowledgement';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_destination_research_run_history_delete` BEFORE DELETE ON `destination_research_runs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research run history cannot be deleted';
END$$

CREATE TRIGGER `protect_destination_research_run_history_update` BEFORE UPDATE ON `destination_research_runs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (OLD.`status` <> 'running') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Completed research run history is immutable';
END IF;
IF NOT (ROW(NEW.`destination_id`, NEW.`run_token`, NEW.`research_mode`, NEW.`research_scope`, NEW.`window_started_at`, NEW.`window_ended_at`, NEW.`started_at`, NEW.`created_at`) <=> ROW(OLD.`destination_id`, OLD.`run_token`, OLD.`research_mode`, OLD.`research_scope`, OLD.`window_started_at`, OLD.`window_ended_at`, OLD.`started_at`, OLD.`created_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research claim identity, scope and requested window are immutable';
END IF;
IF ((OLD.`executing_at` IS NOT NULL) AND NOT (NEW.`executing_at` <=> OLD.`executing_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Execution start is immutable';
END IF;
IF ((OLD.`fallback_started_at` IS NOT NULL) AND NOT (ROW(NEW.`fallback_started_at`, NEW.`fallback_window_started_at`, NEW.`fallback_window_ended_at`, NEW.`primary_usable_evidence_count`, NEW.`primary_provider`) <=> ROW(OLD.`fallback_started_at`, OLD.`fallback_window_started_at`, OLD.`fallback_window_ended_at`, OLD.`primary_usable_evidence_count`, OLD.`primary_provider`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback request and primary result are immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_destination_research_run_origin_insert` BEFORE INSERT ON `destination_research_runs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((NEW.`status` = 'awaiting_verification') AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `d` WHERE (((`d`.`research_run_id` = NEW.`id`) AND (`d`.`destination_id` = NEW.`destination_id`)) AND `d`.`verification_pending`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Awaiting verification requires a pending discovery owned by that exact research run';
END IF;
IF (NEW.`status` = 'superseded') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supersession must reconcile an existing active run';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_destination_research_run_origin_update` BEFORE UPDATE ON `destination_research_runs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((NEW.`status` = 'awaiting_verification') AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `d` WHERE (((`d`.`research_run_id` = NEW.`id`) AND (`d`.`destination_id` = NEW.`destination_id`)) AND `d`.`verification_pending`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Awaiting verification requires a pending discovery owned by that exact research run';
END IF;
IF (NEW.`status` = 'superseded') THEN
IF (((OLD.`status` <> 'running') OR NOT (NEW.`superseded_from_status` <=> OLD.`status`)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `d` WHERE ((((`d`.`id` = NEW.`superseded_by_discovery_id`) AND (`d`.`destination_id` = NEW.`destination_id`)) AND (`d`.`research_run_id` <> NEW.`id`)) AND `d`.`verification_pending`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supersession requires another originating run pending for the same destination';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_destination_research_wait_insert` BEFORE INSERT ON `destination_research_states` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`status` = 'awaiting_fallback') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback waiting cannot be bypassed or fabricated';
END IF;
IF (NEW.`fallback_execution_id` IS NOT NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback identity requires authorized transition';
END IF;
IF ((NEW.`status` = 'awaiting_assessment') AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verifications` AS `v` JOIN `destination_research_discoveries` AS `d` ON (`d`.`id` = `v`.`discovery_id`) WHERE ((`v`.`id` = NEW.`assessment_verification_id`) AND (`d`.`fallback_execution_id` <=> NEW.`fallback_execution_id`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Primary and fallback assessment handoffs cannot be interchanged';
END IF;
IF (NEW.`status` = 'awaiting_verification') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `d` WHERE (`d`.`destination_id` = NEW.`destination_id`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Verification waiting requires a persisted discovery';
END IF;
ELSEIF (NEW.`status` = 'awaiting_assessment') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment waiting must follow an existing verification workflow';
ELSE
IF (NEW.`assessment_verification_id` IS NOT NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment verification identity is only valid while awaiting assessment';
END IF;
IF EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `d` WHERE ((`d`.`destination_id` = NEW.`destination_id`) AND `d`.`verification_pending`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pending verification prevents another research state transition';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_destination_research_wait_update` BEFORE UPDATE ON `destination_research_states` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((OLD.`status` = 'awaiting_verification') AND (NEW.`status` = 'deferred')) AND EXISTS (SELECT 1 AS `value` FROM `destination_evidence_recoveries` AS `e` JOIN `destination_research_discoveries` AS `d` ON (`d`.`id` = `e`.`discovery_id`) WHERE (((((`e`.`destination_id` = OLD.`destination_id`) AND (`e`.`state_before` = JSON_OBJECT('id', OLD.`id`, 'destination_id', OLD.`destination_id`, 'status', OLD.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', OLD.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', OLD.`fallback_status`, 'failure_count', OLD.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', OLD.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', OLD.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', OLD.`assessment_verification_id`, 'fallback_execution_id', OLD.`fallback_execution_id`))) AND (NOT `d`.`verification_pending`)) AND (NEW.`retry_at` = `e`.`created_at`)) AND (NEW.`updated_at` = `e`.`created_at`)))) THEN
IF (((NEW.`fallback_execution_id` IS NOT NULL) OR (NEW.`fallback_status` <> 'not_evaluated')) OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'destination_id', NEW.`destination_id`, 'status', NEW.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', NEW.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', NEW.`fallback_status`, 'failure_count', NEW.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', NEW.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', NEW.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', NEW.`assessment_verification_id`, 'fallback_execution_id', NEW.`fallback_execution_id`), JSON_ARRAY('status', 'retry_at', 'fallback_execution_id', 'fallback_status', 'updated_at'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'destination_id', OLD.`destination_id`, 'status', OLD.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', OLD.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', OLD.`fallback_status`, 'failure_count', OLD.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', OLD.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', OLD.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', OLD.`assessment_verification_id`, 'fallback_execution_id', OLD.`fallback_execution_id`), JSON_ARRAY('status', 'retry_at', 'fallback_execution_id', 'fallback_status', 'updated_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'evidence recovery must preserve research history and counters';
END IF;
LEAVE guard_body;
END IF;
IF ((OLD.`status` = 'awaiting_assessment') AND (NEW.`status` = 'awaiting_fallback')) THEN
IF (((((NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_fallbacks` AS `f` JOIN `destination_evidence_assessments` AS `a` ON (`a`.`id` = `f`.`primary_assessment_id`) WHERE ((((`f`.`id` = NEW.`fallback_execution_id`) AND (`f`.`destination_id` = OLD.`destination_id`)) AND (`f`.`status` = 'pending')) AND (`a`.`verification_id` = OLD.`assessment_verification_id`)))) OR (OLD.`fallback_execution_id` IS NOT NULL)) OR (NEW.`assessment_verification_id` IS NOT NULL)) OR (NEW.`fallback_status` <> 'eligible')) OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'destination_id', NEW.`destination_id`, 'status', NEW.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', NEW.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', NEW.`fallback_status`, 'failure_count', NEW.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', NEW.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', NEW.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', NEW.`assessment_verification_id`, 'fallback_execution_id', NEW.`fallback_execution_id`), JSON_ARRAY('status', 'assessment_verification_id', 'fallback_execution_id', 'fallback_status', 'updated_at'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'destination_id', OLD.`destination_id`, 'status', OLD.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', OLD.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', OLD.`fallback_status`, 'failure_count', OLD.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', OLD.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', OLD.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', OLD.`assessment_verification_id`, 'fallback_execution_id', OLD.`fallback_execution_id`), JSON_ARRAY('status', 'assessment_verification_id', 'fallback_execution_id', 'fallback_status', 'updated_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback waiting requires the exact newly authorized primary assessment';
END IF;
LEAVE guard_body;
END IF;
IF ((OLD.`status` = 'awaiting_assessment') AND (NEW.`status` IN ('succeeded_changed', 'succeeded_no_change'))) THEN
IF ((((((((((((NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_finalizations` AS `f` WHERE ((((((((`f`.`destination_id` = OLD.`destination_id`) AND (`f`.`verification_id` = OLD.`assessment_verification_id`)) AND (`f`.`fallback_execution_id` <=> OLD.`fallback_execution_id`)) AND (`f`.`status` = NEW.`status`)) AND (`f`.`completed_at` = NEW.`last_researched_at`)) AND (`f`.`initial_researched_at` = NEW.`initial_researched_at`)) AND (`f`.`next_research_at` = NEW.`next_research_at`)) AND (`f`.`last_meaningful_change_at` <=> NEW.`last_meaningful_change_at`)))) OR (NEW.`assessment_verification_id` IS NOT NULL)) OR (NEW.`fallback_execution_id` IS NOT NULL)) OR (NEW.`failure_count` <> 0)) OR (NEW.`consecutive_unsuccessful_cycles` <> 0)) OR (NEW.`failed_at` IS NOT NULL)) OR (NEW.`failure_code` IS NOT NULL)) OR (NEW.`retry_at` IS NOT NULL)) OR (NEW.`run_token` IS NOT NULL)) OR (NEW.`lease_expires_at` IS NOT NULL)) OR NOT (NEW.`fallback_status` <=> ((CASE WHEN (OLD.`fallback_execution_id` IS NULL) THEN 'not_eligible' ELSE 'executed' END)))) OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'destination_id', NEW.`destination_id`, 'status', NEW.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', NEW.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', NEW.`fallback_status`, 'failure_count', NEW.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', NEW.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', NEW.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', NEW.`assessment_verification_id`, 'fallback_execution_id', NEW.`fallback_execution_id`), JSON_ARRAY('status', 'assessment_verification_id', 'fallback_execution_id', 'initial_researched_at', 'last_researched_at', 'next_research_at', 'last_meaningful_change_at', 'failure_count', 'consecutive_unsuccessful_cycles', 'failed_at', 'failure_code', 'retry_at', 'fallback_status', 'updated_at'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'destination_id', OLD.`destination_id`, 'status', OLD.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', OLD.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', OLD.`fallback_status`, 'failure_count', OLD.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', OLD.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', OLD.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', OLD.`assessment_verification_id`, 'fallback_execution_id', OLD.`fallback_execution_id`), JSON_ARRAY('status', 'assessment_verification_id', 'fallback_execution_id', 'initial_researched_at', 'last_researched_at', 'next_research_at', 'last_meaningful_change_at', 'failure_count', 'consecutive_unsuccessful_cycles', 'failed_at', 'failure_code', 'retry_at', 'fallback_status', 'updated_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Successful state requires exact atomic assessment finalization';
END IF;
LEAVE guard_body;
END IF;
IF ((OLD.`status` = 'awaiting_fallback') AND (NEW.`status` = 'awaiting_verification')) THEN
IF (((NOT (NEW.`fallback_execution_id` <=> OLD.`fallback_execution_id`) OR (NEW.`fallback_status` <> 'executed')) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_fallbacks` AS `f` JOIN `destination_research_discoveries` AS `d` ON (`d`.`fallback_execution_id` = `f`.`id`) WHERE ((((`f`.`id` = NEW.`fallback_execution_id`) AND (`f`.`destination_id` = NEW.`destination_id`)) AND (`f`.`status` = 'completed')) AND `d`.`verification_pending`)))) OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'destination_id', NEW.`destination_id`, 'status', NEW.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', NEW.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', NEW.`fallback_status`, 'failure_count', NEW.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', NEW.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', NEW.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', NEW.`assessment_verification_id`, 'fallback_execution_id', NEW.`fallback_execution_id`), JSON_ARRAY('status', 'fallback_status', 'updated_at'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'destination_id', OLD.`destination_id`, 'status', OLD.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', OLD.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', OLD.`fallback_status`, 'failure_count', OLD.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', OLD.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', OLD.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', OLD.`assessment_verification_id`, 'fallback_execution_id', OLD.`fallback_execution_id`), JSON_ARRAY('status', 'fallback_status', 'updated_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback handoff requires exact completed authorized discovery';
END IF;
LEAVE guard_body;
END IF;
IF ((NEW.`status` = 'awaiting_fallback') OR ((OLD.`status` = 'awaiting_fallback'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback waiting cannot be bypassed or fabricated';
END IF;
IF NOT (NEW.`fallback_execution_id` <=> OLD.`fallback_execution_id`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Current fallback identity cannot be replaced';
END IF;
IF ((OLD.`status` = 'awaiting_assessment') AND (NEW.`status` <> 'awaiting_assessment')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment waiting requires authorized fallback or finalization';
END IF;
IF ((NEW.`status` = 'awaiting_assessment') AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verifications` AS `v` JOIN `destination_research_discoveries` AS `d` ON (`d`.`id` = `v`.`discovery_id`) WHERE ((`v`.`id` = NEW.`assessment_verification_id`) AND (`d`.`fallback_execution_id` <=> NEW.`fallback_execution_id`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Primary and fallback assessment handoffs cannot be interchanged';
END IF;
IF (NEW.`status` = 'awaiting_verification') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `d` WHERE (`d`.`destination_id` = NEW.`destination_id`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Verification waiting requires a persisted discovery';
END IF;
IF NOT (ROW(NEW.`initial_researched_at`, NEW.`last_researched_at`, NEW.`next_research_at`, NEW.`last_meaningful_change_at`, NEW.`failure_count`, NEW.`consecutive_unsuccessful_cycles`, NEW.`failed_at`) <=> ROW(OLD.`initial_researched_at`, OLD.`last_researched_at`, OLD.`next_research_at`, OLD.`last_meaningful_change_at`, OLD.`failure_count`, OLD.`consecutive_unsuccessful_cycles`, OLD.`failed_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Verification waiting cannot change research cadence or retry budgets';
END IF;
ELSEIF (NEW.`status` = 'awaiting_assessment') THEN
IF (NEW.`assessment_verification_id` IS NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment waiting requires an exact evidence verification';
END IF;
IF (OLD.`status` NOT IN ('awaiting_verification', 'awaiting_assessment')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment waiting can only follow verification waiting';
END IF;
IF (OLD.`status` = 'awaiting_verification') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verifications` AS `v` JOIN `destination_research_discoveries` AS `d` ON (((`d`.`id` = `v`.`discovery_id`) AND (`d`.`destination_id` = `v`.`destination_id`)) AND (`d`.`research_run_id` = `v`.`research_run_id`)) WHERE ((((`v`.`id` = NEW.`assessment_verification_id`) AND (`v`.`destination_id` = NEW.`destination_id`)) AND (`v`.`status` = 'completed')) AND (`d`.`verification_pending` = TRUE)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment handoff requires the exact currently pending discovery verification';
END IF;
ELSE
IF NOT (NEW.`assessment_verification_id` <=> OLD.`assessment_verification_id`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment verification identity is immutable while waiting';
END IF;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verifications` AS `v` JOIN `destination_research_discoveries` AS `d` ON (((`d`.`id` = `v`.`discovery_id`) AND (`d`.`destination_id` = `v`.`destination_id`)) AND (`d`.`research_run_id` = `v`.`research_run_id`)) WHERE ((((`v`.`id` = NEW.`assessment_verification_id`) AND (`v`.`destination_id` = NEW.`destination_id`)) AND (`v`.`status` = 'completed')) AND (`d`.`verification_pending` = FALSE)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment waiting requires its exact completed acknowledged verification';
END IF;
END IF;
IF NOT (ROW(NEW.`initial_researched_at`, NEW.`last_researched_at`, NEW.`next_research_at`, NEW.`last_meaningful_change_at`, NEW.`failure_count`, NEW.`consecutive_unsuccessful_cycles`, NEW.`failed_at`, NEW.`failure_code`, NEW.`fallback_status`) <=> ROW(OLD.`initial_researched_at`, OLD.`last_researched_at`, OLD.`next_research_at`, OLD.`last_meaningful_change_at`, OLD.`failure_count`, OLD.`consecutive_unsuccessful_cycles`, OLD.`failed_at`, OLD.`failure_code`, OLD.`fallback_status`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment waiting cannot change research cadence or retry budgets';
END IF;
ELSE
IF (NEW.`assessment_verification_id` IS NOT NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment verification identity is only valid while awaiting assessment';
END IF;
IF (OLD.`status` = 'awaiting_assessment') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment waiting cannot be bypassed before an assessment execution contract exists';
END IF;
IF EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `d` WHERE ((`d`.`destination_id` = NEW.`destination_id`) AND `d`.`verification_pending`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pending verification prevents another research state transition';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_evidence_attempt_insert` BEFORE INSERT ON `destination_evidence_verification_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((NEW.`status` <> 'running') OR (NEW.`executing_at` IS NOT NULL)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verifications` AS `destination_evidence_verifications` WHERE ((((((`destination_evidence_verifications`.`id` = NEW.`verification_id`) AND (`destination_evidence_verifications`.`status` = 'running')) AND (`destination_evidence_verifications`.`ownership_token` = NEW.`ownership_token`)) AND (`destination_evidence_verifications`.`claim_count` = NEW.`claim_number`)) AND (`destination_evidence_verifications`.`claimed_at` = NEW.`claimed_at`)) AND (`destination_evidence_verifications`.`lease_expires_at` = NEW.`lease_expires_at`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence attempt requires exact verification ownership';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_evidence_attempt_delete` BEFORE DELETE ON `destination_evidence_verification_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence attempt audit cannot be deleted';
END$$

CREATE TRIGGER `protect_evidence_attempt_update` BEFORE UPDATE ON `destination_evidence_verification_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (OLD.`status` <> 'running') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Terminal evidence attempt is immutable';
END IF;
IF (NOT (ROW(NEW.`verification_id`, NEW.`ownership_token`, NEW.`claim_number`, NEW.`claimed_at`, NEW.`lease_expires_at`) <=> ROW(OLD.`verification_id`, OLD.`ownership_token`, OLD.`claim_number`, OLD.`claimed_at`, OLD.`lease_expires_at`)) OR (((OLD.`executing_at` IS NOT NULL) AND NOT (NEW.`executing_at` <=> OLD.`executing_at`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence attempt provenance is immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_evidence_claim_insert` BEFORE INSERT ON `destination_evidence_claims` FOR EACH ROW
guard_body: BEGIN
DECLARE `scope` varchar ( 30 );
DECLARE `window_start` DATETIME(6);
DECLARE `window_end` DATETIME(6);
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT `destination_evidence_verifications`.`id` AS `id` INTO `_discard` FROM `destination_evidence_verifications` AS `destination_evidence_verifications` WHERE (`destination_evidence_verifications`.`id` = NEW.`verification_id`) LIMIT 1 FOR UPDATE;
END;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_source_evidence` AS `e` JOIN `destination_evidence_verifications` AS `v` ON (`v`.`id` = `e`.`verification_id`) WHERE ((((((`e`.`id` = NEW.`source_evidence_id`) AND (`e`.`verification_status` = 'verified')) AND (`v`.`status` = 'running')) AND (`v`.`ownership_token` = `e`.`ownership_token`)) AND (`v`.`executing_at` IS NOT NULL)) AND (`v`.`lease_expires_at` > UTC_TIMESTAMP(6))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence claim requires an owned verified source';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `scope` = NULL;
SET `window_start` = NULL;
SET `window_end` = NULL;
END;
SET `_found` = TRUE;
SELECT `r`.`research_scope` AS `research_scope`, (CASE WHEN (`d`.`phase` = 'fallback') THEN COALESCE((SELECT `destination_research_fallbacks`.`window_started_at` AS `window_started_at` FROM `destination_research_fallbacks` AS `destination_research_fallbacks` WHERE (`destination_research_fallbacks`.`id` = `d`.`fallback_execution_id`)), `r`.`fallback_window_started_at`) ELSE `r`.`window_started_at` END) AS `value`, (CASE WHEN (`d`.`phase` = 'fallback') THEN COALESCE((SELECT `destination_research_fallbacks`.`window_ended_at` AS `window_ended_at` FROM `destination_research_fallbacks` AS `destination_research_fallbacks` WHERE (`destination_research_fallbacks`.`id` = `d`.`fallback_execution_id`)), `r`.`fallback_window_ended_at`) ELSE `r`.`window_ended_at` END) AS `value` INTO `scope`, `window_start`, `window_end` FROM `destination_source_evidence` AS `e` JOIN `destination_research_discoveries` AS `d` ON (`d`.`id` = `e`.`discovery_id`) JOIN `destination_research_runs` AS `r` ON (`r`.`id` = `d`.`research_run_id`) WHERE (`e`.`id` = NEW.`source_evidence_id`) LIMIT 1;
END;
IF ((`scope` = 'recent_changes') AND (((((NEW.`event_date` IS NULL) OR (`window_start` IS NULL)) OR (app_local_time(app_timestamp(NEW.`event_date`), 'UTC') < `window_start`)) OR (app_local_time((((app_timestamp(NEW.`event_date`) + INTERVAL 1 DAY) - INTERVAL 1 MICROSECOND)), 'UTC') > `window_end`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Recent evidence claim requires timing inside the exact originating window';
END IF;
IF ((SELECT COUNT(*) AS `value` FROM `destination_evidence_claims` AS `destination_evidence_claims` WHERE (`destination_evidence_claims`.`source_evidence_id` = NEW.`source_evidence_id`)) >= 3) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence claims must remain bounded';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_evidence_claim_delete` BEFORE DELETE ON `destination_evidence_claims` FOR EACH ROW
guard_body: BEGIN
DECLARE `scope` varchar ( 30 );
DECLARE `window_start` DATETIME(6);
DECLARE `window_end` DATETIME(6);
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Persisted evidence claims are immutable';
END$$

CREATE TRIGGER `protect_evidence_claim_update` BEFORE UPDATE ON `destination_evidence_claims` FOR EACH ROW
guard_body: BEGIN
DECLARE `scope` varchar ( 30 );
DECLARE `window_start` DATETIME(6);
DECLARE `window_end` DATETIME(6);
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Persisted evidence claims are immutable';
END$$

CREATE TRIGGER `protect_evidence_verification_insert` BEFORE INSERT ON `destination_evidence_verifications` FOR EACH ROW
guard_body: BEGIN
DECLARE `d` JSON;
DECLARE `expected_context` JSON;
DECLARE `consecutive_failures` INT;
DECLARE `source_failures` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `d` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_discoveries`.`id`, 'research_run_id', `destination_research_discoveries`.`research_run_id`, 'destination_id', `destination_research_discoveries`.`destination_id`, 'provider', `destination_research_discoveries`.`provider`, 'phase', `destination_research_discoveries`.`phase`, 'discovered_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_discoveries`.`discovered_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'candidate_count', `destination_research_discoveries`.`candidate_count`, 'candidates', CAST(`destination_research_discoveries`.`candidates` AS JSON), 'provider_metadata', CAST(`destination_research_discoveries`.`provider_metadata` AS JSON), 'verification_pending', CAST(IF(`destination_research_discoveries`.`verification_pending` IS NULL, 'null', IF(`destination_research_discoveries`.`verification_pending`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_discoveries`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_execution_id', `destination_research_discoveries`.`fallback_execution_id`, 'fallback_ownership_token', `destination_research_discoveries`.`fallback_ownership_token`) INTO `d` FROM `destination_research_discoveries` AS `destination_research_discoveries` WHERE (`destination_research_discoveries`.`id` = NEW.`discovery_id`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected_context` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('name', `destinations`.`name`, 'city', `destinations`.`city`, 'region', `destinations`.`region`, 'country', `destinations`.`country`, 'country_code', `destinations`.`country_code`) AS `value` INTO `expected_context` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1;
END;
IF ((((((NEW.`status` <> 'pending') OR (NEW.`claim_count` <> 0)) OR (NEW.`failure_count` <> 0)) OR NOT (NEW.`geography_context` <=> `expected_context`)) OR (NOT app_json_boolean(app_json_get(`d`, 'verification_pending')))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `destination_research_states` WHERE ((`destination_research_states`.`destination_id` = NEW.`destination_id`) AND (`destination_research_states`.`status` = 'awaiting_verification'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence verification requires the exact pending discovery context';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_evidence_verification_delete` BEFORE DELETE ON `destination_evidence_verifications` FOR EACH ROW
guard_body: BEGIN
DECLARE `d` JSON;
DECLARE `expected_context` JSON;
DECLARE `consecutive_failures` INT;
DECLARE `source_failures` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence verification audit cannot be deleted';
END$$

CREATE TRIGGER `protect_evidence_verification_update` BEFORE UPDATE ON `destination_evidence_verifications` FOR EACH ROW
guard_body: BEGIN
DECLARE `d` JSON;
DECLARE `expected_context` JSON;
DECLARE `consecutive_failures` INT;
DECLARE `source_failures` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `d` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_discoveries`.`id`, 'research_run_id', `destination_research_discoveries`.`research_run_id`, 'destination_id', `destination_research_discoveries`.`destination_id`, 'provider', `destination_research_discoveries`.`provider`, 'phase', `destination_research_discoveries`.`phase`, 'discovered_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_discoveries`.`discovered_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'candidate_count', `destination_research_discoveries`.`candidate_count`, 'candidates', CAST(`destination_research_discoveries`.`candidates` AS JSON), 'provider_metadata', CAST(`destination_research_discoveries`.`provider_metadata` AS JSON), 'verification_pending', CAST(IF(`destination_research_discoveries`.`verification_pending` IS NULL, 'null', IF(`destination_research_discoveries`.`verification_pending`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_discoveries`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_execution_id', `destination_research_discoveries`.`fallback_execution_id`, 'fallback_ownership_token', `destination_research_discoveries`.`fallback_ownership_token`) INTO `d` FROM `destination_research_discoveries` AS `destination_research_discoveries` WHERE (`destination_research_discoveries`.`id` = NEW.`discovery_id`) LIMIT 1;
END;
IF (OLD.`status` IN ('completed', 'exhausted')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Terminal evidence verification is immutable';
END IF;
IF NOT (ROW(NEW.`discovery_id`, NEW.`destination_id`, NEW.`research_run_id`, NEW.`geography_context`, NEW.`created_at`) <=> ROW(OLD.`discovery_id`, OLD.`destination_id`, OLD.`research_run_id`, OLD.`geography_context`, OLD.`created_at`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence verification origin is immutable';
END IF;
IF ((((NEW.`failure_count` < OLD.`failure_count`) OR (NEW.`failure_count` > (OLD.`failure_count` + 1))) OR (NEW.`claim_count` < OLD.`claim_count`)) OR (NEW.`claim_count` > (OLD.`claim_count` + 1))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence verification accounting must be monotonic';
END IF;
IF ((NEW.`status` = 'running') AND (OLD.`status` <> 'running')) THEN
IF (((((OLD.`status` NOT IN ('pending', 'retry_wait')) OR (NOT app_json_boolean(app_json_get(`d`, 'verification_pending')))) OR (NEW.`claim_count` <> (OLD.`claim_count` + 1))) OR (NEW.`claim_count` > (GREATEST(COALESCE(1, CAST(app_json_scalar_text(app_json_get(`d`, 'candidate_count')) AS SIGNED)), COALESCE(CAST(app_json_scalar_text(app_json_get(`d`, 'candidate_count')) AS SIGNED), 1)) * 12))) OR (NEW.`executing_at` IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid evidence verification claim';
END IF;
ELSEIF ((OLD.`status` = 'running') AND (NEW.`status` = 'running')) THEN
IF (((NOT (ROW(NEW.`ownership_token`, NEW.`claimed_at`, NEW.`lease_expires_at`, NEW.`claim_count`) <=> ROW(OLD.`ownership_token`, OLD.`claimed_at`, OLD.`lease_expires_at`, OLD.`claim_count`)) OR (OLD.`executing_at` IS NOT NULL)) OR (NEW.`executing_at` IS NULL)) OR (OLD.`lease_expires_at` <= UTC_TIMESTAMP(6))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence verifier ownership cannot be replaced or restarted';
END IF;
ELSEIF (NEW.`status` = 'completed') THEN
IF (((((((OLD.`status` <> 'running') OR (OLD.`executing_at` IS NULL)) OR (OLD.`lease_expires_at` <= UTC_TIMESTAMP(6))) OR (NEW.`verified_source_count` <> (SELECT COUNT(*) AS `value` FROM `destination_source_evidence` AS `destination_source_evidence` WHERE ((`destination_source_evidence`.`verification_id` = NEW.`id`) AND (`destination_source_evidence`.`verification_status` = 'verified'))))) OR (NEW.`rejected_source_count` <> (SELECT COUNT(*) AS `value` FROM `destination_source_evidence` AS `destination_source_evidence` WHERE ((`destination_source_evidence`.`verification_id` = NEW.`id`) AND (`destination_source_evidence`.`verification_status` = 'rejected'))))) OR ((NEW.`verified_source_count` + NEW.`rejected_source_count`) <> CAST(app_json_scalar_text(app_json_get(`d`, 'candidate_count')) AS SIGNED))) OR (NEW.`verified_claim_count` <> (SELECT COUNT(*) AS `value` FROM `destination_evidence_claims` AS `destination_evidence_claims` WHERE (`destination_evidence_claims`.`verification_id` = NEW.`id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence completion requires owned complete candidate results';
END IF;
ELSEIF ((OLD.`status` = 'running') AND (NEW.`status` IN ('pending', 'retry_wait', 'exhausted'))) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `consecutive_failures` = NULL;
SET `source_failures` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`a`.`error_code` IN ('source_fetch_unavailable', 'provider_missing_provenance', 'provider_malformed_response', 'provider_unsafe_response', 'provider_response_too_large', 'provider_invalid_response')) THEN 1 END) AS `value` INTO `consecutive_failures`, `source_failures` FROM `destination_evidence_verification_attempts` AS `a` WHERE (((`a`.`verification_id` = NEW.`id`) AND (`a`.`id` > COALESCE((SELECT MAX(`a2`.`id`) AS `value` FROM `destination_evidence_verification_attempts` AS `a2` WHERE ((`a2`.`verification_id` = NEW.`id`) AND (`a2`.`status` = 'completed'))), 0))) AND (`a`.`status` <> 'completed')) LIMIT 1;
END;
IF (NEW.`status` = 'pending') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `a` WHERE (((`a`.`verification_id` = NEW.`id`) AND (`a`.`ownership_token` = OLD.`ownership_token`)) AND (`a`.`status` = 'completed')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pending evidence verification requires a completed checkpoint';
END IF;
ELSEIF (NEW.`status` = 'retry_wait') THEN
IF ((`source_failures` >= 3) OR (`consecutive_failures` >= 12)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Three consecutive source failures or twelve consecutive failures must exhaust verification';
END IF;
ELSEIF (NEW.`status` = 'exhausted') THEN
IF ((`source_failures` < 3) AND (`consecutive_failures` < 12)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence verification exhaustion requires three consecutive source failures or twelve consecutive failures';
END IF;
END IF;
ELSE
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid evidence verification transition';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_owned_discovery_acknowledgement_update` BEFORE UPDATE ON `destination_research_discoveries` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((OLD.`verification_pending` AND (NOT NEW.`verification_pending`)) AND EXISTS (SELECT 1 AS `value` FROM `destination_evidence_recoveries` AS `e` JOIN `destination_research_states` AS `s` ON (`s`.`destination_id` = `e`.`destination_id`) WHERE (((((`e`.`discovery_id` = OLD.`id`) AND (`e`.`destination_id` = OLD.`destination_id`)) AND (`e`.`research_run_id` = OLD.`research_run_id`)) AND (`s`.`status` = 'awaiting_verification')) AND (`e`.`state_before` = JSON_OBJECT('id', `s`.`id`, 'destination_id', `s`.`destination_id`, 'status', `s`.`status`, 'initial_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`initial_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_researched_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`last_researched_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'next_research_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`next_research_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'last_meaningful_change_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`last_meaningful_change_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'run_token', `s`.`run_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_status', `s`.`fallback_status`, 'failure_count', `s`.`failure_count`, 'failed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`failed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_code', `s`.`failure_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`s`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'consecutive_unsuccessful_cycles', `s`.`consecutive_unsuccessful_cycles`, 'assessment_verification_id', `s`.`assessment_verification_id`, 'fallback_execution_id', `s`.`fallback_execution_id`))))) THEN
IF NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'research_run_id', NEW.`research_run_id`, 'destination_id', NEW.`destination_id`, 'provider', NEW.`provider`, 'phase', NEW.`phase`, 'discovered_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`discovered_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'candidate_count', NEW.`candidate_count`, 'candidates', CAST(NEW.`candidates` AS JSON), 'provider_metadata', CAST(NEW.`provider_metadata` AS JSON), 'verification_pending', CAST(IF(NEW.`verification_pending` IS NULL, 'null', IF(NEW.`verification_pending`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_execution_id', NEW.`fallback_execution_id`, 'fallback_ownership_token', NEW.`fallback_ownership_token`), JSON_ARRAY('verification_pending'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'research_run_id', OLD.`research_run_id`, 'destination_id', OLD.`destination_id`, 'provider', OLD.`provider`, 'phase', OLD.`phase`, 'discovered_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`discovered_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'candidate_count', OLD.`candidate_count`, 'candidates', CAST(OLD.`candidates` AS JSON), 'provider_metadata', CAST(OLD.`provider_metadata` AS JSON), 'verification_pending', CAST(IF(OLD.`verification_pending` IS NULL, 'null', IF(OLD.`verification_pending`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'fallback_execution_id', OLD.`fallback_execution_id`, 'fallback_ownership_token', OLD.`fallback_ownership_token`), JSON_ARRAY('verification_pending')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'evidence recovery may only retire operational pending';
END IF;
LEAVE guard_body;
END IF;
IF (OLD.`verification_pending` AND (NOT NEW.`verification_pending`)) THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verifications` AS `v` JOIN `destination_research_states` AS `s` ON (`s`.`destination_id` = `v`.`destination_id`) WHERE ((((((`v`.`discovery_id` = NEW.`id`) AND (`v`.`destination_id` = NEW.`destination_id`)) AND (`v`.`research_run_id` = NEW.`research_run_id`)) AND (`v`.`status` = 'completed')) AND (`s`.`status` = 'awaiting_assessment')) AND (`s`.`assessment_verification_id` = `v`.`id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Discovery acknowledgement requires its exact completed evidence verification';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_research_fallback_insert` BEFORE INSERT ON `destination_research_fallbacks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT `destination_research_states`.`id` AS `id` INTO `_discard` FROM `destination_research_states` AS `destination_research_states` WHERE (`destination_research_states`.`destination_id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
IF ((((NEW.`status` <> 'pending') OR (NEW.`attempt_count` <> 0)) OR (NEW.`failure_count` <> 0)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessments` AS `a` JOIN `destination_research_states` AS `s` ON (`s`.`destination_id` = `a`.`destination_id`) JOIN `destination_research_runs` AS `r` ON ((`r`.`id` = `a`.`research_run_id`) AND (`r`.`destination_id` = `a`.`destination_id`)) WHERE (((((((((((((((((((`a`.`id` = NEW.`primary_assessment_id`) AND (`a`.`destination_id` = NEW.`destination_id`)) AND (`r`.`id` = NEW.`research_run_id`)) AND (`a`.`phase` = 'primary')) AND (`a`.`status` = 'completed')) AND (`a`.`usable_evidence_count` = 0)) AND (`a`.`outcome` = 'no_usable_evidence')) AND (`r`.`research_scope` = 'recent_changes')) AND (`r`.`status` = 'awaiting_verification')) AND (`r`.`fallback_started_at` IS NULL)) AND (`s`.`status` = 'awaiting_assessment')) AND (`s`.`assessment_verification_id` = `a`.`verification_id`)) AND (`s`.`fallback_execution_id` IS NULL)) AND (`s`.`started_at` = `r`.`started_at`)) AND (`s`.`initial_researched_at` <= (`r`.`started_at` - INTERVAL 7 DAY))) AND (NEW.`authorized_at` >= `a`.`completed_at`)) AND (NEW.`window_started_at` = (`r`.`started_at` - INTERVAL 7 DAY))) AND (NEW.`window_ended_at` = `r`.`started_at`)) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_finalizations` AS `f` WHERE (`f`.`research_run_id` = `r`.`id`))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback requires exact current completed zero-new primary assessment and age policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_research_fallback_delete` BEFORE DELETE ON `destination_research_fallbacks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback authorization audit is immutable';
END$$

CREATE TRIGGER `protect_research_fallback_update` BEFORE UPDATE ON `destination_research_fallbacks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (OLD.`status` IN ('completed', 'exhausted')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Terminal fallback audit is immutable';
END IF;
IF (NOT (ROW(NEW.`destination_id`, NEW.`research_run_id`, NEW.`primary_assessment_id`, NEW.`authorized_at`, NEW.`window_started_at`, NEW.`window_ended_at`) <=> ROW(OLD.`destination_id`, OLD.`research_run_id`, OLD.`primary_assessment_id`, OLD.`authorized_at`, OLD.`window_started_at`, OLD.`window_ended_at`)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `destination_research_states` WHERE (((`destination_research_states`.`destination_id` = NEW.`destination_id`) AND (`destination_research_states`.`status` = 'awaiting_fallback')) AND (`destination_research_states`.`fallback_execution_id` = NEW.`id`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback must retain exact current authorization';
END IF;
IF ((NEW.`status` = 'running') AND (OLD.`status` IN ('pending', 'retry_wait'))) THEN
IF (((((NEW.`attempt_count` <> (OLD.`attempt_count` + 1)) OR (NEW.`failure_count` <> OLD.`failure_count`)) OR (NEW.`executing_at` IS NOT NULL)) OR (((OLD.`retry_at` IS NOT NULL) AND (NEW.`claimed_at` < OLD.`retry_at`)))) OR (NEW.`ownership_token` = (SELECT `destination_research_runs`.`run_token` AS `run_token` FROM `destination_research_runs` AS `destination_research_runs` WHERE (`destination_research_runs`.`id` = NEW.`research_run_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid new fallback ownership';
END IF;
ELSEIF ((NEW.`status` = 'running') AND (OLD.`status` = 'running')) THEN
IF ((((OLD.`executing_at` IS NOT NULL) OR (NEW.`executing_at` IS NULL)) OR (OLD.`lease_expires_at` <= UTC_TIMESTAMP(6))) OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'destination_id', NEW.`destination_id`, 'research_run_id', NEW.`research_run_id`, 'primary_assessment_id', NEW.`primary_assessment_id`, 'authorized_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`authorized_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'status', NEW.`status`, 'ownership_token', NEW.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', NEW.`attempt_count`, 'failure_count', NEW.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')), JSON_ARRAY('executing_at'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'destination_id', OLD.`destination_id`, 'research_run_id', OLD.`research_run_id`, 'primary_assessment_id', OLD.`primary_assessment_id`, 'authorized_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`authorized_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'status', OLD.`status`, 'ownership_token', OLD.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', OLD.`attempt_count`, 'failure_count', OLD.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')), JSON_ARRAY('executing_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback execution is one shot';
END IF;
ELSEIF ((OLD.`status` = 'running') AND (NEW.`status` IN ('retry_wait', 'exhausted'))) THEN
IF ((NEW.`failure_count` <> (OLD.`failure_count` + 1)) OR (NEW.`attempt_count` <> OLD.`attempt_count`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback retry accounting must be exact';
END IF;
ELSEIF ((OLD.`status` = 'running') AND (NEW.`status` = 'completed')) THEN
IF (((((OLD.`executing_at` IS NULL) OR (OLD.`lease_expires_at` <= UTC_TIMESTAMP(6))) OR (NEW.`failure_count` <> OLD.`failure_count`)) OR (NEW.`attempt_count` <> OLD.`attempt_count`)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `d` WHERE (((`d`.`fallback_execution_id` = NEW.`id`) AND (`d`.`fallback_ownership_token` = OLD.`ownership_token`)) AND `d`.`verification_pending`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback completion requires exact live discovery handoff';
END IF;
ELSE
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid fallback transition';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_research_fallback_attempt_insert` BEFORE INSERT ON `destination_research_fallback_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((NEW.`status` <> 'running') OR (NEW.`executing_at` IS NOT NULL)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_fallbacks` AS `f` WHERE ((((((`f`.`id` = NEW.`fallback_id`) AND (`f`.`status` = 'running')) AND (`f`.`ownership_token` = NEW.`ownership_token`)) AND (`f`.`attempt_count` = NEW.`attempt_number`)) AND (`f`.`claimed_at` = NEW.`claimed_at`)) AND (`f`.`lease_expires_at` = NEW.`lease_expires_at`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback attempt must match exact owner';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_research_fallback_attempt_delete` BEFORE DELETE ON `destination_research_fallback_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback attempt audit cannot be deleted';
END$$

CREATE TRIGGER `protect_research_fallback_attempt_update` BEFORE UPDATE ON `destination_research_fallback_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((((OLD.`status` <> 'running') OR NOT (ROW(NEW.`fallback_id`, NEW.`ownership_token`, NEW.`attempt_number`, NEW.`claimed_at`, NEW.`lease_expires_at`) <=> ROW(OLD.`fallback_id`, OLD.`ownership_token`, OLD.`attempt_number`, OLD.`claimed_at`, OLD.`lease_expires_at`))) OR (((OLD.`executing_at` IS NOT NULL) AND NOT (NEW.`executing_at` <=> OLD.`executing_at`)))) OR ((((OLD.`executing_at` IS NULL) AND (NEW.`status` <> 'running')) AND (NEW.`executing_at` IS NOT NULL)))) OR (((NEW.`status` = 'running') AND (((OLD.`executing_at` IS NOT NULL) OR (NEW.`executing_at` IS NULL)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback attempt provenance and execution are immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_source_evidence_insert` BEFORE INSERT ON `destination_source_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `candidate` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verifications` AS `v` JOIN `destination_evidence_verification_attempts` AS `a` ON ((`a`.`verification_id` = `v`.`id`) AND (`a`.`ownership_token` = `v`.`ownership_token`)) WHERE ((((((((`v`.`id` = NEW.`verification_id`) AND (`v`.`status` = 'running')) AND (`v`.`ownership_token` = NEW.`ownership_token`)) AND (`v`.`executing_at` IS NOT NULL)) AND (`v`.`lease_expires_at` > UTC_TIMESTAMP(6))) AND (`a`.`id` = NEW.`attempt_id`)) AND (`a`.`status` = 'running')) AND (`a`.`executing_at` IS NOT NULL)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence persistence requires active exact verifier ownership';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `candidate` = NULL;
END;
SET `_found` = TRUE;
SELECT app_json_get(`destination_research_discoveries`.`candidates`, NEW.`candidate_index`) AS `value` INTO `candidate` FROM `destination_research_discoveries` AS `destination_research_discoveries` WHERE (`destination_research_discoveries`.`id` = NEW.`discovery_id`) LIMIT 1;
END;
IF ((`candidate` IS NULL) OR (((NEW.`representation` <> 'invalid_candidate') AND NOT (NEW.`canonical_url` <=> app_split_part(app_json_scalar_text(app_json_get(`candidate`, 'source_url')), '#', 1))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence source must match its exact immutable candidate';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `protect_source_evidence_delete` BEFORE DELETE ON `destination_source_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `candidate` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Persisted evidence provenance is immutable';
END$$

CREATE TRIGGER `protect_source_evidence_update` BEFORE UPDATE ON `destination_source_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `candidate` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Persisted evidence provenance is immutable';
END$$

CREATE TRIGGER `provider_calls_immutable_delete` BEFORE DELETE ON `provider_calls` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `provider_calls_immutable_update` BEFORE UPDATE ON `provider_calls` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `research_recovery_immutable_delete` BEFORE DELETE ON `destination_research_recoveries` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `research_recovery_immutable_update` BEFORE UPDATE ON `destination_research_recoveries` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `retrospective_article_guard_insert` BEFORE INSERT ON `content_retrospective_articles` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `property_snapshots` AS `p` WHERE (((`p`.`id` = NEW.`property_snapshot_id`) AND (`p`.`source_system` = NEW.`source_system`)) AND (`p`.`source_property_id` = NEW.`source_property_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retrospective edition must bind its property';
END IF;
IF ((NEW.`attempt` > 1) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_retrospective_articles` AS `r` WHERE (((((`r`.`source_system` = NEW.`source_system`) AND (`r`.`source_property_id` = NEW.`source_property_id`)) AND (`r`.`edition_date` = NEW.`edition_date`)) AND (`r`.`attempt` = (NEW.`attempt` - 1))) AND (`r`.`status` = 'failed'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'a further attempt requires the previous attempt to have failed';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `retrospective_article_guard_delete` BEFORE DELETE ON `content_retrospective_articles` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'retrospective editions cannot be deleted';
END$$

CREATE TRIGGER `retrospective_article_guard_update` BEFORE UPDATE ON `content_retrospective_articles` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((((((((OLD.`status` <> 'pending') OR (NEW.`edition_date` <> OLD.`edition_date`)) OR (NEW.`created_at` <> OLD.`created_at`)) OR (NEW.`evidence_as_of` <> OLD.`evidence_as_of`)) OR (NEW.`evidence` <> OLD.`evidence`)) OR (NEW.`topic_key` <> OLD.`topic_key`)) OR (NEW.`property_snapshot_id` <> OLD.`property_snapshot_id`)) OR (NEW.`attempt` <> OLD.`attempt`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'finished editions and their dates and evidence are immutable';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `revision_seo_quality_context_insert` BEFORE INSERT ON `content_generation_contexts` FOR EACH ROW
guard_body: BEGIN
DECLARE `revision_id` BIGINT;
DECLARE `plan` JSON;
DECLARE `active_version` LONGTEXT;
DECLARE `plan_version` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `revision_id` = NULL;
END;
SET `_found` = TRUE;
SELECT `content_generation_requests`.`editorial_revision_id` AS `editorial_revision_id` INTO `revision_id` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`id` = NEW.`request_id`) LIMIT 1;
END;
IF (`revision_id` IS NULL) THEN
LEAVE guard_body;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plan` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `plan` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = NEW.`seo_plan_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plan_version` = NULL;
END;
SET `_found` = TRUE;
SELECT app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'version')) AS `value` INTO `plan_version` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`plan`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `active_version` = NULL;
END;
SET `_found` = TRUE;
SELECT app_json_scalar_text(app_json_get(`p`.`payload`, 'version')) AS `value` INTO `active_version` FROM `seo_content_planning_policy_state` AS `s` JOIN `seo_content_planning_policies` AS `p` ON (`p`.`id` = `s`.`policy_id`) WHERE `s`.`id` LIMIT 1;
END;
IF (NOT (CAST(app_json_scalar_text(app_json_get(`plan`, 'evaluation_id')) AS SIGNED) <=> (SELECT `seo_content_plan_evaluations`.`id` AS `id` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`editorial_revision_id` = `revision_id`) ORDER BY (`seo_content_plan_evaluations`.`id` IS NULL) DESC, `seo_content_plan_evaluations`.`id` DESC LIMIT 1)) OR (((`active_version` = 'seo-planning-v2') AND (`plan_version` = 'seo-planning-v1')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'generation must use the current locale-safe revision SEO plan';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `semantic_candidate_guard_insert` BEFORE INSERT ON `content_semantic_candidates` FOR EACH ROW
guard_body: BEGIN
DECLARE `manifest` JSON;
DECLARE `a` JSON;
DECLARE `e` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `manifest` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_generation_inputs`.`attempt_id`, 'evaluation_id', `content_generation_inputs`.`evaluation_id`, 'request_id', `content_generation_inputs`.`request_id`, 'input_token', `content_generation_inputs`.`input_token`, 'policy_id', `content_generation_inputs`.`policy_id`, 'property_snapshot_id', `content_generation_inputs`.`property_snapshot_id`, 'opportunity_id', `content_generation_inputs`.`opportunity_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_generation_inputs`.`payload` AS JSON), 'input_hash', `content_generation_inputs`.`input_hash`) INTO `manifest` FROM `content_generation_inputs` AS `content_generation_inputs` WHERE (`content_generation_inputs`.`attempt_id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF NOT (NEW.`input_hash` <=> app_json_scalar_text(app_json_get(`manifest`, 'input_hash'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'semantic audit input mismatch';
END IF;
SET `NEW`.`response` = `semantic_canonical_response`(NEW.`response`);
SET `NEW`.`response_hash` = SHA2(app_json_text(NEW.`response`), 256);
SET `NEW`.`scoped_units` = `semantic_scoped_units`(app_json_get(`manifest`, 'payload'), NEW.`response`);
SET `NEW`.`scoped_input_hash` = SHA2(app_json_text(NEW.`scoped_units`), 256);
IF (NEW.`purpose` = 'generation') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_attempts`.`id`, 'evaluation_id', `content_generation_attempts`.`evaluation_id`, 'ownership_token', `content_generation_attempts`.`ownership_token`, 'attempt_number', `content_generation_attempts`.`attempt_number`, 'status', `content_generation_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_generation_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_generation_attempts`.`reason_code`) INTO `a` FROM `content_generation_attempts` AS `content_generation_attempts` WHERE (`content_generation_attempts`.`id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_generation_evaluations`.`id`, 'request_id', `content_generation_evaluations`.`request_id`, 'destination_id', `content_generation_evaluations`.`destination_id`, 'status', `content_generation_evaluations`.`status`, 'ownership_token', `content_generation_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_generation_evaluations`.`attempt_count`, 'failure_count', `content_generation_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_generation_evaluations`.`reason_code`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_generation_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `e` FROM `content_generation_evaluations` AS `content_generation_evaluations` WHERE (`content_generation_evaluations`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'evaluation_id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running') OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running')) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (NEW.`verifier_policy` <=> app_json_get(app_json_get(app_json_get(`manifest`, 'payload'), 'policy'), 'semantic_grounding'))) OR (NEW.`verifier_policy` IS NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'semantic candidate requires owned attempt and frozen verifier policy';
END IF;
ELSE
IF ((NOT EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `content_drafts` WHERE ((`content_drafts`.`id` = NEW.`historical_draft_id`) AND (`content_drafts`.`attempt_id` = NEW.`attempt_id`)))) OR NOT (NEW.`response` <=> `semantic_canonical_response`(`semantic_draft_response`(NEW.`historical_draft_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'historical audit must match the original draft exactly';
END IF;
END IF;
IF ((((COALESCE(app_json_scalar_text(app_json_get(NEW.`verifier_policy`, 'version')), '') NOT IN ('closed-world-entailment-v1', 'closed-world-local-guide-v1')) OR NOT (app_json_scalar_text(app_json_get(NEW.`verifier_policy`, 'provider')) <=> 'anthropic')) OR NOT REGEXP_LIKE(COALESCE(app_json_scalar_text(app_json_get(NEW.`verifier_policy`, 'model')), ''), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c')) OR NOT REGEXP_LIKE(COALESCE(app_json_scalar_text(app_json_get(NEW.`verifier_policy`, 'prompt_hash')), ''), '^[0-9a-f]{64}$', 'c')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid semantic verifier policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `semantic_candidate_immutable_delete` BEFORE DELETE ON `content_semantic_candidates` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `semantic_candidate_immutable_update` BEFORE UPDATE ON `content_semantic_candidates` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `semantic_decision_guard_insert` BEFORE INSERT ON `content_semantic_decisions` FOR EACH ROW
guard_body: BEGIN
DECLARE `c` JSON;
DECLARE `u` JSON;
DECLARE `span` JSON;
DECLARE `idx` INT;
DECLARE `overall` LONGTEXT;
DECLARE `reason` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;
SET `idx` = 0;
SET `overall` = 'passed';
SET `reason` = NULL;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `c` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_semantic_candidates`.`id`, 'attempt_id', `content_semantic_candidates`.`attempt_id`, 'historical_draft_id', `content_semantic_candidates`.`historical_draft_id`, 'purpose', `content_semantic_candidates`.`purpose`, 'check_number', `content_semantic_candidates`.`check_number`, 'input_hash', `content_semantic_candidates`.`input_hash`, 'response', CAST(`content_semantic_candidates`.`response` AS JSON), 'response_hash', `content_semantic_candidates`.`response_hash`, 'verifier_policy', CAST(`content_semantic_candidates`.`verifier_policy` AS JSON), 'scoped_units', CAST(`content_semantic_candidates`.`scoped_units` AS JSON), 'scoped_input_hash', `content_semantic_candidates`.`scoped_input_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_semantic_candidates`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `c` FROM `content_semantic_candidates` AS `content_semantic_candidates` WHERE (`content_semantic_candidates`.`id` = NEW.`candidate_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (JSON_LENGTH(NEW.`unit_decisions`) <> JSON_LENGTH(app_json_get(`c`, 'scoped_units'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'semantic units incomplete';
END IF;
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(NEW.`unit_decisions`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `u`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
IF ((((NOT (app_json_type(`u`) <=> 'object') OR (NOT (app_json_has_keys(`u`, JSON_ARRAY('verdict', 'category', 'spans'), TRUE)))) OR ((app_json_remove(`u`, JSON_ARRAY('verdict', 'category', 'spans'))) <> JSON_OBJECT())) OR (COALESCE(app_json_scalar_text(app_json_get(`u`, 'verdict')), '') NOT IN ('passed', 'rejected', 'unavailable'))) OR NOT (app_json_type(app_json_get(`u`, 'spans')) <=> 'array')) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid semantic verdict';
END IF;
IF (app_json_scalar_text(app_json_get(`u`, 'verdict')) = 'passed') THEN
IF ((app_json_get(`u`, 'category') <> CAST('null' AS JSON)) OR (app_json_get(`u`, 'spans') <> JSON_ARRAY())) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'inconsistent semantic pass';
END IF;
ELSE
IF ((COALESCE(app_json_scalar_text(app_json_get(`u`, 'category')), '') NOT IN ('opaque_enum', 'unsupported_suitability', 'unsupported_booking', 'unsupported_price', 'unsupported_location', 'unsupported_description', 'contradiction', 'insufficient_evidence', 'semantic_unavailable', 'semantic_malformed')) OR (((app_json_scalar_text(app_json_get(`u`, 'verdict')) = 'rejected') AND (JSON_LENGTH(app_json_get(`u`, 'spans')) = 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid semantic failure';
END IF;
IF ((`overall` = 'passed') OR (app_json_scalar_text(app_json_get(`u`, 'verdict')) = 'unavailable')) THEN
SET `overall` = app_json_scalar_text(app_json_get(`u`, 'verdict'));
SET `reason` = app_json_scalar_text(app_json_get(`u`, 'category'));
END IF;
END IF;
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(app_json_get(`u`, 'spans'), '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `span`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
IF ((((((NOT (app_json_has_keys(`span`, JSON_ARRAY('start', 'length', 'category'), TRUE))) OR ((app_json_remove(`span`, JSON_ARRAY('start', 'length', 'category'))) <> JSON_OBJECT())) OR (app_integer((app_json_scalar_text(app_json_get(`span`, 'start'))), 'integer') < 0)) OR (app_integer((app_json_scalar_text(app_json_get(`span`, 'length'))), 'integer') <= 0)) OR ((app_integer((app_json_scalar_text(app_json_get(`span`, 'start'))), 'integer') + app_integer((app_json_scalar_text(app_json_get(`span`, 'length'))), 'integer')) > OCTET_LENGTH(app_json_scalar_text(app_json_get(app_json_get(app_json_get(`c`, 'scoped_units'), `idx`), 'text'))))) OR (COALESCE(app_json_scalar_text(app_json_get(`span`, 'category')), '') NOT IN ('opaque_enum', 'unsupported_suitability', 'unsupported_booking', 'unsupported_price', 'unsupported_location', 'unsupported_description', 'contradiction', 'insufficient_evidence'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid semantic span';
END IF;
END LOOP;
CLOSE `_cursor_2`;
END;
SET `idx` = (`idx` + 1);
END LOOP;
CLOSE `_cursor_1`;
END;
IF (NOT (NEW.`verdict` <=> `overall`) OR NOT (NEW.`category` <=> `reason`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'semantic aggregate mismatch';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `semantic_decision_immutable_delete` BEFORE DELETE ON `content_semantic_decisions` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `semantic_decision_immutable_update` BEFORE UPDATE ON `content_semantic_decisions` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `semantic_draft_required_insert` BEFORE INSERT ON `content_drafts` FOR EACH ROW
guard_body: BEGIN
DECLARE `approved` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `approved` = NULL;
END;
SET `_found` = TRUE;
SELECT `c`.`response` AS `response` INTO `approved` FROM `content_semantic_candidates` AS `c` JOIN `content_semantic_decisions` AS `d` ON (`d`.`candidate_id` = `c`.`id`) WHERE (((`c`.`attempt_id` = NEW.`attempt_id`) AND (`c`.`purpose` = 'generation')) AND (`d`.`verdict` = 'passed')) LIMIT 1;
END;
IF (((`approved` IS NULL) OR NOT (app_json_scalar_text(app_json_get(`approved`, 'title')) <=> NEW.`title`)) OR NOT (app_json_scalar_text(app_json_get(`approved`, 'excerpt')) <=> NEW.`excerpt`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'draft requires independent semantic approval for the exact candidate';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `semantic_generation_input_guard_insert` BEFORE INSERT ON `content_generation_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `expected` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF app_json_has_keys(app_json_get(NEW.`payload`, 'policy'), JSON_ARRAY('semantic_grounding'), TRUE) THEN
SET `expected` = `semantic_normalized_property_facts`(app_integer((app_json_scalar_text(app_json_get(app_json_get(NEW.`payload`, 'property'), 'snapshot_id'))), 'bigint'));
IF NOT (app_json_get(NEW.`payload`, 'normalized_property_facts') <=> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'normalized source facts must match the authoritative contract';
END IF;
ELSEIF app_json_has_keys(NEW.`payload`, JSON_ARRAY('normalized_property_facts'), TRUE) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'normalized source facts require a versioned semantic policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `semantic_groundings_closed_insert` BEFORE INSERT ON `content_draft_groundings` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `d` JOIN `content_generation_evaluations` AS `e` ON (`e`.`id` = `d`.`evaluation_id`) WHERE (((`d`.`id` = NEW.`draft_id`) AND (`e`.`status` = 'running')) AND (`e`.`lease_expires_at` > UTC_TIMESTAMP(6))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'terminal draft content and citations cannot be extended';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `semantic_links_closed_insert` BEFORE INSERT ON `content_draft_link_intents` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `d` JOIN `content_generation_evaluations` AS `e` ON (`e`.`id` = `d`.`evaluation_id`) WHERE (((`d`.`id` = NEW.`draft_id`) AND (`e`.`status` = 'running')) AND (`e`.`lease_expires_at` > UTC_TIMESTAMP(6))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'terminal draft content and citations cannot be extended';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `semantic_remediation_guard_insert` BEFORE INSERT ON `content_semantic_remediations` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_semantic_candidates` AS `c` JOIN `content_semantic_decisions` AS `s` ON (`s`.`candidate_id` = `c`.`id`) JOIN `content_draft_review_events` AS `r` ON (`r`.`id` = NEW.`review_event_id`) JOIN `content_studio_access_grants` AS `g` ON (`g`.`id` = `r`.`grant_id`) JOIN `content_generation_requests` AS `req` ON (`req`.`id` = NEW.`request_id`) WHERE (((((((((`c`.`id` = NEW.`candidate_id`) AND (`c`.`purpose` = 'historical')) AND (`c`.`historical_draft_id` = NEW.`draft_id`)) AND (`s`.`verdict` <> 'unavailable')) AND (app_json_scalar_text(app_json_get(`c`.`verifier_policy`, 'version')) = NEW.`verifier_version`)) AND (`r`.`draft_id` = NEW.`draft_id`)) AND (`r`.`action` = 'regenerate')) AND (`g`.`reviewer` = 'operator:semantic-grounding')) AND (`req`.`property_review_event_id` = `r`.`id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'semantic remediation requires an exact audited operator regeneration';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `semantic_remediation_immutable_delete` BEFORE DELETE ON `content_semantic_remediations` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `semantic_remediation_immutable_update` BEFORE UPDATE ON `content_semantic_remediations` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `semantic_review_approval_insert` BEFORE INSERT ON `content_draft_review_events` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((NEW.`action` = 'approved') AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `d` JOIN `content_semantic_candidates` AS `c` ON ((`c`.`attempt_id` = `d`.`attempt_id`) AND (`c`.`purpose` = 'generation')) JOIN `content_semantic_decisions` AS `s` ON (`s`.`candidate_id` = `c`.`id`) WHERE ((`d`.`id` = NEW.`draft_id`) AND (`s`.`verdict` = 'passed'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'approval requires a draft generated with semantic grounding';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `semantic_sections_closed_insert` BEFORE INSERT ON `content_draft_sections` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_drafts` AS `d` JOIN `content_generation_evaluations` AS `e` ON (`e`.`id` = `d`.`evaluation_id`) WHERE (((`d`.`id` = NEW.`draft_id`) AND (`e`.`status` = 'running')) AND (`e`.`lease_expires_at` > UTC_TIMESTAMP(6))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'terminal draft content and citations cannot be extended';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_attempt_guard_insert` BEFORE INSERT ON `seo_content_plan_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `p` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = NEW.`evaluation_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_planning_policies`.`id`, 'fingerprint', `seo_content_planning_policies`.`fingerprint`, 'payload', CAST(`seo_content_planning_policies`.`payload` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_planning_policies`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `p` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = NEW.`policy_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (app_json_scalar_text(app_json_get(`e`, 'ownership_token')) <> NEW.`ownership_token`)) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> NEW.`attempt_number`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))) <> NEW.`claimed_at`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <> NEW.`lease_expires_at`)) OR (NEW.`lease_expires_at` <> (NEW.`claimed_at` + INTERVAL (app_integer((app_json_scalar_text(app_json_get(app_json_get(`p`, 'payload'), 'lease_seconds'))), 'int')) SECOND))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'attempt requires exact planning owner and policy';
END IF;
IF (((NEW.`status` <> 'running') OR (NEW.`executing_at` IS NOT NULL)) OR NOT (NEW.`policy_id` <=> (SELECT `seo_content_planning_policy_state`.`policy_id` AS `policy_id` FROM `seo_content_planning_policy_state` AS `seo_content_planning_policy_state` WHERE `seo_content_planning_policy_state`.`id`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'attempt requires active policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_attempt_guard_update` BEFORE UPDATE ON `seo_content_plan_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `p` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = NEW.`evaluation_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_planning_policies`.`id`, 'fingerprint', `seo_content_planning_policies`.`fingerprint`, 'payload', CAST(`seo_content_planning_policies`.`payload` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_planning_policies`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `p` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = NEW.`policy_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (app_json_scalar_text(app_json_get(`e`, 'ownership_token')) <> NEW.`ownership_token`)) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> NEW.`attempt_number`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))) <> NEW.`claimed_at`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <> NEW.`lease_expires_at`)) OR (NEW.`lease_expires_at` <> (NEW.`claimed_at` + INTERVAL (app_integer((app_json_scalar_text(app_json_get(app_json_get(`p`, 'payload'), 'lease_seconds'))), 'int')) SECOND))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'attempt requires exact planning owner and policy';
END IF;
IF ((OLD.`status` <> 'running') OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'evaluation_id', NEW.`evaluation_id`, 'policy_id', NEW.`policy_id`, 'ownership_token', NEW.`ownership_token`, 'attempt_number', NEW.`attempt_number`, 'status', NEW.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', NEW.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', NEW.`reason_code`), JSON_ARRAY('status', 'executing_at', 'input_token', 'completed_at', 'reason_code'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'evaluation_id', OLD.`evaluation_id`, 'policy_id', OLD.`policy_id`, 'ownership_token', OLD.`ownership_token`, 'attempt_number', OLD.`attempt_number`, 'status', OLD.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', OLD.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', OLD.`reason_code`), JSON_ARRAY('status', 'executing_at', 'input_token', 'completed_at', 'reason_code'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable planning attempt';
END IF;
IF (NEW.`status` = 'running') THEN
IF ((((OLD.`executing_at` IS NOT NULL) OR (NEW.`executing_at` IS NULL)) OR (NEW.`executing_at` <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'one-shot planning attempt';
END IF;
ELSEIF ((((NOT (NEW.`executing_at` <=> OLD.`executing_at`) OR NOT (NEW.`input_token` <=> OLD.`input_token`)) OR (((NEW.`status` = 'expired') AND (((NEW.`completed_at` < app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at')))) OR (NEW.`reason_code` <> 'lease_expired')))))) OR (((NEW.`status` <> 'expired') AND (((app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6)) OR (NEW.`completed_at` >= app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((NEW.`status` = 'completed') AND (NEW.`executing_at` IS NULL)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid terminal planning attempt';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_content_plan_attempts_no_delete_delete` BEFORE DELETE ON `seo_content_plan_attempts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_evaluations_no_delete_delete` BEFORE DELETE ON `seo_content_plan_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_evidence_immutable_delete` BEFORE DELETE ON `seo_content_plan_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_evidence_immutable_update` BEFORE UPDATE ON `seo_content_plan_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_evidence_insert_insert` BEFORE INSERT ON `seo_content_plan_evidence` FOR EACH ROW
guard_body: BEGIN
DECLARE `p` JSON;
DECLARE `f` JSON;
DECLARE `expected_kind` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = NEW.`plan_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((CAST(app_json_scalar_text(app_json_get(`p`, 'created_txid')) AS SIGNED) <> app_transaction_id()) OR (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_evaluations` AS `e` JOIN `seo_content_plan_attempts` AS `a` ON (`a`.`evaluation_id` = `e`.`id`) WHERE ((((((`e`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'evaluation_id')) AS SIGNED)) AND (`a`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED))) AND (`e`.`status` = 'running')) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = `e`.`ownership_token`)) AND (`e`.`lease_expires_at` > UTC_TIMESTAMP(6)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'children require exact live plan transaction';
END IF;
IF (((NEW.`opportunity_id` <> CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_evidence` AS `b` WHERE (((`b`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)) AND (`b`.`evidence_claim_id` = NEW.`evidence_claim_id`)) AND (`b`.`assessment_decision_id` = NEW.`assessment_decision_id`))))) OR (((NEW.`field_path` <> 'source') AND (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `binding` WHERE ((`binding`.`path` = NEW.`field_path`) AND JSON_CONTAINS(app_json_get(`binding`.`node`, 'evidence_claim_ids'), JSON_ARRAY(NEW.`evidence_claim_id`)))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'evidence outside exact opportunity and field';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_content_plan_faq_questions_immutable_delete` BEFORE DELETE ON `seo_content_plan_faq_questions` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_faq_questions_immutable_update` BEFORE UPDATE ON `seo_content_plan_faq_questions` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_faq_questions_insert_insert` BEFORE INSERT ON `seo_content_plan_faq_questions` FOR EACH ROW
guard_body: BEGIN
DECLARE `p` JSON;
DECLARE `f` JSON;
DECLARE `expected_kind` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = NEW.`plan_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((CAST(app_json_scalar_text(app_json_get(`p`, 'created_txid')) AS SIGNED) <> app_transaction_id()) OR (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_evaluations` AS `e` JOIN `seo_content_plan_attempts` AS `a` ON (`a`.`evaluation_id` = `e`.`id`) WHERE ((((((`e`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'evaluation_id')) AS SIGNED)) AND (`a`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED))) AND (`e`.`status` = 'running')) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = `e`.`ownership_token`)) AND (`e`.`lease_expires_at` > UTC_TIMESTAMP(6)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'children require exact live plan transaction';
END IF;
SET `expected_kind` = (CASE 'seo_content_plan_faq_questions' WHEN 'seo_content_plan_topics' THEN 'topic' WHEN 'seo_content_plan_faq_questions' THEN 'faq' ELSE NULL END);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `f` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('path', `x`.`path`, 'kind', `x`.`kind`, 'ordinal', `x`.`ordinal`, 'parent_position', `x`.`parent_position`, 'node', CAST(`x`.`node` AS JSON)) INTO `f` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `x` WHERE ((`x`.`ordinal` = NEW.`position`) AND (((((`expected_kind` IS NOT NULL) AND (`x`.`kind` = `expected_kind`))) OR (((`expected_kind` IS NULL) AND (`x`.`kind` IN ('h2', 'h3'))))))) LIMIT 1;
END;
IF (((app_json_scalar_text(app_json_get(`f`, 'path')) IS NULL) OR NOT (NEW.`text` <=> app_json_scalar_text(app_json_get(app_json_get(`f`, 'node'), 'text')))) OR NOT (NEW.`evidence_claim_ids` <=> app_json_get(app_json_get(`f`, 'node'), 'evidence_claim_ids'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'child must match exact validated response';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_content_plan_inputs_immutable_delete` BEFORE DELETE ON `seo_content_plan_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_inputs_immutable_update` BEFORE UPDATE ON `seo_content_plan_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_sections_immutable_delete` BEFORE DELETE ON `seo_content_plan_sections` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_sections_immutable_update` BEFORE UPDATE ON `seo_content_plan_sections` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_sections_insert_insert` BEFORE INSERT ON `seo_content_plan_sections` FOR EACH ROW
guard_body: BEGIN
DECLARE `p` JSON;
DECLARE `f` JSON;
DECLARE `expected_kind` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = NEW.`plan_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((CAST(app_json_scalar_text(app_json_get(`p`, 'created_txid')) AS SIGNED) <> app_transaction_id()) OR (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_evaluations` AS `e` JOIN `seo_content_plan_attempts` AS `a` ON (`a`.`evaluation_id` = `e`.`id`) WHERE ((((((`e`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'evaluation_id')) AS SIGNED)) AND (`a`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED))) AND (`e`.`status` = 'running')) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = `e`.`ownership_token`)) AND (`e`.`lease_expires_at` > UTC_TIMESTAMP(6)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'children require exact live plan transaction';
END IF;
SET `expected_kind` = (CASE 'seo_content_plan_sections' WHEN 'seo_content_plan_topics' THEN 'topic' WHEN 'seo_content_plan_faq_questions' THEN 'faq' ELSE NULL END);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `f` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('path', `x`.`path`, 'kind', `x`.`kind`, 'ordinal', `x`.`ordinal`, 'parent_position', `x`.`parent_position`, 'node', CAST(`x`.`node` AS JSON)) INTO `f` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `x` WHERE ((`x`.`ordinal` = NEW.`position`) AND (((((`expected_kind` IS NOT NULL) AND (`x`.`kind` = `expected_kind`))) OR (((`expected_kind` IS NULL) AND (`x`.`kind` IN ('h2', 'h3'))))))) LIMIT 1;
END;
IF (((app_json_scalar_text(app_json_get(`f`, 'path')) IS NULL) OR NOT (NEW.`text` <=> app_json_scalar_text(app_json_get(app_json_get(`f`, 'node'), 'text')))) OR NOT (NEW.`evidence_claim_ids` <=> app_json_get(app_json_get(`f`, 'node'), 'evidence_claim_ids'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'child must match exact validated response';
END IF;
IF (NOT (NEW.`parent_position` <=> CAST(app_json_scalar_text(app_json_get(`f`, 'parent_position')) AS SIGNED)) OR (NEW.`level` <> ((CASE WHEN (app_json_scalar_text(app_json_get(`f`, 'kind')) = 'h2') THEN 2 ELSE 3 END)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid outline hierarchy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_content_plan_topics_immutable_delete` BEFORE DELETE ON `seo_content_plan_topics` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_topics_immutable_update` BEFORE UPDATE ON `seo_content_plan_topics` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plan_topics_insert_insert` BEFORE INSERT ON `seo_content_plan_topics` FOR EACH ROW
guard_body: BEGIN
DECLARE `p` JSON;
DECLARE `f` JSON;
DECLARE `expected_kind` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = NEW.`plan_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((CAST(app_json_scalar_text(app_json_get(`p`, 'created_txid')) AS SIGNED) <> app_transaction_id()) OR (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_evaluations` AS `e` JOIN `seo_content_plan_attempts` AS `a` ON (`a`.`evaluation_id` = `e`.`id`) WHERE ((((((`e`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'evaluation_id')) AS SIGNED)) AND (`a`.`id` = CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED))) AND (`e`.`status` = 'running')) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = `e`.`ownership_token`)) AND (`e`.`lease_expires_at` > UTC_TIMESTAMP(6)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'children require exact live plan transaction';
END IF;
SET `expected_kind` = (CASE 'seo_content_plan_topics' WHEN 'seo_content_plan_topics' THEN 'topic' WHEN 'seo_content_plan_faq_questions' THEN 'faq' ELSE NULL END);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `f` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('path', `x`.`path`, 'kind', `x`.`kind`, 'ordinal', `x`.`ordinal`, 'parent_position', `x`.`parent_position`, 'node', CAST(`x`.`node` AS JSON)) INTO `f` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `x` WHERE ((`x`.`ordinal` = NEW.`position`) AND (((((`expected_kind` IS NOT NULL) AND (`x`.`kind` = `expected_kind`))) OR (((`expected_kind` IS NULL) AND (`x`.`kind` IN ('h2', 'h3'))))))) LIMIT 1;
END;
IF (((app_json_scalar_text(app_json_get(`f`, 'path')) IS NULL) OR NOT (NEW.`text` <=> app_json_scalar_text(app_json_get(app_json_get(`f`, 'node'), 'text')))) OR NOT (NEW.`evidence_claim_ids` <=> app_json_get(app_json_get(`f`, 'node'), 'evidence_claim_ids'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'child must match exact validated response';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_content_planning_policies_immutable_delete` BEFORE DELETE ON `seo_content_planning_policies` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_planning_policies_immutable_update` BEFORE UPDATE ON `seo_content_planning_policies` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_planning_policy_state_no_delete_delete` BEFORE DELETE ON `seo_content_planning_policy_state` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plans_immutable_delete` BEFORE DELETE ON `seo_content_plans` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_content_plans_immutable_update` BEFORE UPDATE ON `seo_content_plans` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `seo_editorial_correction_guard_insert` BEFORE INSERT ON `seo_content_plan_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `previous` JSON;
DECLARE `active_policy` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`supersedes_evaluation_id` IS NULL) THEN
LEAVE guard_body;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `seo_content_planning_policy_state` AS `seo_content_planning_policy_state` WHERE `seo_content_planning_policy_state`.`id` LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `previous` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `previous` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = NEW.`supersedes_evaluation_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `active_policy` = NULL;
END;
SET `_found` = TRUE;
SELECT `p`.`payload` AS `payload` INTO `active_policy` FROM `seo_content_planning_policy_state` AS `s` JOIN `seo_content_planning_policies` AS `p` ON (`p`.`id` = `s`.`policy_id`) WHERE `s`.`id` LIMIT 1;
END;
IF (((((((((((NEW.`editorial_revision_id` IS NULL) OR NOT (NEW.`editorial_revision_id` <=> CAST(app_json_scalar_text(app_json_get(`previous`, 'editorial_revision_id')) AS SIGNED))) OR (NEW.`opportunity_id` <> CAST(app_json_scalar_text(app_json_get(`previous`, 'opportunity_id')) AS SIGNED))) OR (NEW.`destination_id` <> CAST(app_json_scalar_text(app_json_get(`previous`, 'destination_id')) AS SIGNED))) OR (app_json_scalar_text(app_json_get(`previous`, 'status')) <> 'completed')) OR (CAST(app_json_scalar_text(app_json_get(`previous`, 'supersedes_evaluation_id')) AS SIGNED) IS NOT NULL)) OR (NEW.`created_at` < app_timestamp(app_json_scalar_text(app_json_get(`previous`, 'completed_at'))))) OR NOT (app_json_scalar_text(app_json_get(`active_policy`, 'version')) <=> 'seo-planning-v2')) OR (NOT COALESCE(app_boolean((app_json_scalar_text(app_json_get(`active_policy`, 'enabled')))), FALSE))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plans` AS `plan` JOIN `seo_content_planning_policies` AS `policy` ON (`policy`.`id` = `plan`.`policy_id`) WHERE ((`plan`.`evaluation_id` = CAST(app_json_scalar_text(app_json_get(`previous`, 'id')) AS SIGNED)) AND (app_json_scalar_text(app_json_get(`policy`.`payload`, 'version')) = 'seo-planning-v1'))))) OR EXISTS (SELECT 1 AS `value` FROM `content_generation_requests` AS `content_generation_requests` WHERE (`content_generation_requests`.`editorial_revision_id` = NEW.`editorial_revision_id`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SEO correction requires an unbound completed legacy revision plan and active locale policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_editorial_revision_binding_insert` BEFORE INSERT ON `seo_content_plan_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `parent` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NEW.`editorial_revision_id` IS NOT NULL) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `parent` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `d`.`id`, 'request_id', `d`.`request_id`, 'evaluation_id', `d`.`evaluation_id`, 'attempt_id', `d`.`attempt_id`, 'destination_id', `d`.`destination_id`, 'property_snapshot_id', `d`.`property_snapshot_id`, 'opportunity_id', `d`.`opportunity_id`, 'target_content_id', `d`.`target_content_id`, 'locale', `d`.`locale`, 'action', `d`.`action`, 'content_type', `d`.`content_type`, 'generation_mode', `d`.`generation_mode`, 'title', `d`.`title`, 'excerpt', `d`.`excerpt`, 'body_markdown', `d`.`body_markdown`, 'body_hash', `d`.`body_hash`, 'word_count', `d`.`word_count`, 'max_prior_similarity', `d`.`max_prior_similarity`, 'provider', `d`.`provider`, 'model_name', `d`.`model_name`, 'review_status', `d`.`review_status`, 'publication_status', `d`.`publication_status`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`d`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `parent` FROM `content_editorial_revisions` AS `r` JOIN `content_drafts` AS `d` ON (`d`.`id` = `r`.`parent_draft_id`) WHERE (`r`.`id` = NEW.`editorial_revision_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((NEW.`destination_id` <> CAST(app_json_scalar_text(app_json_get(`parent`, 'destination_id')) AS SIGNED)) OR NOT (NEW.`opportunity_id` <=> CAST(app_json_scalar_text(app_json_get(`parent`, 'opportunity_id')) AS SIGNED))) OR (NEW.`created_at` < (SELECT `content_editorial_revisions`.`created_at` AS `created_at` FROM `content_editorial_revisions` AS `content_editorial_revisions` WHERE (`content_editorial_revisions`.`id` = NEW.`editorial_revision_id`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'revision cannot change the parent opportunity or destination';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_evaluation_guard_insert` BEFORE INSERT ON `seo_content_plan_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `o` JSON;
DECLARE `p` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `seo_content_planning_policy_state` AS `seo_content_planning_policy_state` WHERE `seo_content_planning_policy_state`.`id` LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `o` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunities`.`id`, 'evaluation_id', `content_opportunities`.`evaluation_id`, 'finalization_id', `content_opportunities`.`finalization_id`, 'destination_id', `content_opportunities`.`destination_id`, 'attempt_id', `content_opportunities`.`attempt_id`, 'inventory_snapshot_id', `content_opportunities`.`inventory_snapshot_id`, 'locale', `content_opportunities`.`locale`, 'action', `content_opportunities`.`action`, 'content_type', `content_opportunities`.`content_type`, 'target_existing_content_id', `content_opportunities`.`target_existing_content_id`, 'priority', `content_opportunities`.`priority`, 'reason_code', `content_opportunities`.`reason_code`, 'subject_fingerprint', `content_opportunities`.`subject_fingerprint`, 'evidence_claim_ids', CAST(`content_opportunities`.`evidence_claim_ids` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunities`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `o` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`id` = NEW.`opportunity_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `policy`.`id`, 'fingerprint', `policy`.`fingerprint`, 'payload', CAST(`policy`.`payload` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`policy`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `p` FROM `seo_content_planning_policy_state` AS `state` JOIN `seo_content_planning_policies` AS `policy` ON (`policy`.`id` = `state`.`policy_id`) WHERE `state`.`id` LIMIT 1;
END;
IF ((CAST(app_json_scalar_text(app_json_get(`o`, 'destination_id')) AS SIGNED) <> NEW.`destination_id`) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE ((`content_opportunity_evaluations`.`id` = CAST(app_json_scalar_text(app_json_get(`o`, 'evaluation_id')) AS SIGNED)) AND (`content_opportunity_evaluations`.`status` = 'completed'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning requires exact immutable completed opportunity';
END IF;
IF ((((((((NEW.`status` <> 'pending') OR (NEW.`attempt_count` <> 0)) OR (NEW.`failure_count` <> 0)) OR (NEW.`reason_code` IS NOT NULL)) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED) IS NULL)) OR (NEW.`max_failures` <> app_integer((app_json_scalar_text(app_json_get(app_json_get(`p`, 'payload'), 'max_failures'))), 'int'))) OR (NEW.`waiting_policy_id` IS NOT NULL)) OR (NEW.`waiting_snapshot_id` IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new planning evaluation must start pending';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_evaluation_guard_update` BEFORE UPDATE ON `seo_content_plan_evaluations` FOR EACH ROW
guard_body: BEGIN
DECLARE `o` JSON;
DECLARE `p` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `seo_content_planning_policy_state` AS `seo_content_planning_policy_state` WHERE `seo_content_planning_policy_state`.`id` LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `o` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunities`.`id`, 'evaluation_id', `content_opportunities`.`evaluation_id`, 'finalization_id', `content_opportunities`.`finalization_id`, 'destination_id', `content_opportunities`.`destination_id`, 'attempt_id', `content_opportunities`.`attempt_id`, 'inventory_snapshot_id', `content_opportunities`.`inventory_snapshot_id`, 'locale', `content_opportunities`.`locale`, 'action', `content_opportunities`.`action`, 'content_type', `content_opportunities`.`content_type`, 'target_existing_content_id', `content_opportunities`.`target_existing_content_id`, 'priority', `content_opportunities`.`priority`, 'reason_code', `content_opportunities`.`reason_code`, 'subject_fingerprint', `content_opportunities`.`subject_fingerprint`, 'evidence_claim_ids', CAST(`content_opportunities`.`evidence_claim_ids` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunities`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `o` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`id` = NEW.`opportunity_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `policy`.`id`, 'fingerprint', `policy`.`fingerprint`, 'payload', CAST(`policy`.`payload` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`policy`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `p` FROM `seo_content_planning_policy_state` AS `state` JOIN `seo_content_planning_policies` AS `policy` ON (`policy`.`id` = `state`.`policy_id`) WHERE `state`.`id` LIMIT 1;
END;
IF ((CAST(app_json_scalar_text(app_json_get(`o`, 'destination_id')) AS SIGNED) <> NEW.`destination_id`) OR (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE ((`content_opportunity_evaluations`.`id` = CAST(app_json_scalar_text(app_json_get(`o`, 'evaluation_id')) AS SIGNED)) AND (`content_opportunity_evaluations`.`status` = 'completed'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning requires exact immutable completed opportunity';
END IF;
IF ((OLD.`status` IN ('completed', 'exhausted')) OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'opportunity_id', NEW.`opportunity_id`, 'destination_id', NEW.`destination_id`, 'status', NEW.`status`, 'ownership_token', NEW.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', NEW.`attempt_count`, 'failure_count', NEW.`failure_count`, 'max_failures', NEW.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', NEW.`reason_code`, 'waiting_policy_id', NEW.`waiting_policy_id`, 'waiting_snapshot_id', NEW.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', NEW.`editorial_revision_id`, 'supersedes_evaluation_id', NEW.`supersedes_evaluation_id`), JSON_ARRAY('status', 'ownership_token', 'claimed_at', 'lease_expires_at', 'executing_at', 'attempt_count', 'failure_count', 'retry_at', 'completed_at', 'reason_code', 'waiting_policy_id', 'waiting_snapshot_id'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'opportunity_id', OLD.`opportunity_id`, 'destination_id', OLD.`destination_id`, 'status', OLD.`status`, 'ownership_token', OLD.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', OLD.`attempt_count`, 'failure_count', OLD.`failure_count`, 'max_failures', OLD.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', OLD.`reason_code`, 'waiting_policy_id', OLD.`waiting_policy_id`, 'waiting_snapshot_id', OLD.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', OLD.`editorial_revision_id`, 'supersedes_evaluation_id', OLD.`supersedes_evaluation_id`), JSON_ARRAY('status', 'ownership_token', 'claimed_at', 'lease_expires_at', 'executing_at', 'attempt_count', 'failure_count', 'retry_at', 'completed_at', 'reason_code', 'waiting_policy_id', 'waiting_snapshot_id'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable planning identity or completed audit';
END IF;
IF ((NEW.`claimed_at` < app_timestamp(app_json_scalar_text(app_json_get(`o`, 'created_at')))) OR (NEW.`completed_at` < app_timestamp(app_json_scalar_text(app_json_get(`o`, 'created_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'plan cannot predate opportunity';
END IF;
IF (NEW.`status` = 'running') THEN
IF (OLD.`status` = 'running') THEN
IF ((((OLD.`executing_at` IS NOT NULL) OR (NEW.`executing_at` IS NULL)) OR (OLD.`lease_expires_at` <= UTC_TIMESTAMP(6))) OR NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'opportunity_id', NEW.`opportunity_id`, 'destination_id', NEW.`destination_id`, 'status', NEW.`status`, 'ownership_token', NEW.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', NEW.`attempt_count`, 'failure_count', NEW.`failure_count`, 'max_failures', NEW.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', NEW.`reason_code`, 'waiting_policy_id', NEW.`waiting_policy_id`, 'waiting_snapshot_id', NEW.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', NEW.`editorial_revision_id`, 'supersedes_evaluation_id', NEW.`supersedes_evaluation_id`), JSON_ARRAY('executing_at'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'opportunity_id', OLD.`opportunity_id`, 'destination_id', OLD.`destination_id`, 'status', OLD.`status`, 'ownership_token', OLD.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', OLD.`attempt_count`, 'failure_count', OLD.`failure_count`, 'max_failures', OLD.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', OLD.`reason_code`, 'waiting_policy_id', OLD.`waiting_policy_id`, 'waiting_snapshot_id', OLD.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', OLD.`editorial_revision_id`, 'supersedes_evaluation_id', OLD.`supersedes_evaluation_id`), JSON_ARRAY('executing_at'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'one-shot planning execution';
END IF;
ELSE
IF ((((((((((((((NOT `seo_plan_due`(NEW.`opportunity_id`, NEW.`claimed_at`, NEW.`editorial_revision_id`)) OR (NEW.`attempt_count` <> (OLD.`attempt_count` + 1))) OR (NEW.`failure_count` <> OLD.`failure_count`)) OR (NEW.`executing_at` IS NOT NULL)) OR (NEW.`reason_code` IS NOT NULL)) OR (NEW.`waiting_policy_id` IS NOT NULL)) OR (NEW.`waiting_snapshot_id` IS NOT NULL)) OR (NEW.`lease_expires_at` <= UTC_TIMESTAMP(6))) OR (NEW.`lease_expires_at` <> (NEW.`claimed_at` + INTERVAL (app_integer((app_json_scalar_text(app_json_get(app_json_get(`p`, 'payload'), 'lease_seconds'))), 'int')) SECOND))) OR EXISTS (SELECT 1 AS `value` FROM `destination_research_runs` AS `destination_research_runs` WHERE (`destination_research_runs`.`run_token` = NEW.`ownership_token`))) OR EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `destination_evidence_verification_attempts` WHERE (`destination_evidence_verification_attempts`.`ownership_token` = NEW.`ownership_token`))) OR EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `destination_evidence_assessment_attempts` WHERE (`destination_evidence_assessment_attempts`.`ownership_token` = NEW.`ownership_token`))) OR EXISTS (SELECT 1 AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE (`destination_research_fallback_attempts`.`ownership_token` = NEW.`ownership_token`))) OR EXISTS (SELECT 1 AS `value` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE (`content_opportunity_attempts`.`ownership_token` = NEW.`ownership_token`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid independent planning claim';
END IF;
END IF;
ELSEIF ((((OLD.`status` <> 'running') OR (NEW.`status` = 'pending')) OR (NEW.`attempt_count` <> OLD.`attempt_count`)) OR (NEW.`failure_count` NOT BETWEEN OLD.`failure_count` AND (OLD.`failure_count` + 1))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid planning release';
END IF;
IF ((NEW.`status` = 'completed') AND ((((((OLD.`executing_at` IS NULL) OR (OLD.`lease_expires_at` <= UTC_TIMESTAMP(6))) OR (NEW.`completed_at` >= OLD.`lease_expires_at`)) OR (NEW.`completed_at` < OLD.`executing_at`)) OR (NEW.`failure_count` <> OLD.`failure_count`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'stale planning completion';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_input_guard_insert` BEFORE INSERT ON `seo_content_plan_inputs` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `expected` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `seo_content_planning_policy_state` AS `seo_content_planning_policy_state` WHERE `seo_content_planning_policy_state`.`id` LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = NEW.`evaluation_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `content_inventory_scopes` AS `content_inventory_scopes` WHERE (`content_inventory_scopes`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'destination_id')) AS SIGNED)) LIMIT 1 FOR UPDATE;
END;
IF ((((((((((((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR (CAST(app_json_scalar_text(app_json_get(`a`, 'attempt_number')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) OR NOT (app_json_scalar_text(app_json_get(`a`, 'input_token')) <=> NEW.`input_token`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NULL)) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <> NEW.`frozen_at`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))) <> NEW.`frozen_at`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) OR (CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED) <> NEW.`policy_id`)) OR NOT (NEW.`policy_id` <=> (SELECT `seo_content_planning_policy_state`.`policy_id` AS `policy_id` FROM `seo_content_planning_policy_state` AS `seo_content_planning_policy_state` WHERE `seo_content_planning_policy_state`.`id`))) OR (`seo_planning_reason`(CAST(app_json_scalar_text(app_json_get(`e`, 'opportunity_id')) AS SIGNED), NEW.`policy_id`, NEW.`inventory_snapshot_id`, NEW.`frozen_at`) IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'input requires exact live planning context';
END IF;
SET `expected` = `build_seo_content_plan_input`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), NEW.`policy_id`, NEW.`inventory_snapshot_id`);
IF (((NOT (NEW.`payload` <=> `expected`) OR (JSON_LENGTH(app_json_get(`expected`, 'claims')) NOT BETWEEN 1 AND 100)) OR (app_json_get(`expected`, 'allowed_search_intents') IS NULL)) OR (app_json_get(`expected`, 'allowed_schema_intents') IS NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning input must match exact bounded persisted truth';
END IF;
SET `NEW`.`input_hash` = SHA2(app_json_text(NEW.`payload`), 256);
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_plan_guard_insert` BEFORE INSERT ON `seo_content_plans` FOR EACH ROW
guard_body: BEGIN
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `m` JSON;
DECLARE `o` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `seo_content_planning_policy_state` AS `seo_content_planning_policy_state` WHERE `seo_content_planning_policy_state`.`id` LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `destinations` AS `destinations` WHERE (`destinations`.`id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `content_inventory_scopes` AS `content_inventory_scopes` WHERE (`content_inventory_scopes`.`destination_id` = NEW.`destination_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = NEW.`evaluation_id`) FOR UPDATE;
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = NEW.`attempt_id`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `o` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunities`.`id`, 'evaluation_id', `content_opportunities`.`evaluation_id`, 'finalization_id', `content_opportunities`.`finalization_id`, 'destination_id', `content_opportunities`.`destination_id`, 'attempt_id', `content_opportunities`.`attempt_id`, 'inventory_snapshot_id', `content_opportunities`.`inventory_snapshot_id`, 'locale', `content_opportunities`.`locale`, 'action', `content_opportunities`.`action`, 'content_type', `content_opportunities`.`content_type`, 'target_existing_content_id', `content_opportunities`.`target_existing_content_id`, 'priority', `content_opportunities`.`priority`, 'reason_code', `content_opportunities`.`reason_code`, 'subject_fingerprint', `content_opportunities`.`subject_fingerprint`, 'evidence_claim_ids', CAST(`content_opportunities`.`evidence_claim_ids` AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunities`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `o` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`id` = CAST(app_json_scalar_text(app_json_get(`e`, 'opportunity_id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF ((((((((((((((((((((((((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR (CAST(app_json_scalar_text(app_json_get(`a`, 'evaluation_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED))) OR (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR (CAST(app_json_scalar_text(app_json_get(`a`, 'attempt_number')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NULL)) OR (app_json_scalar_text(app_json_get(`a`, 'input_token')) <> app_json_scalar_text(app_json_get(`m`, 'input_token')))) OR (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) OR (NEW.`created_at` >= app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))) OR (NEW.`created_at` < app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))))) OR (NEW.`created_txid` <> app_transaction_id())) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), NEW.`created_at`))) OR (NEW.`opportunity_id` <> CAST(app_json_scalar_text(app_json_get(`o`, 'id')) AS SIGNED))) OR (NEW.`destination_id` <> CAST(app_json_scalar_text(app_json_get(`o`, 'destination_id')) AS SIGNED))) OR (NEW.`action` <> app_json_scalar_text(app_json_get(`o`, 'action')))) OR (NEW.`content_type` <> app_json_scalar_text(app_json_get(`o`, 'content_type')))) OR NOT (NEW.`locale` <=> app_json_scalar_text(app_json_get(app_json_get(`m`, 'payload'), 'locale')))) OR (NEW.`inventory_snapshot_id` <> CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED))) OR (NEW.`policy_id` <> CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED))) OR NOT (NEW.`target_content_id` <=> `seo_current_target`(CAST(app_json_scalar_text(app_json_get(`o`, 'id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED)))) OR (((NEW.`action` = 'create') AND NOT (NEW.`slug_candidate` <=> `seo_slug_candidate`(CAST(app_json_scalar_text(app_json_get(`o`, 'id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), app_integer((app_json_scalar_text(app_json_get(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'policy'), 'limits'), 'slug'))), 'int')))))) OR (NEW.`provider` <> ((CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'policy'), 'mode')) = 'deterministic') THEN 'deterministic' ELSE 'anthropic' END)))) OR NOT (NEW.`model_name` <=> ((CASE WHEN (NEW.`provider` = 'anthropic') THEN app_json_scalar_text(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'policy'), 'model')) ELSE NULL END)))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), NEW.`response`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid, stale or ungrounded SEO plan';
END IF;
SET `NEW`.`response_hash` = SHA2(app_json_text(NEW.`response`), 256);
LEAVE guard_body;
END$$

CREATE TRIGGER `seo_policy_guard_insert` BEFORE INSERT ON `seo_content_planning_policies` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT `seo_validate_policy`(NEW.`payload`)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid bounded SEO policy';
END IF;
SET `NEW`.`fingerprint` = SHA2(app_json_text(NEW.`payload`), 256);
LEAVE guard_body;
END$$

CREATE TRIGGER `short_timely_article_guard_insert` BEFORE INSERT ON `content_drafts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((CHAR_LENGTH(NEW.`body_markdown`) < 500) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_article_topics` AS `t` WHERE ((((`t`.`request_id` = NEW.`request_id`) AND (`t`.`theme` IN ('upcoming_events', 'visitor_news'))) AND (JSON_LENGTH(`t`.`local_items`) > 0)) AND (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`t`.`local_items`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `item` WHERE ((NOT (app_json_has_keys(`item`.`value`, JSON_ARRAY('timely'), TRUE))) OR (app_json_scalar_text(app_json_get(`item`.`value`, 'source_authority')) NOT IN ('government', 'official_tourism', 'official_business'))))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Short articles require verified timely topic evidence';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `short_timely_article_guard_update` BEFORE UPDATE ON `content_drafts` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((CHAR_LENGTH(NEW.`body_markdown`) < 500) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_article_topics` AS `t` WHERE ((((`t`.`request_id` = NEW.`request_id`) AND (`t`.`theme` IN ('upcoming_events', 'visitor_news'))) AND (JSON_LENGTH(`t`.`local_items`) > 0)) AND (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`t`.`local_items`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `item` WHERE ((NOT (app_json_has_keys(`item`.`value`, JSON_ARRAY('timely'), TRUE))) OR (app_json_scalar_text(app_json_get(`item`.`value`, 'source_authority')) NOT IN ('government', 'official_tourism', 'official_business'))))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Short articles require verified timely topic evidence';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `studio_account_grant_immutable_delete` BEFORE DELETE ON `content_studio_account_grants` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `studio_account_grant_immutable_update` BEFORE UPDATE ON `content_studio_account_grants` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `studio_account_review_guard_insert` BEFORE INSERT ON `content_draft_review_events` FOR EACH ROW
guard_body: BEGIN
DECLARE `account` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `account` = NULL;
END;
SET `_found` = TRUE;
SELECT `content_studio_account_grants`.`account_id` AS `account_id` INTO `account` FROM `content_studio_account_grants` AS `content_studio_account_grants` WHERE (`content_studio_account_grants`.`grant_id` = NEW.`grant_id`) LIMIT 1;
END;
IF (`account` IS NOT NULL) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `_discard` = NULL;
END;
SET `_found` = TRUE;
SELECT 1 AS `value` INTO `_discard` FROM `content_studio_accounts` AS `content_studio_accounts` WHERE (((`content_studio_accounts`.`id` = `account`) AND `content_studio_accounts`.`can_review`) AND (`content_studio_accounts`.`revoked_at` IS NULL)) LIMIT 1 FOR UPDATE;
END;
IF (NOT `_found`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'studio account review access is unavailable';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `studio_invitation_guard_delete` BEFORE DELETE ON `content_studio_invitations` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'studio invitation history is retained';
END$$

CREATE TRIGGER `studio_invitation_guard_update` BEFORE UPDATE ON `content_studio_invitations` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'token_hash', NEW.`token_hash`, 'email', NEW.`email`, 'can_review', CAST(IF(NEW.`can_review` IS NULL, 'null', IF(NEW.`can_review`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'used_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`used_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'used_by', NEW.`used_by`, 'revoked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`revoked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')), JSON_ARRAY('used_at', 'used_by', 'revoked_at'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'token_hash', OLD.`token_hash`, 'email', OLD.`email`, 'can_review', CAST(IF(OLD.`can_review` IS NULL, 'null', IF(OLD.`can_review`, 'true', 'false')) AS JSON), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'used_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`used_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'used_by', OLD.`used_by`, 'revoked_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`revoked_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')), JSON_ARRAY('used_at', 'used_by', 'revoked_at')))) OR (OLD.`used_at` IS NOT NULL)) OR (OLD.`revoked_at` IS NOT NULL)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'studio invitation identity and terminal state are immutable';
END IF;
IF ((NEW.`used_at` IS NOT NULL) AND (((NEW.`used_at` >= OLD.`expires_at`) OR (OLD.`expires_at` <= UTC_TIMESTAMP(6))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'expired studio invitation';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `timely_candidate_guard_insert` BEFORE INSERT ON `destination_timely_candidates` FOR EACH ROW
guard_body: BEGIN
DECLARE `task` JSON;
DECLARE `scope` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `task` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_timely_tasks`.`id`, 'run_id', `destination_timely_tasks`.`run_id`, 'kind', `destination_timely_tasks`.`kind`, 'url', `destination_timely_tasks`.`url`, 'status', `destination_timely_tasks`.`status`, 'attempts', `destination_timely_tasks`.`attempts`, 'ownership_token', `destination_timely_tasks`.`ownership_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_timely_tasks`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'execution_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_timely_tasks`.`execution_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_timely_tasks`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason', `destination_timely_tasks`.`reason`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_timely_tasks`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'finished_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_timely_tasks`.`finished_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `task` FROM `destination_timely_tasks` AS `destination_timely_tasks` WHERE (`destination_timely_tasks`.`id` = NEW.`observed_task_id`) LIMIT 1 FOR UPDATE;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `scope` = NULL;
END;
SET `_found` = TRUE;
SELECT `r`.`scope` AS `scope` INTO `scope` FROM `destination_timely_runs` AS `r` WHERE (`r`.`id` = NEW.`run_id`) LIMIT 1 FOR UPDATE;
END;
IF ((((((((((CAST(app_json_scalar_text(app_json_get(`task`, 'id')) AS SIGNED) IS NULL) OR (CAST(app_json_scalar_text(app_json_get(`task`, 'run_id')) AS SIGNED) <> NEW.`run_id`)) OR (app_json_scalar_text(app_json_get(`task`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`task`, 'ownership_token')) <=> NEW.`ownership_token`)) OR (app_timestamp(app_json_scalar_text(app_json_get(`task`, 'lease_expires_at'))) <= UTC_TIMESTAMP(6))) OR (NOT `timely_primary_page`(NEW.`url`, `scope`))) OR (app_timestamp(app_json_scalar_text(app_json_get(`task`, 'execution_started_at'))) IS NULL)) OR (NEW.`observed_at` < app_timestamp(app_json_scalar_text(app_json_get(`task`, 'execution_started_at'))))) OR (NEW.`observed_at` > app_timestamp(app_json_scalar_text(app_json_get(`task`, 'lease_expires_at'))))) OR ((SELECT COUNT(*) AS `value` FROM `destination_timely_candidates` AS `destination_timely_candidates` WHERE (`destination_timely_candidates`.`run_id` = NEW.`run_id`)) >= 20)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unowned, unapproved or over-budget timely candidate';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `timely_candidate_guard_delete` BEFORE DELETE ON `destination_timely_candidates` FOR EACH ROW
guard_body: BEGIN
DECLARE `task` JSON;
DECLARE `scope` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Timely discovery provenance is immutable';
END$$

CREATE TRIGGER `timely_candidate_guard_update` BEFORE UPDATE ON `destination_timely_candidates` FOR EACH ROW
guard_body: BEGIN
DECLARE `task` JSON;
DECLARE `scope` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Timely discovery provenance is immutable';
END$$

CREATE TRIGGER `timely_check_guard_insert` BEFORE INSERT ON `destination_timely_checks` FOR EACH ROW
guard_body: BEGIN
DECLARE `item` JSON;
DECLARE `excerpt` LONGTEXT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_timely_tasks` AS `t` JOIN `destination_timely_runs` AS `r` ON (`r`.`id` = `t`.`run_id`) WHERE ((((((((`t`.`id` = NEW.`task_id`) AND (`t`.`kind` = 'page')) AND (`t`.`url` = NEW.`source_url`)) AND (`r`.`destination_id` = NEW.`destination_id`)) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = NEW.`ownership_token`)) AND (`t`.`lease_expires_at` > UTC_TIMESTAMP(6))) AND (NEW.`source_authority` <=> app_json_scalar_text(app_json_get(app_json_get(`r`.`scope`, 'hosts'), app_https_host(NEW.`source_url`))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'timely check requires the exact owned source task';
END IF;
IF ((NEW.`status` = 'verified') AND (((NEW.`fetched_at` > NEW.`checked_at`) OR (NEW.`fetched_at` < (NEW.`checked_at` - INTERVAL 36 HOUR))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'timely check requires a fresh fetched document';
END IF;
IF ((NEW.`status` <> 'verified') AND (NEW.`items` <> CAST('[]' AS JSON))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'unavailable sources cannot supply facts';
END IF;
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(NEW.`items`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `item`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
IF ((((((((NOT (app_json_type(`item`) <=> 'object') OR (COALESCE(app_json_scalar_text(app_json_get(`item`, 'kind')), '') NOT IN ('event', 'news'))) OR (COALESCE(app_json_scalar_text(app_json_get(`item`, 'status')), '') NOT IN ('scheduled', 'cancelled', 'postponed'))) OR NOT REGEXP_LIKE(COALESCE(app_json_scalar_text(app_json_get(`item`, 'identity')), ''), '^[0-9a-f]{64}$', 'c')) OR (NOT EXISTS (SELECT 1 AS `value` FROM `app_time_zones` AS `app_time_zones` WHERE (`app_time_zones`.`name` = app_json_scalar_text(app_json_get(`item`, 'timezone')))))) OR NOT (app_json_type(app_json_get(`item`, 'excerpts')) <=> 'array')) OR (JSON_LENGTH(app_json_get(`item`, 'excerpts')) NOT BETWEEN 1 AND 8)) OR (COALESCE(CHAR_LENGTH(app_json_scalar_text(app_json_get(`item`, 'geography_excerpt'))), 0) NOT BETWEEN 1 AND 700)) OR (LOCATE(app_json_scalar_text(app_json_get(`item`, 'geography_excerpt')), NEW.`page_text`) = 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'timely facts require exact page fragments and valid geographic/calendar metadata';
END IF;
BEGIN
DECLARE `_finished_2` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_2` CURSOR FOR SELECT `jsonb_array_elements_text`.`value` AS `value` FROM JSON_TABLE(app_json_get(`item`, 'excerpts'), '$[*]' COLUMNS (`value` LONGTEXT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements_text`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_2` = TRUE;
OPEN `_cursor_2`;
fetch_loop_2: LOOP
FETCH `_cursor_2` INTO `excerpt`;
IF `_finished_2` THEN LEAVE fetch_loop_2; END IF;
IF ((CHAR_LENGTH(`excerpt`) = 0) OR (LOCATE(`excerpt`, NEW.`page_text`) = 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'timely excerpt is not in fetched page';
END IF;
END LOOP;
CLOSE `_cursor_2`;
END;
IF (app_json_scalar_text(app_json_get(`item`, 'kind')) = 'event') THEN
IF (((NOT REGEXP_LIKE(COALESCE(app_json_scalar_text(app_json_get(`item`, 'starts_on')), ''), '^\d{4}-\d{2}-\d{2}$', 'c') OR NOT REGEXP_LIKE(COALESCE(app_json_scalar_text(app_json_get(`item`, 'ends_on')), ''), '^\d{4}-\d{2}-\d{2}$', 'c')) OR (app_date((app_json_scalar_text(app_json_get(`item`, 'ends_on')))) < app_date((app_json_scalar_text(app_json_get(`item`, 'starts_on')))))) OR (app_date((app_json_scalar_text(app_json_get(`item`, 'ends_on')))) > (app_date((app_json_scalar_text(app_json_get(`item`, 'starts_on')))) + INTERVAL (120) DAY))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'event requires a valid explicit calendar range';
END IF;
ELSE
IF (NOT REGEXP_LIKE(COALESCE(app_json_scalar_text(app_json_get(`item`, 'published_on')), ''), '^\d{4}-\d{2}-\d{2}$', 'c') OR (app_date((app_json_scalar_text(app_json_get(`item`, 'published_on')))) NOT BETWEEN (app_date((app_local_time(NEW.`checked_at`, (app_json_scalar_text(app_json_get(`item`, 'timezone')))))) - INTERVAL (7) DAY) AND app_date((app_local_time(NEW.`checked_at`, (app_json_scalar_text(app_json_get(`item`, 'timezone')))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'news requires a recent explicit publication date';
END IF;
END IF;
END LOOP;
CLOSE `_cursor_1`;
END;
SET `NEW`.`page_hash` = (CASE WHEN (NEW.`page_text` IS NULL) THEN NULL ELSE SHA2(NEW.`page_text`, 256) END);
LEAVE guard_body;
END$$

CREATE TRIGGER `timely_checks_immutable_delete` BEFORE DELETE ON `destination_timely_checks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `timely_checks_immutable_update` BEFORE UPDATE ON `destination_timely_checks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `timely_editorial_budget_insert` BEFORE INSERT ON `destination_timely_editorials` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `_discard` = app_transaction_lock('9bnb-timely-editorial-daily-budget');
IF (((SELECT COUNT(*) AS `value` FROM `destination_timely_editorials` AS `destination_timely_editorials` WHERE (`destination_timely_editorials`.`run_id` = NEW.`run_id`)) >= 2) OR ((SELECT COALESCE(SUM(`destination_timely_editorials`.`attempts`), 0) AS `value` FROM `destination_timely_editorials` AS `destination_timely_editorials` WHERE (`destination_timely_editorials`.`run_id` = NEW.`run_id`)) >= 2)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial repairs share the original daily attempt budget';
END IF;
IF ((NEW.`attempts` + (SELECT COALESCE(SUM(`destination_timely_editorials`.`attempts`), 0) AS `value` FROM `destination_timely_editorials` AS `destination_timely_editorials` WHERE ((`destination_timely_editorials`.`run_id` = NEW.`run_id`) AND (`destination_timely_editorials`.`id` <> NEW.`id`)))) > 2) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial paid attempt budget cannot be exceeded by a policy repair';
END IF;
IF ((NEW.`status` = 'ready') AND NOT (app_json_get(NEW.`verification`, 'unsupported_claims') <=> JSON_ARRAY())) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial verification must report no unsupported claims';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `timely_editorial_budget_update` BEFORE UPDATE ON `destination_timely_editorials` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `_discard` = app_transaction_lock('9bnb-timely-editorial-daily-budget');
IF ((NEW.`attempts` + (SELECT COALESCE(SUM(`destination_timely_editorials`.`attempts`), 0) AS `value` FROM `destination_timely_editorials` AS `destination_timely_editorials` WHERE ((`destination_timely_editorials`.`run_id` = NEW.`run_id`) AND (`destination_timely_editorials`.`id` <> NEW.`id`)))) > 2) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial paid attempt budget cannot be exceeded by a policy repair';
END IF;
IF ((NEW.`status` = 'ready') AND NOT (app_json_get(NEW.`verification`, 'unsupported_claims') <=> JSON_ARRAY())) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial verification must report no unsupported claims';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `timely_editorial_guard_insert` BEFORE INSERT ON `destination_timely_editorials` FOR EACH ROW
guard_body: BEGIN
DECLARE `facts` JSON;
DECLARE `item` JSON;
DECLARE `destination` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((NEW.`status` <> 'pending') OR (NEW.`attempts` <> 0))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorials start pending';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `destination` = NULL;
END;
SET `_found` = TRUE;
SELECT `r`.`destination_id` AS `destination_id` INTO `destination` FROM `destination_timely_runs` AS `r` WHERE (((`r`.`id` = NEW.`run_id`) AND (`r`.`scheduled_date` = app_date((app_local_time(NEW.`created_at`, (app_json_scalar_text(app_json_get(`r`.`scope`, 'timezone')))))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_timely_tasks` AS `t` WHERE ((`t`.`run_id` = `r`.`id`) AND (`t`.`status` IN ('pending', 'running')))))) LIMIT 1;
END;
IF ((`destination` IS NULL) OR (NOT EXISTS (SELECT 1 AS `value` FROM `property_snapshots` AS `p` WHERE ((`p`.`id` = NEW.`property_snapshot_id`) AND (`p`.`destination_id` = `destination`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial requires completed research for its property destination';
END IF;
SET `facts` = `timely_article_catalogue`(NEW.`property_snapshot_id`, COALESCE(NEW.`finished_at`, NEW.`created_at`));
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(NEW.`evidence`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `item`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
IF (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`facts`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `f` WHERE (`f`.`value` = `item`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial evidence must be current verified destination facts';
END IF;
END LOOP;
CLOSE `_cursor_1`;
END;
IF (NEW.`status` = 'ready') THEN
IF (((((((NULL <> 'running') OR (NULL <= UTC_TIMESTAMP(6))) OR (NULL IS NULL)) OR NOT (app_json_scalar_text(app_json_get(NEW.`verification`, 'supported')) <=> 'true')) OR NOT (app_json_scalar_text(app_json_get(NEW.`verification`, 'narrative')) <=> 'true')) OR NOT (app_json_type(app_json_get(NEW.`section`, 'paragraphs')) <=> 'array')) OR (JSON_LENGTH(app_json_get(NEW.`section`, 'paragraphs')) NOT BETWEEN 1 AND 4)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial needs an owned execution and passing factual and narrative verification';
END IF;
SET `NEW`.`body_hash` = SHA2(app_json_text(NEW.`section`), 256);
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `timely_editorial_guard_delete` BEFORE DELETE ON `destination_timely_editorials` FOR EACH ROW
guard_body: BEGIN
DECLARE `facts` JSON;
DECLARE `item` JSON;
DECLARE `destination` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial history cannot be deleted';
END$$

CREATE TRIGGER `timely_editorial_guard_update` BEFORE UPDATE ON `destination_timely_editorials` FOR EACH ROW
guard_body: BEGIN
DECLARE `facts` JSON;
DECLARE `item` JSON;
DECLARE `destination` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((NOT ((app_json_remove(JSON_OBJECT('id', NEW.`id`, 'run_id', NEW.`run_id`, 'property_snapshot_id', NEW.`property_snapshot_id`, 'evidence', CAST(NEW.`evidence` AS JSON), 'policy_hash', NEW.`policy_hash`, 'model_name', NEW.`model_name`, 'status', NEW.`status`, 'attempts', NEW.`attempts`, 'ownership_token', NEW.`ownership_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'execution_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`execution_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason', NEW.`reason`, 'section', CAST(NEW.`section` AS JSON), 'verification', CAST(NEW.`verification` AS JSON), 'body_hash', NEW.`body_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'finished_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(NEW.`finished_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')), JSON_ARRAY('status', 'attempts', 'ownership_token', 'lease_expires_at', 'execution_started_at', 'retry_at', 'reason', 'section', 'verification', 'body_hash', 'finished_at'))) <=> (app_json_remove(JSON_OBJECT('id', OLD.`id`, 'run_id', OLD.`run_id`, 'property_snapshot_id', OLD.`property_snapshot_id`, 'evidence', CAST(OLD.`evidence` AS JSON), 'policy_hash', OLD.`policy_hash`, 'model_name', OLD.`model_name`, 'status', OLD.`status`, 'attempts', OLD.`attempts`, 'ownership_token', OLD.`ownership_token`, 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'execution_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`execution_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason', OLD.`reason`, 'section', CAST(OLD.`section` AS JSON), 'verification', CAST(OLD.`verification` AS JSON), 'body_hash', OLD.`body_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'finished_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(OLD.`finished_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')), JSON_ARRAY('status', 'attempts', 'ownership_token', 'lease_expires_at', 'execution_started_at', 'retry_at', 'reason', 'section', 'verification', 'body_hash', 'finished_at')))) OR (OLD.`status` IN ('ready', 'failed'))) OR (NEW.`attempts` < OLD.`attempts`)) OR (NEW.`attempts` > (OLD.`attempts` + 1))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial inputs, terminal results and attempt budgets are immutable';
END IF;
IF (NEW.`status` = 'ready') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `destination` = NULL;
END;
SET `_found` = TRUE;
SELECT `r`.`destination_id` AS `destination_id` INTO `destination` FROM `destination_timely_runs` AS `r` WHERE (((`r`.`id` = NEW.`run_id`) AND (`r`.`scheduled_date` = app_date((app_local_time(NEW.`created_at`, (app_json_scalar_text(app_json_get(`r`.`scope`, 'timezone')))))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_timely_tasks` AS `t` WHERE ((`t`.`run_id` = `r`.`id`) AND (`t`.`status` IN ('pending', 'running')))))) LIMIT 1;
END;
IF ((`destination` IS NULL) OR (NOT EXISTS (SELECT 1 AS `value` FROM `property_snapshots` AS `p` WHERE ((`p`.`id` = NEW.`property_snapshot_id`) AND (`p`.`destination_id` = `destination`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial requires completed research for its property destination';
END IF;
SET `facts` = `timely_article_catalogue`(NEW.`property_snapshot_id`, COALESCE(NEW.`finished_at`, NEW.`created_at`));
BEGIN
DECLARE `_finished_1` BOOLEAN DEFAULT FALSE;
DECLARE `_cursor_1` CURSOR FOR SELECT `jsonb_array_elements`.`value` AS `value` FROM JSON_TABLE(NEW.`evidence`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `jsonb_array_elements`;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET `_finished_1` = TRUE;
OPEN `_cursor_1`;
fetch_loop_1: LOOP
FETCH `_cursor_1` INTO `item`;
IF `_finished_1` THEN LEAVE fetch_loop_1; END IF;
IF (NOT EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`facts`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `f` WHERE (`f`.`value` = `item`))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial evidence must be current verified destination facts';
END IF;
END LOOP;
CLOSE `_cursor_1`;
END;
END IF;
IF (NEW.`status` = 'ready') THEN
IF (((((((OLD.`status` <> 'running') OR (OLD.`lease_expires_at` <= UTC_TIMESTAMP(6))) OR (OLD.`execution_started_at` IS NULL)) OR NOT (app_json_scalar_text(app_json_get(NEW.`verification`, 'supported')) <=> 'true')) OR NOT (app_json_scalar_text(app_json_get(NEW.`verification`, 'narrative')) <=> 'true')) OR NOT (app_json_type(app_json_get(NEW.`section`, 'paragraphs')) <=> 'array')) OR (JSON_LENGTH(app_json_get(NEW.`section`, 'paragraphs')) NOT BETWEEN 1 AND 4)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'editorial needs an owned execution and passing factual and narrative verification';
END IF;
SET `NEW`.`body_hash` = SHA2(app_json_text(NEW.`section`), 256);
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `timely_locality_items_insert` BEFORE INSERT ON `destination_timely_checks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF EXISTS (SELECT 1 AS `value` FROM `destination_timely_tasks` AS `t` JOIN `destination_timely_runs` AS `r` ON (`r`.`id` = `t`.`run_id`) , JSON_TABLE(NEW.`items`, '$[*]' COLUMNS (`value` JSON PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `item` WHERE ((`t`.`id` = NEW.`task_id`) AND (NOT `timely_locality_matches`(app_json_scalar_text(app_json_get(`item`.`value`, 'geography_excerpt')), `r`.`scope`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'event geography must explicitly identify the configured city or reviewed metropolitan locality';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `timely_primary_items_insert` BEFORE INSERT ON `destination_timely_checks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((JSON_LENGTH(NEW.`items`) > 0) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_timely_tasks` AS `t` JOIN `destination_timely_runs` AS `r` ON (`r`.`id` = `t`.`run_id`) WHERE ((`t`.`id` = NEW.`task_id`) AND `timely_primary_page`(NEW.`source_url`, `r`.`scope`))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'event facts require an approved primary page under the current source policy';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `timely_run_budget_insert` BEFORE INSERT ON `destination_timely_runs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `_discard` = app_transaction_lock('9bnb-timely-research-daily-budget');
IF (NEW.`revision` <> (SELECT (COUNT(*) + 1) AS `value` FROM `destination_timely_runs` AS `destination_timely_runs` WHERE ((`destination_timely_runs`.`destination_id` = NEW.`destination_id`) AND (`destination_timely_runs`.`scheduled_date` = NEW.`scheduled_date`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'daily research revisions must be consecutive and bounded';
END IF;
LEAVE guard_body;
END$$

CREATE TRIGGER `timely_runs_immutable_delete` BEFORE DELETE ON `destination_timely_runs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `timely_runs_immutable_update` BEFORE UPDATE ON `destination_timely_runs` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'immutable content audit';
END$$

CREATE TRIGGER `timely_task_identity_guard_delete` BEFORE DELETE ON `destination_timely_tasks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'timely task history cannot be deleted';
END$$

CREATE TRIGGER `timely_task_identity_guard_update` BEFORE UPDATE ON `destination_timely_tasks` FOR EACH ROW
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (((((((NEW.`run_id` <> OLD.`run_id`) OR (NEW.`kind` <> OLD.`kind`)) OR (NEW.`url` <> OLD.`url`)) OR (NEW.`created_at` <> OLD.`created_at`)) OR (NEW.`attempts` < OLD.`attempts`)) OR (NEW.`attempts` > (OLD.`attempts` + 1))) OR (OLD.`status` IN ('completed', 'failed'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'timely task identity, terminal results and attempt budgets are immutable';
END IF;
LEAVE guard_body;
END$$
DELIMITER ;
