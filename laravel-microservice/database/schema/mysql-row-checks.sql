DELIMITER $$
CREATE TRIGGER `seo_content_plan_inputs_checks_insert` BEFORE INSERT ON `seo_content_plan_inputs` FOR EACH ROW
BEGIN
IF ((((NEW.`input_hash`) = SHA2(app_json_text((NEW.`payload`)), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_inputs_check'; END IF;
IF (((((app_json_type(NEW.`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`payload`))) <= 262144))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_inputs_payload_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_inputs_checks_update` BEFORE UPDATE ON `seo_content_plan_inputs` FOR EACH ROW
BEGIN
IF ((((NEW.`input_hash`) = SHA2(app_json_text((NEW.`payload`)), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_inputs_check'; END IF;
IF (((((app_json_type(NEW.`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`payload`))) <= 262144))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_inputs_payload_check'; END IF;
END$$

CREATE TRIGGER `content_article_days_checks_insert` BEFORE INSERT ON `content_article_days` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) = 'requested')) = ((NEW.`request_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_days_check'; END IF;
IF ((((((NEW.`status`) = 'requested')) = ((NEW.`next_check_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_days_check1'; END IF;
IF ((((NEW.`status`) IN ('waiting_evidence', 'waiting_topic', 'waiting_generation', 'requested')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_days_status_check'; END IF;
END$$

CREATE TRIGGER `content_article_days_checks_update` BEFORE UPDATE ON `content_article_days` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) = 'requested')) = ((NEW.`request_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_days_check'; END IF;
IF ((((((NEW.`status`) = 'requested')) = ((NEW.`next_check_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_days_check1'; END IF;
IF ((((NEW.`status`) IN ('waiting_evidence', 'waiting_topic', 'waiting_generation', 'requested')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_days_status_check'; END IF;
END$$

CREATE TRIGGER `content_article_editorial_requests_checks_insert` BEFORE INSERT ON `content_article_editorial_requests` FOR EACH ROW
BEGIN
IF (((NEW.`reason_code` = 'editorial_article_review'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_editorial_requests_reason_code_check'; END IF;
IF (((NEW.`requested_action` = 'create'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_editorial_requests_requested_action_check'; END IF;
IF (((NEW.`requested_content_type` = 'article'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_editorial_requests_requested_content_type_check'; END IF;
END$$

CREATE TRIGGER `content_article_editorial_requests_checks_update` BEFORE UPDATE ON `content_article_editorial_requests` FOR EACH ROW
BEGIN
IF (((NEW.`reason_code` = 'editorial_article_review'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_editorial_requests_reason_code_check'; END IF;
IF (((NEW.`requested_action` = 'create'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_editorial_requests_requested_action_check'; END IF;
IF (((NEW.`requested_content_type` = 'article'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_editorial_requests_requested_content_type_check'; END IF;
END$$

CREATE TRIGGER `content_article_option_advice_checks_insert` BEFORE INSERT ON `content_article_option_advice` FOR EACH ROW
BEGIN
IF (((((NEW.`advice` IS NULL)) OR ((app_json_type(NEW.`advice`) = 'object'))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_advice_check'; END IF;
IF (((((NEW.`attempts` >= 0)) AND ((NEW.`attempts` <= 2))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((((NEW.`ownership_token` IS NOT NULL)) AND ((NEW.`lease_expires_at` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_check'; END IF;
IF ((((((NEW.`status`) = 'ready')) = ((NEW.`advice` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_check1'; END IF;
IF ((REGEXP_LIKE(NEW.`fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_fingerprint_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'ready', 'failed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_status_check'; END IF;
END$$

CREATE TRIGGER `content_article_option_advice_checks_update` BEFORE UPDATE ON `content_article_option_advice` FOR EACH ROW
BEGIN
IF (((((NEW.`advice` IS NULL)) OR ((app_json_type(NEW.`advice`) = 'object'))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_advice_check'; END IF;
IF (((((NEW.`attempts` >= 0)) AND ((NEW.`attempts` <= 2))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((((NEW.`ownership_token` IS NOT NULL)) AND ((NEW.`lease_expires_at` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_check'; END IF;
IF ((((((NEW.`status`) = 'ready')) = ((NEW.`advice` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_check1'; END IF;
IF ((REGEXP_LIKE(NEW.`fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_fingerprint_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'ready', 'failed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_option_advice_status_check'; END IF;
END$$

CREATE TRIGGER `content_article_options_checks_insert` BEFORE INSERT ON `content_article_options` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) = 'chosen')) = (((((NEW.`request_id` IS NOT NULL)) AND ((NEW.`chosen_by` IS NOT NULL))) AND ((NEW.`chosen_at` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_check'; END IF;
IF (((app_json_type(NEW.`explanation`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_explanation_check'; END IF;
IF (((((NEW.`position` >= 1)) AND ((NEW.`position` <= 4))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_position_check'; END IF;
IF ((((NEW.`status`) IN ('proposed', 'unavailable', 'chosen', 'not_chosen')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_status_check'; END IF;
IF (((((CHAR_LENGTH(NEW.`title_hint`) >= 3)) AND ((CHAR_LENGTH(NEW.`title_hint`) <= 300))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_title_hint_check'; END IF;
IF ((REGEXP_LIKE(NEW.`topic_key`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_topic_key_check'; END IF;
END$$

CREATE TRIGGER `content_article_options_checks_update` BEFORE UPDATE ON `content_article_options` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) = 'chosen')) = (((((NEW.`request_id` IS NOT NULL)) AND ((NEW.`chosen_by` IS NOT NULL))) AND ((NEW.`chosen_at` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_check'; END IF;
IF (((app_json_type(NEW.`explanation`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_explanation_check'; END IF;
IF (((((NEW.`position` >= 1)) AND ((NEW.`position` <= 4))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_position_check'; END IF;
IF ((((NEW.`status`) IN ('proposed', 'unavailable', 'chosen', 'not_chosen')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_status_check'; END IF;
IF (((((CHAR_LENGTH(NEW.`title_hint`) >= 3)) AND ((CHAR_LENGTH(NEW.`title_hint`) <= 300))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_title_hint_check'; END IF;
IF ((REGEXP_LIKE(NEW.`topic_key`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_options_topic_key_check'; END IF;
END$$

CREATE TRIGGER `content_article_reviews_checks_insert` BEFORE INSERT ON `content_article_reviews` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('approved', 'changes_requested')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_reviews_action_check'; END IF;
IF (((CHAR_LENGTH(NEW.`notes`) <= 2000))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_reviews_notes_check'; END IF;
END$$

CREATE TRIGGER `content_article_reviews_checks_update` BEFORE UPDATE ON `content_article_reviews` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('approved', 'changes_requested')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_reviews_action_check'; END IF;
IF (((CHAR_LENGTH(NEW.`notes`) <= 2000))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_reviews_notes_check'; END IF;
END$$

CREATE TRIGGER `content_article_topics_checks_insert` BEFORE INSERT ON `content_article_topics` FOR EACH ROW
BEGIN
IF (((app_json_type(NEW.`brief`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_topics_brief_check'; END IF;
IF (((((JSON_LENGTH(NEW.`local_items`) + JSON_LENGTH(NEW.`claims`))) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_topics_check'; END IF;
IF (((((app_json_type(NEW.`claims`) = 'array')) AND ((((JSON_LENGTH(NEW.`claims`) >= 0)) AND ((JSON_LENGTH(NEW.`claims`) <= 12))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_topics_claims_check'; END IF;
IF (((app_json_type(NEW.`entity_keys`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_topics_entity_keys_check'; END IF;
IF (((((app_json_type(NEW.`local_items`) = 'array')) AND ((((JSON_LENGTH(NEW.`local_items`) >= 0)) AND ((JSON_LENGTH(NEW.`local_items`) <= 12))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_topics_local_items_check'; END IF;
END$$

CREATE TRIGGER `content_article_topics_checks_update` BEFORE UPDATE ON `content_article_topics` FOR EACH ROW
BEGIN
IF (((app_json_type(NEW.`brief`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_topics_brief_check'; END IF;
IF (((((JSON_LENGTH(NEW.`local_items`) + JSON_LENGTH(NEW.`claims`))) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_topics_check'; END IF;
IF (((((app_json_type(NEW.`claims`) = 'array')) AND ((((JSON_LENGTH(NEW.`claims`) >= 0)) AND ((JSON_LENGTH(NEW.`claims`) <= 12))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_topics_claims_check'; END IF;
IF (((app_json_type(NEW.`entity_keys`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_topics_entity_keys_check'; END IF;
IF (((((app_json_type(NEW.`local_items`) = 'array')) AND ((((JSON_LENGTH(NEW.`local_items`) >= 0)) AND ((JSON_LENGTH(NEW.`local_items`) <= 12))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_article_topics_local_items_check'; END IF;
END$$

CREATE TRIGGER `content_draft_groundings_checks_insert` BEFORE INSERT ON `content_draft_groundings` FOR EACH ROW
BEGIN
IF ((((((NEW.`source_kind`) = 'evidence_claim')) = ((NEW.`evidence_claim_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_groundings_check'; END IF;
IF ((((((NEW.`source_kind`) = 'property_fact')) = ((NEW.`property_fact_path` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_groundings_check1'; END IF;
IF (((((NEW.`paragraph_position` >= 0)) AND ((NEW.`paragraph_position` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_groundings_paragraph_position_check'; END IF;
IF ((((NEW.`source_kind`) IN ('evidence_claim', 'property_fact')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_groundings_source_kind_check'; END IF;
END$$

CREATE TRIGGER `content_draft_groundings_checks_update` BEFORE UPDATE ON `content_draft_groundings` FOR EACH ROW
BEGIN
IF ((((((NEW.`source_kind`) = 'evidence_claim')) = ((NEW.`evidence_claim_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_groundings_check'; END IF;
IF ((((((NEW.`source_kind`) = 'property_fact')) = ((NEW.`property_fact_path` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_groundings_check1'; END IF;
IF (((((NEW.`paragraph_position` >= 0)) AND ((NEW.`paragraph_position` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_groundings_paragraph_position_check'; END IF;
IF ((((NEW.`source_kind`) IN ('evidence_claim', 'property_fact')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_groundings_source_kind_check'; END IF;
END$$

CREATE TRIGGER `content_draft_link_intents_checks_insert` BEFORE INSERT ON `content_draft_link_intents` FOR EACH ROW
BEGIN
IF ((((((NEW.`target_kind`) IN ('origin_property', 'related_property'))) = ((NEW.`property_snapshot_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_link_intents_check'; END IF;
IF ((((((NEW.`target_kind`) = 'destination_content')) = ((NEW.`inventory_item_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_link_intents_check1'; END IF;
IF (((((NEW.`position` >= 0)) AND ((NEW.`position` <= 15))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_link_intents_position_check'; END IF;
IF ((((NEW.`relation_reason`) IN ('origin_listing', 'same_destination', 'same_property_type', 'destination_relevance')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_link_intents_relation_reason_check'; END IF;
IF ((((NEW.`target_kind`) IN ('origin_property', 'related_property', 'destination_content')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_link_intents_target_kind_check'; END IF;
END$$

CREATE TRIGGER `content_draft_link_intents_checks_update` BEFORE UPDATE ON `content_draft_link_intents` FOR EACH ROW
BEGIN
IF ((((((NEW.`target_kind`) IN ('origin_property', 'related_property'))) = ((NEW.`property_snapshot_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_link_intents_check'; END IF;
IF ((((((NEW.`target_kind`) = 'destination_content')) = ((NEW.`inventory_item_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_link_intents_check1'; END IF;
IF (((((NEW.`position` >= 0)) AND ((NEW.`position` <= 15))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_link_intents_position_check'; END IF;
IF ((((NEW.`relation_reason`) IN ('origin_listing', 'same_destination', 'same_property_type', 'destination_relevance')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_link_intents_relation_reason_check'; END IF;
IF ((((NEW.`target_kind`) IN ('origin_property', 'related_property', 'destination_content')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_link_intents_target_kind_check'; END IF;
END$$

CREATE TRIGGER `content_draft_local_groundings_checks_insert` BEFORE INSERT ON `content_draft_local_groundings` FOR EACH ROW
BEGIN
IF (((((NEW.`paragraph_position` >= 0)) AND ((NEW.`paragraph_position` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_local_groundings_paragraph_position_check'; END IF;
END$$

CREATE TRIGGER `content_draft_local_groundings_checks_update` BEFORE UPDATE ON `content_draft_local_groundings` FOR EACH ROW
BEGIN
IF (((((NEW.`paragraph_position` >= 0)) AND ((NEW.`paragraph_position` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_local_groundings_paragraph_position_check'; END IF;
END$$

CREATE TRIGGER `content_draft_review_events_checks_insert` BEFORE INSERT ON `content_draft_review_events` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('reviewed', 'approved', 'changes_requested', 'regenerate')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_review_events_action_check'; END IF;
IF (((CHAR_LENGTH(NEW.`notes`) <= 2000))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_review_events_notes_check'; END IF;
END$$

CREATE TRIGGER `content_draft_review_events_checks_update` BEFORE UPDATE ON `content_draft_review_events` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('reviewed', 'approved', 'changes_requested', 'regenerate')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_review_events_action_check'; END IF;
IF (((CHAR_LENGTH(NEW.`notes`) <= 2000))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_review_events_notes_check'; END IF;
END$$

CREATE TRIGGER `content_draft_sections_checks_insert` BEFORE INSERT ON `content_draft_sections` FOR EACH ROW
BEGIN
IF (((((CHAR_LENGTH((NEW.`heading`)) >= 2)) AND ((CHAR_LENGTH((NEW.`heading`)) <= 160))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_sections_heading_check'; END IF;
IF (((((app_json_type(NEW.`paragraphs`) = 'array')) AND ((((JSON_LENGTH(NEW.`paragraphs`) >= 1)) AND ((JSON_LENGTH(NEW.`paragraphs`) <= 4))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_sections_paragraphs_check'; END IF;
IF (((((NEW.`position` >= 0)) AND ((NEW.`position` <= 9))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_sections_position_check'; END IF;
END$$

CREATE TRIGGER `content_draft_sections_checks_update` BEFORE UPDATE ON `content_draft_sections` FOR EACH ROW
BEGIN
IF (((((CHAR_LENGTH((NEW.`heading`)) >= 2)) AND ((CHAR_LENGTH((NEW.`heading`)) <= 160))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_sections_heading_check'; END IF;
IF (((((app_json_type(NEW.`paragraphs`) = 'array')) AND ((((JSON_LENGTH(NEW.`paragraphs`) >= 1)) AND ((JSON_LENGTH(NEW.`paragraphs`) <= 4))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_sections_paragraphs_check'; END IF;
IF (((((NEW.`position` >= 0)) AND ((NEW.`position` <= 9))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_draft_sections_position_check'; END IF;
END$$

CREATE TRIGGER `content_drafts_checks_insert` BEFORE INSERT ON `content_drafts` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('create', 'update')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_action_check'; END IF;
IF ((REGEXP_LIKE(NEW.`body_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_body_hash_check'; END IF;
IF (((((CHAR_LENGTH(NEW.`body_markdown`) >= 200)) AND ((CHAR_LENGTH(NEW.`body_markdown`) <= 20000))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_body_markdown_check'; END IF;
IF ((((NEW.`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_content_type_check'; END IF;
IF (((((CHAR_LENGTH((NEW.`excerpt`)) >= 20)) AND ((CHAR_LENGTH((NEW.`excerpt`)) <= 320))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_excerpt_check'; END IF;
IF ((((NEW.`generation_mode`) IN ('full_draft', 'update_patch')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_generation_mode_check'; END IF;
IF (((((NEW.`max_prior_similarity` >= CAST((0) AS DECIMAL(65,20)))) AND ((NEW.`max_prior_similarity` <= CAST((1) AS DECIMAL(65,20))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_max_prior_similarity_check'; END IF;
IF ((REGEXP_LIKE((NEW.`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_model_name_check'; END IF;
IF ((((NEW.`provider`) = 'anthropic'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_provider_check'; END IF;
IF ((((NEW.`publication_status`) = 'not_published'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_publication_status_check'; END IF;
IF ((((NEW.`review_status`) IN ('draft', 'needs_review', 'approved', 'rejected')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_review_status_check'; END IF;
IF (((((CHAR_LENGTH((NEW.`title`)) >= 3)) AND ((CHAR_LENGTH((NEW.`title`)) <= 140))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_title_check'; END IF;
IF (((((NEW.`word_count` >= 50)) AND ((NEW.`word_count` <= 4000))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_word_count_check'; END IF;
END$$

CREATE TRIGGER `content_drafts_checks_update` BEFORE UPDATE ON `content_drafts` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('create', 'update')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_action_check'; END IF;
IF ((REGEXP_LIKE(NEW.`body_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_body_hash_check'; END IF;
IF (((((CHAR_LENGTH(NEW.`body_markdown`) >= 200)) AND ((CHAR_LENGTH(NEW.`body_markdown`) <= 20000))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_body_markdown_check'; END IF;
IF ((((NEW.`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_content_type_check'; END IF;
IF (((((CHAR_LENGTH((NEW.`excerpt`)) >= 20)) AND ((CHAR_LENGTH((NEW.`excerpt`)) <= 320))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_excerpt_check'; END IF;
IF ((((NEW.`generation_mode`) IN ('full_draft', 'update_patch')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_generation_mode_check'; END IF;
IF (((((NEW.`max_prior_similarity` >= CAST((0) AS DECIMAL(65,20)))) AND ((NEW.`max_prior_similarity` <= CAST((1) AS DECIMAL(65,20))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_max_prior_similarity_check'; END IF;
IF ((REGEXP_LIKE((NEW.`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_model_name_check'; END IF;
IF ((((NEW.`provider`) = 'anthropic'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_provider_check'; END IF;
IF ((((NEW.`publication_status`) = 'not_published'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_publication_status_check'; END IF;
IF ((((NEW.`review_status`) IN ('draft', 'needs_review', 'approved', 'rejected')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_review_status_check'; END IF;
IF (((((CHAR_LENGTH((NEW.`title`)) >= 3)) AND ((CHAR_LENGTH((NEW.`title`)) <= 140))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_title_check'; END IF;
IF (((((NEW.`word_count` >= 50)) AND ((NEW.`word_count` <= 4000))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_drafts_word_count_check'; END IF;
END$$

CREATE TRIGGER `content_editorial_revisions_checks_insert` BEFORE INSERT ON `content_editorial_revisions` FOR EACH ROW
BEGIN
IF (((NEW.`reason_code` IN ('editorial_quality', 'locale_quality', 'seo_quality')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_editorial_revisions_reason_code_check'; END IF;
IF (((NEW.`revision_number` >= 1))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_editorial_revisions_revision_number_check'; END IF;
END$$

CREATE TRIGGER `content_editorial_revisions_checks_update` BEFORE UPDATE ON `content_editorial_revisions` FOR EACH ROW
BEGIN
IF (((NEW.`reason_code` IN ('editorial_quality', 'locale_quality', 'seo_quality')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_editorial_revisions_reason_code_check'; END IF;
IF (((NEW.`revision_number` >= 1))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_editorial_revisions_revision_number_check'; END IF;
END$$

CREATE TRIGGER `content_generation_attempts_checks_insert` BEFORE INSERT ON `content_generation_attempts` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_attempts_attempt_number_check'; END IF;
IF (((((NEW.`lease_expires_at` > NEW.`claimed_at`)) AND ((NEW.`lease_expires_at` <= ((NEW.`claimed_at` + INTERVAL 600 SECOND))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((NEW.`completed_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_attempts_check1'; END IF;
IF (((((NEW.`executing_at` IS NULL)) = ((NEW.`input_token` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_attempts_check2'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired', 'deferred', 'discarded')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `content_generation_attempts_checks_update` BEFORE UPDATE ON `content_generation_attempts` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_attempts_attempt_number_check'; END IF;
IF (((((NEW.`lease_expires_at` > NEW.`claimed_at`)) AND ((NEW.`lease_expires_at` <= ((NEW.`claimed_at` + INTERVAL 600 SECOND))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((NEW.`completed_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_attempts_check1'; END IF;
IF (((((NEW.`executing_at` IS NULL)) = ((NEW.`input_token` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_attempts_check2'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired', 'deferred', 'discarded')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `content_generation_evaluations_checks_insert` BEFORE INSERT ON `content_generation_evaluations` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_attempt_count_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = (((((NEW.`ownership_token` IS NOT NULL)) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_check'; END IF;
IF ((((((NEW.`status`) = 'retry_wait')) = ((NEW.`retry_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_check1'; END IF;
IF ((((((NEW.`status`) IN ('completed', 'stale', 'exhausted'))) = ((NEW.`completed_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_check2'; END IF;
IF ((((((NEW.`status`) = 'exhausted')) = ((NEW.`failure_count` = 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_check3'; END IF;
IF ((((((NEW.`status`) = 'running')) OR ((NEW.`executing_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_check4'; END IF;
IF (((((NEW.`failure_count` >= 0)) AND ((NEW.`failure_count` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_failure_count_check'; END IF;
IF ((((NEW.`reason_code`) IN ('draft_created', 'feature_disabled', 'policy_unavailable', 'policy_changed', 'source_changed', 'seo_plan_changed', 'lease_expired', 'dispatch_failed', 'generator_unavailable', 'generator_configuration', 'generator_rate_limited', 'generator_timeout', 'generator_invalid_response', 'generator_upstream_unavailable', 'generator_response_too_large', 'duplicate_draft', 'thin_content', 'grounding_failed', 'worker_failed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_reason_code_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'stale', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_status_check'; END IF;
END$$

CREATE TRIGGER `content_generation_evaluations_checks_update` BEFORE UPDATE ON `content_generation_evaluations` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_attempt_count_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = (((((NEW.`ownership_token` IS NOT NULL)) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_check'; END IF;
IF ((((((NEW.`status`) = 'retry_wait')) = ((NEW.`retry_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_check1'; END IF;
IF ((((((NEW.`status`) IN ('completed', 'stale', 'exhausted'))) = ((NEW.`completed_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_check2'; END IF;
IF ((((((NEW.`status`) = 'exhausted')) = ((NEW.`failure_count` = 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_check3'; END IF;
IF ((((((NEW.`status`) = 'running')) OR ((NEW.`executing_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_check4'; END IF;
IF (((((NEW.`failure_count` >= 0)) AND ((NEW.`failure_count` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_failure_count_check'; END IF;
IF ((((NEW.`reason_code`) IN ('draft_created', 'feature_disabled', 'policy_unavailable', 'policy_changed', 'source_changed', 'seo_plan_changed', 'lease_expired', 'dispatch_failed', 'generator_unavailable', 'generator_configuration', 'generator_rate_limited', 'generator_timeout', 'generator_invalid_response', 'generator_upstream_unavailable', 'generator_response_too_large', 'duplicate_draft', 'thin_content', 'grounding_failed', 'worker_failed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_reason_code_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'stale', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_evaluations_status_check'; END IF;
END$$

CREATE TRIGGER `content_generation_inputs_checks_insert` BEFORE INSERT ON `content_generation_inputs` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE(NEW.`input_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_inputs_input_hash_check'; END IF;
IF (((((app_json_type(NEW.`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`payload`))) <= 262144))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_inputs_payload_check'; END IF;
END$$

CREATE TRIGGER `content_generation_inputs_checks_update` BEFORE UPDATE ON `content_generation_inputs` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE(NEW.`input_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_inputs_input_hash_check'; END IF;
IF (((((app_json_type(NEW.`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`payload`))) <= 262144))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_inputs_payload_check'; END IF;
END$$

CREATE TRIGGER `content_generation_policies_checks_insert` BEFORE INSERT ON `content_generation_policies` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE((NEW.`create_locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policies_create_locale_check'; END IF;
IF ((REGEXP_LIKE(NEW.`fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policies_fingerprint_check'; END IF;
IF ((REGEXP_LIKE((NEW.`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policies_model_name_check'; END IF;
IF (((((app_json_type(NEW.`policy`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`policy`))) <= 65536))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policies_policy_check'; END IF;
IF ((((NEW.`provider`) = 'anthropic'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policies_provider_check'; END IF;
END$$

CREATE TRIGGER `content_generation_policies_checks_update` BEFORE UPDATE ON `content_generation_policies` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE((NEW.`create_locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policies_create_locale_check'; END IF;
IF ((REGEXP_LIKE(NEW.`fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policies_fingerprint_check'; END IF;
IF ((REGEXP_LIKE((NEW.`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policies_model_name_check'; END IF;
IF (((((app_json_type(NEW.`policy`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`policy`))) <= 65536))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policies_policy_check'; END IF;
IF ((((NEW.`provider`) = 'anthropic'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policies_provider_check'; END IF;
END$$

CREATE TRIGGER `content_generation_policy_state_checks_insert` BEFORE INSERT ON `content_generation_policy_state` FOR EACH ROW
BEGIN
IF (NEW.`singleton`) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policy_state_singleton_check'; END IF;
IF (NEW.`singleton` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policy_state_singleton_boolean'; END IF;
END$$

CREATE TRIGGER `content_generation_policy_state_checks_update` BEFORE UPDATE ON `content_generation_policy_state` FOR EACH ROW
BEGIN
IF (NEW.`singleton`) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policy_state_singleton_check'; END IF;
IF (NEW.`singleton` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_policy_state_singleton_boolean'; END IF;
END$$

CREATE TRIGGER `content_generation_requests_checks_insert` BEFORE INSERT ON `content_generation_requests` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('create', 'update')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_action_check'; END IF;
IF ((((((NEW.`request_kind`) IN ('property', 'property_topic'))) = ((NEW.`property_snapshot_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check'; END IF;
IF ((((((NEW.`request_kind`) = 'property')) = ((((NEW.`property_source_system` IS NOT NULL)) AND ((NEW.`property_source_id` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check1'; END IF;
IF ((((((NEW.`request_kind`) = 'opportunity')) = ((NEW.`opportunity_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check2'; END IF;
IF ((((((NEW.`request_kind`) <> 'property')) OR (((((((NEW.`content_type`) = 'article')) AND (((NEW.`action`) = 'create'))) AND ((NEW.`target_content_id` IS NULL))) AND (((NEW.`generation_mode`) = 'full_draft'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check3'; END IF;
IF ((((((NEW.`action`) = 'update')) = ((NEW.`target_content_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check4'; END IF;
IF ((((((NEW.`action`) = 'update')) = (((NEW.`generation_mode`) = 'update_patch'))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check5'; END IF;
IF ((((NEW.`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_content_type_check'; END IF;
IF ((((NEW.`generation_mode`) IN ('full_draft', 'update_patch')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_generation_mode_check'; END IF;
IF ((REGEXP_LIKE((NEW.`locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_locale_check'; END IF;
IF ((((NEW.`request_kind`) IN ('property', 'opportunity', 'property_topic')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_request_kind_check'; END IF;
IF ((((((NEW.`request_kind`) <> 'property_topic')) OR (((((((((((NEW.`property_source_system` IS NULL)) AND ((NEW.`property_source_id` IS NULL))) AND ((NEW.`opportunity_id` IS NULL))) AND ((NEW.`editorial_revision_id` IS NULL))) AND ((NEW.`property_review_event_id` IS NULL))) AND (((NEW.`content_type`) = 'article'))) AND (((NEW.`action`) = 'create'))) AND ((NEW.`target_content_id` IS NULL))) AND (((NEW.`generation_mode`) = 'full_draft'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_topic_request_shape'; END IF;
END$$

CREATE TRIGGER `content_generation_requests_checks_update` BEFORE UPDATE ON `content_generation_requests` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('create', 'update')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_action_check'; END IF;
IF ((((((NEW.`request_kind`) IN ('property', 'property_topic'))) = ((NEW.`property_snapshot_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check'; END IF;
IF ((((((NEW.`request_kind`) = 'property')) = ((((NEW.`property_source_system` IS NOT NULL)) AND ((NEW.`property_source_id` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check1'; END IF;
IF ((((((NEW.`request_kind`) = 'opportunity')) = ((NEW.`opportunity_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check2'; END IF;
IF ((((((NEW.`request_kind`) <> 'property')) OR (((((((NEW.`content_type`) = 'article')) AND (((NEW.`action`) = 'create'))) AND ((NEW.`target_content_id` IS NULL))) AND (((NEW.`generation_mode`) = 'full_draft'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check3'; END IF;
IF ((((((NEW.`action`) = 'update')) = ((NEW.`target_content_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check4'; END IF;
IF ((((((NEW.`action`) = 'update')) = (((NEW.`generation_mode`) = 'update_patch'))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_check5'; END IF;
IF ((((NEW.`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_content_type_check'; END IF;
IF ((((NEW.`generation_mode`) IN ('full_draft', 'update_patch')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_generation_mode_check'; END IF;
IF ((REGEXP_LIKE((NEW.`locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_locale_check'; END IF;
IF ((((NEW.`request_kind`) IN ('property', 'opportunity', 'property_topic')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_generation_requests_request_kind_check'; END IF;
IF ((((((NEW.`request_kind`) <> 'property_topic')) OR (((((((((((NEW.`property_source_system` IS NULL)) AND ((NEW.`property_source_id` IS NULL))) AND ((NEW.`opportunity_id` IS NULL))) AND ((NEW.`editorial_revision_id` IS NULL))) AND ((NEW.`property_review_event_id` IS NULL))) AND (((NEW.`content_type`) = 'article'))) AND (((NEW.`action`) = 'create'))) AND ((NEW.`target_content_id` IS NULL))) AND (((NEW.`generation_mode`) = 'full_draft'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_topic_request_shape'; END IF;
END$$

CREATE TRIGGER `content_inventory_items_checks_insert` BEFORE INSERT ON `content_inventory_items` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE((NEW.`canonical_url`), '^https?://[^[:space:]]+$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_items_canonical_url_check'; END IF;
IF ((((NEW.`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_items_content_type_check'; END IF;
IF (((CHAR_LENGTH((NEW.`external_content_id`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_items_external_content_id_check'; END IF;
IF ((REGEXP_LIKE((NEW.`locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_items_locale_check'; END IF;
IF ((((NEW.`publication_status`) IN ('published', 'draft', 'scheduled', 'archived', 'deleted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_items_publication_status_check'; END IF;
END$$

CREATE TRIGGER `content_inventory_items_checks_update` BEFORE UPDATE ON `content_inventory_items` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE((NEW.`canonical_url`), '^https?://[^[:space:]]+$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_items_canonical_url_check'; END IF;
IF ((((NEW.`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_items_content_type_check'; END IF;
IF (((CHAR_LENGTH((NEW.`external_content_id`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_items_external_content_id_check'; END IF;
IF ((REGEXP_LIKE((NEW.`locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_items_locale_check'; END IF;
IF ((((NEW.`publication_status`) IN ('published', 'draft', 'scheduled', 'archived', 'deleted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_items_publication_status_check'; END IF;
END$$

CREATE TRIGGER `content_inventory_scopes_checks_insert` BEFORE INSERT ON `content_inventory_scopes` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE((NEW.`source_system`), '^[a-z0-9][a-z0-9_.-]{0,79}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_scopes_source_system_check'; END IF;
IF (((NEW.`locale` IS NULL))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint inventory_scope_all_locales'; END IF;
END$$

CREATE TRIGGER `content_inventory_scopes_checks_update` BEFORE UPDATE ON `content_inventory_scopes` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE((NEW.`source_system`), '^[a-z0-9][a-z0-9_.-]{0,79}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_scopes_source_system_check'; END IF;
IF (((NEW.`locale` IS NULL))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint inventory_scope_all_locales'; END IF;
END$$

CREATE TRIGGER `content_inventory_snapshots_checks_insert` BEFORE INSERT ON `content_inventory_snapshots` FOR EACH ROW
BEGIN
IF (((((NEW.`valid_until` > NEW.`synchronized_at`)) AND ((NEW.`valid_until` <= ((NEW.`synchronized_at` + INTERVAL 86400 SECOND))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_snapshots_check'; END IF;
IF ((((((NEW.`status`) = 'complete')) = ((((NEW.`item_count` IS NOT NULL)) AND ((NEW.`fingerprint` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_snapshots_check1'; END IF;
IF (((NEW.`item_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_snapshots_item_count_check'; END IF;
IF (((CHAR_LENGTH((NEW.`source_version`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_snapshots_source_version_check'; END IF;
IF ((((NEW.`status`) IN ('building', 'complete')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_snapshots_status_check'; END IF;
END$$

CREATE TRIGGER `content_inventory_snapshots_checks_update` BEFORE UPDATE ON `content_inventory_snapshots` FOR EACH ROW
BEGIN
IF (((((NEW.`valid_until` > NEW.`synchronized_at`)) AND ((NEW.`valid_until` <= ((NEW.`synchronized_at` + INTERVAL 86400 SECOND))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_snapshots_check'; END IF;
IF ((((((NEW.`status`) = 'complete')) = ((((NEW.`item_count` IS NOT NULL)) AND ((NEW.`fingerprint` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_snapshots_check1'; END IF;
IF (((NEW.`item_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_snapshots_item_count_check'; END IF;
IF (((CHAR_LENGTH((NEW.`source_version`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_snapshots_source_version_check'; END IF;
IF ((((NEW.`status`) IN ('building', 'complete')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_inventory_snapshots_status_check'; END IF;
END$$

CREATE TRIGGER `content_local_guide_upgrade_results_checks_insert` BEFORE INSERT ON `content_local_guide_upgrade_results` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) = 'requested')) = ((NEW.`request_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_local_guide_upgrade_results_check'; END IF;
IF ((((NEW.`status`) IN ('requested', 'superseded', 'already_enriched')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_local_guide_upgrade_results_status_check'; END IF;
END$$

CREATE TRIGGER `content_local_guide_upgrade_results_checks_update` BEFORE UPDATE ON `content_local_guide_upgrade_results` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) = 'requested')) = ((NEW.`request_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_local_guide_upgrade_results_check'; END IF;
IF ((((NEW.`status`) IN ('requested', 'superseded', 'already_enriched')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_local_guide_upgrade_results_status_check'; END IF;
END$$

CREATE TRIGGER `content_local_guide_upgrades_checks_insert` BEFORE INSERT ON `content_local_guide_upgrades` FOR EACH ROW
BEGIN
IF (((NEW.`fallback_after` = ((NEW.`requested_at` + INTERVAL 2700 SECOND))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_local_guide_upgrades_check'; END IF;
IF (((((CHAR_LENGTH(app_trim(NEW.`requested_by`, ' ', 'BOTH')) >= 1)) AND ((CHAR_LENGTH(app_trim(NEW.`requested_by`, ' ', 'BOTH')) <= 100))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_local_guide_upgrades_requested_by_check'; END IF;
END$$

CREATE TRIGGER `content_local_guide_upgrades_checks_update` BEFORE UPDATE ON `content_local_guide_upgrades` FOR EACH ROW
BEGIN
IF (((NEW.`fallback_after` = ((NEW.`requested_at` + INTERVAL 2700 SECOND))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_local_guide_upgrades_check'; END IF;
IF (((((CHAR_LENGTH(app_trim(NEW.`requested_by`, ' ', 'BOTH')) >= 1)) AND ((CHAR_LENGTH(app_trim(NEW.`requested_by`, ' ', 'BOTH')) <= 100))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_local_guide_upgrades_requested_by_check'; END IF;
END$$

CREATE TRIGGER `content_local_research_demands_checks_insert` BEFORE INSERT ON `content_local_research_demands` FOR EACH ROW
BEGIN
IF (((NEW.`fallback_after` = ((NEW.`requested_at` + INTERVAL 2700 SECOND))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_local_research_demands_check'; END IF;
END$$

CREATE TRIGGER `content_local_research_demands_checks_update` BEFORE UPDATE ON `content_local_research_demands` FOR EACH ROW
BEGIN
IF (((NEW.`fallback_after` = ((NEW.`requested_at` + INTERVAL 2700 SECOND))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_local_research_demands_check'; END IF;
END$$

CREATE TRIGGER `content_opportunities_checks_insert` BEFORE INSERT ON `content_opportunities` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('create', 'update')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_action_check'; END IF;
IF ((((((NEW.`action`) = 'update')) = ((NEW.`target_existing_content_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_check'; END IF;
IF ((((NEW.`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_content_type_check'; END IF;
IF (((((app_json_type(NEW.`evidence_claim_ids`) = 'array')) AND ((((JSON_LENGTH(NEW.`evidence_claim_ids`) >= 1)) AND ((JSON_LENGTH(NEW.`evidence_claim_ids`) <= 100))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_evidence_claim_ids_check'; END IF;
IF ((((NEW.`priority`) IN ('low', 'medium', 'high', 'urgent')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_priority_check'; END IF;
IF ((((NEW.`reason_code`) IN ('baseline_initial_surface_missing', 'baseline_existing_maintenance', 'meaningful_existing_surface_update', 'meaningful_new_surface', 'nonmeaningful_existing_maintenance')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_reason_code_check'; END IF;
IF ((REGEXP_LIKE(NEW.`subject_fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_subject_fingerprint_check'; END IF;
END$$

CREATE TRIGGER `content_opportunities_checks_update` BEFORE UPDATE ON `content_opportunities` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('create', 'update')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_action_check'; END IF;
IF ((((((NEW.`action`) = 'update')) = ((NEW.`target_existing_content_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_check'; END IF;
IF ((((NEW.`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_content_type_check'; END IF;
IF (((((app_json_type(NEW.`evidence_claim_ids`) = 'array')) AND ((((JSON_LENGTH(NEW.`evidence_claim_ids`) >= 1)) AND ((JSON_LENGTH(NEW.`evidence_claim_ids`) <= 100))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_evidence_claim_ids_check'; END IF;
IF ((((NEW.`priority`) IN ('low', 'medium', 'high', 'urgent')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_priority_check'; END IF;
IF ((((NEW.`reason_code`) IN ('baseline_initial_surface_missing', 'baseline_existing_maintenance', 'meaningful_existing_surface_update', 'meaningful_new_surface', 'nonmeaningful_existing_maintenance')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_reason_code_check'; END IF;
IF ((REGEXP_LIKE(NEW.`subject_fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunities_subject_fingerprint_check'; END IF;
END$$

CREATE TRIGGER `content_opportunity_attempts_checks_insert` BEFORE INSERT ON `content_opportunity_attempts` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_attempt_number_check'; END IF;
IF (((((NEW.`lease_expires_at` > NEW.`claimed_at`)) AND ((NEW.`lease_expires_at` <= ((NEW.`claimed_at` + INTERVAL 300 SECOND))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((NEW.`completed_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check1'; END IF;
IF ((((((NEW.`status`) IN ('running', 'completed'))) = ((NEW.`reason_code` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check2'; END IF;
IF (((((NEW.`executing_at` IS NULL)) = ((NEW.`input_token` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check3'; END IF;
IF (((((NEW.`executing_at` IS NULL)) OR ((((NEW.`executing_at` >= NEW.`claimed_at`)) AND ((NEW.`executing_at` < NEW.`lease_expires_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check4'; END IF;
IF (((((NEW.`completed_at` IS NULL)) OR ((NEW.`completed_at` >= COALESCE(NEW.`executing_at`, NEW.`claimed_at`)))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check5'; END IF;
IF ((((NEW.`reason_code`) IN ('inventory_unavailable', 'inventory_changed', 'destination_unavailable', 'lease_expired', 'worker_failed', 'dispatch_failed', 'classifier_unavailable', 'classifier_configuration', 'classifier_rate_limited', 'classifier_timeout', 'classifier_invalid_response', 'classifier_upstream_unavailable', 'classifier_response_too_large')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_reason_code_check'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired', 'deferred', 'discarded')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `content_opportunity_attempts_checks_update` BEFORE UPDATE ON `content_opportunity_attempts` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_attempt_number_check'; END IF;
IF (((((NEW.`lease_expires_at` > NEW.`claimed_at`)) AND ((NEW.`lease_expires_at` <= ((NEW.`claimed_at` + INTERVAL 300 SECOND))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((NEW.`completed_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check1'; END IF;
IF ((((((NEW.`status`) IN ('running', 'completed'))) = ((NEW.`reason_code` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check2'; END IF;
IF (((((NEW.`executing_at` IS NULL)) = ((NEW.`input_token` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check3'; END IF;
IF (((((NEW.`executing_at` IS NULL)) OR ((((NEW.`executing_at` >= NEW.`claimed_at`)) AND ((NEW.`executing_at` < NEW.`lease_expires_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check4'; END IF;
IF (((((NEW.`completed_at` IS NULL)) OR ((NEW.`completed_at` >= COALESCE(NEW.`executing_at`, NEW.`claimed_at`)))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_check5'; END IF;
IF ((((NEW.`reason_code`) IN ('inventory_unavailable', 'inventory_changed', 'destination_unavailable', 'lease_expired', 'worker_failed', 'dispatch_failed', 'classifier_unavailable', 'classifier_configuration', 'classifier_rate_limited', 'classifier_timeout', 'classifier_invalid_response', 'classifier_upstream_unavailable', 'classifier_response_too_large')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_reason_code_check'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired', 'deferred', 'discarded')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `content_opportunity_evaluations_checks_insert` BEFORE INSERT ON `content_opportunity_evaluations` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_attempt_count_check'; END IF;
IF (((((((((((NEW.`status`) = 'running')) AND ((NEW.`ownership_token` IS NOT NULL))) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` > NEW.`claimed_at`)))) OR ((((((((NEW.`status`) <> 'running')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check'; END IF;
IF ((((((NEW.`status`) IN ('retry_wait', 'inventory_wait'))) = ((NEW.`retry_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check1'; END IF;
IF ((((((NEW.`status`) IN ('completed', 'exhausted'))) = ((NEW.`completed_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check2'; END IF;
IF ((((((NEW.`status`) = 'exhausted')) = ((NEW.`failure_count` = 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check3'; END IF;
IF (((((((((((((NEW.`status`) = 'completed')) AND ((NEW.`outcome` IS NOT NULL))) AND ((NEW.`opportunity_count` IS NOT NULL))) AND (((NEW.`policy_version`) = 'content-opportunity-v1'))) AND ((NEW.`reason_code` IS NOT NULL))) AND ((NEW.`policy_version` IS NOT NULL))) AND ((((((NEW.`provider` IS NULL)) AND ((NEW.`model_name` IS NULL)))) OR ((((((NEW.`provider` IS NOT NULL)) AND ((NEW.`model_name` IS NOT NULL))) AND (((NEW.`provider`) = 'anthropic'))) AND (REGEXP_LIKE((NEW.`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c')))))))) OR (((((((((NEW.`status`) <> 'completed')) AND ((NEW.`outcome` IS NULL))) AND ((NEW.`opportunity_count` IS NULL))) AND ((NEW.`policy_version` IS NULL))) AND ((NEW.`provider` IS NULL))) AND ((NEW.`model_name` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check4'; END IF;
IF ((((((NEW.`status`) <> 'completed')) OR (((((NEW.`outcome`) = 'no_content_action')) = ((NEW.`opportunity_count` = 0))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check5'; END IF;
IF (((((NEW.`executing_at` IS NULL)) OR ((((NEW.`executing_at` >= NEW.`claimed_at`)) AND ((NEW.`executing_at` < NEW.`lease_expires_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check6'; END IF;
IF (((((NEW.`failure_count` >= 0)) AND ((NEW.`failure_count` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_failure_count_check'; END IF;
IF (((((NEW.`opportunity_count` >= 0)) AND ((NEW.`opportunity_count` <= 4))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_opportunity_count_check'; END IF;
IF ((((NEW.`outcome`) IN ('no_content_action', 'opportunities')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_outcome_check'; END IF;
IF ((((NEW.`reason_code`) IN ('baseline_zero_evidence', 'repeat_only', 'insufficient_content_value', 'duplicate_pending_opportunity', 'opportunities_identified', 'inventory_unavailable', 'inventory_changed', 'destination_unavailable', 'lease_expired', 'worker_failed', 'dispatch_failed', 'classifier_unavailable', 'classifier_configuration', 'classifier_rate_limited', 'classifier_timeout', 'classifier_invalid_response', 'classifier_upstream_unavailable', 'classifier_response_too_large')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_reason_code_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'inventory_wait', 'completed', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_status_check'; END IF;
END$$

CREATE TRIGGER `content_opportunity_evaluations_checks_update` BEFORE UPDATE ON `content_opportunity_evaluations` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_attempt_count_check'; END IF;
IF (((((((((((NEW.`status`) = 'running')) AND ((NEW.`ownership_token` IS NOT NULL))) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` > NEW.`claimed_at`)))) OR ((((((((NEW.`status`) <> 'running')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check'; END IF;
IF ((((((NEW.`status`) IN ('retry_wait', 'inventory_wait'))) = ((NEW.`retry_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check1'; END IF;
IF ((((((NEW.`status`) IN ('completed', 'exhausted'))) = ((NEW.`completed_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check2'; END IF;
IF ((((((NEW.`status`) = 'exhausted')) = ((NEW.`failure_count` = 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check3'; END IF;
IF (((((((((((((NEW.`status`) = 'completed')) AND ((NEW.`outcome` IS NOT NULL))) AND ((NEW.`opportunity_count` IS NOT NULL))) AND (((NEW.`policy_version`) = 'content-opportunity-v1'))) AND ((NEW.`reason_code` IS NOT NULL))) AND ((NEW.`policy_version` IS NOT NULL))) AND ((((((NEW.`provider` IS NULL)) AND ((NEW.`model_name` IS NULL)))) OR ((((((NEW.`provider` IS NOT NULL)) AND ((NEW.`model_name` IS NOT NULL))) AND (((NEW.`provider`) = 'anthropic'))) AND (REGEXP_LIKE((NEW.`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c')))))))) OR (((((((((NEW.`status`) <> 'completed')) AND ((NEW.`outcome` IS NULL))) AND ((NEW.`opportunity_count` IS NULL))) AND ((NEW.`policy_version` IS NULL))) AND ((NEW.`provider` IS NULL))) AND ((NEW.`model_name` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check4'; END IF;
IF ((((((NEW.`status`) <> 'completed')) OR (((((NEW.`outcome`) = 'no_content_action')) = ((NEW.`opportunity_count` = 0))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check5'; END IF;
IF (((((NEW.`executing_at` IS NULL)) OR ((((NEW.`executing_at` >= NEW.`claimed_at`)) AND ((NEW.`executing_at` < NEW.`lease_expires_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_check6'; END IF;
IF (((((NEW.`failure_count` >= 0)) AND ((NEW.`failure_count` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_failure_count_check'; END IF;
IF (((((NEW.`opportunity_count` >= 0)) AND ((NEW.`opportunity_count` <= 4))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_opportunity_count_check'; END IF;
IF ((((NEW.`outcome`) IN ('no_content_action', 'opportunities')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_outcome_check'; END IF;
IF ((((NEW.`reason_code`) IN ('baseline_zero_evidence', 'repeat_only', 'insufficient_content_value', 'duplicate_pending_opportunity', 'opportunities_identified', 'inventory_unavailable', 'inventory_changed', 'destination_unavailable', 'lease_expired', 'worker_failed', 'dispatch_failed', 'classifier_unavailable', 'classifier_configuration', 'classifier_rate_limited', 'classifier_timeout', 'classifier_invalid_response', 'classifier_upstream_unavailable', 'classifier_response_too_large')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_reason_code_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'inventory_wait', 'completed', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_evaluations_status_check'; END IF;
END$$

CREATE TRIGGER `content_opportunity_inputs_checks_insert` BEFORE INSERT ON `content_opportunity_inputs` FOR EACH ROW
BEGIN
IF ((((NEW.`input_hash`) = SHA2(app_json_text((NEW.`payload`)), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_inputs_check'; END IF;
IF (((((app_json_type(NEW.`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`payload`))) <= 262144))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_inputs_payload_check'; END IF;
END$$

CREATE TRIGGER `content_opportunity_inputs_checks_update` BEFORE UPDATE ON `content_opportunity_inputs` FOR EACH ROW
BEGIN
IF ((((NEW.`input_hash`) = SHA2(app_json_text((NEW.`payload`)), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_inputs_check'; END IF;
IF (((((app_json_type(NEW.`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`payload`))) <= 262144))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_opportunity_inputs_payload_check'; END IF;
END$$

CREATE TRIGGER `content_property_draft_contexts_checks_insert` BEFORE INSERT ON `content_property_draft_contexts` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE(NEW.`facts_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_property_draft_contexts_facts_hash_check'; END IF;
IF (((app_json_type(NEW.`seo`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_property_draft_contexts_seo_check'; END IF;
END$$

CREATE TRIGGER `content_property_draft_contexts_checks_update` BEFORE UPDATE ON `content_property_draft_contexts` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE(NEW.`facts_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_property_draft_contexts_facts_hash_check'; END IF;
IF (((app_json_type(NEW.`seo`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_property_draft_contexts_seo_check'; END IF;
END$$

CREATE TRIGGER `content_property_freshness_events_checks_insert` BEFORE INSERT ON `content_property_freshness_events` FOR EACH ROW
BEGIN
IF ((((NEW.`freshness_status`) IN ('up_to_date', 'updating', 'awaiting_content', 'overdue', 'needs_attention')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_property_freshness_events_freshness_status_check'; END IF;
END$$

CREATE TRIGGER `content_property_freshness_events_checks_update` BEFORE UPDATE ON `content_property_freshness_events` FOR EACH ROW
BEGIN
IF ((((NEW.`freshness_status`) IN ('up_to_date', 'updating', 'awaiting_content', 'overdue', 'needs_attention')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_property_freshness_events_freshness_status_check'; END IF;
END$$

CREATE TRIGGER `content_retrospective_articles_checks_insert` BEFORE INSERT ON `content_retrospective_articles` FOR EACH ROW
BEGIN
IF (((((NEW.`attempt` >= 1)) AND ((NEW.`attempt` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_attempt_check'; END IF;
IF (((NEW.`edition_date` < app_date(((app_local_time(NEW.`created_at`, NEW.`timezone`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_check'; END IF;
IF (((app_date(((app_local_time(NEW.`evidence_as_of`, NEW.`timezone`)))) = NEW.`edition_date`))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_check1'; END IF;
IF ((((((NEW.`status`) = 'ready')) = ((((((NEW.`title` IS NOT NULL)) AND ((NEW.`sections` IS NOT NULL))) AND ((NEW.`word_count` IS NOT NULL))) AND ((NEW.`semantic_decisions` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_check2'; END IF;
IF (((app_json_type(NEW.`entity_keys`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_entity_keys_check'; END IF;
IF (((((app_json_type(NEW.`evidence`) = 'array')) AND ((((JSON_LENGTH(NEW.`evidence`) >= 1)) AND ((JSON_LENGTH(NEW.`evidence`) <= 12))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_evidence_check'; END IF;
IF (((((NEW.`sections` IS NULL)) OR ((app_json_type(NEW.`sections`) = 'array'))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_sections_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'ready', 'failed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_status_check'; END IF;
IF ((REGEXP_LIKE(NEW.`topic_key`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_topic_key_check'; END IF;
END$$

CREATE TRIGGER `content_retrospective_articles_checks_update` BEFORE UPDATE ON `content_retrospective_articles` FOR EACH ROW
BEGIN
IF (((((NEW.`attempt` >= 1)) AND ((NEW.`attempt` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_attempt_check'; END IF;
IF (((NEW.`edition_date` < app_date(((app_local_time(NEW.`created_at`, NEW.`timezone`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_check'; END IF;
IF (((app_date(((app_local_time(NEW.`evidence_as_of`, NEW.`timezone`)))) = NEW.`edition_date`))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_check1'; END IF;
IF ((((((NEW.`status`) = 'ready')) = ((((((NEW.`title` IS NOT NULL)) AND ((NEW.`sections` IS NOT NULL))) AND ((NEW.`word_count` IS NOT NULL))) AND ((NEW.`semantic_decisions` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_check2'; END IF;
IF (((app_json_type(NEW.`entity_keys`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_entity_keys_check'; END IF;
IF (((((app_json_type(NEW.`evidence`) = 'array')) AND ((((JSON_LENGTH(NEW.`evidence`) >= 1)) AND ((JSON_LENGTH(NEW.`evidence`) <= 12))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_evidence_check'; END IF;
IF (((((NEW.`sections` IS NULL)) OR ((app_json_type(NEW.`sections`) = 'array'))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_sections_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'ready', 'failed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_status_check'; END IF;
IF ((REGEXP_LIKE(NEW.`topic_key`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_retrospective_articles_topic_key_check'; END IF;
END$$

CREATE TRIGGER `content_semantic_candidates_checks_insert` BEFORE INSERT ON `content_semantic_candidates` FOR EACH ROW
BEGIN
IF (((((NEW.`check_number` > 0)) AND (((((NEW.`purpose`) = 'historical')) OR ((NEW.`check_number` = 1))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_candidates_check'; END IF;
IF ((((((NEW.`purpose`) = 'historical')) = ((NEW.`historical_draft_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_candidates_check1'; END IF;
IF ((((NEW.`purpose`) IN ('generation', 'historical')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_candidates_purpose_check'; END IF;
IF (((((app_json_type(NEW.`response`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`response`))) <= 131072))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_candidates_response_check'; END IF;
IF ((((((app_json_type(NEW.`scoped_units`) = 'array')) AND ((((JSON_LENGTH(NEW.`scoped_units`) >= 1)) AND ((JSON_LENGTH(NEW.`scoped_units`) <= 52))))) AND ((OCTET_LENGTH(app_json_text((NEW.`scoped_units`))) <= 1048576))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_candidates_scoped_units_check'; END IF;
END$$

CREATE TRIGGER `content_semantic_candidates_checks_update` BEFORE UPDATE ON `content_semantic_candidates` FOR EACH ROW
BEGIN
IF (((((NEW.`check_number` > 0)) AND (((((NEW.`purpose`) = 'historical')) OR ((NEW.`check_number` = 1))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_candidates_check'; END IF;
IF ((((((NEW.`purpose`) = 'historical')) = ((NEW.`historical_draft_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_candidates_check1'; END IF;
IF ((((NEW.`purpose`) IN ('generation', 'historical')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_candidates_purpose_check'; END IF;
IF (((((app_json_type(NEW.`response`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`response`))) <= 131072))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_candidates_response_check'; END IF;
IF ((((((app_json_type(NEW.`scoped_units`) = 'array')) AND ((((JSON_LENGTH(NEW.`scoped_units`) >= 1)) AND ((JSON_LENGTH(NEW.`scoped_units`) <= 52))))) AND ((OCTET_LENGTH(app_json_text((NEW.`scoped_units`))) <= 1048576))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_candidates_scoped_units_check'; END IF;
END$$

CREATE TRIGGER `content_semantic_decisions_checks_insert` BEFORE INSERT ON `content_semantic_decisions` FOR EACH ROW
BEGIN
IF (((((NEW.`category` IS NULL)) OR (((NEW.`category`) IN ('opaque_enum', 'unsupported_suitability', 'unsupported_booking', 'unsupported_price', 'unsupported_location', 'unsupported_description', 'contradiction', 'insufficient_evidence', 'semantic_unavailable', 'semantic_malformed')))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_decisions_category_check'; END IF;
IF ((((((NEW.`verdict`) = 'passed')) = ((NEW.`category` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_decisions_check'; END IF;
IF (((((app_json_type(NEW.`unit_decisions`) = 'array')) AND ((OCTET_LENGTH(app_json_text((NEW.`unit_decisions`))) <= 131072))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_decisions_unit_decisions_check'; END IF;
IF ((((NEW.`verdict`) IN ('passed', 'rejected', 'unavailable')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_decisions_verdict_check'; END IF;
END$$

CREATE TRIGGER `content_semantic_decisions_checks_update` BEFORE UPDATE ON `content_semantic_decisions` FOR EACH ROW
BEGIN
IF (((((NEW.`category` IS NULL)) OR (((NEW.`category`) IN ('opaque_enum', 'unsupported_suitability', 'unsupported_booking', 'unsupported_price', 'unsupported_location', 'unsupported_description', 'contradiction', 'insufficient_evidence', 'semantic_unavailable', 'semantic_malformed')))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_decisions_category_check'; END IF;
IF ((((((NEW.`verdict`) = 'passed')) = ((NEW.`category` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_decisions_check'; END IF;
IF (((((app_json_type(NEW.`unit_decisions`) = 'array')) AND ((OCTET_LENGTH(app_json_text((NEW.`unit_decisions`))) <= 131072))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_decisions_unit_decisions_check'; END IF;
IF ((((NEW.`verdict`) IN ('passed', 'rejected', 'unavailable')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_semantic_decisions_verdict_check'; END IF;
END$$

CREATE TRIGGER `content_studio_access_grants_checks_insert` BEFORE INSERT ON `content_studio_access_grants` FOR EACH ROW
BEGIN
IF (((((NEW.`expires_at` > NEW.`created_at`)) AND ((NEW.`expires_at` <= ((NEW.`created_at` + INTERVAL 7 DAY))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_access_grants_check'; END IF;
IF (((((CHAR_LENGTH(app_trim(NEW.`reviewer`, ' ', 'BOTH')) >= 1)) AND ((CHAR_LENGTH(app_trim(NEW.`reviewer`, ' ', 'BOTH')) <= 100))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_access_grants_reviewer_check'; END IF;
IF (NEW.`can_review` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_access_grants_can_review_boolean'; END IF;
END$$

CREATE TRIGGER `content_studio_access_grants_checks_update` BEFORE UPDATE ON `content_studio_access_grants` FOR EACH ROW
BEGIN
IF (((((NEW.`expires_at` > NEW.`created_at`)) AND ((NEW.`expires_at` <= ((NEW.`created_at` + INTERVAL 7 DAY))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_access_grants_check'; END IF;
IF (((((CHAR_LENGTH(app_trim(NEW.`reviewer`, ' ', 'BOTH')) >= 1)) AND ((CHAR_LENGTH(app_trim(NEW.`reviewer`, ' ', 'BOTH')) <= 100))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_access_grants_reviewer_check'; END IF;
IF (NEW.`can_review` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_access_grants_can_review_boolean'; END IF;
END$$

CREATE TRIGGER `content_studio_accounts_checks_insert` BEFORE INSERT ON `content_studio_accounts` FOR EACH ROW
BEGIN
IF ((((NEW.`email`) = LOWER((NEW.`email`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_accounts_email_check'; END IF;
IF (NEW.`can_review` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_accounts_can_review_boolean'; END IF;
END$$

CREATE TRIGGER `content_studio_accounts_checks_update` BEFORE UPDATE ON `content_studio_accounts` FOR EACH ROW
BEGIN
IF ((((NEW.`email`) = LOWER((NEW.`email`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_accounts_email_check'; END IF;
IF (NEW.`can_review` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_accounts_can_review_boolean'; END IF;
END$$

CREATE TRIGGER `content_studio_invitations_checks_insert` BEFORE INSERT ON `content_studio_invitations` FOR EACH ROW
BEGIN
IF (((((NEW.`expires_at` > NEW.`created_at`)) AND ((NEW.`expires_at` <= ((NEW.`created_at` + INTERVAL 7 DAY))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_invitations_check'; END IF;
IF (((((NEW.`used_at` IS NULL)) = ((NEW.`used_by` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_invitations_check1'; END IF;
IF (((((NEW.`email` IS NULL)) OR (((NEW.`email`) = LOWER((NEW.`email`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_invitations_email_check'; END IF;
IF (NEW.`can_review` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_invitations_can_review_boolean'; END IF;
END$$

CREATE TRIGGER `content_studio_invitations_checks_update` BEFORE UPDATE ON `content_studio_invitations` FOR EACH ROW
BEGIN
IF (((((NEW.`expires_at` > NEW.`created_at`)) AND ((NEW.`expires_at` <= ((NEW.`created_at` + INTERVAL 7 DAY))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_invitations_check'; END IF;
IF (((((NEW.`used_at` IS NULL)) = ((NEW.`used_by` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_invitations_check1'; END IF;
IF (((((NEW.`email` IS NULL)) OR (((NEW.`email`) = LOWER((NEW.`email`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_invitations_email_check'; END IF;
IF (NEW.`can_review` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint content_studio_invitations_can_review_boolean'; END IF;
END$$

CREATE TRIGGER `destination_evidence_assessment_attempts_checks_insert` BEFORE INSERT ON `destination_evidence_assessment_attempts` FOR EACH ROW
BEGIN
IF (((NEW.`lease_expires_at` > NEW.`claimed_at`))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_attempt_lease'; END IF;
IF ((((((((((NEW.`status`) = 'running')) AND ((NEW.`completed_at` IS NULL))) AND ((NEW.`failure_code` IS NULL)))) OR ((((((NEW.`status`) = 'completed')) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`failure_code` IS NULL))))) OR (((((((NEW.`status`) IN ('failed', 'expired'))) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`failure_code` IS NOT NULL))) AND (REGEXP_LIKE((NEW.`failure_code`), '^[a-z0-9_.-]{1,64}$', 'c'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_attempt_terminal'; END IF;
IF (((NEW.`attempt_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_attempts_attempt_number_check'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_assessment_attempts_checks_update` BEFORE UPDATE ON `destination_evidence_assessment_attempts` FOR EACH ROW
BEGIN
IF (((NEW.`lease_expires_at` > NEW.`claimed_at`))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_attempt_lease'; END IF;
IF ((((((((((NEW.`status`) = 'running')) AND ((NEW.`completed_at` IS NULL))) AND ((NEW.`failure_code` IS NULL)))) OR ((((((NEW.`status`) = 'completed')) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`failure_code` IS NULL))))) OR (((((((NEW.`status`) IN ('failed', 'expired'))) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`failure_code` IS NOT NULL))) AND (REGEXP_LIKE((NEW.`failure_code`), '^[a-z0-9_.-]{1,64}$', 'c'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_attempt_terminal'; END IF;
IF (((NEW.`attempt_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_attempts_attempt_number_check'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_assessment_claims_checks_insert` BEFORE INSERT ON `destination_evidence_assessment_claims` FOR EACH ROW
BEGIN
IF (((NEW.`supporting_claim_count` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_cl_supporting_claim_count_check'; END IF;
IF (((((((((((NEW.`classification`) = 'exact_repeat')) AND (((NEW.`decision_method`) = 'exact_hash'))) AND ((NEW.`matched_prior_claim_id` IS NOT NULL)))) OR ((((((NEW.`classification`) = 'semantic_repeat')) AND (((NEW.`decision_method`) = 'model_assisted'))) AND ((NEW.`matched_prior_claim_id` IS NOT NULL))))) OR ((((((NEW.`classification`) = 'baseline_fact')) AND (((NEW.`decision_method`) = 'baseline_policy'))) AND ((NEW.`matched_prior_claim_id` IS NULL))))) OR ((((((NEW.`classification`) IN ('new_nonmeaningful', 'new_meaningful'))) AND (((NEW.`decision_method`) = 'model_assisted'))) AND ((NEW.`matched_prior_claim_id` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claim_method'; END IF;
IF ((((NEW.`category`) IN ('opening', 'event', 'operating_change', 'access_update', 'destination_update', 'destination_fact')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claims_category_check'; END IF;
IF ((REGEXP_LIKE(NEW.`claim_hash`, '^[a-f0-9]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claims_claim_hash_check'; END IF;
IF ((((NEW.`classification`) IN ('exact_repeat', 'semantic_repeat', 'baseline_fact', 'new_nonmeaningful', 'new_meaningful')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claims_classification_check'; END IF;
IF ((((NEW.`decision_method`) IN ('exact_hash', 'baseline_policy', 'model_assisted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claims_decision_method_check'; END IF;
IF ((REGEXP_LIKE((NEW.`reason_code`), '^[a-z0-9_.-]{1,64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claims_reason_code_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_assessment_claims_checks_update` BEFORE UPDATE ON `destination_evidence_assessment_claims` FOR EACH ROW
BEGIN
IF (((NEW.`supporting_claim_count` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_cl_supporting_claim_count_check'; END IF;
IF (((((((((((NEW.`classification`) = 'exact_repeat')) AND (((NEW.`decision_method`) = 'exact_hash'))) AND ((NEW.`matched_prior_claim_id` IS NOT NULL)))) OR ((((((NEW.`classification`) = 'semantic_repeat')) AND (((NEW.`decision_method`) = 'model_assisted'))) AND ((NEW.`matched_prior_claim_id` IS NOT NULL))))) OR ((((((NEW.`classification`) = 'baseline_fact')) AND (((NEW.`decision_method`) = 'baseline_policy'))) AND ((NEW.`matched_prior_claim_id` IS NULL))))) OR ((((((NEW.`classification`) IN ('new_nonmeaningful', 'new_meaningful'))) AND (((NEW.`decision_method`) = 'model_assisted'))) AND ((NEW.`matched_prior_claim_id` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claim_method'; END IF;
IF ((((NEW.`category`) IN ('opening', 'event', 'operating_change', 'access_update', 'destination_update', 'destination_fact')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claims_category_check'; END IF;
IF ((REGEXP_LIKE(NEW.`claim_hash`, '^[a-f0-9]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claims_claim_hash_check'; END IF;
IF ((((NEW.`classification`) IN ('exact_repeat', 'semantic_repeat', 'baseline_fact', 'new_nonmeaningful', 'new_meaningful')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claims_classification_check'; END IF;
IF ((((NEW.`decision_method`) IN ('exact_hash', 'baseline_policy', 'model_assisted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claims_decision_method_check'; END IF;
IF ((REGEXP_LIKE((NEW.`reason_code`), '^[a-z0-9_.-]{1,64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_claims_reason_code_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_assessment_inputs_checks_insert` BEFORE INSERT ON `destination_evidence_assessment_inputs` FOR EACH ROW
BEGIN
IF (((((app_json_type(NEW.`allowed_prior_ids`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`allowed_prior_ids`))) <= 65536))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_inputs_allowed_prior_ids_check'; END IF;
IF ((REGEXP_LIKE((NEW.`assessor_version`), '^[a-zA-Z0-9_.:-]{1,100}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_inputs_assessor_version_check'; END IF;
IF ((REGEXP_LIKE(NEW.`input_hash`, '^[a-f0-9]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_inputs_input_hash_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_assessment_inputs_checks_update` BEFORE UPDATE ON `destination_evidence_assessment_inputs` FOR EACH ROW
BEGIN
IF (((((app_json_type(NEW.`allowed_prior_ids`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`allowed_prior_ids`))) <= 65536))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_inputs_allowed_prior_ids_check'; END IF;
IF ((REGEXP_LIKE((NEW.`assessor_version`), '^[a-zA-Z0-9_.:-]{1,100}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_inputs_assessor_version_check'; END IF;
IF ((REGEXP_LIKE(NEW.`input_hash`, '^[a-f0-9]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_inputs_input_hash_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_assessments_checks_insert` BEFORE INSERT ON `destination_evidence_assessments` FOR EACH ROW
BEGIN
IF (((((((((((((NEW.`verified_claim_count` IS NULL)) OR ((NEW.`verified_claim_count` >= 0)))) AND ((((NEW.`distinct_claim_count` IS NULL)) OR ((NEW.`distinct_claim_count` >= 0))))) AND ((((NEW.`exact_repeat_claim_count` IS NULL)) OR ((NEW.`exact_repeat_claim_count` >= 0))))) AND ((((NEW.`semantic_repeat_claim_count` IS NULL)) OR ((NEW.`semantic_repeat_claim_count` >= 0))))) AND ((((NEW.`baseline_claim_count` IS NULL)) OR ((NEW.`baseline_claim_count` >= 0))))) AND ((((NEW.`new_nonmeaningful_claim_count` IS NULL)) OR ((NEW.`new_nonmeaningful_claim_count` >= 0))))) AND ((((NEW.`new_meaningful_claim_count` IS NULL)) OR ((NEW.`new_meaningful_claim_count` >= 0))))) AND ((((NEW.`usable_evidence_count` IS NULL)) OR ((NEW.`usable_evidence_count` >= 0))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_counts_nonnegative'; END IF;
IF (((((((NEW.`model_provider` IS NULL)) AND ((NEW.`model_name` IS NULL)))) OR ((((((NEW.`model_provider` IS NOT NULL)) AND ((NEW.`model_name` IS NOT NULL))) AND (REGEXP_LIKE((NEW.`model_provider`), '^[a-zA-Z0-9_.-]{1,50}$', 'c'))) AND (REGEXP_LIKE((NEW.`model_name`), '^[a-zA-Z0-9_.:/-]{1,100}$', 'c'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_model_pair'; END IF;
IF ((((((((((((((((NEW.`status`) = 'pending')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))) AND ((NEW.`retry_at` IS NULL))) AND ((NEW.`completed_at` IS NULL)))) OR ((((((((((NEW.`status`) = 'running')) AND ((NEW.`ownership_token` IS NOT NULL))) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` > NEW.`claimed_at`))) AND ((NEW.`retry_at` IS NULL))) AND ((NEW.`completed_at` IS NULL))))) OR ((((((((((NEW.`status`) = 'retry_wait')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))) AND ((NEW.`retry_at` IS NOT NULL))) AND ((NEW.`completed_at` IS NULL))))) OR ((((((((((NEW.`status`) = 'completed')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))) AND ((NEW.`retry_at` IS NULL))) AND ((NEW.`completed_at` IS NOT NULL))))) OR (((((((((((NEW.`status`) = 'exhausted')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))) AND ((NEW.`retry_at` IS NULL))) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`failure_count` = 3))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_ownership'; END IF;
IF ((((((NEW.`status`) <> 'completed')) OR (((((((NEW.`verified_claim_count` >= NEW.`distinct_claim_count`)) AND ((NEW.`distinct_claim_count` = ((((((((NEW.`exact_repeat_claim_count` + NEW.`semantic_repeat_claim_count`)) + NEW.`baseline_claim_count`)) + NEW.`new_nonmeaningful_claim_count`)) + NEW.`new_meaningful_claim_count`))))) AND ((NEW.`usable_evidence_count` = ((((NEW.`baseline_claim_count` + NEW.`new_nonmeaningful_claim_count`)) + NEW.`new_meaningful_claim_count`))))) AND ((NEW.`meaningful_change_detected` = ((NEW.`new_meaningful_claim_count` > 0))))) AND (((((((((((((((NEW.`outcome`) = 'baseline_complete')) AND (((NEW.`phase`) = 'primary'))) AND ((NOT NEW.`meaningful_change_detected`))) AND ((NEW.`exact_repeat_claim_count` = 0))) AND ((NEW.`semantic_repeat_claim_count` = 0))) AND ((NEW.`new_nonmeaningful_claim_count` = 0))) AND ((NEW.`new_meaningful_claim_count` = 0))) AND ((NEW.`baseline_claim_count` = NEW.`distinct_claim_count`)))) OR ((((((NEW.`outcome`) = 'meaningful_change')) AND NEW.`meaningful_change_detected`) AND ((NEW.`new_meaningful_claim_count` > 0))))) OR (((((((NEW.`outcome`) = 'no_meaningful_change')) AND ((NOT NEW.`meaningful_change_detected`))) AND ((NEW.`usable_evidence_count` > 0))) AND ((NEW.`baseline_claim_count` = 0))))) OR (((((((NEW.`outcome`) = 'no_usable_evidence')) AND ((NOT NEW.`meaningful_change_detected`))) AND ((NEW.`usable_evidence_count` = 0))) AND ((NEW.`baseline_claim_count` = 0))))))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_result_accounting'; END IF;
IF ((((((((((((((((((((((NEW.`status`) = 'completed')) AND ((NEW.`verified_claim_count` IS NOT NULL))) AND ((NEW.`distinct_claim_count` IS NOT NULL))) AND ((NEW.`exact_repeat_claim_count` IS NOT NULL))) AND ((NEW.`semantic_repeat_claim_count` IS NOT NULL))) AND ((NEW.`baseline_claim_count` IS NOT NULL))) AND ((NEW.`new_nonmeaningful_claim_count` IS NOT NULL))) AND ((NEW.`new_meaningful_claim_count` IS NOT NULL))) AND ((NEW.`usable_evidence_count` IS NOT NULL))) AND ((NEW.`meaningful_change_detected` IS NOT NULL))) AND ((NEW.`outcome` IS NOT NULL))) AND ((NEW.`evidence_references` IS NOT NULL))) AND ((app_json_type(NEW.`evidence_references`) = 'array'))) AND ((JSON_LENGTH(NEW.`evidence_references`) <= 100))) AND ((NEW.`assessor_version` IS NOT NULL))) AND (REGEXP_LIKE((NEW.`assessor_version`), '^[a-zA-Z0-9_.:-]{1,100}$', 'c')))) OR ((((((((((((((((((NEW.`status`) <> 'completed')) AND ((NEW.`verified_claim_count` IS NULL))) AND ((NEW.`distinct_claim_count` IS NULL))) AND ((NEW.`exact_repeat_claim_count` IS NULL))) AND ((NEW.`semantic_repeat_claim_count` IS NULL))) AND ((NEW.`baseline_claim_count` IS NULL))) AND ((NEW.`new_nonmeaningful_claim_count` IS NULL))) AND ((NEW.`new_meaningful_claim_count` IS NULL))) AND ((NEW.`usable_evidence_count` IS NULL))) AND ((NEW.`meaningful_change_detected` IS NULL))) AND ((NEW.`outcome` IS NULL))) AND ((NEW.`evidence_references` IS NULL))) AND ((NEW.`assessor_version` IS NULL))) AND ((NEW.`model_provider` IS NULL))) AND ((NEW.`model_name` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_result_shape'; END IF;
IF (((NEW.`attempt_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_attempt_count_check'; END IF;
IF (((((NEW.`failure_count` >= 0)) AND ((NEW.`failure_count` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_failure_count_check'; END IF;
IF (((((NEW.`outcome` IS NULL)) OR (((NEW.`outcome`) IN ('baseline_complete', 'meaningful_change', 'no_meaningful_change', 'no_usable_evidence')))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_outcome_check'; END IF;
IF ((((NEW.`phase`) IN ('primary', 'fallback')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_phase_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_status_check'; END IF;
IF (NEW.`meaningful_change_detected` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_meaningful_change_detected_boolean'; END IF;
END$$

CREATE TRIGGER `destination_evidence_assessments_checks_update` BEFORE UPDATE ON `destination_evidence_assessments` FOR EACH ROW
BEGIN
IF (((((((((((((NEW.`verified_claim_count` IS NULL)) OR ((NEW.`verified_claim_count` >= 0)))) AND ((((NEW.`distinct_claim_count` IS NULL)) OR ((NEW.`distinct_claim_count` >= 0))))) AND ((((NEW.`exact_repeat_claim_count` IS NULL)) OR ((NEW.`exact_repeat_claim_count` >= 0))))) AND ((((NEW.`semantic_repeat_claim_count` IS NULL)) OR ((NEW.`semantic_repeat_claim_count` >= 0))))) AND ((((NEW.`baseline_claim_count` IS NULL)) OR ((NEW.`baseline_claim_count` >= 0))))) AND ((((NEW.`new_nonmeaningful_claim_count` IS NULL)) OR ((NEW.`new_nonmeaningful_claim_count` >= 0))))) AND ((((NEW.`new_meaningful_claim_count` IS NULL)) OR ((NEW.`new_meaningful_claim_count` >= 0))))) AND ((((NEW.`usable_evidence_count` IS NULL)) OR ((NEW.`usable_evidence_count` >= 0))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_counts_nonnegative'; END IF;
IF (((((((NEW.`model_provider` IS NULL)) AND ((NEW.`model_name` IS NULL)))) OR ((((((NEW.`model_provider` IS NOT NULL)) AND ((NEW.`model_name` IS NOT NULL))) AND (REGEXP_LIKE((NEW.`model_provider`), '^[a-zA-Z0-9_.-]{1,50}$', 'c'))) AND (REGEXP_LIKE((NEW.`model_name`), '^[a-zA-Z0-9_.:/-]{1,100}$', 'c'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_model_pair'; END IF;
IF ((((((((((((((((NEW.`status`) = 'pending')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))) AND ((NEW.`retry_at` IS NULL))) AND ((NEW.`completed_at` IS NULL)))) OR ((((((((((NEW.`status`) = 'running')) AND ((NEW.`ownership_token` IS NOT NULL))) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` > NEW.`claimed_at`))) AND ((NEW.`retry_at` IS NULL))) AND ((NEW.`completed_at` IS NULL))))) OR ((((((((((NEW.`status`) = 'retry_wait')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))) AND ((NEW.`retry_at` IS NOT NULL))) AND ((NEW.`completed_at` IS NULL))))) OR ((((((((((NEW.`status`) = 'completed')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))) AND ((NEW.`retry_at` IS NULL))) AND ((NEW.`completed_at` IS NOT NULL))))) OR (((((((((((NEW.`status`) = 'exhausted')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))) AND ((NEW.`retry_at` IS NULL))) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`failure_count` = 3))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_ownership'; END IF;
IF ((((((NEW.`status`) <> 'completed')) OR (((((((NEW.`verified_claim_count` >= NEW.`distinct_claim_count`)) AND ((NEW.`distinct_claim_count` = ((((((((NEW.`exact_repeat_claim_count` + NEW.`semantic_repeat_claim_count`)) + NEW.`baseline_claim_count`)) + NEW.`new_nonmeaningful_claim_count`)) + NEW.`new_meaningful_claim_count`))))) AND ((NEW.`usable_evidence_count` = ((((NEW.`baseline_claim_count` + NEW.`new_nonmeaningful_claim_count`)) + NEW.`new_meaningful_claim_count`))))) AND ((NEW.`meaningful_change_detected` = ((NEW.`new_meaningful_claim_count` > 0))))) AND (((((((((((((((NEW.`outcome`) = 'baseline_complete')) AND (((NEW.`phase`) = 'primary'))) AND ((NOT NEW.`meaningful_change_detected`))) AND ((NEW.`exact_repeat_claim_count` = 0))) AND ((NEW.`semantic_repeat_claim_count` = 0))) AND ((NEW.`new_nonmeaningful_claim_count` = 0))) AND ((NEW.`new_meaningful_claim_count` = 0))) AND ((NEW.`baseline_claim_count` = NEW.`distinct_claim_count`)))) OR ((((((NEW.`outcome`) = 'meaningful_change')) AND NEW.`meaningful_change_detected`) AND ((NEW.`new_meaningful_claim_count` > 0))))) OR (((((((NEW.`outcome`) = 'no_meaningful_change')) AND ((NOT NEW.`meaningful_change_detected`))) AND ((NEW.`usable_evidence_count` > 0))) AND ((NEW.`baseline_claim_count` = 0))))) OR (((((((NEW.`outcome`) = 'no_usable_evidence')) AND ((NOT NEW.`meaningful_change_detected`))) AND ((NEW.`usable_evidence_count` = 0))) AND ((NEW.`baseline_claim_count` = 0))))))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_result_accounting'; END IF;
IF ((((((((((((((((((((((NEW.`status`) = 'completed')) AND ((NEW.`verified_claim_count` IS NOT NULL))) AND ((NEW.`distinct_claim_count` IS NOT NULL))) AND ((NEW.`exact_repeat_claim_count` IS NOT NULL))) AND ((NEW.`semantic_repeat_claim_count` IS NOT NULL))) AND ((NEW.`baseline_claim_count` IS NOT NULL))) AND ((NEW.`new_nonmeaningful_claim_count` IS NOT NULL))) AND ((NEW.`new_meaningful_claim_count` IS NOT NULL))) AND ((NEW.`usable_evidence_count` IS NOT NULL))) AND ((NEW.`meaningful_change_detected` IS NOT NULL))) AND ((NEW.`outcome` IS NOT NULL))) AND ((NEW.`evidence_references` IS NOT NULL))) AND ((app_json_type(NEW.`evidence_references`) = 'array'))) AND ((JSON_LENGTH(NEW.`evidence_references`) <= 100))) AND ((NEW.`assessor_version` IS NOT NULL))) AND (REGEXP_LIKE((NEW.`assessor_version`), '^[a-zA-Z0-9_.:-]{1,100}$', 'c')))) OR ((((((((((((((((((NEW.`status`) <> 'completed')) AND ((NEW.`verified_claim_count` IS NULL))) AND ((NEW.`distinct_claim_count` IS NULL))) AND ((NEW.`exact_repeat_claim_count` IS NULL))) AND ((NEW.`semantic_repeat_claim_count` IS NULL))) AND ((NEW.`baseline_claim_count` IS NULL))) AND ((NEW.`new_nonmeaningful_claim_count` IS NULL))) AND ((NEW.`new_meaningful_claim_count` IS NULL))) AND ((NEW.`usable_evidence_count` IS NULL))) AND ((NEW.`meaningful_change_detected` IS NULL))) AND ((NEW.`outcome` IS NULL))) AND ((NEW.`evidence_references` IS NULL))) AND ((NEW.`assessor_version` IS NULL))) AND ((NEW.`model_provider` IS NULL))) AND ((NEW.`model_name` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessment_result_shape'; END IF;
IF (((NEW.`attempt_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_attempt_count_check'; END IF;
IF (((((NEW.`failure_count` >= 0)) AND ((NEW.`failure_count` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_failure_count_check'; END IF;
IF (((((NEW.`outcome` IS NULL)) OR (((NEW.`outcome`) IN ('baseline_complete', 'meaningful_change', 'no_meaningful_change', 'no_usable_evidence')))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_outcome_check'; END IF;
IF ((((NEW.`phase`) IN ('primary', 'fallback')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_phase_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_status_check'; END IF;
IF (NEW.`meaningful_change_detected` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_assessments_meaningful_change_detected_boolean'; END IF;
END$$

CREATE TRIGGER `destination_evidence_claims_checks_insert` BEFORE INSERT ON `destination_evidence_claims` FOR EACH ROW
BEGIN
IF ((((NEW.`category`) IN ('opening', 'event', 'operating_change', 'access_update', 'destination_update', 'destination_fact')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_category_check'; END IF;
IF ((((NEW.`claim_hash`) = SHA2((NEW.`statement`), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_check'; END IF;
IF ((((NEW.`support_extract`) = (NEW.`statement`)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_check1'; END IF;
IF ((((NEW.`support_reference`) = (CONCAT('sentence:', SHA2((NEW.`statement`), 256)))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_check2'; END IF;
IF (((((CHAR_LENGTH((NEW.`statement`)) >= 15)) AND ((CHAR_LENGTH((NEW.`statement`)) <= 240))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_statement_check'; END IF;
IF ((((NEW.`verification_status`) = 'verified'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_verification_status_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_claims_checks_update` BEFORE UPDATE ON `destination_evidence_claims` FOR EACH ROW
BEGIN
IF ((((NEW.`category`) IN ('opening', 'event', 'operating_change', 'access_update', 'destination_update', 'destination_fact')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_category_check'; END IF;
IF ((((NEW.`claim_hash`) = SHA2((NEW.`statement`), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_check'; END IF;
IF ((((NEW.`support_extract`) = (NEW.`statement`)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_check1'; END IF;
IF ((((NEW.`support_reference`) = (CONCAT('sentence:', SHA2((NEW.`statement`), 256)))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_check2'; END IF;
IF (((((CHAR_LENGTH((NEW.`statement`)) >= 15)) AND ((CHAR_LENGTH((NEW.`statement`)) <= 240))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_statement_check'; END IF;
IF ((((NEW.`verification_status`) = 'verified'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_claims_verification_status_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_recoveries_checks_insert` BEFORE INSERT ON `destination_evidence_recoveries` FOR EACH ROW
BEGIN
IF (`evidence_failure_recoverable`(NEW.`reason_code`)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_recoveries_reason_code_check'; END IF;
IF ((REGEXP_LIKE((NEW.`requested_by`), '^[a-zA-Z0-9_.:@-]{1,100}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_recoveries_requested_by_check'; END IF;
IF (((app_json_type(NEW.`state_before`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_recoveries_state_before_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_recoveries_checks_update` BEFORE UPDATE ON `destination_evidence_recoveries` FOR EACH ROW
BEGIN
IF (`evidence_failure_recoverable`(NEW.`reason_code`)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_recoveries_reason_code_check'; END IF;
IF ((REGEXP_LIKE((NEW.`requested_by`), '^[a-zA-Z0-9_.:@-]{1,100}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_recoveries_requested_by_check'; END IF;
IF (((app_json_type(NEW.`state_before`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_recoveries_state_before_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_verification_attempts_checks_insert` BEFORE INSERT ON `destination_evidence_verification_attempts` FOR EACH ROW
BEGIN
IF (((NEW.`lease_expires_at` > NEW.`claimed_at`))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((NEW.`completed_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_check1'; END IF;
IF (((((NEW.`completed_at` IS NULL)) OR ((NEW.`completed_at` >= NEW.`claimed_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_check2'; END IF;
IF (((NEW.`claim_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_claim_number_check'; END IF;
IF ((REGEXP_LIKE((NEW.`error_code`), '^[a-z_]{1,64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_error_code_check'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_verification_attempts_checks_update` BEFORE UPDATE ON `destination_evidence_verification_attempts` FOR EACH ROW
BEGIN
IF (((NEW.`lease_expires_at` > NEW.`claimed_at`))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((NEW.`completed_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_check1'; END IF;
IF (((((NEW.`completed_at` IS NULL)) OR ((NEW.`completed_at` >= NEW.`claimed_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_check2'; END IF;
IF (((NEW.`claim_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_claim_number_check'; END IF;
IF ((REGEXP_LIKE((NEW.`error_code`), '^[a-z_]{1,64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_error_code_check'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verification_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `destination_evidence_verifications_checks_insert` BEFORE INSERT ON `destination_evidence_verifications` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) <> 'exhausted')) OR ((NEW.`failure_count` >= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_check'; END IF;
IF (((NEW.`claim_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_claim_count_check'; END IF;
IF ((((NEW.`error_code`) IN ('lease_expired', 'worker_failed', 'dispatch_failed', 'provider_unavailable', 'provider_configuration', 'provider_rate_limited', 'provider_request_unavailable', 'provider_upstream_unavailable', 'provider_unsafe_response', 'provider_malformed_response', 'provider_missing_provenance', 'source_fetch_unavailable', 'provider_timeout', 'provider_invalid_response', 'provider_response_too_large')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_error_code_check'; END IF;
IF (((NEW.`failure_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_failure_count_check'; END IF;
IF (((app_json_type(NEW.`geography_context`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_geography_context_check'; END IF;
IF (((NEW.`rejected_source_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_rejected_source_count_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_status_check'; END IF;
IF (((NEW.`verified_claim_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_verified_claim_count_check'; END IF;
IF (((NEW.`verified_source_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_verified_source_count_check'; END IF;
IF (((((((((((NEW.`status`) = 'completed')) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`verified_source_count` IS NOT NULL))) AND ((NEW.`rejected_source_count` IS NOT NULL))) AND ((NEW.`verified_claim_count` IS NOT NULL)))) OR ((((((((NEW.`status`) <> 'completed')) AND ((NEW.`completed_at` IS NULL))) AND ((NEW.`verified_source_count` IS NULL))) AND ((NEW.`rejected_source_count` IS NULL))) AND ((NEW.`verified_claim_count` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint evidence_verification_completion'; END IF;
IF ((((((((((((NEW.`status`) = 'running')) AND ((NEW.`ownership_token` IS NOT NULL))) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` > NEW.`claimed_at`))) AND ((NEW.`retry_at` IS NULL))) AND ((((NEW.`executing_at` IS NULL)) OR ((NEW.`executing_at` >= NEW.`claimed_at`)))))) OR ((((((((NEW.`status`) <> 'running')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint evidence_verification_ownership'; END IF;
IF ((((((NEW.`status`) = 'retry_wait')) = ((NEW.`retry_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint evidence_verification_retry'; END IF;
END$$

CREATE TRIGGER `destination_evidence_verifications_checks_update` BEFORE UPDATE ON `destination_evidence_verifications` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) <> 'exhausted')) OR ((NEW.`failure_count` >= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_check'; END IF;
IF (((NEW.`claim_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_claim_count_check'; END IF;
IF ((((NEW.`error_code`) IN ('lease_expired', 'worker_failed', 'dispatch_failed', 'provider_unavailable', 'provider_configuration', 'provider_rate_limited', 'provider_request_unavailable', 'provider_upstream_unavailable', 'provider_unsafe_response', 'provider_malformed_response', 'provider_missing_provenance', 'source_fetch_unavailable', 'provider_timeout', 'provider_invalid_response', 'provider_response_too_large')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_error_code_check'; END IF;
IF (((NEW.`failure_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_failure_count_check'; END IF;
IF (((app_json_type(NEW.`geography_context`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_geography_context_check'; END IF;
IF (((NEW.`rejected_source_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_rejected_source_count_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_status_check'; END IF;
IF (((NEW.`verified_claim_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_verified_claim_count_check'; END IF;
IF (((NEW.`verified_source_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_evidence_verifications_verified_source_count_check'; END IF;
IF (((((((((((NEW.`status`) = 'completed')) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`verified_source_count` IS NOT NULL))) AND ((NEW.`rejected_source_count` IS NOT NULL))) AND ((NEW.`verified_claim_count` IS NOT NULL)))) OR ((((((((NEW.`status`) <> 'completed')) AND ((NEW.`completed_at` IS NULL))) AND ((NEW.`verified_source_count` IS NULL))) AND ((NEW.`rejected_source_count` IS NULL))) AND ((NEW.`verified_claim_count` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint evidence_verification_completion'; END IF;
IF ((((((((((((NEW.`status`) = 'running')) AND ((NEW.`ownership_token` IS NOT NULL))) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` > NEW.`claimed_at`))) AND ((NEW.`retry_at` IS NULL))) AND ((((NEW.`executing_at` IS NULL)) OR ((NEW.`executing_at` >= NEW.`claimed_at`)))))) OR ((((((((NEW.`status`) <> 'running')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint evidence_verification_ownership'; END IF;
IF ((((((NEW.`status`) = 'retry_wait')) = ((NEW.`retry_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint evidence_verification_retry'; END IF;
END$$

CREATE TRIGGER `destination_local_evidence_checks_insert` BEFORE INSERT ON `destination_local_evidence` FOR EACH ROW
BEGIN
IF ((((NEW.`category`) IN ('restaurant', 'cafe', 'medical', 'grocery', 'pharmacy', 'attraction', 'museum', 'park', 'landmark', 'shopping', 'activity', 'experience', 'food', 'destination')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_category_check'; END IF;
IF (((((NEW.`latitude` IS NULL)) = ((NEW.`longitude` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_check'; END IF;
IF ((((((NEW.`operating_status`) <> 'not_applicable')) OR (((NEW.`category`) IN ('food', 'destination')))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_check1'; END IF;
IF (((((CHAR_LENGTH(NEW.`description`) >= 1)) AND ((CHAR_LENGTH(NEW.`description`) <= 1800))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_description_check'; END IF;
IF ((((((app_json_type(NEW.`excerpts`) = 'array')) AND ((((JSON_LENGTH(NEW.`excerpts`) >= 1)) AND ((JSON_LENGTH(NEW.`excerpts`) <= 8))))) AND ((OCTET_LENGTH(app_json_text((NEW.`excerpts`))) <= 16000))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_excerpts_check'; END IF;
IF (((((CHAR_LENGTH(NEW.`geography_excerpt`) >= 1)) AND ((CHAR_LENGTH(NEW.`geography_excerpt`) <= 700))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_geography_excerpt_check'; END IF;
IF (((CHAR_LENGTH((NEW.`identity_key`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_identity_key_check'; END IF;
IF (((((NEW.`latitude` >= CAST((app_integer('-90', 'integer')) AS DECIMAL(65,20)))) AND ((NEW.`latitude` <= CAST((90) AS DECIMAL(65,20))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_latitude_check'; END IF;
IF (((((NEW.`longitude` >= CAST((app_integer('-180', 'integer')) AS DECIMAL(65,20)))) AND ((NEW.`longitude` <= CAST((180) AS DECIMAL(65,20))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_longitude_check'; END IF;
IF (((CHAR_LENGTH((NEW.`name`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_name_check'; END IF;
IF ((((NEW.`operating_status`) IN ('listed', 'operating', 'closed', 'permanently_closed', 'unknown', 'not_applicable')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_operating_status_check'; END IF;
IF (((((NEW.`rating` >= CAST((0) AS DECIMAL(65,20)))) AND ((NEW.`rating` <= CAST((5) AS DECIMAL(65,20))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_rating_check'; END IF;
IF (((((NEW.`rating_count` >= 0)) AND ((NEW.`rating_count` <= 100000000))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_rating_count_check'; END IF;
IF ((((NEW.`source_authority`) IN ('official_business', 'official_tourism', 'government', 'authoritative_profile', 'reputable_editorial')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_source_authority_check'; END IF;
IF ((((((((NEW.`source_evidence_id` IS NOT NULL)) AND ((NEW.`timely_check_id` IS NULL))) AND ((NEW.`timely_item_index` IS NULL)))) OR (((((NEW.`source_evidence_id` IS NULL)) AND ((NEW.`timely_check_id` IS NOT NULL))) AND ((((NEW.`timely_item_index` >= 0)) AND ((NEW.`timely_item_index` <= 5))))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint local_evidence_origin'; END IF;
IF (NEW.`latitude` BETWEEN -90 AND 90) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_latitude_bounds'; END IF;
IF (NEW.`longitude` BETWEEN -180 AND 180) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_longitude_bounds'; END IF;
END$$

CREATE TRIGGER `destination_local_evidence_checks_update` BEFORE UPDATE ON `destination_local_evidence` FOR EACH ROW
BEGIN
IF ((((NEW.`category`) IN ('restaurant', 'cafe', 'medical', 'grocery', 'pharmacy', 'attraction', 'museum', 'park', 'landmark', 'shopping', 'activity', 'experience', 'food', 'destination')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_category_check'; END IF;
IF (((((NEW.`latitude` IS NULL)) = ((NEW.`longitude` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_check'; END IF;
IF ((((((NEW.`operating_status`) <> 'not_applicable')) OR (((NEW.`category`) IN ('food', 'destination')))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_check1'; END IF;
IF (((((CHAR_LENGTH(NEW.`description`) >= 1)) AND ((CHAR_LENGTH(NEW.`description`) <= 1800))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_description_check'; END IF;
IF ((((((app_json_type(NEW.`excerpts`) = 'array')) AND ((((JSON_LENGTH(NEW.`excerpts`) >= 1)) AND ((JSON_LENGTH(NEW.`excerpts`) <= 8))))) AND ((OCTET_LENGTH(app_json_text((NEW.`excerpts`))) <= 16000))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_excerpts_check'; END IF;
IF (((((CHAR_LENGTH(NEW.`geography_excerpt`) >= 1)) AND ((CHAR_LENGTH(NEW.`geography_excerpt`) <= 700))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_geography_excerpt_check'; END IF;
IF (((CHAR_LENGTH((NEW.`identity_key`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_identity_key_check'; END IF;
IF (((((NEW.`latitude` >= CAST((app_integer('-90', 'integer')) AS DECIMAL(65,20)))) AND ((NEW.`latitude` <= CAST((90) AS DECIMAL(65,20))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_latitude_check'; END IF;
IF (((((NEW.`longitude` >= CAST((app_integer('-180', 'integer')) AS DECIMAL(65,20)))) AND ((NEW.`longitude` <= CAST((180) AS DECIMAL(65,20))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_longitude_check'; END IF;
IF (((CHAR_LENGTH((NEW.`name`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_name_check'; END IF;
IF ((((NEW.`operating_status`) IN ('listed', 'operating', 'closed', 'permanently_closed', 'unknown', 'not_applicable')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_operating_status_check'; END IF;
IF (((((NEW.`rating` >= CAST((0) AS DECIMAL(65,20)))) AND ((NEW.`rating` <= CAST((5) AS DECIMAL(65,20))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_rating_check'; END IF;
IF (((((NEW.`rating_count` >= 0)) AND ((NEW.`rating_count` <= 100000000))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_rating_count_check'; END IF;
IF ((((NEW.`source_authority`) IN ('official_business', 'official_tourism', 'government', 'authoritative_profile', 'reputable_editorial')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_source_authority_check'; END IF;
IF ((((((((NEW.`source_evidence_id` IS NOT NULL)) AND ((NEW.`timely_check_id` IS NULL))) AND ((NEW.`timely_item_index` IS NULL)))) OR (((((NEW.`source_evidence_id` IS NULL)) AND ((NEW.`timely_check_id` IS NOT NULL))) AND ((((NEW.`timely_item_index` >= 0)) AND ((NEW.`timely_item_index` <= 5))))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint local_evidence_origin'; END IF;
IF (NEW.`latitude` BETWEEN -90 AND 90) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_latitude_bounds'; END IF;
IF (NEW.`longitude` BETWEEN -180 AND 180) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_longitude_bounds'; END IF;
END$$

CREATE TRIGGER `destination_local_evidence_checks_checks_insert` BEFORE INSERT ON `destination_local_evidence_checks` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE(NEW.`extractor_prompt_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_checks_extractor_prompt_hash_check'; END IF;
IF ((REGEXP_LIKE((NEW.`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_checks_model_name_check'; END IF;
IF ((((NEW.`status`) IN ('completed', 'unavailable', 'ineligible')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_checks_status_check'; END IF;
IF ((REGEXP_LIKE(NEW.`verifier_prompt_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_checks_verifier_prompt_hash_check'; END IF;
IF ((((NEW.`version`) = 'verified-local-evidence-v1'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_checks_version_check'; END IF;
END$$

CREATE TRIGGER `destination_local_evidence_checks_checks_update` BEFORE UPDATE ON `destination_local_evidence_checks` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE(NEW.`extractor_prompt_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_checks_extractor_prompt_hash_check'; END IF;
IF ((REGEXP_LIKE((NEW.`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_checks_model_name_check'; END IF;
IF ((((NEW.`status`) IN ('completed', 'unavailable', 'ineligible')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_checks_status_check'; END IF;
IF ((REGEXP_LIKE(NEW.`verifier_prompt_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_checks_verifier_prompt_hash_check'; END IF;
IF ((((NEW.`version`) = 'verified-local-evidence-v1'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_local_evidence_checks_version_check'; END IF;
END$$

CREATE TRIGGER `destination_region_assignments_checks_insert` BEFORE INSERT ON `destination_region_assignments` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE((NEW.`actor`), '^operator:[A-Za-z0-9._-]{1,100}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_region_assignments_actor_check'; END IF;
IF (((CHAR_LENGTH(app_trim((NEW.`region`), ' ', 'BOTH')) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_region_assignments_region_check'; END IF;
END$$

CREATE TRIGGER `destination_region_assignments_checks_update` BEFORE UPDATE ON `destination_region_assignments` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE((NEW.`actor`), '^operator:[A-Za-z0-9._-]{1,100}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_region_assignments_actor_check'; END IF;
IF (((CHAR_LENGTH(app_trim((NEW.`region`), ' ', 'BOTH')) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_region_assignments_region_check'; END IF;
END$$

CREATE TRIGGER `destination_research_discoveries_checks_insert` BEFORE INSERT ON `destination_research_discoveries` FOR EACH ROW
BEGIN
IF ((((((((((((NEW.`phase`) IN ('primary', 'fallback'))) AND (REGEXP_LIKE((NEW.`provider`), '^[a-zA-Z0-9_.-]{1,100}$', 'c'))) AND ((((NEW.`candidate_count` >= 0)) AND ((NEW.`candidate_count` <= 20))))) AND ((app_json_type(NEW.`candidates`) = 'array'))) AND ((JSON_LENGTH(NEW.`candidates`) = NEW.`candidate_count`))) AND ((OCTET_LENGTH(app_json_text((NEW.`candidates`))) <= 131072))) AND ((app_json_type(NEW.`provider_metadata`) = 'object'))) AND ((OCTET_LENGTH(app_json_text((NEW.`provider_metadata`))) <= 4096))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_discovery_shape'; END IF;
IF (((((((NEW.`fallback_execution_id` IS NULL)) AND ((NEW.`fallback_ownership_token` IS NULL)))) OR ((((((NEW.`phase`) = 'fallback')) AND ((NEW.`fallback_execution_id` IS NOT NULL))) AND ((NEW.`fallback_ownership_token` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint discovery_fallback_identity'; END IF;
IF (NEW.`verification_pending` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_discoveries_verification_pending_boolean'; END IF;
END$$

CREATE TRIGGER `destination_research_discoveries_checks_update` BEFORE UPDATE ON `destination_research_discoveries` FOR EACH ROW
BEGIN
IF ((((((((((((NEW.`phase`) IN ('primary', 'fallback'))) AND (REGEXP_LIKE((NEW.`provider`), '^[a-zA-Z0-9_.-]{1,100}$', 'c'))) AND ((((NEW.`candidate_count` >= 0)) AND ((NEW.`candidate_count` <= 20))))) AND ((app_json_type(NEW.`candidates`) = 'array'))) AND ((JSON_LENGTH(NEW.`candidates`) = NEW.`candidate_count`))) AND ((OCTET_LENGTH(app_json_text((NEW.`candidates`))) <= 131072))) AND ((app_json_type(NEW.`provider_metadata`) = 'object'))) AND ((OCTET_LENGTH(app_json_text((NEW.`provider_metadata`))) <= 4096))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_discovery_shape'; END IF;
IF (((((((NEW.`fallback_execution_id` IS NULL)) AND ((NEW.`fallback_ownership_token` IS NULL)))) OR ((((((NEW.`phase`) = 'fallback')) AND ((NEW.`fallback_execution_id` IS NOT NULL))) AND ((NEW.`fallback_ownership_token` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint discovery_fallback_identity'; END IF;
IF (NEW.`verification_pending` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_discoveries_verification_pending_boolean'; END IF;
END$$

CREATE TRIGGER `destination_research_fallback_attempts_checks_insert` BEFORE INSERT ON `destination_research_fallback_attempts` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallback_attempts_attempt_number_check'; END IF;
IF (((NEW.`lease_expires_at` > NEW.`claimed_at`))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallback_attempts_check'; END IF;
IF ((((((((((NEW.`status`) = 'running')) AND ((NEW.`completed_at` IS NULL))) AND ((NEW.`failure_code` IS NULL)))) OR (((((((NEW.`status`) = 'completed')) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`executing_at` IS NOT NULL))) AND ((NEW.`failure_code` IS NULL))))) OR (((((((NEW.`status`) IN ('failed', 'expired'))) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`failure_code` IS NOT NULL))) AND (REGEXP_LIKE((NEW.`failure_code`), '^[a-z0-9_.-]{1,64}$', 'c'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallback_attempts_check1'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallback_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `destination_research_fallback_attempts_checks_update` BEFORE UPDATE ON `destination_research_fallback_attempts` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallback_attempts_attempt_number_check'; END IF;
IF (((NEW.`lease_expires_at` > NEW.`claimed_at`))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallback_attempts_check'; END IF;
IF ((((((((((NEW.`status`) = 'running')) AND ((NEW.`completed_at` IS NULL))) AND ((NEW.`failure_code` IS NULL)))) OR (((((((NEW.`status`) = 'completed')) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`executing_at` IS NOT NULL))) AND ((NEW.`failure_code` IS NULL))))) OR (((((((NEW.`status`) IN ('failed', 'expired'))) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`failure_code` IS NOT NULL))) AND (REGEXP_LIKE((NEW.`failure_code`), '^[a-z0-9_.-]{1,64}$', 'c'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallback_attempts_check1'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallback_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `destination_research_fallbacks_checks_insert` BEFORE INSERT ON `destination_research_fallbacks` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_attempt_count_check'; END IF;
IF (((NEW.`window_started_at` < NEW.`window_ended_at`))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check'; END IF;
IF (((((((((((NEW.`status`) = 'running')) AND ((NEW.`ownership_token` IS NOT NULL))) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` > NEW.`claimed_at`)))) OR ((((((((NEW.`status`) <> 'running')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check1'; END IF;
IF ((((((NEW.`status`) = 'retry_wait')) = ((NEW.`retry_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check2'; END IF;
IF ((((((NEW.`status`) IN ('completed', 'exhausted'))) = ((NEW.`completed_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check3'; END IF;
IF ((((((NEW.`status`) = 'exhausted')) = ((NEW.`failure_count` = 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check4'; END IF;
IF (((((NEW.`claimed_at` IS NULL)) OR ((NEW.`claimed_at` >= NEW.`authorized_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check5'; END IF;
IF (((((NEW.`executing_at` IS NULL)) OR ((((NEW.`executing_at` >= NEW.`claimed_at`)) AND ((NEW.`executing_at` < NEW.`lease_expires_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check6'; END IF;
IF (((((NEW.`completed_at` IS NULL)) OR ((NEW.`completed_at` >= NEW.`authorized_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check7'; END IF;
IF (((((NEW.`failure_count` >= 0)) AND ((NEW.`failure_count` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_failure_count_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_status_check'; END IF;
END$$

CREATE TRIGGER `destination_research_fallbacks_checks_update` BEFORE UPDATE ON `destination_research_fallbacks` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_attempt_count_check'; END IF;
IF (((NEW.`window_started_at` < NEW.`window_ended_at`))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check'; END IF;
IF (((((((((((NEW.`status`) = 'running')) AND ((NEW.`ownership_token` IS NOT NULL))) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` > NEW.`claimed_at`)))) OR ((((((((NEW.`status`) <> 'running')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check1'; END IF;
IF ((((((NEW.`status`) = 'retry_wait')) = ((NEW.`retry_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check2'; END IF;
IF ((((((NEW.`status`) IN ('completed', 'exhausted'))) = ((NEW.`completed_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check3'; END IF;
IF ((((((NEW.`status`) = 'exhausted')) = ((NEW.`failure_count` = 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check4'; END IF;
IF (((((NEW.`claimed_at` IS NULL)) OR ((NEW.`claimed_at` >= NEW.`authorized_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check5'; END IF;
IF (((((NEW.`executing_at` IS NULL)) OR ((((NEW.`executing_at` >= NEW.`claimed_at`)) AND ((NEW.`executing_at` < NEW.`lease_expires_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check6'; END IF;
IF (((((NEW.`completed_at` IS NULL)) OR ((NEW.`completed_at` >= NEW.`authorized_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_check7'; END IF;
IF (((((NEW.`failure_count` >= 0)) AND ((NEW.`failure_count` <= 3))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_failure_count_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallbacks_status_check'; END IF;
END$$

CREATE TRIGGER `destination_research_finalizations_checks_insert` BEFORE INSERT ON `destination_research_finalizations` FOR EACH ROW
BEGIN
IF (((NEW.`next_research_at` = ((NEW.`completed_at` + INTERVAL 3 DAY))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_check'; END IF;
IF (((NEW.`meaningful_change_detected` = (((NEW.`status`) = 'succeeded_changed'))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_check1'; END IF;
IF (((app_json_type(NEW.`evidence_references`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_evidence_references_check'; END IF;
IF ((((NEW.`status`) IN ('succeeded_changed', 'succeeded_no_change')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_status_check'; END IF;
IF (((NEW.`usable_evidence_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_usable_evidence_count_check'; END IF;
IF (NEW.`meaningful_change_detected` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_meaningful_change_detected_boolean'; END IF;
END$$

CREATE TRIGGER `destination_research_finalizations_checks_update` BEFORE UPDATE ON `destination_research_finalizations` FOR EACH ROW
BEGIN
IF (((NEW.`next_research_at` = ((NEW.`completed_at` + INTERVAL 3 DAY))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_check'; END IF;
IF (((NEW.`meaningful_change_detected` = (((NEW.`status`) = 'succeeded_changed'))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_check1'; END IF;
IF (((app_json_type(NEW.`evidence_references`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_evidence_references_check'; END IF;
IF ((((NEW.`status`) IN ('succeeded_changed', 'succeeded_no_change')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_status_check'; END IF;
IF (((NEW.`usable_evidence_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_usable_evidence_count_check'; END IF;
IF (NEW.`meaningful_change_detected` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_finalizations_meaningful_change_detected_boolean'; END IF;
END$$

CREATE TRIGGER `destination_research_recoveries_checks_insert` BEFORE INSERT ON `destination_research_recoveries` FOR EACH ROW
BEGIN
IF (((((CHAR_LENGTH(NEW.`reason`) >= 10)) AND ((CHAR_LENGTH(NEW.`reason`) <= 1000))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_recoveries_reason_check'; END IF;
END$$

CREATE TRIGGER `destination_research_recoveries_checks_update` BEFORE UPDATE ON `destination_research_recoveries` FOR EACH ROW
BEGIN
IF (((((CHAR_LENGTH(NEW.`reason`) >= 10)) AND ((CHAR_LENGTH(NEW.`reason`) <= 1000))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_recoveries_reason_check'; END IF;
END$$

CREATE TRIGGER `destination_research_runs_checks_insert` BEFORE INSERT ON `destination_research_runs` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) <> 'awaiting_verification')) OR (((((((NEW.`usable_evidence_count` IS NULL)) AND ((NEW.`meaningful_change_detected` IS NULL))) AND ((NEW.`evidence_references` IS NULL))) AND ((NEW.`failure_code` IS NULL))) AND ((NEW.`failure_message` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_handoff'; END IF;
IF ((((NEW.`research_mode`) IN ('initial', 'recurring', 'retry', 'recovery')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_mode'; END IF;
IF (((((((((((((((NEW.`primary_usable_evidence_count` IS NULL)) OR ((NEW.`primary_usable_evidence_count` >= 0)))) AND ((((NEW.`usable_evidence_count` IS NULL)) OR ((NEW.`usable_evidence_count` >= 0))))) AND ((((NEW.`meaningful_change_detected` IS NOT TRUE)) OR ((((NEW.`usable_evidence_count` IS NOT NULL)) AND ((NEW.`usable_evidence_count` > 0))))))) AND (((((((NEW.`status`) = 'running')) AND ((NEW.`completed_at` IS NULL)))) OR (((((NEW.`status`) <> 'running')) AND ((NEW.`completed_at` IS NOT NULL))))))) AND (((((NEW.`status`) NOT IN ('succeeded_changed', 'succeeded_no_change'))) OR (((((NEW.`usable_evidence_count` IS NOT NULL)) AND ((NEW.`meaningful_change_detected` IS NOT NULL))) AND ((NEW.`primary_usable_evidence_count` IS NOT NULL))))))) AND (((((NEW.`status`) <> 'succeeded_changed')) OR ((((NEW.`usable_evidence_count` > 0)) AND NEW.`meaningful_change_detected`))))) AND (((((NEW.`status`) <> 'succeeded_no_change')) OR ((NOT NEW.`meaningful_change_detected`))))) AND (((((NEW.`status`) NOT IN ('failed', 'deferred', 'expired'))) OR ((((NEW.`usable_evidence_count` IS NULL)) AND ((NEW.`meaningful_change_detected` IS NULL))))))) AND (((((((NEW.`fallback_started_at` IS NULL)) AND ((NEW.`fallback_window_started_at` IS NULL))) AND ((NEW.`fallback_window_ended_at` IS NULL)))) OR ((((((((((NEW.`fallback_started_at` IS NOT NULL)) AND ((NEW.`fallback_window_started_at` IS NOT NULL))) AND ((NEW.`fallback_window_ended_at` IS NOT NULL))) AND ((NEW.`primary_usable_evidence_count` IS NOT NULL))) AND ((NEW.`primary_usable_evidence_count` = 0))) AND ((NEW.`primary_provider` IS NOT NULL))) AND ((NEW.`fallback_window_started_at` < NEW.`window_started_at`))) AND ((NEW.`fallback_window_ended_at` = NEW.`window_ended_at`))))))) AND ((((NEW.`completed_at` IS NULL)) OR ((NEW.`completed_at` >= NEW.`started_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_result'; END IF;
IF (((((((((NEW.`research_scope`) = 'baseline')) AND ((NEW.`window_started_at` IS NULL))) AND ((NEW.`fallback_started_at` IS NULL)))) OR ((((((NEW.`research_scope`) = 'recent_changes')) AND ((NEW.`window_started_at` IS NOT NULL))) AND ((NEW.`window_started_at` < NEW.`window_ended_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_scope'; END IF;
IF ((((NEW.`status`) IN ('running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred', 'expired', 'awaiting_verification', 'superseded')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_status'; END IF;
IF ((((((((((((((((((NEW.`status`) = 'superseded')) AND ((NEW.`superseded_by_discovery_id` IS NOT NULL))) AND ((NEW.`superseded_from_status` IS NOT NULL))) AND (((NEW.`superseded_from_status`) IN ('running', 'awaiting_verification')))) AND ((NEW.`superseded_at` IS NOT NULL))) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`superseded_at` >= NEW.`completed_at`))) AND ((NEW.`usable_evidence_count` IS NULL))) AND ((NEW.`meaningful_change_detected` IS NULL))) AND ((NEW.`evidence_references` IS NULL))) AND ((NEW.`failure_code` IS NULL))) AND ((NEW.`failure_message` IS NULL)))) OR (((((((NEW.`status`) <> 'superseded')) AND ((NEW.`superseded_by_discovery_id` IS NULL))) AND ((NEW.`superseded_from_status` IS NULL))) AND ((NEW.`superseded_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_supersession'; END IF;
IF (NEW.`meaningful_change_detected` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_runs_meaningful_change_detected_boolean'; END IF;
END$$

CREATE TRIGGER `destination_research_runs_checks_update` BEFORE UPDATE ON `destination_research_runs` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) <> 'awaiting_verification')) OR (((((((NEW.`usable_evidence_count` IS NULL)) AND ((NEW.`meaningful_change_detected` IS NULL))) AND ((NEW.`evidence_references` IS NULL))) AND ((NEW.`failure_code` IS NULL))) AND ((NEW.`failure_message` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_handoff'; END IF;
IF ((((NEW.`research_mode`) IN ('initial', 'recurring', 'retry', 'recovery')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_mode'; END IF;
IF (((((((((((((((NEW.`primary_usable_evidence_count` IS NULL)) OR ((NEW.`primary_usable_evidence_count` >= 0)))) AND ((((NEW.`usable_evidence_count` IS NULL)) OR ((NEW.`usable_evidence_count` >= 0))))) AND ((((NEW.`meaningful_change_detected` IS NOT TRUE)) OR ((((NEW.`usable_evidence_count` IS NOT NULL)) AND ((NEW.`usable_evidence_count` > 0))))))) AND (((((((NEW.`status`) = 'running')) AND ((NEW.`completed_at` IS NULL)))) OR (((((NEW.`status`) <> 'running')) AND ((NEW.`completed_at` IS NOT NULL))))))) AND (((((NEW.`status`) NOT IN ('succeeded_changed', 'succeeded_no_change'))) OR (((((NEW.`usable_evidence_count` IS NOT NULL)) AND ((NEW.`meaningful_change_detected` IS NOT NULL))) AND ((NEW.`primary_usable_evidence_count` IS NOT NULL))))))) AND (((((NEW.`status`) <> 'succeeded_changed')) OR ((((NEW.`usable_evidence_count` > 0)) AND NEW.`meaningful_change_detected`))))) AND (((((NEW.`status`) <> 'succeeded_no_change')) OR ((NOT NEW.`meaningful_change_detected`))))) AND (((((NEW.`status`) NOT IN ('failed', 'deferred', 'expired'))) OR ((((NEW.`usable_evidence_count` IS NULL)) AND ((NEW.`meaningful_change_detected` IS NULL))))))) AND (((((((NEW.`fallback_started_at` IS NULL)) AND ((NEW.`fallback_window_started_at` IS NULL))) AND ((NEW.`fallback_window_ended_at` IS NULL)))) OR ((((((((((NEW.`fallback_started_at` IS NOT NULL)) AND ((NEW.`fallback_window_started_at` IS NOT NULL))) AND ((NEW.`fallback_window_ended_at` IS NOT NULL))) AND ((NEW.`primary_usable_evidence_count` IS NOT NULL))) AND ((NEW.`primary_usable_evidence_count` = 0))) AND ((NEW.`primary_provider` IS NOT NULL))) AND ((NEW.`fallback_window_started_at` < NEW.`window_started_at`))) AND ((NEW.`fallback_window_ended_at` = NEW.`window_ended_at`))))))) AND ((((NEW.`completed_at` IS NULL)) OR ((NEW.`completed_at` >= NEW.`started_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_result'; END IF;
IF (((((((((NEW.`research_scope`) = 'baseline')) AND ((NEW.`window_started_at` IS NULL))) AND ((NEW.`fallback_started_at` IS NULL)))) OR ((((((NEW.`research_scope`) = 'recent_changes')) AND ((NEW.`window_started_at` IS NOT NULL))) AND ((NEW.`window_started_at` < NEW.`window_ended_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_scope'; END IF;
IF ((((NEW.`status`) IN ('running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred', 'expired', 'awaiting_verification', 'superseded')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_status'; END IF;
IF ((((((((((((((((((NEW.`status`) = 'superseded')) AND ((NEW.`superseded_by_discovery_id` IS NOT NULL))) AND ((NEW.`superseded_from_status` IS NOT NULL))) AND (((NEW.`superseded_from_status`) IN ('running', 'awaiting_verification')))) AND ((NEW.`superseded_at` IS NOT NULL))) AND ((NEW.`completed_at` IS NOT NULL))) AND ((NEW.`superseded_at` >= NEW.`completed_at`))) AND ((NEW.`usable_evidence_count` IS NULL))) AND ((NEW.`meaningful_change_detected` IS NULL))) AND ((NEW.`evidence_references` IS NULL))) AND ((NEW.`failure_code` IS NULL))) AND ((NEW.`failure_message` IS NULL)))) OR (((((((NEW.`status`) <> 'superseded')) AND ((NEW.`superseded_by_discovery_id` IS NULL))) AND ((NEW.`superseded_from_status` IS NULL))) AND ((NEW.`superseded_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_run_supersession'; END IF;
IF (NEW.`meaningful_change_detected` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_runs_meaningful_change_detected_boolean'; END IF;
END$$

CREATE TRIGGER `destination_research_states_checks_insert` BEFORE INSERT ON `destination_research_states` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) <> 'awaiting_assessment')) OR (((((NEW.`run_token` IS NULL)) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`retry_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint assessment_wait_releases_ownership'; END IF;
IF ((((((NEW.`status`) = 'awaiting_assessment')) = ((NEW.`assessment_verification_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_assessment_identity'; END IF;
IF (((NEW.`consecutive_unsuccessful_cycles` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_attempts_nonnegative'; END IF;
IF (((NEW.`failure_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_failure_count'; END IF;
IF ((((NEW.`fallback_status`) IN ('not_evaluated', 'not_eligible', 'eligible', 'executed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallback'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred', 'awaiting_verification', 'awaiting_assessment', 'awaiting_fallback')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_status'; END IF;
IF ((((((NEW.`status`) <> 'awaiting_verification')) OR (((((NEW.`run_token` IS NULL)) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`retry_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_wait_releases_ownership'; END IF;
IF ((((((((NEW.`status`) <> 'awaiting_fallback')) OR ((((((NEW.`fallback_execution_id` IS NOT NULL)) AND ((NEW.`run_token` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`retry_at` IS NULL)))))) AND ((((NEW.`fallback_execution_id` IS NULL)) OR (((NEW.`status`) IN ('awaiting_fallback', 'awaiting_verification', 'awaiting_assessment')))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint fallback_state_shape'; END IF;
END$$

CREATE TRIGGER `destination_research_states_checks_update` BEFORE UPDATE ON `destination_research_states` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) <> 'awaiting_assessment')) OR (((((NEW.`run_token` IS NULL)) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`retry_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint assessment_wait_releases_ownership'; END IF;
IF ((((((NEW.`status`) = 'awaiting_assessment')) = ((NEW.`assessment_verification_id` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_assessment_identity'; END IF;
IF (((NEW.`consecutive_unsuccessful_cycles` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_attempts_nonnegative'; END IF;
IF (((NEW.`failure_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_failure_count'; END IF;
IF ((((NEW.`fallback_status`) IN ('not_evaluated', 'not_eligible', 'eligible', 'executed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_fallback'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred', 'awaiting_verification', 'awaiting_assessment', 'awaiting_fallback')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_status'; END IF;
IF ((((((NEW.`status`) <> 'awaiting_verification')) OR (((((NEW.`run_token` IS NULL)) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`retry_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_research_wait_releases_ownership'; END IF;
IF ((((((((NEW.`status`) <> 'awaiting_fallback')) OR ((((((NEW.`fallback_execution_id` IS NOT NULL)) AND ((NEW.`run_token` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`retry_at` IS NULL)))))) AND ((((NEW.`fallback_execution_id` IS NULL)) OR (((NEW.`status`) IN ('awaiting_fallback', 'awaiting_verification', 'awaiting_assessment')))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint fallback_state_shape'; END IF;
END$$

CREATE TRIGGER `destination_source_evidence_checks_insert` BEFORE INSERT ON `destination_source_evidence` FOR EACH ROW
BEGIN
IF (((NEW.`candidate_index` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_candidate_index_check'; END IF;
IF ((((NEW.`url_hash`) = SHA2((NEW.`canonical_url`), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check'; END IF;
IF ((((((NEW.`verification_status`) = 'rejected')) = ((NEW.`rejection_reason` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check1'; END IF;
IF ((((((NEW.`verification_status`) <> 'verified')) OR ((((((((NEW.`fetch_status`) = 'fetched')) AND ((NEW.`content_fingerprint` IS NOT NULL))) AND (((NEW.`geography_status`) = 'confirmed'))) AND ((NEW.`geography_support` IS NOT NULL))) AND (((NEW.`window_status`) IN ('baseline_current', 'within_window')))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check2'; END IF;
IF (((((NEW.`published_at` IS NULL)) = ((NEW.`publication_support` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check3'; END IF;
IF (((((NEW.`source_updated_at` IS NULL)) = ((NEW.`update_support` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check4'; END IF;
IF (((((NEW.`published_at` IS NULL)) OR ((NEW.`published_at` <= NEW.`verified_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check5'; END IF;
IF (((((NEW.`source_updated_at` IS NULL)) OR ((NEW.`source_updated_at` <= NEW.`verified_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check6'; END IF;
IF (((((NEW.`fetched_at` IS NULL)) OR ((NEW.`fetched_at` <= NEW.`verified_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check7'; END IF;
IF ((REGEXP_LIKE(NEW.`content_fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_content_fingerprint_check'; END IF;
IF ((((NEW.`fetch_status`) IN ('fetched', 'unsupported', 'invalid', 'unavailable')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_fetch_status_check'; END IF;
IF ((((NEW.`geography_status`) IN ('confirmed', 'probable', 'ambiguous', 'mismatch', 'unknown')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_geography_status_check'; END IF;
IF ((((NEW.`rejection_reason`) IN ('empty_content', 'unsupported_source', 'fetch_url_too_long', 'geography_mismatch', 'geography_unconfirmed', 'outside_research_window', 'insufficient_event_timing', 'no_supported_atomic_claim', 'invalid_candidate', 'duplicate_source', 'duplicate_content', 'source_unavailable')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_rejection_reason_check'; END IF;
IF ((((NEW.`representation`) IN ('persisted_web_fetch_extract', 'anthropic_web_fetch', 'invalid_candidate')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_representation_check'; END IF;
IF ((((NEW.`verification_status`) IN ('verified', 'rejected')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_verification_status_check'; END IF;
IF ((((NEW.`verifier_version`) = 'extractive_v1'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_verifier_version_check'; END IF;
IF ((((NEW.`window_status`) IN ('baseline_current', 'within_window', 'outside_window', 'unknown')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_window_status_check'; END IF;
END$$

CREATE TRIGGER `destination_source_evidence_checks_update` BEFORE UPDATE ON `destination_source_evidence` FOR EACH ROW
BEGIN
IF (((NEW.`candidate_index` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_candidate_index_check'; END IF;
IF ((((NEW.`url_hash`) = SHA2((NEW.`canonical_url`), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check'; END IF;
IF ((((((NEW.`verification_status`) = 'rejected')) = ((NEW.`rejection_reason` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check1'; END IF;
IF ((((((NEW.`verification_status`) <> 'verified')) OR ((((((((NEW.`fetch_status`) = 'fetched')) AND ((NEW.`content_fingerprint` IS NOT NULL))) AND (((NEW.`geography_status`) = 'confirmed'))) AND ((NEW.`geography_support` IS NOT NULL))) AND (((NEW.`window_status`) IN ('baseline_current', 'within_window')))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check2'; END IF;
IF (((((NEW.`published_at` IS NULL)) = ((NEW.`publication_support` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check3'; END IF;
IF (((((NEW.`source_updated_at` IS NULL)) = ((NEW.`update_support` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check4'; END IF;
IF (((((NEW.`published_at` IS NULL)) OR ((NEW.`published_at` <= NEW.`verified_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check5'; END IF;
IF (((((NEW.`source_updated_at` IS NULL)) OR ((NEW.`source_updated_at` <= NEW.`verified_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check6'; END IF;
IF (((((NEW.`fetched_at` IS NULL)) OR ((NEW.`fetched_at` <= NEW.`verified_at`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_check7'; END IF;
IF ((REGEXP_LIKE(NEW.`content_fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_content_fingerprint_check'; END IF;
IF ((((NEW.`fetch_status`) IN ('fetched', 'unsupported', 'invalid', 'unavailable')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_fetch_status_check'; END IF;
IF ((((NEW.`geography_status`) IN ('confirmed', 'probable', 'ambiguous', 'mismatch', 'unknown')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_geography_status_check'; END IF;
IF ((((NEW.`rejection_reason`) IN ('empty_content', 'unsupported_source', 'fetch_url_too_long', 'geography_mismatch', 'geography_unconfirmed', 'outside_research_window', 'insufficient_event_timing', 'no_supported_atomic_claim', 'invalid_candidate', 'duplicate_source', 'duplicate_content', 'source_unavailable')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_rejection_reason_check'; END IF;
IF ((((NEW.`representation`) IN ('persisted_web_fetch_extract', 'anthropic_web_fetch', 'invalid_candidate')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_representation_check'; END IF;
IF ((((NEW.`verification_status`) IN ('verified', 'rejected')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_verification_status_check'; END IF;
IF ((((NEW.`verifier_version`) = 'extractive_v1'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_verifier_version_check'; END IF;
IF ((((NEW.`window_status`) IN ('baseline_current', 'within_window', 'outside_window', 'unknown')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_source_evidence_window_status_check'; END IF;
END$$

CREATE TRIGGER `destination_timely_candidates_checks_insert` BEFORE INSERT ON `destination_timely_candidates` FOR EACH ROW
BEGIN
IF (((((CHAR_LENGTH(NEW.`url`) >= 12)) AND ((CHAR_LENGTH(NEW.`url`) <= 2048))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_candidates_url_check'; END IF;
END$$

CREATE TRIGGER `destination_timely_candidates_checks_update` BEFORE UPDATE ON `destination_timely_candidates` FOR EACH ROW
BEGIN
IF (((((CHAR_LENGTH(NEW.`url`) >= 12)) AND ((CHAR_LENGTH(NEW.`url`) <= 2048))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_candidates_url_check'; END IF;
END$$

CREATE TRIGGER `destination_timely_checks_checks_insert` BEFORE INSERT ON `destination_timely_checks` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) <> 'verified')) OR (((((NEW.`page_text` IS NOT NULL)) AND ((NEW.`fetched_at` IS NOT NULL))) AND ((NEW.`page_hash` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_checks_check'; END IF;
IF (((((app_json_type(NEW.`items`) = 'array')) AND ((JSON_LENGTH(NEW.`items`) <= 6))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_checks_items_check'; END IF;
IF (((OCTET_LENGTH(NEW.`page_text`) <= 65536))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_checks_page_text_check'; END IF;
IF ((((NEW.`status`) IN ('verified', 'unavailable', 'rejected')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_checks_status_check'; END IF;
END$$

CREATE TRIGGER `destination_timely_checks_checks_update` BEFORE UPDATE ON `destination_timely_checks` FOR EACH ROW
BEGIN
IF ((((((NEW.`status`) <> 'verified')) OR (((((NEW.`page_text` IS NOT NULL)) AND ((NEW.`fetched_at` IS NOT NULL))) AND ((NEW.`page_hash` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_checks_check'; END IF;
IF (((((app_json_type(NEW.`items`) = 'array')) AND ((JSON_LENGTH(NEW.`items`) <= 6))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_checks_items_check'; END IF;
IF (((OCTET_LENGTH(NEW.`page_text`) <= 65536))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_checks_page_text_check'; END IF;
IF ((((NEW.`status`) IN ('verified', 'unavailable', 'rejected')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_checks_status_check'; END IF;
END$$

CREATE TRIGGER `destination_timely_editorials_checks_insert` BEFORE INSERT ON `destination_timely_editorials` FOR EACH ROW
BEGIN
IF (((((NEW.`attempts` >= 0)) AND ((NEW.`attempts` <= 2))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((((NEW.`ownership_token` IS NOT NULL)) AND ((NEW.`lease_expires_at` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_check'; END IF;
IF ((((((((((NEW.`status`) = 'ready')) AND ((NEW.`section` IS NOT NULL))) AND ((NEW.`verification` IS NOT NULL))) AND ((NEW.`body_hash` IS NOT NULL)))) OR (((((((NEW.`status`) <> 'ready')) AND ((NEW.`section` IS NULL))) AND ((NEW.`verification` IS NULL))) AND ((NEW.`body_hash` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_check1'; END IF;
IF (((((app_json_type(NEW.`evidence`) = 'array')) AND ((((JSON_LENGTH(NEW.`evidence`) >= 1)) AND ((JSON_LENGTH(NEW.`evidence`) <= 3))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_evidence_check'; END IF;
IF (((OCTET_LENGTH(app_json_text((NEW.`section`))) <= 16000))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_section_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'ready', 'failed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_status_check'; END IF;
END$$

CREATE TRIGGER `destination_timely_editorials_checks_update` BEFORE UPDATE ON `destination_timely_editorials` FOR EACH ROW
BEGIN
IF (((((NEW.`attempts` >= 0)) AND ((NEW.`attempts` <= 2))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((((NEW.`ownership_token` IS NOT NULL)) AND ((NEW.`lease_expires_at` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_check'; END IF;
IF ((((((((((NEW.`status`) = 'ready')) AND ((NEW.`section` IS NOT NULL))) AND ((NEW.`verification` IS NOT NULL))) AND ((NEW.`body_hash` IS NOT NULL)))) OR (((((((NEW.`status`) <> 'ready')) AND ((NEW.`section` IS NULL))) AND ((NEW.`verification` IS NULL))) AND ((NEW.`body_hash` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_check1'; END IF;
IF (((((app_json_type(NEW.`evidence`) = 'array')) AND ((((JSON_LENGTH(NEW.`evidence`) >= 1)) AND ((JSON_LENGTH(NEW.`evidence`) <= 3))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_evidence_check'; END IF;
IF (((OCTET_LENGTH(app_json_text((NEW.`section`))) <= 16000))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_section_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'ready', 'failed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_editorials_status_check'; END IF;
END$$

CREATE TRIGGER `destination_timely_runs_checks_insert` BEFORE INSERT ON `destination_timely_runs` FOR EACH ROW
BEGIN
IF (((((NEW.`revision` >= 1)) AND ((NEW.`revision` <= 2))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_runs_revision_check'; END IF;
IF (((app_json_type(NEW.`scope`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_runs_scope_check'; END IF;
END$$

CREATE TRIGGER `destination_timely_runs_checks_update` BEFORE UPDATE ON `destination_timely_runs` FOR EACH ROW
BEGIN
IF (((((NEW.`revision` >= 1)) AND ((NEW.`revision` <= 2))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_runs_revision_check'; END IF;
IF (((app_json_type(NEW.`scope`) = 'object'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_runs_scope_check'; END IF;
END$$

CREATE TRIGGER `destination_timely_tasks_checks_insert` BEFORE INSERT ON `destination_timely_tasks` FOR EACH ROW
BEGIN
IF (((((NEW.`attempts` >= 0)) AND ((NEW.`attempts` <= 2))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_tasks_attempts_check'; END IF;
IF ((((((NEW.`kind`) = 'discovery')) = (((NEW.`url`) = ''))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_tasks_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((((NEW.`ownership_token` IS NOT NULL)) AND ((NEW.`lease_expires_at` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_tasks_check1'; END IF;
IF ((((NEW.`kind`) IN ('discovery', 'page')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_tasks_kind_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'completed', 'failed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_tasks_status_check'; END IF;
END$$

CREATE TRIGGER `destination_timely_tasks_checks_update` BEFORE UPDATE ON `destination_timely_tasks` FOR EACH ROW
BEGIN
IF (((((NEW.`attempts` >= 0)) AND ((NEW.`attempts` <= 2))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_tasks_attempts_check'; END IF;
IF ((((((NEW.`kind`) = 'discovery')) = (((NEW.`url`) = ''))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_tasks_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((((NEW.`ownership_token` IS NOT NULL)) AND ((NEW.`lease_expires_at` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_tasks_check1'; END IF;
IF ((((NEW.`kind`) IN ('discovery', 'page')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_tasks_kind_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'completed', 'failed')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destination_timely_tasks_status_check'; END IF;
END$$

CREATE TRIGGER `destinations_checks_insert` BEFORE INSERT ON `destinations` FOR EACH ROW
BEGIN
IF (NEW.`latitude` BETWEEN -90 AND 90) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destinations_latitude_bounds'; END IF;
IF (NEW.`longitude` BETWEEN -180 AND 180) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destinations_longitude_bounds'; END IF;
END$$

CREATE TRIGGER `destinations_checks_update` BEFORE UPDATE ON `destinations` FOR EACH ROW
BEGIN
IF (NEW.`latitude` BETWEEN -90 AND 90) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destinations_latitude_bounds'; END IF;
IF (NEW.`longitude` BETWEEN -180 AND 180) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint destinations_longitude_bounds'; END IF;
END$$

CREATE TRIGGER `evidence_provider_cooldowns_checks_insert` BEFORE INSERT ON `evidence_provider_cooldowns` FOR EACH ROW
BEGIN
IF ((((NEW.`provider`) = 'anthropic'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint evidence_provider_cooldowns_provider_check'; END IF;
END$$

CREATE TRIGGER `evidence_provider_cooldowns_checks_update` BEFORE UPDATE ON `evidence_provider_cooldowns` FOR EACH ROW
BEGIN
IF ((((NEW.`provider`) = 'anthropic'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint evidence_provider_cooldowns_provider_check'; END IF;
END$$

CREATE TRIGGER `property_ingestion_events_checks_insert` BEFORE INSERT ON `property_ingestion_events` FOR EACH ROW
BEGIN
IF ((((NEW.`ingestion_outcome`) IN ('created', 'updated', 'unchanged')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_ingestion_outcome_check'; END IF;
IF ((REGEXP_LIKE(NEW.`payload_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_ingestion_payload_hash_check'; END IF;
END$$

CREATE TRIGGER `property_ingestion_events_checks_update` BEFORE UPDATE ON `property_ingestion_events` FOR EACH ROW
BEGIN
IF ((((NEW.`ingestion_outcome`) IN ('created', 'updated', 'unchanged')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_ingestion_outcome_check'; END IF;
IF ((REGEXP_LIKE(NEW.`payload_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_ingestion_payload_hash_check'; END IF;
END$$

CREATE TRIGGER `property_location_resolutions_checks_insert` BEFORE INSERT ON `property_location_resolutions` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE(NEW.`source_location_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_location_resolution_hash_check'; END IF;
IF ((((((OCTET_LENGTH(NEW.`external_place_id`) > 0)) AND ((OCTET_LENGTH(NEW.`external_place_id`) <= 262144))) AND (NOT REGEXP_LIKE(NEW.`external_place_id`, '[[:cntrl:]]', 'c'))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_location_resolution_place_id_check'; END IF;
IF ((REGEXP_LIKE((NEW.`provider`), '^[a-z0-9_.-]{1,50}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_location_resolution_provider_check'; END IF;
IF ((REGEXP_LIKE((NEW.`resolver_version`), '^[a-zA-Z0-9_.-]{1,64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_location_resolution_version_check'; END IF;
END$$

CREATE TRIGGER `property_location_resolutions_checks_update` BEFORE UPDATE ON `property_location_resolutions` FOR EACH ROW
BEGIN
IF ((REGEXP_LIKE(NEW.`source_location_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_location_resolution_hash_check'; END IF;
IF ((((((OCTET_LENGTH(NEW.`external_place_id`) > 0)) AND ((OCTET_LENGTH(NEW.`external_place_id`) <= 262144))) AND (NOT REGEXP_LIKE(NEW.`external_place_id`, '[[:cntrl:]]', 'c'))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_location_resolution_place_id_check'; END IF;
IF ((REGEXP_LIKE((NEW.`provider`), '^[a-z0-9_.-]{1,50}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_location_resolution_provider_check'; END IF;
IF ((REGEXP_LIKE((NEW.`resolver_version`), '^[a-zA-Z0-9_.-]{1,64}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_location_resolution_version_check'; END IF;
END$$

CREATE TRIGGER `property_snapshots_checks_insert` BEFORE INSERT ON `property_snapshots` FOR EACH ROW
BEGIN
IF (NEW.`is_current` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_snapshots_is_current_boolean'; END IF;
IF (NEW.`latitude` BETWEEN -90 AND 90) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_snapshots_latitude_bounds'; END IF;
IF (NEW.`longitude` BETWEEN -180 AND 180) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_snapshots_longitude_bounds'; END IF;
END$$

CREATE TRIGGER `property_snapshots_checks_update` BEFORE UPDATE ON `property_snapshots` FOR EACH ROW
BEGIN
IF (NEW.`is_current` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_snapshots_is_current_boolean'; END IF;
IF (NEW.`latitude` BETWEEN -90 AND 90) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_snapshots_latitude_bounds'; END IF;
IF (NEW.`longitude` BETWEEN -180 AND 180) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint property_snapshots_longitude_bounds'; END IF;
END$$

CREATE TRIGGER `provider_calls_checks_insert` BEFORE INSERT ON `provider_calls` FOR EACH ROW
BEGIN
IF (((NEW.`input_tokens` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_calls_input_tokens_check'; END IF;
IF (((NEW.`output_tokens` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_calls_output_tokens_check'; END IF;
IF (((NEW.`reserved_tokens` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_calls_reserved_tokens_check'; END IF;
IF ((REGEXP_LIKE((NEW.`route`), '^[a-z_]{1,32}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_calls_route_check'; END IF;
END$$

CREATE TRIGGER `provider_calls_checks_update` BEFORE UPDATE ON `provider_calls` FOR EACH ROW
BEGIN
IF (((NEW.`input_tokens` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_calls_input_tokens_check'; END IF;
IF (((NEW.`output_tokens` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_calls_output_tokens_check'; END IF;
IF (((NEW.`reserved_tokens` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_calls_reserved_tokens_check'; END IF;
IF ((REGEXP_LIKE((NEW.`route`), '^[a-z_]{1,32}$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_calls_route_check'; END IF;
END$$

CREATE TRIGGER `provider_usage_days_checks_insert` BEFORE INSERT ON `provider_usage_days` FOR EACH ROW
BEGIN
IF (((NEW.`calls` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_usage_days_calls_check'; END IF;
IF (((NEW.`reserved_tokens` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_usage_days_reserved_tokens_check'; END IF;
IF (((NEW.`used_tokens` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_usage_days_used_tokens_check'; END IF;
END$$

CREATE TRIGGER `provider_usage_days_checks_update` BEFORE UPDATE ON `provider_usage_days` FOR EACH ROW
BEGIN
IF (((NEW.`calls` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_usage_days_calls_check'; END IF;
IF (((NEW.`reserved_tokens` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_usage_days_reserved_tokens_check'; END IF;
IF (((NEW.`used_tokens` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint provider_usage_days_used_tokens_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_attempts_checks_insert` BEFORE INSERT ON `seo_content_plan_attempts` FOR EACH ROW
BEGIN
IF (((((((((((NEW.`status`) IN ('running', 'completed'))) AND ((NEW.`reason_code` IS NULL)))) OR (((((NEW.`status`) = 'expired')) AND (((NEW.`reason_code`) = 'lease_expired'))))) OR (((((NEW.`status`) = 'failed')) AND (((NEW.`reason_code`) IN ('worker_failed', 'dispatch_failed', 'planner_unavailable', 'planner_configuration', 'planner_rate_limited', 'planner_timeout', 'planner_invalid_response', 'planner_upstream_unavailable', 'planner_response_too_large')))))) OR (((((NEW.`status`) = 'deferred')) AND (((NEW.`reason_code`) IN ('feature_disabled', 'policy_unavailable', 'locale_policy_unavailable', 'target_locale_unavailable', 'content_type_disabled', 'inventory_unavailable', 'inventory_changed', 'policy_changed', 'destination_unavailable', 'target_unavailable', 'target_identity_changed', 'singleton_conflict', 'slug_collision', 'unsafe_source_data')))))) OR (((((NEW.`status`) = 'discarded')) AND (((NEW.`reason_code`) IN ('feature_disabled', 'inventory_changed', 'policy_changed')))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_attempt_reason_semantics'; END IF;
IF (((NEW.`attempt_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_attempt_number_check'; END IF;
IF (((((NEW.`lease_expires_at` > NEW.`claimed_at`)) AND ((NEW.`lease_expires_at` <= ((NEW.`claimed_at` + INTERVAL 300 SECOND))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((NEW.`completed_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check1'; END IF;
IF ((((((NEW.`status`) IN ('running', 'completed'))) = ((NEW.`reason_code` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check2'; END IF;
IF (((((NEW.`executing_at` IS NULL)) = ((NEW.`input_token` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check3'; END IF;
IF (((((NEW.`executing_at` IS NULL)) OR ((((NEW.`executing_at` >= NEW.`claimed_at`)) AND ((NEW.`executing_at` < NEW.`lease_expires_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check4'; END IF;
IF (((((NEW.`completed_at` IS NULL)) OR ((NEW.`completed_at` >= COALESCE(NEW.`executing_at`, NEW.`claimed_at`)))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check5'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired', 'deferred', 'discarded')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_attempts_checks_update` BEFORE UPDATE ON `seo_content_plan_attempts` FOR EACH ROW
BEGIN
IF (((((((((((NEW.`status`) IN ('running', 'completed'))) AND ((NEW.`reason_code` IS NULL)))) OR (((((NEW.`status`) = 'expired')) AND (((NEW.`reason_code`) = 'lease_expired'))))) OR (((((NEW.`status`) = 'failed')) AND (((NEW.`reason_code`) IN ('worker_failed', 'dispatch_failed', 'planner_unavailable', 'planner_configuration', 'planner_rate_limited', 'planner_timeout', 'planner_invalid_response', 'planner_upstream_unavailable', 'planner_response_too_large')))))) OR (((((NEW.`status`) = 'deferred')) AND (((NEW.`reason_code`) IN ('feature_disabled', 'policy_unavailable', 'locale_policy_unavailable', 'target_locale_unavailable', 'content_type_disabled', 'inventory_unavailable', 'inventory_changed', 'policy_changed', 'destination_unavailable', 'target_unavailable', 'target_identity_changed', 'singleton_conflict', 'slug_collision', 'unsafe_source_data')))))) OR (((((NEW.`status`) = 'discarded')) AND (((NEW.`reason_code`) IN ('feature_disabled', 'inventory_changed', 'policy_changed')))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_attempt_reason_semantics'; END IF;
IF (((NEW.`attempt_number` > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_attempt_number_check'; END IF;
IF (((((NEW.`lease_expires_at` > NEW.`claimed_at`)) AND ((NEW.`lease_expires_at` <= ((NEW.`claimed_at` + INTERVAL 300 SECOND))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check'; END IF;
IF ((((((NEW.`status`) = 'running')) = ((NEW.`completed_at` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check1'; END IF;
IF ((((((NEW.`status`) IN ('running', 'completed'))) = ((NEW.`reason_code` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check2'; END IF;
IF (((((NEW.`executing_at` IS NULL)) = ((NEW.`input_token` IS NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check3'; END IF;
IF (((((NEW.`executing_at` IS NULL)) OR ((((NEW.`executing_at` >= NEW.`claimed_at`)) AND ((NEW.`executing_at` < NEW.`lease_expires_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check4'; END IF;
IF (((((NEW.`completed_at` IS NULL)) OR ((NEW.`completed_at` >= COALESCE(NEW.`executing_at`, NEW.`claimed_at`)))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_check5'; END IF;
IF ((((NEW.`status`) IN ('running', 'completed', 'failed', 'expired', 'deferred', 'discarded')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_attempts_status_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_evaluations_checks_insert` BEFORE INSERT ON `seo_content_plan_evaluations` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_attempt_count_check'; END IF;
IF (((((((NEW.`max_failures` >= 1)) AND ((NEW.`max_failures` <= 5)))) AND ((NEW.`failure_count` <= NEW.`max_failures`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check'; END IF;
IF (((((((((((NEW.`status`) = 'running')) AND ((NEW.`ownership_token` IS NOT NULL))) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` > NEW.`claimed_at`)))) OR ((((((((NEW.`status`) <> 'running')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check1'; END IF;
IF ((((((NEW.`status`) IN ('retry_wait', 'inventory_wait', 'policy_wait', 'reconciliation_required'))) = ((NEW.`retry_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check2'; END IF;
IF ((((((NEW.`status`) IN ('completed', 'exhausted'))) = ((NEW.`completed_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check3'; END IF;
IF ((((((NEW.`status`) = 'exhausted')) = ((NEW.`failure_count` = NEW.`max_failures`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check4'; END IF;
IF ((((((NEW.`status`) = 'completed')) = ((NOT (NOT ((NEW.`reason_code`) <=> 'plan_created'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check5'; END IF;
IF (((((NEW.`executing_at` IS NULL)) OR ((((NEW.`executing_at` >= NEW.`claimed_at`)) AND ((NEW.`executing_at` < NEW.`lease_expires_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check6'; END IF;
IF (((NEW.`failure_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_failure_count_check'; END IF;
IF ((((NEW.`reason_code`) IN ('plan_created', 'feature_disabled', 'policy_unavailable', 'locale_policy_unavailable', 'target_locale_unavailable', 'content_type_disabled', 'inventory_unavailable', 'inventory_changed', 'policy_changed', 'destination_unavailable', 'target_unavailable', 'target_identity_changed', 'singleton_conflict', 'slug_collision', 'unsafe_source_data', 'lease_expired', 'worker_failed', 'dispatch_failed', 'planner_unavailable', 'planner_configuration', 'planner_rate_limited', 'planner_timeout', 'planner_invalid_response', 'planner_upstream_unavailable', 'planner_response_too_large')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_reason_code_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'inventory_wait', 'policy_wait', 'reconciliation_required', 'completed', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_status_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_evaluations_checks_update` BEFORE UPDATE ON `seo_content_plan_evaluations` FOR EACH ROW
BEGIN
IF (((NEW.`attempt_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_attempt_count_check'; END IF;
IF (((((((NEW.`max_failures` >= 1)) AND ((NEW.`max_failures` <= 5)))) AND ((NEW.`failure_count` <= NEW.`max_failures`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check'; END IF;
IF (((((((((((NEW.`status`) = 'running')) AND ((NEW.`ownership_token` IS NOT NULL))) AND ((NEW.`claimed_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` IS NOT NULL))) AND ((NEW.`lease_expires_at` > NEW.`claimed_at`)))) OR ((((((((NEW.`status`) <> 'running')) AND ((NEW.`ownership_token` IS NULL))) AND ((NEW.`claimed_at` IS NULL))) AND ((NEW.`lease_expires_at` IS NULL))) AND ((NEW.`executing_at` IS NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check1'; END IF;
IF ((((((NEW.`status`) IN ('retry_wait', 'inventory_wait', 'policy_wait', 'reconciliation_required'))) = ((NEW.`retry_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check2'; END IF;
IF ((((((NEW.`status`) IN ('completed', 'exhausted'))) = ((NEW.`completed_at` IS NOT NULL))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check3'; END IF;
IF ((((((NEW.`status`) = 'exhausted')) = ((NEW.`failure_count` = NEW.`max_failures`))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check4'; END IF;
IF ((((((NEW.`status`) = 'completed')) = ((NOT (NOT ((NEW.`reason_code`) <=> 'plan_created'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check5'; END IF;
IF (((((NEW.`executing_at` IS NULL)) OR ((((NEW.`executing_at` >= NEW.`claimed_at`)) AND ((NEW.`executing_at` < NEW.`lease_expires_at`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_check6'; END IF;
IF (((NEW.`failure_count` >= 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_failure_count_check'; END IF;
IF ((((NEW.`reason_code`) IN ('plan_created', 'feature_disabled', 'policy_unavailable', 'locale_policy_unavailable', 'target_locale_unavailable', 'content_type_disabled', 'inventory_unavailable', 'inventory_changed', 'policy_changed', 'destination_unavailable', 'target_unavailable', 'target_identity_changed', 'singleton_conflict', 'slug_collision', 'unsafe_source_data', 'lease_expired', 'worker_failed', 'dispatch_failed', 'planner_unavailable', 'planner_configuration', 'planner_rate_limited', 'planner_timeout', 'planner_invalid_response', 'planner_upstream_unavailable', 'planner_response_too_large')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_reason_code_check'; END IF;
IF ((((NEW.`status`) IN ('pending', 'running', 'retry_wait', 'inventory_wait', 'policy_wait', 'reconciliation_required', 'completed', 'exhausted')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_evaluations_status_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_faq_questions_checks_insert` BEFORE INSERT ON `seo_content_plan_faq_questions` FOR EACH ROW
BEGIN
IF (((app_json_type(NEW.`evidence_claim_ids`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_faq_questions_evidence_claim_ids_check'; END IF;
IF (((((NEW.`position` >= 0)) AND ((NEW.`position` <= 7))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_faq_questions_position_check'; END IF;
IF (((CHAR_LENGTH((NEW.`text`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_faq_questions_text_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_faq_questions_checks_update` BEFORE UPDATE ON `seo_content_plan_faq_questions` FOR EACH ROW
BEGIN
IF (((app_json_type(NEW.`evidence_claim_ids`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_faq_questions_evidence_claim_ids_check'; END IF;
IF (((((NEW.`position` >= 0)) AND ((NEW.`position` <= 7))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_faq_questions_position_check'; END IF;
IF (((CHAR_LENGTH((NEW.`text`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_faq_questions_text_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_sections_checks_insert` BEFORE INSERT ON `seo_content_plan_sections` FOR EACH ROW
BEGIN
IF (((((((NEW.`level` = 2)) AND ((NEW.`parent_position` IS NULL)))) OR (((((NEW.`level` = 3)) AND ((NEW.`parent_position` IS NOT NULL))) AND ((NEW.`parent_position` < NEW.`position`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_sections_check'; END IF;
IF (((app_json_type(NEW.`evidence_claim_ids`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_sections_evidence_claim_ids_check'; END IF;
IF (((NEW.`level` IN (2, 3)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_sections_level_check'; END IF;
IF (((((NEW.`position` >= 0)) AND ((NEW.`position` <= 59))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_sections_position_check'; END IF;
IF (((CHAR_LENGTH((NEW.`text`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_sections_text_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_sections_checks_update` BEFORE UPDATE ON `seo_content_plan_sections` FOR EACH ROW
BEGIN
IF (((((((NEW.`level` = 2)) AND ((NEW.`parent_position` IS NULL)))) OR (((((NEW.`level` = 3)) AND ((NEW.`parent_position` IS NOT NULL))) AND ((NEW.`parent_position` < NEW.`position`))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_sections_check'; END IF;
IF (((app_json_type(NEW.`evidence_claim_ids`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_sections_evidence_claim_ids_check'; END IF;
IF (((NEW.`level` IN (2, 3)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_sections_level_check'; END IF;
IF (((((NEW.`position` >= 0)) AND ((NEW.`position` <= 59))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_sections_position_check'; END IF;
IF (((CHAR_LENGTH((NEW.`text`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_sections_text_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_topics_checks_insert` BEFORE INSERT ON `seo_content_plan_topics` FOR EACH ROW
BEGIN
IF (((app_json_type(NEW.`evidence_claim_ids`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_topics_evidence_claim_ids_check'; END IF;
IF (((((NEW.`position` >= 0)) AND ((NEW.`position` <= 8))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_topics_position_check'; END IF;
IF (((CHAR_LENGTH((NEW.`text`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_topics_text_check'; END IF;
END$$

CREATE TRIGGER `seo_content_plan_topics_checks_update` BEFORE UPDATE ON `seo_content_plan_topics` FOR EACH ROW
BEGIN
IF (((app_json_type(NEW.`evidence_claim_ids`) = 'array'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_topics_evidence_claim_ids_check'; END IF;
IF (((((NEW.`position` >= 0)) AND ((NEW.`position` <= 8))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_topics_position_check'; END IF;
IF (((CHAR_LENGTH((NEW.`text`)) > 0))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plan_topics_text_check'; END IF;
END$$

CREATE TRIGGER `seo_content_planning_policies_checks_insert` BEFORE INSERT ON `seo_content_planning_policies` FOR EACH ROW
BEGIN
IF ((((NEW.`fingerprint`) = SHA2(app_json_text((NEW.`payload`)), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_planning_policies_check'; END IF;
IF (((((app_json_type(NEW.`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`payload`))) <= 32768))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_planning_policies_payload_check'; END IF;
END$$

CREATE TRIGGER `seo_content_planning_policies_checks_update` BEFORE UPDATE ON `seo_content_planning_policies` FOR EACH ROW
BEGIN
IF ((((NEW.`fingerprint`) = SHA2(app_json_text((NEW.`payload`)), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_planning_policies_check'; END IF;
IF (((((app_json_type(NEW.`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`payload`))) <= 32768))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_planning_policies_payload_check'; END IF;
END$$

CREATE TRIGGER `seo_content_planning_policy_state_checks_insert` BEFORE INSERT ON `seo_content_planning_policy_state` FOR EACH ROW
BEGIN
IF (NEW.`id`) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_planning_policy_state_id_check'; END IF;
IF (NEW.`id` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_planning_policy_state_id_boolean'; END IF;
END$$

CREATE TRIGGER `seo_content_planning_policy_state_checks_update` BEFORE UPDATE ON `seo_content_planning_policy_state` FOR EACH ROW
BEGIN
IF (NEW.`id`) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_planning_policy_state_id_check'; END IF;
IF (NEW.`id` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_planning_policy_state_id_boolean'; END IF;
END$$

CREATE TRIGGER `seo_content_plans_checks_insert` BEFORE INSERT ON `seo_content_plans` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('create', 'update')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_action_check'; END IF;
IF ((((NEW.`response_hash`) = SHA2(app_json_text((NEW.`response`)), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_check'; END IF;
IF ((((((((((NEW.`action`) = 'update')) AND ((NEW.`target_content_id` IS NOT NULL))) AND NEW.`preserve_existing_slug`) AND ((NEW.`slug_candidate` IS NULL)))) OR (((((((NEW.`action`) = 'create')) AND ((NEW.`target_content_id` IS NULL))) AND ((NOT NEW.`preserve_existing_slug`))) AND ((NEW.`slug_candidate` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_check1'; END IF;
IF ((((((((NEW.`provider`) = 'deterministic')) AND ((NEW.`model_name` IS NULL)))) OR ((((((NEW.`provider`) = 'anthropic')) AND ((NEW.`model_name` IS NOT NULL))) AND (REGEXP_LIKE((NEW.`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_check2'; END IF;
IF ((((NEW.`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_content_type_check'; END IF;
IF ((REGEXP_LIKE((NEW.`locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_locale_check'; END IF;
IF ((((NEW.`provider`) IN ('anthropic', 'deterministic')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_provider_check'; END IF;
IF (((((app_json_type(NEW.`response`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`response`))) <= 65536))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_response_check'; END IF;
IF ((REGEXP_LIKE((NEW.`slug_candidate`), '^[a-z0-9]+(-[a-z0-9]+)*$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_slug_candidate_check'; END IF;
IF (NEW.`preserve_existing_slug` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_preserve_existing_slug_boolean'; END IF;
END$$

CREATE TRIGGER `seo_content_plans_checks_update` BEFORE UPDATE ON `seo_content_plans` FOR EACH ROW
BEGIN
IF ((((NEW.`action`) IN ('create', 'update')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_action_check'; END IF;
IF ((((NEW.`response_hash`) = SHA2(app_json_text((NEW.`response`)), 256)))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_check'; END IF;
IF ((((((((((NEW.`action`) = 'update')) AND ((NEW.`target_content_id` IS NOT NULL))) AND NEW.`preserve_existing_slug`) AND ((NEW.`slug_candidate` IS NULL)))) OR (((((((NEW.`action`) = 'create')) AND ((NEW.`target_content_id` IS NULL))) AND ((NOT NEW.`preserve_existing_slug`))) AND ((NEW.`slug_candidate` IS NOT NULL))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_check1'; END IF;
IF ((((((((NEW.`provider`) = 'deterministic')) AND ((NEW.`model_name` IS NULL)))) OR ((((((NEW.`provider`) = 'anthropic')) AND ((NEW.`model_name` IS NOT NULL))) AND (REGEXP_LIKE((NEW.`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_check2'; END IF;
IF ((((NEW.`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_content_type_check'; END IF;
IF ((REGEXP_LIKE((NEW.`locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_locale_check'; END IF;
IF ((((NEW.`provider`) IN ('anthropic', 'deterministic')))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_provider_check'; END IF;
IF (((((app_json_type(NEW.`response`) = 'object')) AND ((OCTET_LENGTH(app_json_text((NEW.`response`))) <= 65536))))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_response_check'; END IF;
IF ((REGEXP_LIKE((NEW.`slug_candidate`), '^[a-z0-9]+(-[a-z0-9]+)*$', 'c'))) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_slug_candidate_check'; END IF;
IF (NEW.`preserve_existing_slug` IN (0,1)) IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Constraint seo_content_plans_preserve_existing_slug_boolean'; END IF;
END$$
DELIMITER ;
