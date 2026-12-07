DELIMITER $$
CREATE TRIGGER `seo_content_plan_inputs_types_insert` BEFORE INSERT ON `seo_content_plan_inputs` FOR EACH ROW
BEGIN
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `seo_content_plan_inputs_types_update` BEFORE UPDATE ON `seo_content_plan_inputs` FOR EACH ROW
BEGIN
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `content_article_option_advice_types_insert` BEFORE INSERT ON `content_article_option_advice` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `content_article_option_advice_types_update` BEFORE UPDATE ON `content_article_option_advice` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `content_article_options_types_insert` BEFORE INSERT ON `content_article_options` FOR EACH ROW
BEGIN
SET NEW.`chosen_by`=app_uuid(NEW.`chosen_by`);
END$$

CREATE TRIGGER `content_article_options_types_update` BEFORE UPDATE ON `content_article_options` FOR EACH ROW
BEGIN
SET NEW.`chosen_by`=app_uuid(NEW.`chosen_by`);
END$$

CREATE TRIGGER `content_article_reviews_types_insert` BEFORE INSERT ON `content_article_reviews` FOR EACH ROW
BEGIN
SET NEW.`grant_id`=app_uuid(NEW.`grant_id`);
SET NEW.`idempotency_key`=app_uuid(NEW.`idempotency_key`);
END$$

CREATE TRIGGER `content_article_reviews_types_update` BEFORE UPDATE ON `content_article_reviews` FOR EACH ROW
BEGIN
SET NEW.`grant_id`=app_uuid(NEW.`grant_id`);
SET NEW.`idempotency_key`=app_uuid(NEW.`idempotency_key`);
END$$

CREATE TRIGGER `content_draft_review_events_types_insert` BEFORE INSERT ON `content_draft_review_events` FOR EACH ROW
BEGIN
SET NEW.`grant_id`=app_uuid(NEW.`grant_id`);
SET NEW.`idempotency_key`=app_uuid(NEW.`idempotency_key`);
END$$

CREATE TRIGGER `content_draft_review_events_types_update` BEFORE UPDATE ON `content_draft_review_events` FOR EACH ROW
BEGIN
SET NEW.`grant_id`=app_uuid(NEW.`grant_id`);
SET NEW.`idempotency_key`=app_uuid(NEW.`idempotency_key`);
END$$

CREATE TRIGGER `content_generation_attempts_types_insert` BEFORE INSERT ON `content_generation_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `content_generation_attempts_types_update` BEFORE UPDATE ON `content_generation_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `content_generation_evaluations_types_insert` BEFORE INSERT ON `content_generation_evaluations` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `content_generation_evaluations_types_update` BEFORE UPDATE ON `content_generation_evaluations` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `content_generation_inputs_types_insert` BEFORE INSERT ON `content_generation_inputs` FOR EACH ROW
BEGIN
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `content_generation_inputs_types_update` BEFORE UPDATE ON `content_generation_inputs` FOR EACH ROW
BEGIN
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `content_local_guide_upgrades_types_insert` BEFORE INSERT ON `content_local_guide_upgrades` FOR EACH ROW
BEGIN
SET NEW.`idempotency_key`=app_uuid(NEW.`idempotency_key`);
END$$

CREATE TRIGGER `content_local_guide_upgrades_types_update` BEFORE UPDATE ON `content_local_guide_upgrades` FOR EACH ROW
BEGIN
SET NEW.`idempotency_key`=app_uuid(NEW.`idempotency_key`);
END$$

CREATE TRIGGER `content_opportunity_attempts_types_insert` BEFORE INSERT ON `content_opportunity_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `content_opportunity_attempts_types_update` BEFORE UPDATE ON `content_opportunity_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `content_opportunity_evaluations_types_insert` BEFORE INSERT ON `content_opportunity_evaluations` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `content_opportunity_evaluations_types_update` BEFORE UPDATE ON `content_opportunity_evaluations` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `content_opportunity_inputs_types_insert` BEFORE INSERT ON `content_opportunity_inputs` FOR EACH ROW
BEGIN
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `content_opportunity_inputs_types_update` BEFORE UPDATE ON `content_opportunity_inputs` FOR EACH ROW
BEGIN
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `content_studio_access_grants_types_insert` BEFORE INSERT ON `content_studio_access_grants` FOR EACH ROW
BEGIN
SET NEW.`id`=app_uuid(NEW.`id`);
END$$

CREATE TRIGGER `content_studio_access_grants_types_update` BEFORE UPDATE ON `content_studio_access_grants` FOR EACH ROW
BEGIN
SET NEW.`id`=app_uuid(NEW.`id`);
END$$

CREATE TRIGGER `content_studio_account_grants_types_insert` BEFORE INSERT ON `content_studio_account_grants` FOR EACH ROW
BEGIN
SET NEW.`grant_id`=app_uuid(NEW.`grant_id`);
END$$

CREATE TRIGGER `content_studio_account_grants_types_update` BEFORE UPDATE ON `content_studio_account_grants` FOR EACH ROW
BEGIN
SET NEW.`grant_id`=app_uuid(NEW.`grant_id`);
END$$

CREATE TRIGGER `content_studio_invitations_types_insert` BEFORE INSERT ON `content_studio_invitations` FOR EACH ROW
BEGIN
SET NEW.`id`=app_uuid(NEW.`id`);
END$$

CREATE TRIGGER `content_studio_invitations_types_update` BEFORE UPDATE ON `content_studio_invitations` FOR EACH ROW
BEGIN
SET NEW.`id`=app_uuid(NEW.`id`);
END$$

CREATE TRIGGER `destination_evidence_assessment_attempts_types_insert` BEFORE INSERT ON `destination_evidence_assessment_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `destination_evidence_assessment_attempts_types_update` BEFORE UPDATE ON `destination_evidence_assessment_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `destination_evidence_assessment_claims_types_insert` BEFORE INSERT ON `destination_evidence_assessment_claims` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_evidence_assessment_claims_types_update` BEFORE UPDATE ON `destination_evidence_assessment_claims` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_evidence_assessment_inputs_types_insert` BEFORE INSERT ON `destination_evidence_assessment_inputs` FOR EACH ROW
BEGIN
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `destination_evidence_assessment_inputs_types_update` BEFORE UPDATE ON `destination_evidence_assessment_inputs` FOR EACH ROW
BEGIN
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `destination_evidence_assessments_types_insert` BEFORE INSERT ON `destination_evidence_assessments` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_evidence_assessments_types_update` BEFORE UPDATE ON `destination_evidence_assessments` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_evidence_verification_attempts_types_insert` BEFORE INSERT ON `destination_evidence_verification_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_evidence_verification_attempts_types_update` BEFORE UPDATE ON `destination_evidence_verification_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_evidence_verifications_types_insert` BEFORE INSERT ON `destination_evidence_verifications` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_evidence_verifications_types_update` BEFORE UPDATE ON `destination_evidence_verifications` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_research_discoveries_types_insert` BEFORE INSERT ON `destination_research_discoveries` FOR EACH ROW
BEGIN
SET NEW.`fallback_ownership_token`=app_uuid(NEW.`fallback_ownership_token`);
END$$

CREATE TRIGGER `destination_research_discoveries_types_update` BEFORE UPDATE ON `destination_research_discoveries` FOR EACH ROW
BEGIN
SET NEW.`fallback_ownership_token`=app_uuid(NEW.`fallback_ownership_token`);
END$$

CREATE TRIGGER `destination_research_fallback_attempts_types_insert` BEFORE INSERT ON `destination_research_fallback_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_research_fallback_attempts_types_update` BEFORE UPDATE ON `destination_research_fallback_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_research_fallbacks_types_insert` BEFORE INSERT ON `destination_research_fallbacks` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_research_fallbacks_types_update` BEFORE UPDATE ON `destination_research_fallbacks` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_research_runs_types_insert` BEFORE INSERT ON `destination_research_runs` FOR EACH ROW
BEGIN
SET NEW.`run_token`=app_uuid(NEW.`run_token`);
END$$

CREATE TRIGGER `destination_research_runs_types_update` BEFORE UPDATE ON `destination_research_runs` FOR EACH ROW
BEGIN
SET NEW.`run_token`=app_uuid(NEW.`run_token`);
END$$

CREATE TRIGGER `destination_research_states_types_insert` BEFORE INSERT ON `destination_research_states` FOR EACH ROW
BEGIN
SET NEW.`run_token`=app_uuid(NEW.`run_token`);
END$$

CREATE TRIGGER `destination_research_states_types_update` BEFORE UPDATE ON `destination_research_states` FOR EACH ROW
BEGIN
SET NEW.`run_token`=app_uuid(NEW.`run_token`);
END$$

CREATE TRIGGER `destination_source_evidence_types_insert` BEFORE INSERT ON `destination_source_evidence` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_source_evidence_types_update` BEFORE UPDATE ON `destination_source_evidence` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_timely_candidates_types_insert` BEFORE INSERT ON `destination_timely_candidates` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_timely_candidates_types_update` BEFORE UPDATE ON `destination_timely_candidates` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_timely_checks_types_insert` BEFORE INSERT ON `destination_timely_checks` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_timely_checks_types_update` BEFORE UPDATE ON `destination_timely_checks` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_timely_editorials_types_insert` BEFORE INSERT ON `destination_timely_editorials` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_timely_editorials_types_update` BEFORE UPDATE ON `destination_timely_editorials` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_timely_tasks_types_insert` BEFORE INSERT ON `destination_timely_tasks` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destination_timely_tasks_types_update` BEFORE UPDATE ON `destination_timely_tasks` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `destinations_types_insert` BEFORE INSERT ON `destinations` FOR EACH ROW
BEGIN
SET NEW.`public_id`=app_uuid(NEW.`public_id`);
IF NEW.`latitude` NOT BETWEEN -90 AND 90 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destinations_latitude_bounds'; END IF;
IF NEW.`longitude` NOT BETWEEN -180 AND 180 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destinations_longitude_bounds'; END IF;
SET NEW.`location`=IF(NEW.latitude IS NULL OR NEW.longitude IS NULL,NULL,ST_GeomFromText(CONCAT('POINT(',IF(NEW.longitude=-180,180,NEW.longitude),' ',NEW.latitude,')'),4326,'axis-order=long-lat'));
END$$

CREATE TRIGGER `destinations_types_update` BEFORE UPDATE ON `destinations` FOR EACH ROW
BEGIN
SET NEW.`public_id`=app_uuid(NEW.`public_id`);
IF NEW.`latitude` NOT BETWEEN -90 AND 90 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destinations_latitude_bounds'; END IF;
IF NEW.`longitude` NOT BETWEEN -180 AND 180 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destinations_longitude_bounds'; END IF;
SET NEW.`location`=IF(NEW.latitude IS NULL OR NEW.longitude IS NULL,NULL,ST_GeomFromText(CONCAT('POINT(',IF(NEW.longitude=-180,180,NEW.longitude),' ',NEW.latitude,')'),4326,'axis-order=long-lat'));
END$$

CREATE TRIGGER `property_snapshots_types_insert` BEFORE INSERT ON `property_snapshots` FOR EACH ROW
BEGIN
SET NEW.`public_id`=app_uuid(NEW.`public_id`);
IF NEW.`latitude` NOT BETWEEN -90 AND 90 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_snapshots_latitude_bounds'; END IF;
IF NEW.`longitude` NOT BETWEEN -180 AND 180 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_snapshots_longitude_bounds'; END IF;
SET NEW.`location`=IF(NEW.latitude IS NULL OR NEW.longitude IS NULL,NULL,ST_GeomFromText(CONCAT('POINT(',IF(NEW.longitude=-180,180,NEW.longitude),' ',NEW.latitude,')'),4326,'axis-order=long-lat'));
END$$

CREATE TRIGGER `property_snapshots_types_update` BEFORE UPDATE ON `property_snapshots` FOR EACH ROW
BEGIN
SET NEW.`public_id`=app_uuid(NEW.`public_id`);
IF NEW.`latitude` NOT BETWEEN -90 AND 90 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_snapshots_latitude_bounds'; END IF;
IF NEW.`longitude` NOT BETWEEN -180 AND 180 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_snapshots_longitude_bounds'; END IF;
SET NEW.`location`=IF(NEW.latitude IS NULL OR NEW.longitude IS NULL,NULL,ST_GeomFromText(CONCAT('POINT(',IF(NEW.longitude=-180,180,NEW.longitude),' ',NEW.latitude,')'),4326,'axis-order=long-lat'));
END$$

CREATE TRIGGER `seo_content_plan_attempts_types_insert` BEFORE INSERT ON `seo_content_plan_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `seo_content_plan_attempts_types_update` BEFORE UPDATE ON `seo_content_plan_attempts` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
SET NEW.`input_token`=app_uuid(NEW.`input_token`);
END$$

CREATE TRIGGER `seo_content_plan_evaluations_types_insert` BEFORE INSERT ON `seo_content_plan_evaluations` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `seo_content_plan_evaluations_types_update` BEFORE UPDATE ON `seo_content_plan_evaluations` FOR EACH ROW
BEGIN
SET NEW.`ownership_token`=app_uuid(NEW.`ownership_token`);
END$$

CREATE TRIGGER `seo_content_plan_faq_questions_types_insert` BEFORE INSERT ON `seo_content_plan_faq_questions` FOR EACH ROW
BEGIN
SET NEW.`normalized_text`=LOWER(REGEXP_REPLACE(app_trim((NEW.`text`), ' ', 'BOTH'), '[[:space:]]+', ' ', 1, 0, 'c'));
END$$

CREATE TRIGGER `seo_content_plan_faq_questions_types_update` BEFORE UPDATE ON `seo_content_plan_faq_questions` FOR EACH ROW
BEGIN
SET NEW.`normalized_text`=LOWER(REGEXP_REPLACE(app_trim((NEW.`text`), ' ', 'BOTH'), '[[:space:]]+', ' ', 1, 0, 'c'));
END$$

CREATE TRIGGER `seo_content_plan_topics_types_insert` BEFORE INSERT ON `seo_content_plan_topics` FOR EACH ROW
BEGIN
SET NEW.`normalized_text`=LOWER(REGEXP_REPLACE(app_trim((NEW.`text`), ' ', 'BOTH'), '[[:space:]]+', ' ', 1, 0, 'c'));
END$$

CREATE TRIGGER `seo_content_plan_topics_types_update` BEFORE UPDATE ON `seo_content_plan_topics` FOR EACH ROW
BEGIN
SET NEW.`normalized_text`=LOWER(REGEXP_REPLACE(app_trim((NEW.`text`), ' ', 'BOTH'), '[[:space:]]+', ' ', 1, 0, 'c'));
END$$
DELIMITER ;
