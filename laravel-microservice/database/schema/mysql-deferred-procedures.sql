DELIMITER $$
CREATE PROCEDURE `content_generation_atomic_completion_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `d` JSON;
DECLARE `missing` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (app_json_scalar_text(app_json_get(`NEW`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `d` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_drafts`.`id`, 'request_id', `content_drafts`.`request_id`, 'evaluation_id', `content_drafts`.`evaluation_id`, 'attempt_id', `content_drafts`.`attempt_id`, 'destination_id', `content_drafts`.`destination_id`, 'property_snapshot_id', `content_drafts`.`property_snapshot_id`, 'opportunity_id', `content_drafts`.`opportunity_id`, 'target_content_id', `content_drafts`.`target_content_id`, 'locale', `content_drafts`.`locale`, 'action', `content_drafts`.`action`, 'content_type', `content_drafts`.`content_type`, 'generation_mode', `content_drafts`.`generation_mode`, 'title', `content_drafts`.`title`, 'excerpt', `content_drafts`.`excerpt`, 'body_markdown', `content_drafts`.`body_markdown`, 'body_hash', `content_drafts`.`body_hash`, 'word_count', `content_drafts`.`word_count`, 'max_prior_similarity', `content_drafts`.`max_prior_similarity`, 'provider', `content_drafts`.`provider`, 'model_name', `content_drafts`.`model_name`, 'review_status', `content_drafts`.`review_status`, 'publication_status', `content_drafts`.`publication_status`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_drafts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `d` FROM `content_drafts` AS `content_drafts` WHERE (`content_drafts`.`evaluation_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_draft_sections` AS `content_draft_sections` WHERE (`content_draft_sections`.`draft_id` = CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completed generation requires sections';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `missing` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `missing` FROM `content_draft_sections` AS `s` CROSS JOIN JSON_TABLE(app_integer_series(0, (JSON_LENGTH(`s`.`paragraphs`) - 1)), '$[*]' COLUMNS (`pos` BIGINT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `n` WHERE (((`s`.`draft_id` = CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED)) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_draft_groundings` AS `g` WHERE (((`g`.`draft_id` = CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED)) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = `n`.`pos`))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_draft_local_groundings` AS `g` WHERE (((`g`.`draft_id` = CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED)) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = `n`.`pos`))))) LIMIT 1;
END;
IF (`missing` <> 0) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'every generated paragraph requires persisted provenance';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `content_generation_atomic_completion_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `d` JSON;
DECLARE `missing` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (app_json_scalar_text(app_json_get(`NEW`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `d` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_drafts`.`id`, 'request_id', `content_drafts`.`request_id`, 'evaluation_id', `content_drafts`.`evaluation_id`, 'attempt_id', `content_drafts`.`attempt_id`, 'destination_id', `content_drafts`.`destination_id`, 'property_snapshot_id', `content_drafts`.`property_snapshot_id`, 'opportunity_id', `content_drafts`.`opportunity_id`, 'target_content_id', `content_drafts`.`target_content_id`, 'locale', `content_drafts`.`locale`, 'action', `content_drafts`.`action`, 'content_type', `content_drafts`.`content_type`, 'generation_mode', `content_drafts`.`generation_mode`, 'title', `content_drafts`.`title`, 'excerpt', `content_drafts`.`excerpt`, 'body_markdown', `content_drafts`.`body_markdown`, 'body_hash', `content_drafts`.`body_hash`, 'word_count', `content_drafts`.`word_count`, 'max_prior_similarity', `content_drafts`.`max_prior_similarity`, 'provider', `content_drafts`.`provider`, 'model_name', `content_drafts`.`model_name`, 'review_status', `content_drafts`.`review_status`, 'publication_status', `content_drafts`.`publication_status`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_drafts`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `d` FROM `content_drafts` AS `content_drafts` WHERE (`content_drafts`.`evaluation_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_draft_sections` AS `content_draft_sections` WHERE (`content_draft_sections`.`draft_id` = CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completed generation requires sections';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `missing` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `missing` FROM `content_draft_sections` AS `s` CROSS JOIN JSON_TABLE(app_integer_series(0, (JSON_LENGTH(`s`.`paragraphs`) - 1)), '$[*]' COLUMNS (`pos` BIGINT PATH '$' NULL ON EMPTY ERROR ON ERROR)) AS `n` WHERE (((`s`.`draft_id` = CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED)) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_draft_groundings` AS `g` WHERE (((`g`.`draft_id` = CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED)) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = `n`.`pos`))))) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_draft_local_groundings` AS `g` WHERE (((`g`.`draft_id` = CAST(app_json_scalar_text(app_json_get(`d`, 'id')) AS SIGNED)) AND (`g`.`section_position` = `s`.`position`)) AND (`g`.`paragraph_position` = `n`.`pos`))))) LIMIT 1;
END;
IF (`missing` <> 0) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'every generated paragraph requires persisted provenance';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `content_generation_request_plan_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((app_json_scalar_text(app_json_get(`NEW`, 'request_kind')) = 'opportunity') AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_contexts` AS `content_generation_contexts` WHERE (`content_generation_contexts`.`request_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'new opportunity generation requires an atomic SEO plan context';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `inventory_snapshot_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_snapshots` AS `s` JOIN `content_inventory_scopes` AS `c` ON (`c`.`current_snapshot_id` = `s`.`id`) WHERE ((`s`.`id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED)) AND (`s`.`status` = 'complete')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'inventory batch must seal and advance pointer atomically';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `inventory_snapshot_atomic_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_snapshots` AS `s` JOIN `content_inventory_scopes` AS `c` ON (`c`.`current_snapshot_id` = `s`.`id`) WHERE ((`s`.`id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED)) AND (`s`.`status` = 'complete')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'inventory batch must seal and advance pointer atomically';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `opportunity_attempt_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `opps` INT;
DECLARE `eligible` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'evaluation_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE (`content_opportunity_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_attempts`.`id`, 'evaluation_id', `content_opportunity_attempts`.`evaluation_id`, 'ownership_token', `content_opportunity_attempts`.`ownership_token`, 'attempt_number', `content_opportunity_attempts`.`attempt_number`, 'status', `content_opportunity_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_opportunity_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_attempts`.`reason_code`) INTO `a` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE ((`content_opportunity_attempts`.`evaluation_id` = `eid`) AND (`content_opportunity_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `opps` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `opps` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE ((`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`content_opportunity_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`opps` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial opportunity commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_opportunity_inputs`.`attempt_id`, 'evaluation_id', `content_opportunity_inputs`.`evaluation_id`, 'input_token', `content_opportunity_inputs`.`input_token`, 'inventory_snapshot_id', `content_opportunity_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_opportunity_inputs`.`payload` AS JSON), 'input_hash', `content_opportunity_inputs`.`input_hash`) INTO `m` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE (`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
SET `eligible` = JSON_LENGTH(app_json_get(app_json_get(`m`, 'payload'), 'claims'));
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed') OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'opportunity_count')) AS SIGNED) <> `opps`)) OR (NOT `content_finalization_processable`(CAST(app_json_scalar_text(app_json_get(`e`, 'finalization_id')) AS SIGNED)))) OR NOT (app_json_get(`m`, 'payload') <=> `build_content_opportunity_input`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic opportunity completion';
END IF;
IF (`eligible` = 0) THEN
IF (((`opps` <> 0) OR (app_json_scalar_text(app_json_get(`e`, 'provider')) IS NOT NULL)) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> ((CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'finalization'), 'research_scope')) = 'baseline') THEN 'baseline_zero_evidence' ELSE 'repeat_only' END)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'zero evidence is deterministic no action';
END IF;
ELSE
IF (((NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_scopes` AS `c` JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `c`.`current_snapshot_id`) WHERE ((((`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'destination_id')) AS SIGNED)) AND (`s`.`id` = CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED))) AND (`s`.`valid_until` > UTC_TIMESTAMP(6))) AND (`s`.`valid_until` > app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))))) OR (((`opps` > 0) AND (((app_json_scalar_text(app_json_get(`e`, 'provider')) IS NULL) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> 'opportunities_identified')))))) OR (((`opps` = 0) AND (app_json_scalar_text(app_json_get(`e`, 'reason_code')) NOT IN ('insufficient_content_value', 'duplicate_pending_opportunity'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completion requires current inventory and controlled result';
END IF;
END IF;
IF EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `o` WHERE ((`o`.`evaluation_id` = `eid`) AND ((((`o`.`attempt_id` <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) OR (`o`.`created_at` <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (JSON_LENGTH(`o`.`evidence_claim_ids`) <> (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `b` WHERE (`b`.`opportunity_id` = `o`.`id`))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity must commit with exact successful attempt and complete evidence';
END IF;
ELSEIF ((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait', 'exhausted')) AND (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) > 0)) THEN
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'inventory_wait') AND (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'deferred')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait')) AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL 5 MINUTE))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'release must match exact terminal attempt';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `opportunity_attempt_atomic_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `opps` INT;
DECLARE `eligible` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'evaluation_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE (`content_opportunity_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_attempts`.`id`, 'evaluation_id', `content_opportunity_attempts`.`evaluation_id`, 'ownership_token', `content_opportunity_attempts`.`ownership_token`, 'attempt_number', `content_opportunity_attempts`.`attempt_number`, 'status', `content_opportunity_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_opportunity_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_attempts`.`reason_code`) INTO `a` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE ((`content_opportunity_attempts`.`evaluation_id` = `eid`) AND (`content_opportunity_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `opps` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `opps` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE ((`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`content_opportunity_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`opps` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial opportunity commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_opportunity_inputs`.`attempt_id`, 'evaluation_id', `content_opportunity_inputs`.`evaluation_id`, 'input_token', `content_opportunity_inputs`.`input_token`, 'inventory_snapshot_id', `content_opportunity_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_opportunity_inputs`.`payload` AS JSON), 'input_hash', `content_opportunity_inputs`.`input_hash`) INTO `m` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE (`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
SET `eligible` = JSON_LENGTH(app_json_get(app_json_get(`m`, 'payload'), 'claims'));
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed') OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'opportunity_count')) AS SIGNED) <> `opps`)) OR (NOT `content_finalization_processable`(CAST(app_json_scalar_text(app_json_get(`e`, 'finalization_id')) AS SIGNED)))) OR NOT (app_json_get(`m`, 'payload') <=> `build_content_opportunity_input`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic opportunity completion';
END IF;
IF (`eligible` = 0) THEN
IF (((`opps` <> 0) OR (app_json_scalar_text(app_json_get(`e`, 'provider')) IS NOT NULL)) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> ((CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'finalization'), 'research_scope')) = 'baseline') THEN 'baseline_zero_evidence' ELSE 'repeat_only' END)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'zero evidence is deterministic no action';
END IF;
ELSE
IF (((NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_scopes` AS `c` JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `c`.`current_snapshot_id`) WHERE ((((`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'destination_id')) AS SIGNED)) AND (`s`.`id` = CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED))) AND (`s`.`valid_until` > UTC_TIMESTAMP(6))) AND (`s`.`valid_until` > app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))))) OR (((`opps` > 0) AND (((app_json_scalar_text(app_json_get(`e`, 'provider')) IS NULL) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> 'opportunities_identified')))))) OR (((`opps` = 0) AND (app_json_scalar_text(app_json_get(`e`, 'reason_code')) NOT IN ('insufficient_content_value', 'duplicate_pending_opportunity'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completion requires current inventory and controlled result';
END IF;
END IF;
IF EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `o` WHERE ((`o`.`evaluation_id` = `eid`) AND ((((`o`.`attempt_id` <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) OR (`o`.`created_at` <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (JSON_LENGTH(`o`.`evidence_claim_ids`) <> (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `b` WHERE (`b`.`opportunity_id` = `o`.`id`))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity must commit with exact successful attempt and complete evidence';
END IF;
ELSEIF ((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait', 'exhausted')) AND (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) > 0)) THEN
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'inventory_wait') AND (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'deferred')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait')) AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL 5 MINUTE))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'release must match exact terminal attempt';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `opportunity_evaluation_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `opps` INT;
DECLARE `eligible` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE (`content_opportunity_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_attempts`.`id`, 'evaluation_id', `content_opportunity_attempts`.`evaluation_id`, 'ownership_token', `content_opportunity_attempts`.`ownership_token`, 'attempt_number', `content_opportunity_attempts`.`attempt_number`, 'status', `content_opportunity_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_opportunity_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_attempts`.`reason_code`) INTO `a` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE ((`content_opportunity_attempts`.`evaluation_id` = `eid`) AND (`content_opportunity_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `opps` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `opps` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE ((`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`content_opportunity_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`opps` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial opportunity commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_opportunity_inputs`.`attempt_id`, 'evaluation_id', `content_opportunity_inputs`.`evaluation_id`, 'input_token', `content_opportunity_inputs`.`input_token`, 'inventory_snapshot_id', `content_opportunity_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_opportunity_inputs`.`payload` AS JSON), 'input_hash', `content_opportunity_inputs`.`input_hash`) INTO `m` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE (`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
SET `eligible` = JSON_LENGTH(app_json_get(app_json_get(`m`, 'payload'), 'claims'));
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed') OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'opportunity_count')) AS SIGNED) <> `opps`)) OR (NOT `content_finalization_processable`(CAST(app_json_scalar_text(app_json_get(`e`, 'finalization_id')) AS SIGNED)))) OR NOT (app_json_get(`m`, 'payload') <=> `build_content_opportunity_input`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic opportunity completion';
END IF;
IF (`eligible` = 0) THEN
IF (((`opps` <> 0) OR (app_json_scalar_text(app_json_get(`e`, 'provider')) IS NOT NULL)) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> ((CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'finalization'), 'research_scope')) = 'baseline') THEN 'baseline_zero_evidence' ELSE 'repeat_only' END)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'zero evidence is deterministic no action';
END IF;
ELSE
IF (((NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_scopes` AS `c` JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `c`.`current_snapshot_id`) WHERE ((((`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'destination_id')) AS SIGNED)) AND (`s`.`id` = CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED))) AND (`s`.`valid_until` > UTC_TIMESTAMP(6))) AND (`s`.`valid_until` > app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))))) OR (((`opps` > 0) AND (((app_json_scalar_text(app_json_get(`e`, 'provider')) IS NULL) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> 'opportunities_identified')))))) OR (((`opps` = 0) AND (app_json_scalar_text(app_json_get(`e`, 'reason_code')) NOT IN ('insufficient_content_value', 'duplicate_pending_opportunity'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completion requires current inventory and controlled result';
END IF;
END IF;
IF EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `o` WHERE ((`o`.`evaluation_id` = `eid`) AND ((((`o`.`attempt_id` <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) OR (`o`.`created_at` <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (JSON_LENGTH(`o`.`evidence_claim_ids`) <> (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `b` WHERE (`b`.`opportunity_id` = `o`.`id`))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity must commit with exact successful attempt and complete evidence';
END IF;
ELSEIF ((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait', 'exhausted')) AND (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) > 0)) THEN
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'inventory_wait') AND (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'deferred')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait')) AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL 5 MINUTE))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'release must match exact terminal attempt';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `opportunity_evaluation_atomic_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `opps` INT;
DECLARE `eligible` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE (`content_opportunity_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_attempts`.`id`, 'evaluation_id', `content_opportunity_attempts`.`evaluation_id`, 'ownership_token', `content_opportunity_attempts`.`ownership_token`, 'attempt_number', `content_opportunity_attempts`.`attempt_number`, 'status', `content_opportunity_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_opportunity_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_attempts`.`reason_code`) INTO `a` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE ((`content_opportunity_attempts`.`evaluation_id` = `eid`) AND (`content_opportunity_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `opps` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `opps` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE ((`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`content_opportunity_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`opps` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial opportunity commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_opportunity_inputs`.`attempt_id`, 'evaluation_id', `content_opportunity_inputs`.`evaluation_id`, 'input_token', `content_opportunity_inputs`.`input_token`, 'inventory_snapshot_id', `content_opportunity_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_opportunity_inputs`.`payload` AS JSON), 'input_hash', `content_opportunity_inputs`.`input_hash`) INTO `m` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE (`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
SET `eligible` = JSON_LENGTH(app_json_get(app_json_get(`m`, 'payload'), 'claims'));
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed') OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'opportunity_count')) AS SIGNED) <> `opps`)) OR (NOT `content_finalization_processable`(CAST(app_json_scalar_text(app_json_get(`e`, 'finalization_id')) AS SIGNED)))) OR NOT (app_json_get(`m`, 'payload') <=> `build_content_opportunity_input`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic opportunity completion';
END IF;
IF (`eligible` = 0) THEN
IF (((`opps` <> 0) OR (app_json_scalar_text(app_json_get(`e`, 'provider')) IS NOT NULL)) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> ((CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'finalization'), 'research_scope')) = 'baseline') THEN 'baseline_zero_evidence' ELSE 'repeat_only' END)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'zero evidence is deterministic no action';
END IF;
ELSE
IF (((NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_scopes` AS `c` JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `c`.`current_snapshot_id`) WHERE ((((`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'destination_id')) AS SIGNED)) AND (`s`.`id` = CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED))) AND (`s`.`valid_until` > UTC_TIMESTAMP(6))) AND (`s`.`valid_until` > app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))))) OR (((`opps` > 0) AND (((app_json_scalar_text(app_json_get(`e`, 'provider')) IS NULL) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> 'opportunities_identified')))))) OR (((`opps` = 0) AND (app_json_scalar_text(app_json_get(`e`, 'reason_code')) NOT IN ('insufficient_content_value', 'duplicate_pending_opportunity'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completion requires current inventory and controlled result';
END IF;
END IF;
IF EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `o` WHERE ((`o`.`evaluation_id` = `eid`) AND ((((`o`.`attempt_id` <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) OR (`o`.`created_at` <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (JSON_LENGTH(`o`.`evidence_claim_ids`) <> (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `b` WHERE (`b`.`opportunity_id` = `o`.`id`))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity must commit with exact successful attempt and complete evidence';
END IF;
ELSEIF ((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait', 'exhausted')) AND (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) > 0)) THEN
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'inventory_wait') AND (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'deferred')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait')) AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL 5 MINUTE))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'release must match exact terminal attempt';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `opportunity_evidence_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `opps` INT;
DECLARE `eligible` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `eid` = NULL;
END;
SET `_found` = TRUE;
SELECT `content_opportunities`.`evaluation_id` AS `evaluation_id` INTO `eid` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'opportunity_id')) AS SIGNED)) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE (`content_opportunity_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_attempts`.`id`, 'evaluation_id', `content_opportunity_attempts`.`evaluation_id`, 'ownership_token', `content_opportunity_attempts`.`ownership_token`, 'attempt_number', `content_opportunity_attempts`.`attempt_number`, 'status', `content_opportunity_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_opportunity_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_attempts`.`reason_code`) INTO `a` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE ((`content_opportunity_attempts`.`evaluation_id` = `eid`) AND (`content_opportunity_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `opps` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `opps` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE ((`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`content_opportunity_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`opps` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial opportunity commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_opportunity_inputs`.`attempt_id`, 'evaluation_id', `content_opportunity_inputs`.`evaluation_id`, 'input_token', `content_opportunity_inputs`.`input_token`, 'inventory_snapshot_id', `content_opportunity_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_opportunity_inputs`.`payload` AS JSON), 'input_hash', `content_opportunity_inputs`.`input_hash`) INTO `m` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE (`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
SET `eligible` = JSON_LENGTH(app_json_get(app_json_get(`m`, 'payload'), 'claims'));
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed') OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'opportunity_count')) AS SIGNED) <> `opps`)) OR (NOT `content_finalization_processable`(CAST(app_json_scalar_text(app_json_get(`e`, 'finalization_id')) AS SIGNED)))) OR NOT (app_json_get(`m`, 'payload') <=> `build_content_opportunity_input`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic opportunity completion';
END IF;
IF (`eligible` = 0) THEN
IF (((`opps` <> 0) OR (app_json_scalar_text(app_json_get(`e`, 'provider')) IS NOT NULL)) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> ((CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'finalization'), 'research_scope')) = 'baseline') THEN 'baseline_zero_evidence' ELSE 'repeat_only' END)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'zero evidence is deterministic no action';
END IF;
ELSE
IF (((NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_scopes` AS `c` JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `c`.`current_snapshot_id`) WHERE ((((`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'destination_id')) AS SIGNED)) AND (`s`.`id` = CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED))) AND (`s`.`valid_until` > UTC_TIMESTAMP(6))) AND (`s`.`valid_until` > app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))))) OR (((`opps` > 0) AND (((app_json_scalar_text(app_json_get(`e`, 'provider')) IS NULL) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> 'opportunities_identified')))))) OR (((`opps` = 0) AND (app_json_scalar_text(app_json_get(`e`, 'reason_code')) NOT IN ('insufficient_content_value', 'duplicate_pending_opportunity'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completion requires current inventory and controlled result';
END IF;
END IF;
IF EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `o` WHERE ((`o`.`evaluation_id` = `eid`) AND ((((`o`.`attempt_id` <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) OR (`o`.`created_at` <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (JSON_LENGTH(`o`.`evidence_claim_ids`) <> (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `b` WHERE (`b`.`opportunity_id` = `o`.`id`))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity must commit with exact successful attempt and complete evidence';
END IF;
ELSEIF ((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait', 'exhausted')) AND (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) > 0)) THEN
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'inventory_wait') AND (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'deferred')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait')) AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL 5 MINUTE))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'release must match exact terminal attempt';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `opportunity_input_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `opps` INT;
DECLARE `eligible` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'evaluation_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE (`content_opportunity_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_attempts`.`id`, 'evaluation_id', `content_opportunity_attempts`.`evaluation_id`, 'ownership_token', `content_opportunity_attempts`.`ownership_token`, 'attempt_number', `content_opportunity_attempts`.`attempt_number`, 'status', `content_opportunity_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_opportunity_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_attempts`.`reason_code`) INTO `a` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE ((`content_opportunity_attempts`.`evaluation_id` = `eid`) AND (`content_opportunity_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `opps` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `opps` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE ((`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`content_opportunity_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`opps` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial opportunity commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_opportunity_inputs`.`attempt_id`, 'evaluation_id', `content_opportunity_inputs`.`evaluation_id`, 'input_token', `content_opportunity_inputs`.`input_token`, 'inventory_snapshot_id', `content_opportunity_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_opportunity_inputs`.`payload` AS JSON), 'input_hash', `content_opportunity_inputs`.`input_hash`) INTO `m` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE (`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
SET `eligible` = JSON_LENGTH(app_json_get(app_json_get(`m`, 'payload'), 'claims'));
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed') OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'opportunity_count')) AS SIGNED) <> `opps`)) OR (NOT `content_finalization_processable`(CAST(app_json_scalar_text(app_json_get(`e`, 'finalization_id')) AS SIGNED)))) OR NOT (app_json_get(`m`, 'payload') <=> `build_content_opportunity_input`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic opportunity completion';
END IF;
IF (`eligible` = 0) THEN
IF (((`opps` <> 0) OR (app_json_scalar_text(app_json_get(`e`, 'provider')) IS NOT NULL)) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> ((CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'finalization'), 'research_scope')) = 'baseline') THEN 'baseline_zero_evidence' ELSE 'repeat_only' END)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'zero evidence is deterministic no action';
END IF;
ELSE
IF (((NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_scopes` AS `c` JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `c`.`current_snapshot_id`) WHERE ((((`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'destination_id')) AS SIGNED)) AND (`s`.`id` = CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED))) AND (`s`.`valid_until` > UTC_TIMESTAMP(6))) AND (`s`.`valid_until` > app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))))) OR (((`opps` > 0) AND (((app_json_scalar_text(app_json_get(`e`, 'provider')) IS NULL) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> 'opportunities_identified')))))) OR (((`opps` = 0) AND (app_json_scalar_text(app_json_get(`e`, 'reason_code')) NOT IN ('insufficient_content_value', 'duplicate_pending_opportunity'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completion requires current inventory and controlled result';
END IF;
END IF;
IF EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `o` WHERE ((`o`.`evaluation_id` = `eid`) AND ((((`o`.`attempt_id` <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) OR (`o`.`created_at` <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (JSON_LENGTH(`o`.`evidence_claim_ids`) <> (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `b` WHERE (`b`.`opportunity_id` = `o`.`id`))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity must commit with exact successful attempt and complete evidence';
END IF;
ELSEIF ((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait', 'exhausted')) AND (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) > 0)) THEN
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'inventory_wait') AND (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'deferred')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait')) AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL 5 MINUTE))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'release must match exact terminal attempt';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `opportunity_row_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `opps` INT;
DECLARE `eligible` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'evaluation_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_evaluations`.`id`, 'finalization_id', `content_opportunity_evaluations`.`finalization_id`, 'assessment_id', `content_opportunity_evaluations`.`assessment_id`, 'destination_id', `content_opportunity_evaluations`.`destination_id`, 'status', `content_opportunity_evaluations`.`status`, 'ownership_token', `content_opportunity_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `content_opportunity_evaluations`.`attempt_count`, 'failure_count', `content_opportunity_evaluations`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_evaluations`.`reason_code`, 'outcome', `content_opportunity_evaluations`.`outcome`, 'opportunity_count', `content_opportunity_evaluations`.`opportunity_count`, 'policy_version', `content_opportunity_evaluations`.`policy_version`, 'provider', `content_opportunity_evaluations`.`provider`, 'model_name', `content_opportunity_evaluations`.`model_name`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_request_id', `content_opportunity_evaluations`.`editorial_request_id`) INTO `e` FROM `content_opportunity_evaluations` AS `content_opportunity_evaluations` WHERE (`content_opportunity_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`content_opportunity_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE (`content_opportunity_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `content_opportunity_attempts`.`id`, 'evaluation_id', `content_opportunity_attempts`.`evaluation_id`, 'ownership_token', `content_opportunity_attempts`.`ownership_token`, 'attempt_number', `content_opportunity_attempts`.`attempt_number`, 'status', `content_opportunity_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `content_opportunity_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `content_opportunity_attempts`.`reason_code`) INTO `a` FROM `content_opportunity_attempts` AS `content_opportunity_attempts` WHERE ((`content_opportunity_attempts`.`evaluation_id` = `eid`) AND (`content_opportunity_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `opps` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `opps` FROM `content_opportunities` AS `content_opportunities` WHERE (`content_opportunities`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE ((`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`content_opportunity_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`opps` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial opportunity commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `content_opportunity_inputs`.`attempt_id`, 'evaluation_id', `content_opportunity_inputs`.`evaluation_id`, 'input_token', `content_opportunity_inputs`.`input_token`, 'inventory_snapshot_id', `content_opportunity_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`content_opportunity_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`content_opportunity_inputs`.`payload` AS JSON), 'input_hash', `content_opportunity_inputs`.`input_hash`) INTO `m` FROM `content_opportunity_inputs` AS `content_opportunity_inputs` WHERE (`content_opportunity_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
SET `eligible` = JSON_LENGTH(app_json_get(app_json_get(`m`, 'payload'), 'claims'));
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed') OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'opportunity_count')) AS SIGNED) <> `opps`)) OR (NOT `content_finalization_processable`(CAST(app_json_scalar_text(app_json_get(`e`, 'finalization_id')) AS SIGNED)))) OR NOT (app_json_get(`m`, 'payload') <=> `build_content_opportunity_input`(CAST(app_json_scalar_text(app_json_get(`e`, 'id')) AS SIGNED), CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic opportunity completion';
END IF;
IF (`eligible` = 0) THEN
IF (((`opps` <> 0) OR (app_json_scalar_text(app_json_get(`e`, 'provider')) IS NOT NULL)) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> ((CASE WHEN (app_json_scalar_text(app_json_get(app_json_get(app_json_get(`m`, 'payload'), 'finalization'), 'research_scope')) = 'baseline') THEN 'baseline_zero_evidence' ELSE 'repeat_only' END)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'zero evidence is deterministic no action';
END IF;
ELSE
IF (((NOT EXISTS (SELECT 1 AS `value` FROM `content_inventory_scopes` AS `c` JOIN `content_inventory_snapshots` AS `s` ON (`s`.`id` = `c`.`current_snapshot_id`) WHERE ((((`c`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`e`, 'destination_id')) AS SIGNED)) AND (`s`.`id` = CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED))) AND (`s`.`valid_until` > UTC_TIMESTAMP(6))) AND (`s`.`valid_until` > app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))))) OR (((`opps` > 0) AND (((app_json_scalar_text(app_json_get(`e`, 'provider')) IS NULL) OR (app_json_scalar_text(app_json_get(`e`, 'reason_code')) <> 'opportunities_identified')))))) OR (((`opps` = 0) AND (app_json_scalar_text(app_json_get(`e`, 'reason_code')) NOT IN ('insufficient_content_value', 'duplicate_pending_opportunity'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'completion requires current inventory and controlled result';
END IF;
END IF;
IF EXISTS (SELECT 1 AS `value` FROM `content_opportunities` AS `o` WHERE ((`o`.`evaluation_id` = `eid`) AND ((((`o`.`attempt_id` <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) OR (`o`.`created_at` <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (JSON_LENGTH(`o`.`evidence_claim_ids`) <> (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `b` WHERE (`b`.`opportunity_id` = `o`.`id`))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'opportunity must commit with exact successful attempt and complete evidence';
END IF;
ELSEIF ((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait', 'exhausted')) AND (CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) > 0)) THEN
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'inventory_wait') AND (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'deferred')))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) IN ('retry_wait', 'inventory_wait')) AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL 5 MINUTE))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'release must match exact terminal attempt';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `property_article_context_required_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((app_json_scalar_text(app_json_get(`NEW`, 'request_kind')) = 'property_topic') AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_article_topics` AS `t` JOIN `content_article_days` AS `day` ON ((`day`.`id` = `t`.`day_id`) AND (`day`.`request_id` = `t`.`request_id`)) WHERE (`t`.`request_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'daily article request requires an atomic topic and daily reservation';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `property_review_binding_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((app_json_scalar_text(app_json_get(`NEW`, 'action')) = 'regenerate') AND (NOT EXISTS (SELECT 1 AS `value` FROM `content_generation_requests` AS `r` JOIN `content_property_draft_contexts` AS `c` ON (`c`.`request_id` = `r`.`id`) WHERE ((`r`.`property_review_event_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED)) AND (`c`.`parent_draft_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'draft_id')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'regeneration event and exact request/context must commit atomically';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_assessed_research_finalization_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `destination_research_states` WHERE ((((((((`destination_research_states`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'destination_id')) AS SIGNED)) AND (`destination_research_states`.`status` = app_json_scalar_text(app_json_get(`NEW`, 'status')))) AND (`destination_research_states`.`assessment_verification_id` IS NULL)) AND (`destination_research_states`.`fallback_execution_id` IS NULL)) AND (`destination_research_states`.`last_researched_at` = app_timestamp(app_json_scalar_text(app_json_get(`NEW`, 'completed_at'))))) AND (`destination_research_states`.`initial_researched_at` = app_timestamp(app_json_scalar_text(app_json_get(`NEW`, 'initial_researched_at'))))) AND (`destination_research_states`.`next_research_at` = app_timestamp(app_json_scalar_text(app_json_get(`NEW`, 'next_research_at'))))) AND (`destination_research_states`.`last_meaningful_change_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`NEW`, 'last_meaningful_change_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Finalization and exact destination cadence must commit atomically';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_atomic_assessment_decisions_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `parent_id` BIGINT;
DECLARE `expected_attempt` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `parent_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'assessment_id')) AS SIGNED);
SET `expected_attempt` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'attempt_id')) AS SIGNED);
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessments` AS `a` JOIN `destination_evidence_assessment_attempts` AS `t` ON (`t`.`assessment_id` = `a`.`id`) WHERE (((((`a`.`id` = `parent_id`) AND (`a`.`status` = 'completed')) AND (`t`.`id` = `expected_attempt`)) AND (`t`.`status` = 'completed')) AND (`t`.`attempt_number` = `a`.`attempt_count`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'All assessment decisions must commit with their completed exact attempt and assessment';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_atomic_assessment_input_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `parent_id` BIGINT;
DECLARE `expected_attempt` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `expected_attempt` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'attempt_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `parent_id` = NULL;
END;
SET `_found` = TRUE;
SELECT `destination_evidence_assessment_attempts`.`assessment_id` AS `assessment_id` INTO `parent_id` FROM `destination_evidence_assessment_attempts` AS `destination_evidence_assessment_attempts` WHERE (`destination_evidence_assessment_attempts`.`id` = `expected_attempt`) LIMIT 1;
END;
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessments` AS `a` JOIN `destination_evidence_assessment_attempts` AS `t` ON (`t`.`assessment_id` = `a`.`id`) WHERE (((((`a`.`id` = `parent_id`) AND (`a`.`status` = 'completed')) AND (`t`.`id` = `expected_attempt`)) AND (`t`.`status` = 'completed')) AND (`t`.`attempt_number` = `a`.`attempt_count`)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'All assessment decisions must commit with their completed exact attempt and assessment';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_destination_discovery_handoff_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_runs` AS `destination_research_runs` WHERE ((`destination_research_runs`.`id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'research_run_id')) AS SIGNED)) AND (`destination_research_runs`.`status` = 'awaiting_verification')))) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `destination_research_states` WHERE ((`destination_research_states`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'destination_id')) AS SIGNED)) AND (`destination_research_states`.`status` = 'awaiting_verification'))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Research discovery must atomically release execution into verification waiting';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_destination_evidence_assessment_attempt_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `assessment_key` BIGINT;
DECLARE `a` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `assessment_key` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_assessments`.`id`, 'verification_id', `destination_evidence_assessments`.`verification_id`, 'destination_id', `destination_evidence_assessments`.`destination_id`, 'discovery_id', `destination_evidence_assessments`.`discovery_id`, 'research_run_id', `destination_evidence_assessments`.`research_run_id`, 'phase', `destination_evidence_assessments`.`phase`, 'status', `destination_evidence_assessments`.`status`, 'ownership_token', `destination_evidence_assessments`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_assessments`.`failure_count`, 'attempt_count', `destination_evidence_assessments`.`attempt_count`, 'verified_claim_count', `destination_evidence_assessments`.`verified_claim_count`, 'distinct_claim_count', `destination_evidence_assessments`.`distinct_claim_count`, 'exact_repeat_claim_count', `destination_evidence_assessments`.`exact_repeat_claim_count`, 'semantic_repeat_claim_count', `destination_evidence_assessments`.`semantic_repeat_claim_count`, 'baseline_claim_count', `destination_evidence_assessments`.`baseline_claim_count`, 'new_nonmeaningful_claim_count', `destination_evidence_assessments`.`new_nonmeaningful_claim_count`, 'new_meaningful_claim_count', `destination_evidence_assessments`.`new_meaningful_claim_count`, 'usable_evidence_count', `destination_evidence_assessments`.`usable_evidence_count`, 'meaningful_change_detected', CAST(IF(`destination_evidence_assessments`.`meaningful_change_detected` IS NULL, 'null', IF(`destination_evidence_assessments`.`meaningful_change_detected`, 'true', 'false')) AS JSON), 'outcome', `destination_evidence_assessments`.`outcome`, 'evidence_references', CAST(`destination_evidence_assessments`.`evidence_references` AS JSON), 'assessor_version', `destination_evidence_assessments`.`assessor_version`, 'model_provider', `destination_evidence_assessments`.`model_provider`, 'model_name', `destination_evidence_assessments`.`model_name`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `a` FROM `destination_evidence_assessments` AS `destination_evidence_assessments` WHERE (`destination_evidence_assessments`.`id` = `assessment_key`) LIMIT 1;
END;
IF (app_json_scalar_text(app_json_get(`a`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `t` WHERE (((((((`t`.`assessment_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = app_json_scalar_text(app_json_get(`a`, 'ownership_token')))) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`a`, 'attempt_count')) AS SIGNED))) AND (`t`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))))) AND (`t`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))))) AND (`t`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment and attempt ownership must commit together';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `destination_evidence_assessment_attempts` WHERE ((`destination_evidence_assessment_attempts`.`assessment_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`destination_evidence_assessment_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inactive assessment cannot retain an active attempt';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_destination_evidence_assessment_attempt_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `assessment_key` BIGINT;
DECLARE `a` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `assessment_key` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_assessments`.`id`, 'verification_id', `destination_evidence_assessments`.`verification_id`, 'destination_id', `destination_evidence_assessments`.`destination_id`, 'discovery_id', `destination_evidence_assessments`.`discovery_id`, 'research_run_id', `destination_evidence_assessments`.`research_run_id`, 'phase', `destination_evidence_assessments`.`phase`, 'status', `destination_evidence_assessments`.`status`, 'ownership_token', `destination_evidence_assessments`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_assessments`.`failure_count`, 'attempt_count', `destination_evidence_assessments`.`attempt_count`, 'verified_claim_count', `destination_evidence_assessments`.`verified_claim_count`, 'distinct_claim_count', `destination_evidence_assessments`.`distinct_claim_count`, 'exact_repeat_claim_count', `destination_evidence_assessments`.`exact_repeat_claim_count`, 'semantic_repeat_claim_count', `destination_evidence_assessments`.`semantic_repeat_claim_count`, 'baseline_claim_count', `destination_evidence_assessments`.`baseline_claim_count`, 'new_nonmeaningful_claim_count', `destination_evidence_assessments`.`new_nonmeaningful_claim_count`, 'new_meaningful_claim_count', `destination_evidence_assessments`.`new_meaningful_claim_count`, 'usable_evidence_count', `destination_evidence_assessments`.`usable_evidence_count`, 'meaningful_change_detected', CAST(IF(`destination_evidence_assessments`.`meaningful_change_detected` IS NULL, 'null', IF(`destination_evidence_assessments`.`meaningful_change_detected`, 'true', 'false')) AS JSON), 'outcome', `destination_evidence_assessments`.`outcome`, 'evidence_references', CAST(`destination_evidence_assessments`.`evidence_references` AS JSON), 'assessor_version', `destination_evidence_assessments`.`assessor_version`, 'model_provider', `destination_evidence_assessments`.`model_provider`, 'model_name', `destination_evidence_assessments`.`model_name`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `a` FROM `destination_evidence_assessments` AS `destination_evidence_assessments` WHERE (`destination_evidence_assessments`.`id` = `assessment_key`) LIMIT 1;
END;
IF (app_json_scalar_text(app_json_get(`a`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `t` WHERE (((((((`t`.`assessment_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = app_json_scalar_text(app_json_get(`a`, 'ownership_token')))) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`a`, 'attempt_count')) AS SIGNED))) AND (`t`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))))) AND (`t`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))))) AND (`t`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment and attempt ownership must commit together';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `destination_evidence_assessment_attempts` WHERE ((`destination_evidence_assessment_attempts`.`assessment_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`destination_evidence_assessment_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inactive assessment cannot retain an active attempt';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_destination_evidence_assessment_parent_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `assessment_key` BIGINT;
DECLARE `a` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `assessment_key` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'assessment_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_assessments`.`id`, 'verification_id', `destination_evidence_assessments`.`verification_id`, 'destination_id', `destination_evidence_assessments`.`destination_id`, 'discovery_id', `destination_evidence_assessments`.`discovery_id`, 'research_run_id', `destination_evidence_assessments`.`research_run_id`, 'phase', `destination_evidence_assessments`.`phase`, 'status', `destination_evidence_assessments`.`status`, 'ownership_token', `destination_evidence_assessments`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_assessments`.`failure_count`, 'attempt_count', `destination_evidence_assessments`.`attempt_count`, 'verified_claim_count', `destination_evidence_assessments`.`verified_claim_count`, 'distinct_claim_count', `destination_evidence_assessments`.`distinct_claim_count`, 'exact_repeat_claim_count', `destination_evidence_assessments`.`exact_repeat_claim_count`, 'semantic_repeat_claim_count', `destination_evidence_assessments`.`semantic_repeat_claim_count`, 'baseline_claim_count', `destination_evidence_assessments`.`baseline_claim_count`, 'new_nonmeaningful_claim_count', `destination_evidence_assessments`.`new_nonmeaningful_claim_count`, 'new_meaningful_claim_count', `destination_evidence_assessments`.`new_meaningful_claim_count`, 'usable_evidence_count', `destination_evidence_assessments`.`usable_evidence_count`, 'meaningful_change_detected', CAST(IF(`destination_evidence_assessments`.`meaningful_change_detected` IS NULL, 'null', IF(`destination_evidence_assessments`.`meaningful_change_detected`, 'true', 'false')) AS JSON), 'outcome', `destination_evidence_assessments`.`outcome`, 'evidence_references', CAST(`destination_evidence_assessments`.`evidence_references` AS JSON), 'assessor_version', `destination_evidence_assessments`.`assessor_version`, 'model_provider', `destination_evidence_assessments`.`model_provider`, 'model_name', `destination_evidence_assessments`.`model_name`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `a` FROM `destination_evidence_assessments` AS `destination_evidence_assessments` WHERE (`destination_evidence_assessments`.`id` = `assessment_key`) LIMIT 1;
END;
IF (app_json_scalar_text(app_json_get(`a`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `t` WHERE (((((((`t`.`assessment_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = app_json_scalar_text(app_json_get(`a`, 'ownership_token')))) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`a`, 'attempt_count')) AS SIGNED))) AND (`t`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))))) AND (`t`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))))) AND (`t`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment and attempt ownership must commit together';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `destination_evidence_assessment_attempts` WHERE ((`destination_evidence_assessment_attempts`.`assessment_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`destination_evidence_assessment_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inactive assessment cannot retain an active attempt';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_destination_evidence_assessment_parent_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `assessment_key` BIGINT;
DECLARE `a` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `assessment_key` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'assessment_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_assessments`.`id`, 'verification_id', `destination_evidence_assessments`.`verification_id`, 'destination_id', `destination_evidence_assessments`.`destination_id`, 'discovery_id', `destination_evidence_assessments`.`discovery_id`, 'research_run_id', `destination_evidence_assessments`.`research_run_id`, 'phase', `destination_evidence_assessments`.`phase`, 'status', `destination_evidence_assessments`.`status`, 'ownership_token', `destination_evidence_assessments`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_assessments`.`failure_count`, 'attempt_count', `destination_evidence_assessments`.`attempt_count`, 'verified_claim_count', `destination_evidence_assessments`.`verified_claim_count`, 'distinct_claim_count', `destination_evidence_assessments`.`distinct_claim_count`, 'exact_repeat_claim_count', `destination_evidence_assessments`.`exact_repeat_claim_count`, 'semantic_repeat_claim_count', `destination_evidence_assessments`.`semantic_repeat_claim_count`, 'baseline_claim_count', `destination_evidence_assessments`.`baseline_claim_count`, 'new_nonmeaningful_claim_count', `destination_evidence_assessments`.`new_nonmeaningful_claim_count`, 'new_meaningful_claim_count', `destination_evidence_assessments`.`new_meaningful_claim_count`, 'usable_evidence_count', `destination_evidence_assessments`.`usable_evidence_count`, 'meaningful_change_detected', CAST(IF(`destination_evidence_assessments`.`meaningful_change_detected` IS NULL, 'null', IF(`destination_evidence_assessments`.`meaningful_change_detected`, 'true', 'false')) AS JSON), 'outcome', `destination_evidence_assessments`.`outcome`, 'evidence_references', CAST(`destination_evidence_assessments`.`evidence_references` AS JSON), 'assessor_version', `destination_evidence_assessments`.`assessor_version`, 'model_provider', `destination_evidence_assessments`.`model_provider`, 'model_name', `destination_evidence_assessments`.`model_name`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_assessments`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `a` FROM `destination_evidence_assessments` AS `destination_evidence_assessments` WHERE (`destination_evidence_assessments`.`id` = `assessment_key`) LIMIT 1;
END;
IF (app_json_scalar_text(app_json_get(`a`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `t` WHERE (((((((`t`.`assessment_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = app_json_scalar_text(app_json_get(`a`, 'ownership_token')))) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`a`, 'attempt_count')) AS SIGNED))) AND (`t`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))))) AND (`t`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))))) AND (`t`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assessment and attempt ownership must commit together';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_evidence_assessment_attempts` AS `destination_evidence_assessment_attempts` WHERE ((`destination_evidence_assessment_attempts`.`assessment_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`destination_evidence_assessment_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inactive assessment cannot retain an active attempt';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_evidence_attempt_ownership_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `v` JSON;
DECLARE `verification_key` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `verification_key` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `v` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_verifications`.`id`, 'discovery_id', `destination_evidence_verifications`.`discovery_id`, 'destination_id', `destination_evidence_verifications`.`destination_id`, 'research_run_id', `destination_evidence_verifications`.`research_run_id`, 'geography_context', CAST(`destination_evidence_verifications`.`geography_context` AS JSON), 'status', `destination_evidence_verifications`.`status`, 'ownership_token', `destination_evidence_verifications`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_verifications`.`failure_count`, 'claim_count', `destination_evidence_verifications`.`claim_count`, 'error_code', `destination_evidence_verifications`.`error_code`, 'verified_source_count', `destination_evidence_verifications`.`verified_source_count`, 'rejected_source_count', `destination_evidence_verifications`.`rejected_source_count`, 'verified_claim_count', `destination_evidence_verifications`.`verified_claim_count`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `v` FROM `destination_evidence_verifications` AS `destination_evidence_verifications` WHERE (`destination_evidence_verifications`.`id` = `verification_key`) LIMIT 1;
END;
IF (app_json_scalar_text(app_json_get(`v`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `a` WHERE (((((((`a`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`v`, 'id')) AS SIGNED)) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = app_json_scalar_text(app_json_get(`v`, 'ownership_token')))) AND (`a`.`claim_number` = CAST(app_json_scalar_text(app_json_get(`v`, 'claim_count')) AS SIGNED))) AND (`a`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`v`, 'claimed_at'))))) AND (`a`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`v`, 'lease_expires_at'))))) AND (`a`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`v`, 'executing_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Verification and attempt ownership must commit together';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `destination_evidence_verification_attempts` WHERE ((`destination_evidence_verification_attempts`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`v`, 'id')) AS SIGNED)) AND (`destination_evidence_verification_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inactive evidence verification cannot retain an active attempt';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_evidence_attempt_ownership_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `v` JSON;
DECLARE `verification_key` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `verification_key` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `v` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_verifications`.`id`, 'discovery_id', `destination_evidence_verifications`.`discovery_id`, 'destination_id', `destination_evidence_verifications`.`destination_id`, 'research_run_id', `destination_evidence_verifications`.`research_run_id`, 'geography_context', CAST(`destination_evidence_verifications`.`geography_context` AS JSON), 'status', `destination_evidence_verifications`.`status`, 'ownership_token', `destination_evidence_verifications`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_verifications`.`failure_count`, 'claim_count', `destination_evidence_verifications`.`claim_count`, 'error_code', `destination_evidence_verifications`.`error_code`, 'verified_source_count', `destination_evidence_verifications`.`verified_source_count`, 'rejected_source_count', `destination_evidence_verifications`.`rejected_source_count`, 'verified_claim_count', `destination_evidence_verifications`.`verified_claim_count`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `v` FROM `destination_evidence_verifications` AS `destination_evidence_verifications` WHERE (`destination_evidence_verifications`.`id` = `verification_key`) LIMIT 1;
END;
IF (app_json_scalar_text(app_json_get(`v`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `a` WHERE (((((((`a`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`v`, 'id')) AS SIGNED)) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = app_json_scalar_text(app_json_get(`v`, 'ownership_token')))) AND (`a`.`claim_number` = CAST(app_json_scalar_text(app_json_get(`v`, 'claim_count')) AS SIGNED))) AND (`a`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`v`, 'claimed_at'))))) AND (`a`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`v`, 'lease_expires_at'))))) AND (`a`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`v`, 'executing_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Verification and attempt ownership must commit together';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `destination_evidence_verification_attempts` WHERE ((`destination_evidence_verification_attempts`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`v`, 'id')) AS SIGNED)) AND (`destination_evidence_verification_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inactive evidence verification cannot retain an active attempt';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_evidence_attempt_parent_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `v` JSON;
DECLARE `verification_key` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `verification_key` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'verification_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `v` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_verifications`.`id`, 'discovery_id', `destination_evidence_verifications`.`discovery_id`, 'destination_id', `destination_evidence_verifications`.`destination_id`, 'research_run_id', `destination_evidence_verifications`.`research_run_id`, 'geography_context', CAST(`destination_evidence_verifications`.`geography_context` AS JSON), 'status', `destination_evidence_verifications`.`status`, 'ownership_token', `destination_evidence_verifications`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_verifications`.`failure_count`, 'claim_count', `destination_evidence_verifications`.`claim_count`, 'error_code', `destination_evidence_verifications`.`error_code`, 'verified_source_count', `destination_evidence_verifications`.`verified_source_count`, 'rejected_source_count', `destination_evidence_verifications`.`rejected_source_count`, 'verified_claim_count', `destination_evidence_verifications`.`verified_claim_count`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `v` FROM `destination_evidence_verifications` AS `destination_evidence_verifications` WHERE (`destination_evidence_verifications`.`id` = `verification_key`) LIMIT 1;
END;
IF (app_json_scalar_text(app_json_get(`v`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `a` WHERE (((((((`a`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`v`, 'id')) AS SIGNED)) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = app_json_scalar_text(app_json_get(`v`, 'ownership_token')))) AND (`a`.`claim_number` = CAST(app_json_scalar_text(app_json_get(`v`, 'claim_count')) AS SIGNED))) AND (`a`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`v`, 'claimed_at'))))) AND (`a`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`v`, 'lease_expires_at'))))) AND (`a`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`v`, 'executing_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Verification and attempt ownership must commit together';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `destination_evidence_verification_attempts` WHERE ((`destination_evidence_verification_attempts`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`v`, 'id')) AS SIGNED)) AND (`destination_evidence_verification_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inactive evidence verification cannot retain an active attempt';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_evidence_attempt_parent_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `v` JSON;
DECLARE `verification_key` BIGINT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `verification_key` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'verification_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `v` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_evidence_verifications`.`id`, 'discovery_id', `destination_evidence_verifications`.`discovery_id`, 'destination_id', `destination_evidence_verifications`.`destination_id`, 'research_run_id', `destination_evidence_verifications`.`research_run_id`, 'geography_context', CAST(`destination_evidence_verifications`.`geography_context` AS JSON), 'status', `destination_evidence_verifications`.`status`, 'ownership_token', `destination_evidence_verifications`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'failure_count', `destination_evidence_verifications`.`failure_count`, 'claim_count', `destination_evidence_verifications`.`claim_count`, 'error_code', `destination_evidence_verifications`.`error_code`, 'verified_source_count', `destination_evidence_verifications`.`verified_source_count`, 'rejected_source_count', `destination_evidence_verifications`.`rejected_source_count`, 'verified_claim_count', `destination_evidence_verifications`.`verified_claim_count`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'updated_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_evidence_verifications`.`updated_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `v` FROM `destination_evidence_verifications` AS `destination_evidence_verifications` WHERE (`destination_evidence_verifications`.`id` = `verification_key`) LIMIT 1;
END;
IF (app_json_scalar_text(app_json_get(`v`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `a` WHERE (((((((`a`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`v`, 'id')) AS SIGNED)) AND (`a`.`status` = 'running')) AND (`a`.`ownership_token` = app_json_scalar_text(app_json_get(`v`, 'ownership_token')))) AND (`a`.`claim_number` = CAST(app_json_scalar_text(app_json_get(`v`, 'claim_count')) AS SIGNED))) AND (`a`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`v`, 'claimed_at'))))) AND (`a`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`v`, 'lease_expires_at'))))) AND (`a`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`v`, 'executing_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Verification and attempt ownership must commit together';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `destination_evidence_verification_attempts` WHERE ((`destination_evidence_verification_attempts`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`v`, 'id')) AS SIGNED)) AND (`destination_evidence_verification_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inactive evidence verification cannot retain an active attempt';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_evidence_completion_handoff_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((app_json_scalar_text(app_json_get(`NEW`, 'status')) = 'completed') AND (((EXISTS (SELECT 1 AS `value` FROM `destination_research_discoveries` AS `d` WHERE ((`d`.`id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'discovery_id')) AS SIGNED)) AND `d`.`verification_pending`)) OR (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `s` WHERE (((`s`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'destination_id')) AS SIGNED)) AND (`s`.`status` = 'awaiting_assessment')) AND (`s`.`assessment_verification_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED)))))) OR EXISTS (SELECT 1 AS `value` FROM `destination_evidence_verification_attempts` AS `a` WHERE ((`a`.`verification_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED)) AND (`a`.`status` = 'running')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Evidence completion must atomically acknowledge its exact discovery and bind its exact assessment verification';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_evidence_source_claims_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ((app_json_scalar_text(app_json_get(`NEW`, 'verification_status')) = 'verified') AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_evidence_claims` AS `destination_evidence_claims` WHERE (`destination_evidence_claims`.`source_evidence_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Verified source must atomically persist supported claims';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_research_fallback_attempt_parent_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `root_id` BIGINT;
DECLARE `f` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `root_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'fallback_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `f` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_fallbacks`.`id`, 'destination_id', `destination_research_fallbacks`.`destination_id`, 'research_run_id', `destination_research_fallbacks`.`research_run_id`, 'primary_assessment_id', `destination_research_fallbacks`.`primary_assessment_id`, 'authorized_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`authorized_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'status', `destination_research_fallbacks`.`status`, 'ownership_token', `destination_research_fallbacks`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `destination_research_fallbacks`.`attempt_count`, 'failure_count', `destination_research_fallbacks`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `f` FROM `destination_research_fallbacks` AS `destination_research_fallbacks` WHERE (`destination_research_fallbacks`.`id` = `root_id`) LIMIT 1;
END;
IF ((CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED) <> (SELECT COUNT(*) AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE (`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)))) OR (CAST(app_json_scalar_text(app_json_get(`f`, 'failure_count')) AS SIGNED) <> (SELECT COUNT(*) AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE ((`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`destination_research_fallback_attempts`.`status` IN ('failed', 'expired')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback counts must match persisted attempt audit';
END IF;
IF (app_json_scalar_text(app_json_get(`f`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_fallback_attempts` AS `t` WHERE (((((((`t`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = app_json_scalar_text(app_json_get(`f`, 'ownership_token')))) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED))) AND (`t`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`f`, 'executing_at'))))) AND (`t`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`f`, 'claimed_at'))))) AND (`t`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`f`, 'lease_expires_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback requires matching exact attempt';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE ((`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`destination_research_fallback_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unowned fallback cannot retain running attempt';
END IF;
IF ((app_json_scalar_text(app_json_get(`f`, 'status')) IN ('pending', 'running', 'retry_wait', 'exhausted')) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `destination_research_states` WHERE (((`destination_research_states`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'destination_id')) AS SIGNED)) AND (`destination_research_states`.`status` = 'awaiting_fallback')) AND (`destination_research_states`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback authorization must atomically retain its exact lifecycle';
END IF;
IF ((app_json_scalar_text(app_json_get(`f`, 'status')) = 'completed') AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `s` JOIN `destination_research_discoveries` AS `d` ON (`d`.`destination_id` = `s`.`destination_id`) JOIN `destination_research_fallback_attempts` AS `t` ON ((`t`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`t`.`ownership_token` = `d`.`fallback_ownership_token`)) WHERE (((((((`s`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'destination_id')) AS SIGNED)) AND (`s`.`status` = 'awaiting_verification')) AND (`s`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED))) AND (`d`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED))) AND `d`.`verification_pending`) AND (`t`.`status` = 'completed')) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback must atomically hand off to verification';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_research_fallback_attempt_parent_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `root_id` BIGINT;
DECLARE `f` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `root_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'fallback_id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `f` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_fallbacks`.`id`, 'destination_id', `destination_research_fallbacks`.`destination_id`, 'research_run_id', `destination_research_fallbacks`.`research_run_id`, 'primary_assessment_id', `destination_research_fallbacks`.`primary_assessment_id`, 'authorized_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`authorized_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'status', `destination_research_fallbacks`.`status`, 'ownership_token', `destination_research_fallbacks`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `destination_research_fallbacks`.`attempt_count`, 'failure_count', `destination_research_fallbacks`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `f` FROM `destination_research_fallbacks` AS `destination_research_fallbacks` WHERE (`destination_research_fallbacks`.`id` = `root_id`) LIMIT 1;
END;
IF ((CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED) <> (SELECT COUNT(*) AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE (`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)))) OR (CAST(app_json_scalar_text(app_json_get(`f`, 'failure_count')) AS SIGNED) <> (SELECT COUNT(*) AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE ((`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`destination_research_fallback_attempts`.`status` IN ('failed', 'expired')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback counts must match persisted attempt audit';
END IF;
IF (app_json_scalar_text(app_json_get(`f`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_fallback_attempts` AS `t` WHERE (((((((`t`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = app_json_scalar_text(app_json_get(`f`, 'ownership_token')))) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED))) AND (`t`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`f`, 'executing_at'))))) AND (`t`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`f`, 'claimed_at'))))) AND (`t`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`f`, 'lease_expires_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback requires matching exact attempt';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE ((`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`destination_research_fallback_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unowned fallback cannot retain running attempt';
END IF;
IF ((app_json_scalar_text(app_json_get(`f`, 'status')) IN ('pending', 'running', 'retry_wait', 'exhausted')) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `destination_research_states` WHERE (((`destination_research_states`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'destination_id')) AS SIGNED)) AND (`destination_research_states`.`status` = 'awaiting_fallback')) AND (`destination_research_states`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback authorization must atomically retain its exact lifecycle';
END IF;
IF ((app_json_scalar_text(app_json_get(`f`, 'status')) = 'completed') AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `s` JOIN `destination_research_discoveries` AS `d` ON (`d`.`destination_id` = `s`.`destination_id`) JOIN `destination_research_fallback_attempts` AS `t` ON ((`t`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`t`.`ownership_token` = `d`.`fallback_ownership_token`)) WHERE (((((((`s`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'destination_id')) AS SIGNED)) AND (`s`.`status` = 'awaiting_verification')) AND (`s`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED))) AND (`d`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED))) AND `d`.`verification_pending`) AND (`t`.`status` = 'completed')) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback must atomically hand off to verification';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_research_fallback_ownership_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `root_id` BIGINT;
DECLARE `f` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `root_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `f` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_fallbacks`.`id`, 'destination_id', `destination_research_fallbacks`.`destination_id`, 'research_run_id', `destination_research_fallbacks`.`research_run_id`, 'primary_assessment_id', `destination_research_fallbacks`.`primary_assessment_id`, 'authorized_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`authorized_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'status', `destination_research_fallbacks`.`status`, 'ownership_token', `destination_research_fallbacks`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `destination_research_fallbacks`.`attempt_count`, 'failure_count', `destination_research_fallbacks`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `f` FROM `destination_research_fallbacks` AS `destination_research_fallbacks` WHERE (`destination_research_fallbacks`.`id` = `root_id`) LIMIT 1;
END;
IF ((CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED) <> (SELECT COUNT(*) AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE (`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)))) OR (CAST(app_json_scalar_text(app_json_get(`f`, 'failure_count')) AS SIGNED) <> (SELECT COUNT(*) AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE ((`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`destination_research_fallback_attempts`.`status` IN ('failed', 'expired')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback counts must match persisted attempt audit';
END IF;
IF (app_json_scalar_text(app_json_get(`f`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_fallback_attempts` AS `t` WHERE (((((((`t`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = app_json_scalar_text(app_json_get(`f`, 'ownership_token')))) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED))) AND (`t`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`f`, 'executing_at'))))) AND (`t`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`f`, 'claimed_at'))))) AND (`t`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`f`, 'lease_expires_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback requires matching exact attempt';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE ((`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`destination_research_fallback_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unowned fallback cannot retain running attempt';
END IF;
IF ((app_json_scalar_text(app_json_get(`f`, 'status')) IN ('pending', 'running', 'retry_wait', 'exhausted')) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `destination_research_states` WHERE (((`destination_research_states`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'destination_id')) AS SIGNED)) AND (`destination_research_states`.`status` = 'awaiting_fallback')) AND (`destination_research_states`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback authorization must atomically retain its exact lifecycle';
END IF;
IF ((app_json_scalar_text(app_json_get(`f`, 'status')) = 'completed') AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `s` JOIN `destination_research_discoveries` AS `d` ON (`d`.`destination_id` = `s`.`destination_id`) JOIN `destination_research_fallback_attempts` AS `t` ON ((`t`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`t`.`ownership_token` = `d`.`fallback_ownership_token`)) WHERE (((((((`s`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'destination_id')) AS SIGNED)) AND (`s`.`status` = 'awaiting_verification')) AND (`s`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED))) AND (`d`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED))) AND `d`.`verification_pending`) AND (`t`.`status` = 'completed')) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback must atomically hand off to verification';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `require_research_fallback_ownership_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `root_id` BIGINT;
DECLARE `f` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `root_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `f` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `destination_research_fallbacks`.`id`, 'destination_id', `destination_research_fallbacks`.`destination_id`, 'research_run_id', `destination_research_fallbacks`.`research_run_id`, 'primary_assessment_id', `destination_research_fallbacks`.`primary_assessment_id`, 'authorized_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`authorized_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_started_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`window_started_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'window_ended_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`window_ended_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'status', `destination_research_fallbacks`.`status`, 'ownership_token', `destination_research_fallbacks`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `destination_research_fallbacks`.`attempt_count`, 'failure_count', `destination_research_fallbacks`.`failure_count`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`destination_research_fallbacks`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00')) INTO `f` FROM `destination_research_fallbacks` AS `destination_research_fallbacks` WHERE (`destination_research_fallbacks`.`id` = `root_id`) LIMIT 1;
END;
IF ((CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED) <> (SELECT COUNT(*) AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE (`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)))) OR (CAST(app_json_scalar_text(app_json_get(`f`, 'failure_count')) AS SIGNED) <> (SELECT COUNT(*) AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE ((`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`destination_research_fallback_attempts`.`status` IN ('failed', 'expired')))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback counts must match persisted attempt audit';
END IF;
IF (app_json_scalar_text(app_json_get(`f`, 'status')) = 'running') THEN
IF (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_fallback_attempts` AS `t` WHERE (((((((`t`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`t`.`status` = 'running')) AND (`t`.`ownership_token` = app_json_scalar_text(app_json_get(`f`, 'ownership_token')))) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED))) AND (`t`.`executing_at` <=> app_timestamp(app_json_scalar_text(app_json_get(`f`, 'executing_at'))))) AND (`t`.`claimed_at` = app_timestamp(app_json_scalar_text(app_json_get(`f`, 'claimed_at'))))) AND (`t`.`lease_expires_at` = app_timestamp(app_json_scalar_text(app_json_get(`f`, 'lease_expires_at'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback requires matching exact attempt';
END IF;
ELSEIF EXISTS (SELECT 1 AS `value` FROM `destination_research_fallback_attempts` AS `destination_research_fallback_attempts` WHERE ((`destination_research_fallback_attempts`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`destination_research_fallback_attempts`.`status` = 'running'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unowned fallback cannot retain running attempt';
END IF;
IF ((app_json_scalar_text(app_json_get(`f`, 'status')) IN ('pending', 'running', 'retry_wait', 'exhausted')) AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `destination_research_states` WHERE (((`destination_research_states`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'destination_id')) AS SIGNED)) AND (`destination_research_states`.`status` = 'awaiting_fallback')) AND (`destination_research_states`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback authorization must atomically retain its exact lifecycle';
END IF;
IF ((app_json_scalar_text(app_json_get(`f`, 'status')) = 'completed') AND (NOT EXISTS (SELECT 1 AS `value` FROM `destination_research_states` AS `s` JOIN `destination_research_discoveries` AS `d` ON (`d`.`destination_id` = `s`.`destination_id`) JOIN `destination_research_fallback_attempts` AS `t` ON ((`t`.`fallback_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED)) AND (`t`.`ownership_token` = `d`.`fallback_ownership_token`)) WHERE (((((((`s`.`destination_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'destination_id')) AS SIGNED)) AND (`s`.`status` = 'awaiting_verification')) AND (`s`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED))) AND (`d`.`fallback_execution_id` = CAST(app_json_scalar_text(app_json_get(`f`, 'id')) AS SIGNED))) AND `d`.`verification_pending`) AND (`t`.`status` = 'completed')) AND (`t`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`f`, 'attempt_count')) AS SIGNED)))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Fallback must atomically hand off to verification';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `semantic_draft_binding_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `approved` JSON;
DECLARE `payload` JSON;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `approved` = NULL;
END;
SET `_found` = TRUE;
SELECT `content_semantic_candidates`.`response` AS `response` INTO `approved` FROM `content_semantic_candidates` AS `content_semantic_candidates` WHERE ((`content_semantic_candidates`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'attempt_id')) AS SIGNED)) AND (`content_semantic_candidates`.`purpose` = 'generation'));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF NOT (`approved` <=> `semantic_canonical_response`(`semantic_draft_response`(CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'draft text or paragraph citations differ from the semantic candidate';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `payload` = NULL;
END;
SET `_found` = TRUE;
SELECT `i`.`payload` AS `payload` INTO `payload` FROM `content_generation_inputs` AS `i` WHERE (`i`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'attempt_id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF NOT (`render_grounded_content_body`(`approved`, `payload`) <=> app_json_scalar_text(app_json_get(`NEW`, 'body_markdown'))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'draft body or links differ from the semantic candidate';
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `seo_content_plan_attempts_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `p` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `plans` INT;
DECLARE `expected` INT;
DECLARE `retry_seconds` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('seo_content_plan_attempts' IN ('seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `eid` = NULL;
END;
SET `_found` = TRUE;
SELECT `seo_content_plans`.`evaluation_id` AS `evaluation_id` INTO `eid` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = `NEW`.`plan_id`) LIMIT 1;
END;
ELSE
SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'evaluation_id')) AS SIGNED);
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE ((`seo_content_plan_attempts`.`evaluation_id` = `eid`) AND (`seo_content_plan_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plans` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `plans` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE ((`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`seo_content_plan_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`plans` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial SEO plan commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((`plans` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`p`, 'created_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED))) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at')))))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), app_json_get(`p`, 'response')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic SEO completion';
END IF;
IF ((((SELECT COUNT(*) AS `value` FROM `seo_content_plan_topics` AS `seo_content_plan_topics` WHERE (`seo_content_plan_topics`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'topic'))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_sections` AS `seo_content_plan_sections` WHERE (`seo_content_plan_sections`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('h2', 'h3'))))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_faq_questions` AS `seo_content_plan_faq_questions` WHERE (`seo_content_plan_faq_questions`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'faq')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete structured SEO plan';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(SUM(JSON_LENGTH(app_json_get(`seo_plan_fields`.`node`, 'evidence_claim_ids'))), 0) + (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)))) AS `value` INTO `expected` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_evidence` AS `seo_content_plan_evidence` WHERE (`seo_content_plan_evidence`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete exact planning evidence';
END IF;
ELSEIF (app_json_scalar_text(app_json_get(`e`, 'status')) NOT IN ('pending', 'running')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `retry_seconds` = NULL;
END;
SET `_found` = TRUE;
SELECT app_integer((app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'retry_seconds'))), 'int') AS `value` INTO `retry_seconds` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> `seo_release_state`(app_json_scalar_text(app_json_get(`a`, 'status')), app_json_scalar_text(app_json_get(`a`, 'reason_code')), `failures`, CAST(app_json_scalar_text(app_json_get(`e`, 'max_failures')) AS SIGNED)))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'exhausted') AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL (GREATEST(COALESCE(`retry_seconds`, (300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1)))), COALESCE((300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1))), `retry_seconds`))) SECOND))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning release requires exact audit and bounded retry';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `seo_content_plan_attempts_atomic_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `p` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `plans` INT;
DECLARE `expected` INT;
DECLARE `retry_seconds` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('seo_content_plan_attempts' IN ('seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `eid` = NULL;
END;
SET `_found` = TRUE;
SELECT `seo_content_plans`.`evaluation_id` AS `evaluation_id` INTO `eid` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = `NEW`.`plan_id`) LIMIT 1;
END;
ELSE
SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'evaluation_id')) AS SIGNED);
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE ((`seo_content_plan_attempts`.`evaluation_id` = `eid`) AND (`seo_content_plan_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plans` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `plans` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE ((`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`seo_content_plan_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`plans` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial SEO plan commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((`plans` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`p`, 'created_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED))) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at')))))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), app_json_get(`p`, 'response')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic SEO completion';
END IF;
IF ((((SELECT COUNT(*) AS `value` FROM `seo_content_plan_topics` AS `seo_content_plan_topics` WHERE (`seo_content_plan_topics`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'topic'))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_sections` AS `seo_content_plan_sections` WHERE (`seo_content_plan_sections`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('h2', 'h3'))))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_faq_questions` AS `seo_content_plan_faq_questions` WHERE (`seo_content_plan_faq_questions`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'faq')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete structured SEO plan';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(SUM(JSON_LENGTH(app_json_get(`seo_plan_fields`.`node`, 'evidence_claim_ids'))), 0) + (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)))) AS `value` INTO `expected` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_evidence` AS `seo_content_plan_evidence` WHERE (`seo_content_plan_evidence`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete exact planning evidence';
END IF;
ELSEIF (app_json_scalar_text(app_json_get(`e`, 'status')) NOT IN ('pending', 'running')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `retry_seconds` = NULL;
END;
SET `_found` = TRUE;
SELECT app_integer((app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'retry_seconds'))), 'int') AS `value` INTO `retry_seconds` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> `seo_release_state`(app_json_scalar_text(app_json_get(`a`, 'status')), app_json_scalar_text(app_json_get(`a`, 'reason_code')), `failures`, CAST(app_json_scalar_text(app_json_get(`e`, 'max_failures')) AS SIGNED)))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'exhausted') AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL (GREATEST(COALESCE(`retry_seconds`, (300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1)))), COALESCE((300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1))), `retry_seconds`))) SECOND))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning release requires exact audit and bounded retry';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `seo_content_plan_evaluations_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `p` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `plans` INT;
DECLARE `expected` INT;
DECLARE `retry_seconds` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE ((`seo_content_plan_attempts`.`evaluation_id` = `eid`) AND (`seo_content_plan_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plans` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `plans` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE ((`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`seo_content_plan_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`plans` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial SEO plan commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((`plans` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`p`, 'created_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED))) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at')))))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), app_json_get(`p`, 'response')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic SEO completion';
END IF;
IF ((((SELECT COUNT(*) AS `value` FROM `seo_content_plan_topics` AS `seo_content_plan_topics` WHERE (`seo_content_plan_topics`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'topic'))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_sections` AS `seo_content_plan_sections` WHERE (`seo_content_plan_sections`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('h2', 'h3'))))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_faq_questions` AS `seo_content_plan_faq_questions` WHERE (`seo_content_plan_faq_questions`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'faq')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete structured SEO plan';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(SUM(JSON_LENGTH(app_json_get(`seo_plan_fields`.`node`, 'evidence_claim_ids'))), 0) + (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)))) AS `value` INTO `expected` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_evidence` AS `seo_content_plan_evidence` WHERE (`seo_content_plan_evidence`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete exact planning evidence';
END IF;
ELSEIF (app_json_scalar_text(app_json_get(`e`, 'status')) NOT IN ('pending', 'running')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `retry_seconds` = NULL;
END;
SET `_found` = TRUE;
SELECT app_integer((app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'retry_seconds'))), 'int') AS `value` INTO `retry_seconds` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> `seo_release_state`(app_json_scalar_text(app_json_get(`a`, 'status')), app_json_scalar_text(app_json_get(`a`, 'reason_code')), `failures`, CAST(app_json_scalar_text(app_json_get(`e`, 'max_failures')) AS SIGNED)))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'exhausted') AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL (GREATEST(COALESCE(`retry_seconds`, (300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1)))), COALESCE((300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1))), `retry_seconds`))) SECOND))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning release requires exact audit and bounded retry';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `seo_content_plan_evaluations_atomic_update`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `p` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `plans` INT;
DECLARE `expected` INT;
DECLARE `retry_seconds` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'id')) AS SIGNED);
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE ((`seo_content_plan_attempts`.`evaluation_id` = `eid`) AND (`seo_content_plan_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plans` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `plans` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE ((`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`seo_content_plan_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`plans` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial SEO plan commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((`plans` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`p`, 'created_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED))) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at')))))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), app_json_get(`p`, 'response')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic SEO completion';
END IF;
IF ((((SELECT COUNT(*) AS `value` FROM `seo_content_plan_topics` AS `seo_content_plan_topics` WHERE (`seo_content_plan_topics`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'topic'))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_sections` AS `seo_content_plan_sections` WHERE (`seo_content_plan_sections`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('h2', 'h3'))))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_faq_questions` AS `seo_content_plan_faq_questions` WHERE (`seo_content_plan_faq_questions`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'faq')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete structured SEO plan';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(SUM(JSON_LENGTH(app_json_get(`seo_plan_fields`.`node`, 'evidence_claim_ids'))), 0) + (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)))) AS `value` INTO `expected` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_evidence` AS `seo_content_plan_evidence` WHERE (`seo_content_plan_evidence`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete exact planning evidence';
END IF;
ELSEIF (app_json_scalar_text(app_json_get(`e`, 'status')) NOT IN ('pending', 'running')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `retry_seconds` = NULL;
END;
SET `_found` = TRUE;
SELECT app_integer((app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'retry_seconds'))), 'int') AS `value` INTO `retry_seconds` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> `seo_release_state`(app_json_scalar_text(app_json_get(`a`, 'status')), app_json_scalar_text(app_json_get(`a`, 'reason_code')), `failures`, CAST(app_json_scalar_text(app_json_get(`e`, 'max_failures')) AS SIGNED)))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'exhausted') AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL (GREATEST(COALESCE(`retry_seconds`, (300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1)))), COALESCE((300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1))), `retry_seconds`))) SECOND))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning release requires exact audit and bounded retry';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `seo_content_plan_evidence_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `p` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `plans` INT;
DECLARE `expected` INT;
DECLARE `retry_seconds` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('seo_content_plan_evidence' IN ('seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `eid` = NULL;
END;
SET `_found` = TRUE;
SELECT `seo_content_plans`.`evaluation_id` AS `evaluation_id` INTO `eid` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'plan_id')) AS SIGNED)) LIMIT 1;
END;
ELSE
SET `eid` = `NEW`.`evaluation_id`;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE ((`seo_content_plan_attempts`.`evaluation_id` = `eid`) AND (`seo_content_plan_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plans` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `plans` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE ((`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`seo_content_plan_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`plans` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial SEO plan commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((`plans` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`p`, 'created_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED))) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at')))))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), app_json_get(`p`, 'response')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic SEO completion';
END IF;
IF ((((SELECT COUNT(*) AS `value` FROM `seo_content_plan_topics` AS `seo_content_plan_topics` WHERE (`seo_content_plan_topics`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'topic'))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_sections` AS `seo_content_plan_sections` WHERE (`seo_content_plan_sections`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('h2', 'h3'))))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_faq_questions` AS `seo_content_plan_faq_questions` WHERE (`seo_content_plan_faq_questions`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'faq')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete structured SEO plan';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(SUM(JSON_LENGTH(app_json_get(`seo_plan_fields`.`node`, 'evidence_claim_ids'))), 0) + (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)))) AS `value` INTO `expected` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_evidence` AS `seo_content_plan_evidence` WHERE (`seo_content_plan_evidence`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete exact planning evidence';
END IF;
ELSEIF (app_json_scalar_text(app_json_get(`e`, 'status')) NOT IN ('pending', 'running')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `retry_seconds` = NULL;
END;
SET `_found` = TRUE;
SELECT app_integer((app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'retry_seconds'))), 'int') AS `value` INTO `retry_seconds` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> `seo_release_state`(app_json_scalar_text(app_json_get(`a`, 'status')), app_json_scalar_text(app_json_get(`a`, 'reason_code')), `failures`, CAST(app_json_scalar_text(app_json_get(`e`, 'max_failures')) AS SIGNED)))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'exhausted') AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL (GREATEST(COALESCE(`retry_seconds`, (300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1)))), COALESCE((300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1))), `retry_seconds`))) SECOND))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning release requires exact audit and bounded retry';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `seo_content_plan_faq_questions_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `p` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `plans` INT;
DECLARE `expected` INT;
DECLARE `retry_seconds` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('seo_content_plan_faq_questions' IN ('seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `eid` = NULL;
END;
SET `_found` = TRUE;
SELECT `seo_content_plans`.`evaluation_id` AS `evaluation_id` INTO `eid` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'plan_id')) AS SIGNED)) LIMIT 1;
END;
ELSE
SET `eid` = `NEW`.`evaluation_id`;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE ((`seo_content_plan_attempts`.`evaluation_id` = `eid`) AND (`seo_content_plan_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plans` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `plans` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE ((`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`seo_content_plan_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`plans` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial SEO plan commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((`plans` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`p`, 'created_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED))) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at')))))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), app_json_get(`p`, 'response')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic SEO completion';
END IF;
IF ((((SELECT COUNT(*) AS `value` FROM `seo_content_plan_topics` AS `seo_content_plan_topics` WHERE (`seo_content_plan_topics`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'topic'))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_sections` AS `seo_content_plan_sections` WHERE (`seo_content_plan_sections`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('h2', 'h3'))))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_faq_questions` AS `seo_content_plan_faq_questions` WHERE (`seo_content_plan_faq_questions`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'faq')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete structured SEO plan';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(SUM(JSON_LENGTH(app_json_get(`seo_plan_fields`.`node`, 'evidence_claim_ids'))), 0) + (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)))) AS `value` INTO `expected` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_evidence` AS `seo_content_plan_evidence` WHERE (`seo_content_plan_evidence`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete exact planning evidence';
END IF;
ELSEIF (app_json_scalar_text(app_json_get(`e`, 'status')) NOT IN ('pending', 'running')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `retry_seconds` = NULL;
END;
SET `_found` = TRUE;
SELECT app_integer((app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'retry_seconds'))), 'int') AS `value` INTO `retry_seconds` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> `seo_release_state`(app_json_scalar_text(app_json_get(`a`, 'status')), app_json_scalar_text(app_json_get(`a`, 'reason_code')), `failures`, CAST(app_json_scalar_text(app_json_get(`e`, 'max_failures')) AS SIGNED)))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'exhausted') AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL (GREATEST(COALESCE(`retry_seconds`, (300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1)))), COALESCE((300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1))), `retry_seconds`))) SECOND))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning release requires exact audit and bounded retry';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `seo_content_plan_inputs_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `p` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `plans` INT;
DECLARE `expected` INT;
DECLARE `retry_seconds` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('seo_content_plan_inputs' IN ('seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `eid` = NULL;
END;
SET `_found` = TRUE;
SELECT `seo_content_plans`.`evaluation_id` AS `evaluation_id` INTO `eid` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = `NEW`.`plan_id`) LIMIT 1;
END;
ELSE
SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'evaluation_id')) AS SIGNED);
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE ((`seo_content_plan_attempts`.`evaluation_id` = `eid`) AND (`seo_content_plan_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plans` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `plans` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE ((`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`seo_content_plan_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`plans` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial SEO plan commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((`plans` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`p`, 'created_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED))) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at')))))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), app_json_get(`p`, 'response')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic SEO completion';
END IF;
IF ((((SELECT COUNT(*) AS `value` FROM `seo_content_plan_topics` AS `seo_content_plan_topics` WHERE (`seo_content_plan_topics`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'topic'))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_sections` AS `seo_content_plan_sections` WHERE (`seo_content_plan_sections`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('h2', 'h3'))))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_faq_questions` AS `seo_content_plan_faq_questions` WHERE (`seo_content_plan_faq_questions`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'faq')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete structured SEO plan';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(SUM(JSON_LENGTH(app_json_get(`seo_plan_fields`.`node`, 'evidence_claim_ids'))), 0) + (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)))) AS `value` INTO `expected` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_evidence` AS `seo_content_plan_evidence` WHERE (`seo_content_plan_evidence`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete exact planning evidence';
END IF;
ELSEIF (app_json_scalar_text(app_json_get(`e`, 'status')) NOT IN ('pending', 'running')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `retry_seconds` = NULL;
END;
SET `_found` = TRUE;
SELECT app_integer((app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'retry_seconds'))), 'int') AS `value` INTO `retry_seconds` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> `seo_release_state`(app_json_scalar_text(app_json_get(`a`, 'status')), app_json_scalar_text(app_json_get(`a`, 'reason_code')), `failures`, CAST(app_json_scalar_text(app_json_get(`e`, 'max_failures')) AS SIGNED)))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'exhausted') AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL (GREATEST(COALESCE(`retry_seconds`, (300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1)))), COALESCE((300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1))), `retry_seconds`))) SECOND))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning release requires exact audit and bounded retry';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `seo_content_plan_sections_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `p` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `plans` INT;
DECLARE `expected` INT;
DECLARE `retry_seconds` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('seo_content_plan_sections' IN ('seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `eid` = NULL;
END;
SET `_found` = TRUE;
SELECT `seo_content_plans`.`evaluation_id` AS `evaluation_id` INTO `eid` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'plan_id')) AS SIGNED)) LIMIT 1;
END;
ELSE
SET `eid` = `NEW`.`evaluation_id`;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE ((`seo_content_plan_attempts`.`evaluation_id` = `eid`) AND (`seo_content_plan_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plans` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `plans` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE ((`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`seo_content_plan_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`plans` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial SEO plan commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((`plans` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`p`, 'created_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED))) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at')))))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), app_json_get(`p`, 'response')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic SEO completion';
END IF;
IF ((((SELECT COUNT(*) AS `value` FROM `seo_content_plan_topics` AS `seo_content_plan_topics` WHERE (`seo_content_plan_topics`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'topic'))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_sections` AS `seo_content_plan_sections` WHERE (`seo_content_plan_sections`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('h2', 'h3'))))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_faq_questions` AS `seo_content_plan_faq_questions` WHERE (`seo_content_plan_faq_questions`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'faq')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete structured SEO plan';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(SUM(JSON_LENGTH(app_json_get(`seo_plan_fields`.`node`, 'evidence_claim_ids'))), 0) + (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)))) AS `value` INTO `expected` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_evidence` AS `seo_content_plan_evidence` WHERE (`seo_content_plan_evidence`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete exact planning evidence';
END IF;
ELSEIF (app_json_scalar_text(app_json_get(`e`, 'status')) NOT IN ('pending', 'running')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `retry_seconds` = NULL;
END;
SET `_found` = TRUE;
SELECT app_integer((app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'retry_seconds'))), 'int') AS `value` INTO `retry_seconds` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> `seo_release_state`(app_json_scalar_text(app_json_get(`a`, 'status')), app_json_scalar_text(app_json_get(`a`, 'reason_code')), `failures`, CAST(app_json_scalar_text(app_json_get(`e`, 'max_failures')) AS SIGNED)))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'exhausted') AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL (GREATEST(COALESCE(`retry_seconds`, (300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1)))), COALESCE((300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1))), `retry_seconds`))) SECOND))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning release requires exact audit and bounded retry';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `seo_content_plan_topics_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `p` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `plans` INT;
DECLARE `expected` INT;
DECLARE `retry_seconds` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('seo_content_plan_topics' IN ('seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `eid` = NULL;
END;
SET `_found` = TRUE;
SELECT `seo_content_plans`.`evaluation_id` AS `evaluation_id` INTO `eid` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'plan_id')) AS SIGNED)) LIMIT 1;
END;
ELSE
SET `eid` = `NEW`.`evaluation_id`;
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE ((`seo_content_plan_attempts`.`evaluation_id` = `eid`) AND (`seo_content_plan_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plans` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `plans` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE ((`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`seo_content_plan_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`plans` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial SEO plan commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((`plans` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`p`, 'created_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED))) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at')))))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), app_json_get(`p`, 'response')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic SEO completion';
END IF;
IF ((((SELECT COUNT(*) AS `value` FROM `seo_content_plan_topics` AS `seo_content_plan_topics` WHERE (`seo_content_plan_topics`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'topic'))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_sections` AS `seo_content_plan_sections` WHERE (`seo_content_plan_sections`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('h2', 'h3'))))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_faq_questions` AS `seo_content_plan_faq_questions` WHERE (`seo_content_plan_faq_questions`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'faq')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete structured SEO plan';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(SUM(JSON_LENGTH(app_json_get(`seo_plan_fields`.`node`, 'evidence_claim_ids'))), 0) + (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)))) AS `value` INTO `expected` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_evidence` AS `seo_content_plan_evidence` WHERE (`seo_content_plan_evidence`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete exact planning evidence';
END IF;
ELSEIF (app_json_scalar_text(app_json_get(`e`, 'status')) NOT IN ('pending', 'running')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `retry_seconds` = NULL;
END;
SET `_found` = TRUE;
SELECT app_integer((app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'retry_seconds'))), 'int') AS `value` INTO `retry_seconds` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> `seo_release_state`(app_json_scalar_text(app_json_get(`a`, 'status')), app_json_scalar_text(app_json_get(`a`, 'reason_code')), `failures`, CAST(app_json_scalar_text(app_json_get(`e`, 'max_failures')) AS SIGNED)))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'exhausted') AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL (GREATEST(COALESCE(`retry_seconds`, (300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1)))), COALESCE((300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1))), `retry_seconds`))) SECOND))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning release requires exact audit and bounded retry';
END IF;
END IF;
LEAVE guard_body;
END$$

CREATE PROCEDURE `seo_content_plans_atomic_insert`(IN `NEW` JSON, IN `OLD` JSON)
guard_body: BEGIN
DECLARE `eid` BIGINT;
DECLARE `e` JSON;
DECLARE `a` JSON;
DECLARE `p` JSON;
DECLARE `m` JSON;
DECLARE `n` INT;
DECLARE `failures` INT;
DECLARE `running` INT;
DECLARE `plans` INT;
DECLARE `expected` INT;
DECLARE `retry_seconds` INT;
DECLARE `_found` BOOLEAN DEFAULT FALSE;
DECLARE `_discard` LONGTEXT;

IF ('seo_content_plans' IN ('seo_content_plan_topics', 'seo_content_plan_sections', 'seo_content_plan_faq_questions', 'seo_content_plan_evidence')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `eid` = NULL;
END;
SET `_found` = TRUE;
SELECT `seo_content_plans`.`evaluation_id` AS `evaluation_id` INTO `eid` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`id` = `NEW`.`plan_id`) LIMIT 1;
END;
ELSE
SET `eid` = CAST(app_json_scalar_text(app_json_get(`NEW`, 'evaluation_id')) AS SIGNED);
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `e` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_evaluations`.`id`, 'opportunity_id', `seo_content_plan_evaluations`.`opportunity_id`, 'destination_id', `seo_content_plan_evaluations`.`destination_id`, 'status', `seo_content_plan_evaluations`.`status`, 'ownership_token', `seo_content_plan_evaluations`.`ownership_token`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'attempt_count', `seo_content_plan_evaluations`.`attempt_count`, 'failure_count', `seo_content_plan_evaluations`.`failure_count`, 'max_failures', `seo_content_plan_evaluations`.`max_failures`, 'retry_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`retry_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_evaluations`.`reason_code`, 'waiting_policy_id', `seo_content_plan_evaluations`.`waiting_policy_id`, 'waiting_snapshot_id', `seo_content_plan_evaluations`.`waiting_snapshot_id`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_evaluations`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'editorial_revision_id', `seo_content_plan_evaluations`.`editorial_revision_id`, 'supersedes_evaluation_id', `seo_content_plan_evaluations`.`supersedes_evaluation_id`) INTO `e` FROM `seo_content_plan_evaluations` AS `seo_content_plan_evaluations` WHERE (`seo_content_plan_evaluations`.`id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `n` = NULL;
SET `failures` = NULL;
SET `running` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` IN ('failed', 'expired')) THEN 1 END) AS `value`, COUNT(CASE WHEN (`seo_content_plan_attempts`.`status` = 'running') THEN 1 END) AS `value` INTO `n`, `failures`, `running` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE (`seo_content_plan_attempts`.`evaluation_id` = `eid`) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `a` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plan_attempts`.`id`, 'evaluation_id', `seo_content_plan_attempts`.`evaluation_id`, 'policy_id', `seo_content_plan_attempts`.`policy_id`, 'ownership_token', `seo_content_plan_attempts`.`ownership_token`, 'attempt_number', `seo_content_plan_attempts`.`attempt_number`, 'status', `seo_content_plan_attempts`.`status`, 'claimed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`claimed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'lease_expires_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`lease_expires_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'executing_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`executing_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'input_token', `seo_content_plan_attempts`.`input_token`, 'completed_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_attempts`.`completed_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'reason_code', `seo_content_plan_attempts`.`reason_code`) INTO `a` FROM `seo_content_plan_attempts` AS `seo_content_plan_attempts` WHERE ((`seo_content_plan_attempts`.`evaluation_id` = `eid`) AND (`seo_content_plan_attempts`.`attempt_number` = CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED))) LIMIT 1;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `plans` = NULL;
END;
SET `_found` = TRUE;
SELECT COUNT(*) AS `value` INTO `plans` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`) LIMIT 1;
END;
IF ((((CAST(app_json_scalar_text(app_json_get(`e`, 'attempt_count')) AS SIGNED) <> `n`) OR (CAST(app_json_scalar_text(app_json_get(`e`, 'failure_count')) AS SIGNED) <> `failures`)) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'running') AND (((((((`running` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'running')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'ownership_token')) <=> app_json_scalar_text(app_json_get(`e`, 'ownership_token')))) OR NOT (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) <=> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'executing_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'claimed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'claimed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'lease_expires_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'lease_expires_at'))))))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'running') AND (`running` <> 0)))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning attempt accounting mismatch';
END IF;
IF ((app_timestamp(app_json_scalar_text(app_json_get(`a`, 'executing_at'))) IS NOT NULL) AND (NOT EXISTS (SELECT 1 AS `value` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE ((`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED)) AND (`seo_content_plan_inputs`.`input_token` = app_json_scalar_text(app_json_get(`a`, 'input_token'))))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'execution requires immutable input at commit';
END IF;
IF ((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'completed') AND (`plans` <> 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'partial SEO plan commit forbidden';
END IF;
IF (app_json_scalar_text(app_json_get(`e`, 'status')) = 'completed') THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `p` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('id', `seo_content_plans`.`id`, 'evaluation_id', `seo_content_plans`.`evaluation_id`, 'opportunity_id', `seo_content_plans`.`opportunity_id`, 'destination_id', `seo_content_plans`.`destination_id`, 'attempt_id', `seo_content_plans`.`attempt_id`, 'inventory_snapshot_id', `seo_content_plans`.`inventory_snapshot_id`, 'policy_id', `seo_content_plans`.`policy_id`, 'locale', `seo_content_plans`.`locale`, 'action', `seo_content_plans`.`action`, 'content_type', `seo_content_plans`.`content_type`, 'target_content_id', `seo_content_plans`.`target_content_id`, 'preserve_existing_slug', CAST(IF(`seo_content_plans`.`preserve_existing_slug` IS NULL, 'null', IF(`seo_content_plans`.`preserve_existing_slug`, 'true', 'false')) AS JSON), 'slug_candidate', `seo_content_plans`.`slug_candidate`, 'provider', `seo_content_plans`.`provider`, 'model_name', `seo_content_plans`.`model_name`, 'response', CAST(`seo_content_plans`.`response` AS JSON), 'response_hash', `seo_content_plans`.`response_hash`, 'created_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plans`.`created_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'created_txid', `seo_content_plans`.`created_txid`) INTO `p` FROM `seo_content_plans` AS `seo_content_plans` WHERE (`seo_content_plans`.`evaluation_id` = `eid`);
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `m` = NULL;
END;
SET `_found` = TRUE;
SELECT JSON_OBJECT('attempt_id', `seo_content_plan_inputs`.`attempt_id`, 'evaluation_id', `seo_content_plan_inputs`.`evaluation_id`, 'input_token', `seo_content_plan_inputs`.`input_token`, 'policy_id', `seo_content_plan_inputs`.`policy_id`, 'inventory_snapshot_id', `seo_content_plan_inputs`.`inventory_snapshot_id`, 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(`seo_content_plan_inputs`.`frozen_at`, '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(`seo_content_plan_inputs`.`payload` AS JSON), 'input_hash', `seo_content_plan_inputs`.`input_hash`) INTO `m` FROM `seo_content_plan_inputs` AS `seo_content_plan_inputs` WHERE (`seo_content_plan_inputs`.`attempt_id` = CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED));
IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;
END;
IF (((((((`plans` <> 1) OR (app_json_scalar_text(app_json_get(`a`, 'status')) <> 'completed')) OR (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (app_timestamp(app_json_scalar_text(app_json_get(`p`, 'created_at'))) <> app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at'))))) OR (CAST(app_json_scalar_text(app_json_get(`p`, 'attempt_id')) AS SIGNED) <> CAST(app_json_scalar_text(app_json_get(`a`, 'id')) AS SIGNED))) OR (NOT `seo_input_current`(JSON_OBJECT('attempt_id', CAST(app_json_scalar_text(app_json_get(`m`, 'attempt_id')) AS SIGNED), 'evaluation_id', CAST(app_json_scalar_text(app_json_get(`m`, 'evaluation_id')) AS SIGNED), 'input_token', app_json_scalar_text(app_json_get(`m`, 'input_token')), 'policy_id', CAST(app_json_scalar_text(app_json_get(`m`, 'policy_id')) AS SIGNED), 'inventory_snapshot_id', CAST(app_json_scalar_text(app_json_get(`m`, 'inventory_snapshot_id')) AS SIGNED), 'frozen_at', CONCAT(TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT(app_timestamp(app_json_scalar_text(app_json_get(`m`, 'frozen_at'))), '%Y-%m-%dT%H:%i:%s.%f'))), '+00:00'), 'payload', CAST(app_json_get(`m`, 'payload') AS JSON), 'input_hash', app_json_scalar_text(app_json_get(`m`, 'input_hash'))), app_timestamp(app_json_scalar_text(app_json_get(`e`, 'completed_at')))))) OR (NOT `seo_validate_response`(app_json_get(`m`, 'payload'), app_json_get(`p`, 'response')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid atomic SEO completion';
END IF;
IF ((((SELECT COUNT(*) AS `value` FROM `seo_content_plan_topics` AS `seo_content_plan_topics` WHERE (`seo_content_plan_topics`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'topic'))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_sections` AS `seo_content_plan_sections` WHERE (`seo_content_plan_sections`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` IN ('h2', 'h3'))))) OR ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_faq_questions` AS `seo_content_plan_faq_questions` WHERE (`seo_content_plan_faq_questions`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> (SELECT COUNT(*) AS `value` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` WHERE (`seo_plan_fields`.`kind` = 'faq')))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete structured SEO plan';
END IF;
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `expected` = NULL;
END;
SET `_found` = TRUE;
SELECT (COALESCE(SUM(JSON_LENGTH(app_json_get(`seo_plan_fields`.`node`, 'evidence_claim_ids'))), 0) + (SELECT COUNT(*) AS `value` FROM `content_opportunity_evidence` AS `content_opportunity_evidence` WHERE (`content_opportunity_evidence`.`opportunity_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'opportunity_id')) AS SIGNED)))) AS `value` INTO `expected` FROM JSON_TABLE(seo_plan_fields(app_json_get(`p`, 'response')), '$[*]' COLUMNS (`path` LONGTEXT PATH '$."path"' NULL ON EMPTY ERROR ON ERROR, `kind` LONGTEXT PATH '$."kind"' NULL ON EMPTY ERROR ON ERROR, `ordinal` BIGINT PATH '$."ordinal"' NULL ON EMPTY ERROR ON ERROR, `parent_position` BIGINT PATH '$."parent_position"' NULL ON EMPTY ERROR ON ERROR, `node` JSON PATH '$."node"' NULL ON EMPTY ERROR ON ERROR)) AS `seo_plan_fields` LIMIT 1;
END;
IF ((SELECT COUNT(*) AS `value` FROM `seo_content_plan_evidence` AS `seo_content_plan_evidence` WHERE (`seo_content_plan_evidence`.`plan_id` = CAST(app_json_scalar_text(app_json_get(`p`, 'id')) AS SIGNED))) <> `expected`) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'incomplete exact planning evidence';
END IF;
ELSEIF (app_json_scalar_text(app_json_get(`e`, 'status')) NOT IN ('pending', 'running')) THEN
BEGIN
DECLARE CONTINUE HANDLER FOR NOT FOUND
BEGIN
SET `_found` = FALSE;
SET `retry_seconds` = NULL;
END;
SET `_found` = TRUE;
SELECT app_integer((app_json_scalar_text(app_json_get(`seo_content_planning_policies`.`payload`, 'retry_seconds'))), 'int') AS `value` INTO `retry_seconds` FROM `seo_content_planning_policies` AS `seo_content_planning_policies` WHERE (`seo_content_planning_policies`.`id` = CAST(app_json_scalar_text(app_json_get(`a`, 'policy_id')) AS SIGNED)) LIMIT 1;
END;
IF (((((app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired', 'deferred', 'discarded')) OR NOT (app_json_scalar_text(app_json_get(`a`, 'reason_code')) <=> app_json_scalar_text(app_json_get(`e`, 'reason_code')))) OR (app_json_scalar_text(app_json_get(`e`, 'status')) <> `seo_release_state`(app_json_scalar_text(app_json_get(`a`, 'status')), app_json_scalar_text(app_json_get(`a`, 'reason_code')), `failures`, CAST(app_json_scalar_text(app_json_get(`e`, 'max_failures')) AS SIGNED)))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) = 'exhausted') AND (app_json_scalar_text(app_json_get(`a`, 'status')) NOT IN ('failed', 'expired'))))) OR (((app_json_scalar_text(app_json_get(`e`, 'status')) <> 'exhausted') AND (app_timestamp(app_json_scalar_text(app_json_get(`e`, 'retry_at'))) < (app_timestamp(app_json_scalar_text(app_json_get(`a`, 'completed_at'))) + INTERVAL (GREATEST(COALESCE(`retry_seconds`, (300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1)))), COALESCE((300 * GREATEST(COALESCE(1, `failures`), COALESCE(`failures`, 1))), `retry_seconds`))) SECOND))))) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'planning release requires exact audit and bounded retry';
END IF;
END IF;
LEAVE guard_body;
END$$
DELIMITER ;
