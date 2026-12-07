SELECT contract_name,violations FROM (
SELECT 'seo_content_plan_inputs_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_inputs` WHERE ((((`input_hash`) = SHA2(app_json_text((`payload`)), 256)))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_inputs_payload_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_inputs` WHERE (((((app_json_type(`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((`payload`))) <= 262144))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_inputs_attempt_id_evaluation_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_inputs` child WHERE child.`attempt_id` IS NOT NULL AND child.`evaluation_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plan_attempts` parent WHERE parent.`id`=child.`attempt_id` AND parent.`evaluation_id`=child.`evaluation_id`)
UNION ALL
SELECT 'seo_content_plan_inputs_input_token_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_inputs` child WHERE child.`input_token` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plan_attempts` parent WHERE parent.`input_token`=child.`input_token`)
UNION ALL
SELECT 'seo_content_plan_inputs_inventory_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_inputs` child WHERE child.`inventory_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_snapshots` parent WHERE parent.`id`=child.`inventory_snapshot_id`)
UNION ALL
SELECT 'seo_content_plan_inputs_policy_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_inputs` child WHERE child.`policy_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_planning_policies` parent WHERE parent.`id`=child.`policy_id`)
UNION ALL
SELECT 'content_article_days_check' AS contract_name, COUNT(*) AS violations FROM `content_article_days` WHERE ((((((`status`) = 'requested')) = ((`request_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_article_days_check1' AS contract_name, COUNT(*) AS violations FROM `content_article_days` WHERE ((((((`status`) = 'requested')) = ((`next_check_at` IS NULL))))) IS FALSE
UNION ALL
SELECT 'content_article_days_status_check' AS contract_name, COUNT(*) AS violations FROM `content_article_days` WHERE ((((`status`) IN ('waiting_evidence', 'waiting_topic', 'waiting_generation', 'requested')))) IS FALSE
UNION ALL
SELECT 'content_article_days_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_days` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_article_days_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_days` child WHERE child.`request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_requests` parent WHERE parent.`id`=child.`request_id`)
UNION ALL
SELECT 'content_article_editorial_requests_reason_code_check' AS contract_name, COUNT(*) AS violations FROM `content_article_editorial_requests` WHERE (((`reason_code` = 'editorial_article_review'))) IS FALSE
UNION ALL
SELECT 'content_article_editorial_requests_requested_action_check' AS contract_name, COUNT(*) AS violations FROM `content_article_editorial_requests` WHERE (((`requested_action` = 'create'))) IS FALSE
UNION ALL
SELECT 'content_article_editorial_requests_requested_content_type_check' AS contract_name, COUNT(*) AS violations FROM `content_article_editorial_requests` WHERE (((`requested_content_type` = 'article'))) IS FALSE
UNION ALL
SELECT 'content_article_editorial_req_parent_evaluation_id_finaliz_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_editorial_requests` child WHERE child.`parent_evaluation_id` IS NOT NULL AND child.`finalization_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunity_evaluations` parent WHERE parent.`id`=child.`parent_evaluation_id` AND parent.`finalization_id`=child.`finalization_id` AND parent.`destination_id`=child.`destination_id`)
UNION ALL
SELECT 'content_article_option_advice_advice_check' AS contract_name, COUNT(*) AS violations FROM `content_article_option_advice` WHERE (((((`advice` IS NULL)) OR ((app_json_type(`advice`) = 'object'))))) IS FALSE
UNION ALL
SELECT 'content_article_option_advice_attempts_check' AS contract_name, COUNT(*) AS violations FROM `content_article_option_advice` WHERE (((((`attempts` >= 0)) AND ((`attempts` <= 2))))) IS FALSE
UNION ALL
SELECT 'content_article_option_advice_check' AS contract_name, COUNT(*) AS violations FROM `content_article_option_advice` WHERE ((((((`status`) = 'running')) = ((((`ownership_token` IS NOT NULL)) AND ((`lease_expires_at` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'content_article_option_advice_check1' AS contract_name, COUNT(*) AS violations FROM `content_article_option_advice` WHERE ((((((`status`) = 'ready')) = ((`advice` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_article_option_advice_fingerprint_check' AS contract_name, COUNT(*) AS violations FROM `content_article_option_advice` WHERE ((REGEXP_LIKE(`fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_article_option_advice_status_check' AS contract_name, COUNT(*) AS violations FROM `content_article_option_advice` WHERE ((((`status`) IN ('pending', 'running', 'ready', 'failed')))) IS FALSE
UNION ALL
SELECT 'content_article_option_advice_day_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_option_advice` child WHERE child.`day_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_article_days` parent WHERE parent.`id`=child.`day_id`)
UNION ALL
SELECT 'content_article_options_check' AS contract_name, COUNT(*) AS violations FROM `content_article_options` WHERE ((((((`status`) = 'chosen')) = (((((`request_id` IS NOT NULL)) AND ((`chosen_by` IS NOT NULL))) AND ((`chosen_at` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'content_article_options_explanation_check' AS contract_name, COUNT(*) AS violations FROM `content_article_options` WHERE (((app_json_type(`explanation`) = 'object'))) IS FALSE
UNION ALL
SELECT 'content_article_options_position_check' AS contract_name, COUNT(*) AS violations FROM `content_article_options` WHERE (((((`position` >= 1)) AND ((`position` <= 4))))) IS FALSE
UNION ALL
SELECT 'content_article_options_status_check' AS contract_name, COUNT(*) AS violations FROM `content_article_options` WHERE ((((`status`) IN ('proposed', 'unavailable', 'chosen', 'not_chosen')))) IS FALSE
UNION ALL
SELECT 'content_article_options_title_hint_check' AS contract_name, COUNT(*) AS violations FROM `content_article_options` WHERE (((((CHAR_LENGTH(`title_hint`) >= 3)) AND ((CHAR_LENGTH(`title_hint`) <= 300))))) IS FALSE
UNION ALL
SELECT 'content_article_options_topic_key_check' AS contract_name, COUNT(*) AS violations FROM `content_article_options` WHERE ((REGEXP_LIKE(`topic_key`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_article_options_day_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_options` child WHERE child.`day_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_article_days` parent WHERE parent.`id`=child.`day_id`)
UNION ALL
SELECT 'content_article_options_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_options` child WHERE child.`request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_requests` parent WHERE parent.`id`=child.`request_id`)
UNION ALL
SELECT 'content_article_reviews_action_check' AS contract_name, COUNT(*) AS violations FROM `content_article_reviews` WHERE ((((`action`) IN ('approved', 'changes_requested')))) IS FALSE
UNION ALL
SELECT 'content_article_reviews_notes_check' AS contract_name, COUNT(*) AS violations FROM `content_article_reviews` WHERE (((CHAR_LENGTH(`notes`) <= 2000))) IS FALSE
UNION ALL
SELECT 'content_article_reviews_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_reviews` child WHERE child.`draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`draft_id`)
UNION ALL
SELECT 'content_article_topics_brief_check' AS contract_name, COUNT(*) AS violations FROM `content_article_topics` WHERE (((app_json_type(`brief`) = 'object'))) IS FALSE
UNION ALL
SELECT 'content_article_topics_check' AS contract_name, COUNT(*) AS violations FROM `content_article_topics` WHERE (((((JSON_LENGTH(`local_items`) + JSON_LENGTH(`claims`))) > 0))) IS FALSE
UNION ALL
SELECT 'content_article_topics_claims_check' AS contract_name, COUNT(*) AS violations FROM `content_article_topics` WHERE (((((app_json_type(`claims`) = 'array')) AND ((((JSON_LENGTH(`claims`) >= 0)) AND ((JSON_LENGTH(`claims`) <= 12))))))) IS FALSE
UNION ALL
SELECT 'content_article_topics_entity_keys_check' AS contract_name, COUNT(*) AS violations FROM `content_article_topics` WHERE (((app_json_type(`entity_keys`) = 'array'))) IS FALSE
UNION ALL
SELECT 'content_article_topics_local_items_check' AS contract_name, COUNT(*) AS violations FROM `content_article_topics` WHERE (((((app_json_type(`local_items`) = 'array')) AND ((((JSON_LENGTH(`local_items`) >= 0)) AND ((JSON_LENGTH(`local_items`) <= 12))))))) IS FALSE
UNION ALL
SELECT 'content_article_topics_day_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_topics` child WHERE child.`day_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_article_days` parent WHERE parent.`id`=child.`day_id`)
UNION ALL
SELECT 'content_article_topics_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_topics` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'content_article_topics_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_topics` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_article_topics_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_article_topics` child WHERE child.`request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_requests` parent WHERE parent.`id`=child.`request_id`)
UNION ALL
SELECT 'content_draft_groundings_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_groundings` WHERE ((((((`source_kind`) = 'evidence_claim')) = ((`evidence_claim_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_draft_groundings_check1' AS contract_name, COUNT(*) AS violations FROM `content_draft_groundings` WHERE ((((((`source_kind`) = 'property_fact')) = ((`property_fact_path` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_draft_groundings_paragraph_position_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_groundings` WHERE (((((`paragraph_position` >= 0)) AND ((`paragraph_position` <= 3))))) IS FALSE
UNION ALL
SELECT 'content_draft_groundings_source_kind_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_groundings` WHERE ((((`source_kind`) IN ('evidence_claim', 'property_fact')))) IS FALSE
UNION ALL
SELECT 'content_draft_groundings_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_groundings` child WHERE child.`draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`draft_id`)
UNION ALL
SELECT 'content_draft_groundings_draft_id_section_position_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_groundings` child WHERE child.`draft_id` IS NOT NULL AND child.`section_position` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_draft_sections` parent WHERE parent.`draft_id`=child.`draft_id` AND parent.`position`=child.`section_position`)
UNION ALL
SELECT 'content_draft_groundings_evidence_claim_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_groundings` child WHERE child.`evidence_claim_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_claims` parent WHERE parent.`id`=child.`evidence_claim_id`)
UNION ALL
SELECT 'content_draft_link_intents_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_link_intents` WHERE ((((((`target_kind`) IN ('origin_property', 'related_property'))) = ((`property_snapshot_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_draft_link_intents_check1' AS contract_name, COUNT(*) AS violations FROM `content_draft_link_intents` WHERE ((((((`target_kind`) = 'destination_content')) = ((`inventory_item_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_draft_link_intents_position_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_link_intents` WHERE (((((`position` >= 0)) AND ((`position` <= 15))))) IS FALSE
UNION ALL
SELECT 'content_draft_link_intents_relation_reason_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_link_intents` WHERE ((((`relation_reason`) IN ('origin_listing', 'same_destination', 'same_property_type', 'destination_relevance')))) IS FALSE
UNION ALL
SELECT 'content_draft_link_intents_target_kind_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_link_intents` WHERE ((((`target_kind`) IN ('origin_property', 'related_property', 'destination_content')))) IS FALSE
UNION ALL
SELECT 'content_draft_link_intents_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_link_intents` child WHERE child.`draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`draft_id`)
UNION ALL
SELECT 'content_draft_link_intents_inventory_item_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_link_intents` child WHERE child.`inventory_item_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_items` parent WHERE parent.`id`=child.`inventory_item_id`)
UNION ALL
SELECT 'content_draft_link_intents_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_link_intents` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_draft_local_groundings_paragraph_position_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_local_groundings` WHERE (((((`paragraph_position` >= 0)) AND ((`paragraph_position` <= 3))))) IS FALSE
UNION ALL
SELECT 'content_draft_local_groundings_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_local_groundings` child WHERE child.`draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`draft_id`)
UNION ALL
SELECT 'content_draft_local_groundings_draft_id_section_position_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_local_groundings` child WHERE child.`draft_id` IS NOT NULL AND child.`section_position` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_draft_sections` parent WHERE parent.`draft_id`=child.`draft_id` AND parent.`position`=child.`section_position`)
UNION ALL
SELECT 'content_draft_local_groundings_local_evidence_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_local_groundings` child WHERE child.`local_evidence_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_local_evidence` parent WHERE parent.`id`=child.`local_evidence_id`)
UNION ALL
SELECT 'content_draft_review_events_action_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_review_events` WHERE ((((`action`) IN ('reviewed', 'approved', 'changes_requested', 'regenerate')))) IS FALSE
UNION ALL
SELECT 'content_draft_review_events_notes_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_review_events` WHERE (((CHAR_LENGTH(`notes`) <= 2000))) IS FALSE
UNION ALL
SELECT 'content_draft_review_events_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_review_events` child WHERE child.`draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`draft_id`)
UNION ALL
SELECT 'content_draft_review_events_grant_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_review_events` child WHERE child.`grant_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_studio_access_grants` parent WHERE parent.`id`=child.`grant_id`)
UNION ALL
SELECT 'content_draft_review_events_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_review_events` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_draft_sections_heading_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_sections` WHERE (((((CHAR_LENGTH((`heading`)) >= 2)) AND ((CHAR_LENGTH((`heading`)) <= 160))))) IS FALSE
UNION ALL
SELECT 'content_draft_sections_paragraphs_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_sections` WHERE (((((app_json_type(`paragraphs`) = 'array')) AND ((((JSON_LENGTH(`paragraphs`) >= 1)) AND ((JSON_LENGTH(`paragraphs`) <= 4))))))) IS FALSE
UNION ALL
SELECT 'content_draft_sections_position_check' AS contract_name, COUNT(*) AS violations FROM `content_draft_sections` WHERE (((((`position` >= 0)) AND ((`position` <= 9))))) IS FALSE
UNION ALL
SELECT 'content_draft_sections_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_draft_sections` child WHERE child.`draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`draft_id`)
UNION ALL
SELECT 'content_drafts_action_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE ((((`action`) IN ('create', 'update')))) IS FALSE
UNION ALL
SELECT 'content_drafts_body_hash_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE ((REGEXP_LIKE(`body_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_drafts_body_markdown_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE (((((CHAR_LENGTH(`body_markdown`) >= 200)) AND ((CHAR_LENGTH(`body_markdown`) <= 20000))))) IS FALSE
UNION ALL
SELECT 'content_drafts_content_type_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE ((((`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE
UNION ALL
SELECT 'content_drafts_excerpt_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE (((((CHAR_LENGTH((`excerpt`)) >= 20)) AND ((CHAR_LENGTH((`excerpt`)) <= 320))))) IS FALSE
UNION ALL
SELECT 'content_drafts_generation_mode_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE ((((`generation_mode`) IN ('full_draft', 'update_patch')))) IS FALSE
UNION ALL
SELECT 'content_drafts_max_prior_similarity_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE (((((`max_prior_similarity` >= CAST((0) AS DECIMAL(65,20)))) AND ((`max_prior_similarity` <= CAST((1) AS DECIMAL(65,20))))))) IS FALSE
UNION ALL
SELECT 'content_drafts_model_name_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE ((REGEXP_LIKE((`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_drafts_provider_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE ((((`provider`) = 'anthropic'))) IS FALSE
UNION ALL
SELECT 'content_drafts_publication_status_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE ((((`publication_status`) = 'not_published'))) IS FALSE
UNION ALL
SELECT 'content_drafts_review_status_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE ((((`review_status`) IN ('draft', 'needs_review', 'approved', 'rejected')))) IS FALSE
UNION ALL
SELECT 'content_drafts_title_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE (((((CHAR_LENGTH((`title`)) >= 3)) AND ((CHAR_LENGTH((`title`)) <= 140))))) IS FALSE
UNION ALL
SELECT 'content_drafts_word_count_check' AS contract_name, COUNT(*) AS violations FROM `content_drafts` WHERE (((((`word_count` >= 50)) AND ((`word_count` <= 4000))))) IS FALSE
UNION ALL
SELECT 'content_drafts_attempt_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_drafts` child WHERE child.`attempt_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_inputs` parent WHERE parent.`attempt_id`=child.`attempt_id`)
UNION ALL
SELECT 'content_drafts_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_drafts` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'content_drafts_evaluation_id_request_id_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_drafts` child WHERE child.`evaluation_id` IS NOT NULL AND child.`request_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_evaluations` parent WHERE parent.`id`=child.`evaluation_id` AND parent.`request_id`=child.`request_id` AND parent.`destination_id`=child.`destination_id`)
UNION ALL
SELECT 'content_drafts_opportunity_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_drafts` child WHERE child.`opportunity_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunities` parent WHERE parent.`id`=child.`opportunity_id`)
UNION ALL
SELECT 'content_drafts_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_drafts` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_drafts_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_drafts` child WHERE child.`request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_requests` parent WHERE parent.`id`=child.`request_id`)
UNION ALL
SELECT 'content_drafts_target_content_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_drafts` child WHERE child.`target_content_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_items` parent WHERE parent.`id`=child.`target_content_id`)
UNION ALL
SELECT 'content_editorial_revisions_reason_code_check' AS contract_name, COUNT(*) AS violations FROM `content_editorial_revisions` WHERE (((`reason_code` IN ('editorial_quality', 'locale_quality', 'seo_quality')))) IS FALSE
UNION ALL
SELECT 'content_editorial_revisions_revision_number_check' AS contract_name, COUNT(*) AS violations FROM `content_editorial_revisions` WHERE (((`revision_number` >= 1))) IS FALSE
UNION ALL
SELECT 'content_editorial_revisions_parent_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_editorial_revisions` child WHERE child.`parent_draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`parent_draft_id`)
UNION ALL
SELECT 'content_generation_attempts_attempt_number_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_attempts` WHERE (((`attempt_number` > 0))) IS FALSE
UNION ALL
SELECT 'content_generation_attempts_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_attempts` WHERE (((((`lease_expires_at` > `claimed_at`)) AND ((`lease_expires_at` <= ((`claimed_at` + INTERVAL 600 SECOND))))))) IS FALSE
UNION ALL
SELECT 'content_generation_attempts_check1' AS contract_name, COUNT(*) AS violations FROM `content_generation_attempts` WHERE ((((((`status`) = 'running')) = ((`completed_at` IS NULL))))) IS FALSE
UNION ALL
SELECT 'content_generation_attempts_check2' AS contract_name, COUNT(*) AS violations FROM `content_generation_attempts` WHERE (((((`executing_at` IS NULL)) = ((`input_token` IS NULL))))) IS FALSE
UNION ALL
SELECT 'content_generation_attempts_status_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_attempts` WHERE ((((`status`) IN ('running', 'completed', 'failed', 'expired', 'deferred', 'discarded')))) IS FALSE
UNION ALL
SELECT 'content_generation_attempts_evaluation_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_attempts` child WHERE child.`evaluation_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_evaluations` parent WHERE parent.`id`=child.`evaluation_id`)
UNION ALL
SELECT 'content_generation_contexts_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_contexts` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_generation_contexts_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_contexts` child WHERE child.`request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_requests` parent WHERE parent.`id`=child.`request_id`)
UNION ALL
SELECT 'content_generation_contexts_seo_plan_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_contexts` child WHERE child.`seo_plan_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plans` parent WHERE parent.`id`=child.`seo_plan_id`)
UNION ALL
SELECT 'content_generation_evaluations_attempt_count_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` WHERE (((`attempt_count` >= 0))) IS FALSE
UNION ALL
SELECT 'content_generation_evaluations_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` WHERE ((((((`status`) = 'running')) = (((((`ownership_token` IS NOT NULL)) AND ((`claimed_at` IS NOT NULL))) AND ((`lease_expires_at` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'content_generation_evaluations_check1' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` WHERE ((((((`status`) = 'retry_wait')) = ((`retry_at` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_generation_evaluations_check2' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` WHERE ((((((`status`) IN ('completed', 'stale', 'exhausted'))) = ((`completed_at` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_generation_evaluations_check3' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` WHERE ((((((`status`) = 'exhausted')) = ((`failure_count` = 3))))) IS FALSE
UNION ALL
SELECT 'content_generation_evaluations_check4' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` WHERE ((((((`status`) = 'running')) OR ((`executing_at` IS NULL))))) IS FALSE
UNION ALL
SELECT 'content_generation_evaluations_failure_count_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` WHERE (((((`failure_count` >= 0)) AND ((`failure_count` <= 3))))) IS FALSE
UNION ALL
SELECT 'content_generation_evaluations_reason_code_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` WHERE ((((`reason_code`) IN ('draft_created', 'feature_disabled', 'policy_unavailable', 'policy_changed', 'source_changed', 'seo_plan_changed', 'lease_expired', 'dispatch_failed', 'generator_unavailable', 'generator_configuration', 'generator_rate_limited', 'generator_timeout', 'generator_invalid_response', 'generator_upstream_unavailable', 'generator_response_too_large', 'duplicate_draft', 'thin_content', 'grounding_failed', 'worker_failed')))) IS FALSE
UNION ALL
SELECT 'content_generation_evaluations_status_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` WHERE ((((`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'stale', 'exhausted')))) IS FALSE
UNION ALL
SELECT 'content_generation_evaluations_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'content_generation_evaluations_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_evaluations` child WHERE child.`request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_requests` parent WHERE parent.`id`=child.`request_id`)
UNION ALL
SELECT 'content_generation_inputs_input_hash_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_inputs` WHERE ((REGEXP_LIKE(`input_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_generation_inputs_payload_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_inputs` WHERE (((((app_json_type(`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((`payload`))) <= 262144))))) IS FALSE
UNION ALL
SELECT 'content_generation_inputs_attempt_id_evaluation_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_inputs` child WHERE child.`attempt_id` IS NOT NULL AND child.`evaluation_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_attempts` parent WHERE parent.`id`=child.`attempt_id` AND parent.`evaluation_id`=child.`evaluation_id`)
UNION ALL
SELECT 'content_generation_inputs_evaluation_id_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_inputs` child WHERE child.`evaluation_id` IS NOT NULL AND child.`request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_evaluations` parent WHERE parent.`id`=child.`evaluation_id` AND parent.`request_id`=child.`request_id`)
UNION ALL
SELECT 'content_generation_inputs_input_token_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_inputs` child WHERE child.`input_token` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_attempts` parent WHERE parent.`input_token`=child.`input_token`)
UNION ALL
SELECT 'content_generation_inputs_opportunity_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_inputs` child WHERE child.`opportunity_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunities` parent WHERE parent.`id`=child.`opportunity_id`)
UNION ALL
SELECT 'content_generation_inputs_policy_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_inputs` child WHERE child.`policy_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_policies` parent WHERE parent.`id`=child.`policy_id`)
UNION ALL
SELECT 'content_generation_inputs_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_inputs` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_generation_policies_create_locale_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_policies` WHERE ((REGEXP_LIKE((`create_locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_generation_policies_fingerprint_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_policies` WHERE ((REGEXP_LIKE(`fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_generation_policies_model_name_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_policies` WHERE ((REGEXP_LIKE((`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_generation_policies_policy_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_policies` WHERE (((((app_json_type(`policy`) = 'object')) AND ((OCTET_LENGTH(app_json_text((`policy`))) <= 65536))))) IS FALSE
UNION ALL
SELECT 'content_generation_policies_provider_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_policies` WHERE ((((`provider`) = 'anthropic'))) IS FALSE
UNION ALL
SELECT 'content_generation_policy_state_singleton_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_policy_state` WHERE (`singleton`) IS FALSE
UNION ALL
SELECT 'content_generation_policy_state_singleton_boolean' AS contract_name, COUNT(*) AS violations FROM `content_generation_policy_state` WHERE (`singleton` IN (0,1)) IS FALSE
UNION ALL
SELECT 'content_generation_policy_state_policy_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_policy_state` child WHERE child.`policy_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_policies` parent WHERE parent.`id`=child.`policy_id`)
UNION ALL
SELECT 'content_generation_requests_action_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((`action`) IN ('create', 'update')))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((((`request_kind`) IN ('property', 'property_topic'))) = ((`property_snapshot_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_check1' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((((`request_kind`) = 'property')) = ((((`property_source_system` IS NOT NULL)) AND ((`property_source_id` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_check2' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((((`request_kind`) = 'opportunity')) = ((`opportunity_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_check3' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((((`request_kind`) <> 'property')) OR (((((((`content_type`) = 'article')) AND (((`action`) = 'create'))) AND ((`target_content_id` IS NULL))) AND (((`generation_mode`) = 'full_draft'))))))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_check4' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((((`action`) = 'update')) = ((`target_content_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_check5' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((((`action`) = 'update')) = (((`generation_mode`) = 'update_patch'))))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_content_type_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_generation_mode_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((`generation_mode`) IN ('full_draft', 'update_patch')))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_locale_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((REGEXP_LIKE((`locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_request_kind_check' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((`request_kind`) IN ('property', 'opportunity', 'property_topic')))) IS FALSE
UNION ALL
SELECT 'property_topic_request_shape' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` WHERE ((((((`request_kind`) <> 'property_topic')) OR (((((((((((`property_source_system` IS NULL)) AND ((`property_source_id` IS NULL))) AND ((`opportunity_id` IS NULL))) AND ((`editorial_revision_id` IS NULL))) AND ((`property_review_event_id` IS NULL))) AND (((`content_type`) = 'article'))) AND (((`action`) = 'create'))) AND ((`target_content_id` IS NULL))) AND (((`generation_mode`) = 'full_draft'))))))) IS FALSE
UNION ALL
SELECT 'content_generation_requests_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'content_generation_requests_editorial_revision_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` child WHERE child.`editorial_revision_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_editorial_revisions` parent WHERE parent.`id`=child.`editorial_revision_id`)
UNION ALL
SELECT 'content_generation_requests_opportunity_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` child WHERE child.`opportunity_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunities` parent WHERE parent.`id`=child.`opportunity_id`)
UNION ALL
SELECT 'content_generation_requests_property_review_event_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` child WHERE child.`property_review_event_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_draft_review_events` parent WHERE parent.`id`=child.`property_review_event_id`)
UNION ALL
SELECT 'content_generation_requests_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_generation_requests_target_content_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_generation_requests` child WHERE child.`target_content_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_items` parent WHERE parent.`id`=child.`target_content_id`)
UNION ALL
SELECT 'content_inventory_items_canonical_url_check' AS contract_name, COUNT(*) AS violations FROM `content_inventory_items` WHERE ((REGEXP_LIKE((`canonical_url`), '^https?://[^[:space:]]+$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_inventory_items_content_type_check' AS contract_name, COUNT(*) AS violations FROM `content_inventory_items` WHERE ((((`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE
UNION ALL
SELECT 'content_inventory_items_external_content_id_check' AS contract_name, COUNT(*) AS violations FROM `content_inventory_items` WHERE (((CHAR_LENGTH((`external_content_id`)) > 0))) IS FALSE
UNION ALL
SELECT 'content_inventory_items_locale_check' AS contract_name, COUNT(*) AS violations FROM `content_inventory_items` WHERE ((REGEXP_LIKE((`locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_inventory_items_publication_status_check' AS contract_name, COUNT(*) AS violations FROM `content_inventory_items` WHERE ((((`publication_status`) IN ('published', 'draft', 'scheduled', 'archived', 'deleted')))) IS FALSE
UNION ALL
SELECT 'content_inventory_items_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_inventory_items` child WHERE child.`snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_snapshots` parent WHERE parent.`id`=child.`snapshot_id`)
UNION ALL
SELECT 'content_inventory_scopes_source_system_check' AS contract_name, COUNT(*) AS violations FROM `content_inventory_scopes` WHERE ((REGEXP_LIKE((`source_system`), '^[a-z0-9][a-z0-9_.-]{0,79}$', 'c'))) IS FALSE
UNION ALL
SELECT 'inventory_scope_all_locales' AS contract_name, COUNT(*) AS violations FROM `content_inventory_scopes` WHERE (((`locale` IS NULL))) IS FALSE
UNION ALL
SELECT 'content_inventory_scopes_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_inventory_scopes` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'inventory_current_snapshot_fk' AS contract_name, COUNT(*) AS violations FROM `content_inventory_scopes` child WHERE child.`current_snapshot_id` IS NOT NULL AND child.`id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_snapshots` parent WHERE parent.`id`=child.`current_snapshot_id` AND parent.`scope_id`=child.`id`)
UNION ALL
SELECT 'content_inventory_snapshots_check' AS contract_name, COUNT(*) AS violations FROM `content_inventory_snapshots` WHERE (((((`valid_until` > `synchronized_at`)) AND ((`valid_until` <= ((`synchronized_at` + INTERVAL 86400 SECOND))))))) IS FALSE
UNION ALL
SELECT 'content_inventory_snapshots_check1' AS contract_name, COUNT(*) AS violations FROM `content_inventory_snapshots` WHERE ((((((`status`) = 'complete')) = ((((`item_count` IS NOT NULL)) AND ((`fingerprint` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'content_inventory_snapshots_item_count_check' AS contract_name, COUNT(*) AS violations FROM `content_inventory_snapshots` WHERE (((`item_count` >= 0))) IS FALSE
UNION ALL
SELECT 'content_inventory_snapshots_source_version_check' AS contract_name, COUNT(*) AS violations FROM `content_inventory_snapshots` WHERE (((CHAR_LENGTH((`source_version`)) > 0))) IS FALSE
UNION ALL
SELECT 'content_inventory_snapshots_status_check' AS contract_name, COUNT(*) AS violations FROM `content_inventory_snapshots` WHERE ((((`status`) IN ('building', 'complete')))) IS FALSE
UNION ALL
SELECT 'content_inventory_snapshots_scope_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_inventory_snapshots` child WHERE child.`scope_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_scopes` parent WHERE parent.`id`=child.`scope_id`)
UNION ALL
SELECT 'content_local_guide_upgrade_results_check' AS contract_name, COUNT(*) AS violations FROM `content_local_guide_upgrade_results` WHERE ((((((`status`) = 'requested')) = ((`request_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_local_guide_upgrade_results_status_check' AS contract_name, COUNT(*) AS violations FROM `content_local_guide_upgrade_results` WHERE ((((`status`) IN ('requested', 'superseded', 'already_enriched')))) IS FALSE
UNION ALL
SELECT 'content_local_guide_upgrade_results_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_local_guide_upgrade_results` child WHERE child.`request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_requests` parent WHERE parent.`id`=child.`request_id`)
UNION ALL
SELECT 'content_local_guide_upgrade_results_upgrade_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_local_guide_upgrade_results` child WHERE child.`upgrade_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_local_guide_upgrades` parent WHERE parent.`id`=child.`upgrade_id`)
UNION ALL
SELECT 'content_local_guide_upgrades_check' AS contract_name, COUNT(*) AS violations FROM `content_local_guide_upgrades` WHERE (((`fallback_after` = ((`requested_at` + INTERVAL 2700 SECOND))))) IS FALSE
UNION ALL
SELECT 'content_local_guide_upgrades_requested_by_check' AS contract_name, COUNT(*) AS violations FROM `content_local_guide_upgrades` WHERE (((((CHAR_LENGTH(app_trim(`requested_by`, ' ', 'BOTH')) >= 1)) AND ((CHAR_LENGTH(app_trim(`requested_by`, ' ', 'BOTH')) <= 100))))) IS FALSE
UNION ALL
SELECT 'content_local_guide_upgrades_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_local_guide_upgrades` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'content_local_guide_upgrades_parent_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_local_guide_upgrades` child WHERE child.`parent_draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`parent_draft_id`)
UNION ALL
SELECT 'content_local_guide_upgrades_policy_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_local_guide_upgrades` child WHERE child.`policy_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_policies` parent WHERE parent.`id`=child.`policy_id`)
UNION ALL
SELECT 'content_local_guide_upgrades_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_local_guide_upgrades` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_local_research_demands_check' AS contract_name, COUNT(*) AS violations FROM `content_local_research_demands` WHERE (((`fallback_after` = ((`requested_at` + INTERVAL 2700 SECOND))))) IS FALSE
UNION ALL
SELECT 'content_local_research_demands_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_local_research_demands` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'content_local_research_demands_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_local_research_demands` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_opportunities_action_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` WHERE ((((`action`) IN ('create', 'update')))) IS FALSE
UNION ALL
SELECT 'content_opportunities_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` WHERE ((((((`action`) = 'update')) = ((`target_existing_content_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_opportunities_content_type_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` WHERE ((((`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE
UNION ALL
SELECT 'content_opportunities_evidence_claim_ids_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` WHERE (((((app_json_type(`evidence_claim_ids`) = 'array')) AND ((((JSON_LENGTH(`evidence_claim_ids`) >= 1)) AND ((JSON_LENGTH(`evidence_claim_ids`) <= 100))))))) IS FALSE
UNION ALL
SELECT 'content_opportunities_priority_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` WHERE ((((`priority`) IN ('low', 'medium', 'high', 'urgent')))) IS FALSE
UNION ALL
SELECT 'content_opportunities_reason_code_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` WHERE ((((`reason_code`) IN ('baseline_initial_surface_missing', 'baseline_existing_maintenance', 'meaningful_existing_surface_update', 'meaningful_new_surface', 'nonmeaningful_existing_maintenance')))) IS FALSE
UNION ALL
SELECT 'content_opportunities_subject_fingerprint_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` WHERE ((REGEXP_LIKE(`subject_fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_opportunities_attempt_id_evaluation_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` child WHERE child.`attempt_id` IS NOT NULL AND child.`evaluation_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunity_attempts` parent WHERE parent.`id`=child.`attempt_id` AND parent.`evaluation_id`=child.`evaluation_id`)
UNION ALL
SELECT 'content_opportunities_attempt_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` child WHERE child.`attempt_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunity_inputs` parent WHERE parent.`attempt_id`=child.`attempt_id`)
UNION ALL
SELECT 'content_opportunities_evaluation_id_finalization_id_destin_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` child WHERE child.`evaluation_id` IS NOT NULL AND child.`finalization_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunity_evaluations` parent WHERE parent.`id`=child.`evaluation_id` AND parent.`finalization_id`=child.`finalization_id` AND parent.`destination_id`=child.`destination_id`)
UNION ALL
SELECT 'content_opportunities_inventory_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` child WHERE child.`inventory_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_snapshots` parent WHERE parent.`id`=child.`inventory_snapshot_id`)
UNION ALL
SELECT 'content_opportunities_target_existing_content_id_inventory_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunities` child WHERE child.`target_existing_content_id` IS NOT NULL AND child.`inventory_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_items` parent WHERE parent.`id`=child.`target_existing_content_id` AND parent.`snapshot_id`=child.`inventory_snapshot_id`)
UNION ALL
SELECT 'content_opportunity_attempts_attempt_number_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_attempts` WHERE (((`attempt_number` > 0))) IS FALSE
UNION ALL
SELECT 'content_opportunity_attempts_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_attempts` WHERE (((((`lease_expires_at` > `claimed_at`)) AND ((`lease_expires_at` <= ((`claimed_at` + INTERVAL 300 SECOND))))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_attempts_check1' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_attempts` WHERE ((((((`status`) = 'running')) = ((`completed_at` IS NULL))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_attempts_check2' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_attempts` WHERE ((((((`status`) IN ('running', 'completed'))) = ((`reason_code` IS NULL))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_attempts_check3' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_attempts` WHERE (((((`executing_at` IS NULL)) = ((`input_token` IS NULL))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_attempts_check4' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_attempts` WHERE (((((`executing_at` IS NULL)) OR ((((`executing_at` >= `claimed_at`)) AND ((`executing_at` < `lease_expires_at`))))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_attempts_check5' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_attempts` WHERE (((((`completed_at` IS NULL)) OR ((`completed_at` >= COALESCE(`executing_at`, `claimed_at`)))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_attempts_reason_code_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_attempts` WHERE ((((`reason_code`) IN ('inventory_unavailable', 'inventory_changed', 'destination_unavailable', 'lease_expired', 'worker_failed', 'dispatch_failed', 'classifier_unavailable', 'classifier_configuration', 'classifier_rate_limited', 'classifier_timeout', 'classifier_invalid_response', 'classifier_upstream_unavailable', 'classifier_response_too_large')))) IS FALSE
UNION ALL
SELECT 'content_opportunity_attempts_status_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_attempts` WHERE ((((`status`) IN ('running', 'completed', 'failed', 'expired', 'deferred', 'discarded')))) IS FALSE
UNION ALL
SELECT 'content_opportunity_attempts_evaluation_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_attempts` child WHERE child.`evaluation_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunity_evaluations` parent WHERE parent.`id`=child.`evaluation_id`)
UNION ALL
SELECT 'content_opportunity_evaluations_attempt_count_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE (((`attempt_count` >= 0))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE (((((((((((`status`) = 'running')) AND ((`ownership_token` IS NOT NULL))) AND ((`claimed_at` IS NOT NULL))) AND ((`lease_expires_at` IS NOT NULL))) AND ((`lease_expires_at` > `claimed_at`)))) OR ((((((((`status`) <> 'running')) AND ((`ownership_token` IS NULL))) AND ((`claimed_at` IS NULL))) AND ((`lease_expires_at` IS NULL))) AND ((`executing_at` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_check1' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE ((((((`status`) IN ('retry_wait', 'inventory_wait'))) = ((`retry_at` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_check2' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE ((((((`status`) IN ('completed', 'exhausted'))) = ((`completed_at` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_check3' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE ((((((`status`) = 'exhausted')) = ((`failure_count` = 3))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_check4' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE (((((((((((((`status`) = 'completed')) AND ((`outcome` IS NOT NULL))) AND ((`opportunity_count` IS NOT NULL))) AND (((`policy_version`) = 'content-opportunity-v1'))) AND ((`reason_code` IS NOT NULL))) AND ((`policy_version` IS NOT NULL))) AND ((((((`provider` IS NULL)) AND ((`model_name` IS NULL)))) OR ((((((`provider` IS NOT NULL)) AND ((`model_name` IS NOT NULL))) AND (((`provider`) = 'anthropic'))) AND (REGEXP_LIKE((`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c')))))))) OR (((((((((`status`) <> 'completed')) AND ((`outcome` IS NULL))) AND ((`opportunity_count` IS NULL))) AND ((`policy_version` IS NULL))) AND ((`provider` IS NULL))) AND ((`model_name` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_check5' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE ((((((`status`) <> 'completed')) OR (((((`outcome`) = 'no_content_action')) = ((`opportunity_count` = 0))))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_check6' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE (((((`executing_at` IS NULL)) OR ((((`executing_at` >= `claimed_at`)) AND ((`executing_at` < `lease_expires_at`))))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_failure_count_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE (((((`failure_count` >= 0)) AND ((`failure_count` <= 3))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_opportunity_count_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE (((((`opportunity_count` >= 0)) AND ((`opportunity_count` <= 4))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_outcome_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE ((((`outcome`) IN ('no_content_action', 'opportunities')))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_reason_code_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE ((((`reason_code`) IN ('baseline_zero_evidence', 'repeat_only', 'insufficient_content_value', 'duplicate_pending_opportunity', 'opportunities_identified', 'inventory_unavailable', 'inventory_changed', 'destination_unavailable', 'lease_expired', 'worker_failed', 'dispatch_failed', 'classifier_unavailable', 'classifier_configuration', 'classifier_rate_limited', 'classifier_timeout', 'classifier_invalid_response', 'classifier_upstream_unavailable', 'classifier_response_too_large')))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_status_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` WHERE ((((`status`) IN ('pending', 'running', 'retry_wait', 'inventory_wait', 'completed', 'exhausted')))) IS FALSE
UNION ALL
SELECT 'content_opportunity_evaluations_assessment_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` child WHERE child.`assessment_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_assessments` parent WHERE parent.`id`=child.`assessment_id`)
UNION ALL
SELECT 'content_opportunity_evaluations_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'content_opportunity_evaluations_editorial_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` child WHERE child.`editorial_request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_article_editorial_requests` parent WHERE parent.`id`=child.`editorial_request_id`)
UNION ALL
SELECT 'content_opportunity_evaluations_finalization_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evaluations` child WHERE child.`finalization_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_finalizations` parent WHERE parent.`id`=child.`finalization_id`)
UNION ALL
SELECT 'content_opportunity_evidence_assessment_decision_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evidence` child WHERE child.`assessment_decision_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_assessment_claims` parent WHERE parent.`id`=child.`assessment_decision_id`)
UNION ALL
SELECT 'content_opportunity_evidence_evidence_claim_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evidence` child WHERE child.`evidence_claim_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_claims` parent WHERE parent.`id`=child.`evidence_claim_id`)
UNION ALL
SELECT 'content_opportunity_evidence_opportunity_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_evidence` child WHERE child.`opportunity_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunities` parent WHERE parent.`id`=child.`opportunity_id`)
UNION ALL
SELECT 'content_opportunity_inputs_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_inputs` WHERE ((((`input_hash`) = SHA2(app_json_text((`payload`)), 256)))) IS FALSE
UNION ALL
SELECT 'content_opportunity_inputs_payload_check' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_inputs` WHERE (((((app_json_type(`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((`payload`))) <= 262144))))) IS FALSE
UNION ALL
SELECT 'content_opportunity_inputs_attempt_id_evaluation_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_inputs` child WHERE child.`attempt_id` IS NOT NULL AND child.`evaluation_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunity_attempts` parent WHERE parent.`id`=child.`attempt_id` AND parent.`evaluation_id`=child.`evaluation_id`)
UNION ALL
SELECT 'content_opportunity_inputs_input_token_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_inputs` child WHERE child.`input_token` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunity_attempts` parent WHERE parent.`input_token`=child.`input_token`)
UNION ALL
SELECT 'content_opportunity_inputs_inventory_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_opportunity_inputs` child WHERE child.`inventory_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_snapshots` parent WHERE parent.`id`=child.`inventory_snapshot_id`)
UNION ALL
SELECT 'content_property_draft_contexts_facts_hash_check' AS contract_name, COUNT(*) AS violations FROM `content_property_draft_contexts` WHERE ((REGEXP_LIKE(`facts_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_property_draft_contexts_seo_check' AS contract_name, COUNT(*) AS violations FROM `content_property_draft_contexts` WHERE (((app_json_type(`seo`) = 'object'))) IS FALSE
UNION ALL
SELECT 'content_property_draft_contexts_parent_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_property_draft_contexts` child WHERE child.`parent_draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`parent_draft_id`)
UNION ALL
SELECT 'content_property_draft_contexts_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_property_draft_contexts` child WHERE child.`request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_requests` parent WHERE parent.`id`=child.`request_id`)
UNION ALL
SELECT 'content_property_draft_contexts_research_finalization_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_property_draft_contexts` child WHERE child.`research_finalization_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_finalizations` parent WHERE parent.`id`=child.`research_finalization_id`)
UNION ALL
SELECT 'content_property_freshness_events_freshness_status_check' AS contract_name, COUNT(*) AS violations FROM `content_property_freshness_events` WHERE ((((`freshness_status`) IN ('up_to_date', 'updating', 'awaiting_content', 'overdue', 'needs_attention')))) IS FALSE
UNION ALL
SELECT 'content_property_freshness_events_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_property_freshness_events` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_retrospective_articles_attempt_check' AS contract_name, COUNT(*) AS violations FROM `content_retrospective_articles` WHERE (((((`attempt` >= 1)) AND ((`attempt` <= 3))))) IS FALSE
UNION ALL
SELECT 'content_retrospective_articles_check' AS contract_name, COUNT(*) AS violations FROM `content_retrospective_articles` WHERE (((`edition_date` < app_date(((app_local_time(`created_at`, `timezone`))))))) IS FALSE
UNION ALL
SELECT 'content_retrospective_articles_check1' AS contract_name, COUNT(*) AS violations FROM `content_retrospective_articles` WHERE (((app_date(((app_local_time(`evidence_as_of`, `timezone`)))) = `edition_date`))) IS FALSE
UNION ALL
SELECT 'content_retrospective_articles_check2' AS contract_name, COUNT(*) AS violations FROM `content_retrospective_articles` WHERE ((((((`status`) = 'ready')) = ((((((`title` IS NOT NULL)) AND ((`sections` IS NOT NULL))) AND ((`word_count` IS NOT NULL))) AND ((`semantic_decisions` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'content_retrospective_articles_entity_keys_check' AS contract_name, COUNT(*) AS violations FROM `content_retrospective_articles` WHERE (((app_json_type(`entity_keys`) = 'array'))) IS FALSE
UNION ALL
SELECT 'content_retrospective_articles_evidence_check' AS contract_name, COUNT(*) AS violations FROM `content_retrospective_articles` WHERE (((((app_json_type(`evidence`) = 'array')) AND ((((JSON_LENGTH(`evidence`) >= 1)) AND ((JSON_LENGTH(`evidence`) <= 12))))))) IS FALSE
UNION ALL
SELECT 'content_retrospective_articles_sections_check' AS contract_name, COUNT(*) AS violations FROM `content_retrospective_articles` WHERE (((((`sections` IS NULL)) OR ((app_json_type(`sections`) = 'array'))))) IS FALSE
UNION ALL
SELECT 'content_retrospective_articles_status_check' AS contract_name, COUNT(*) AS violations FROM `content_retrospective_articles` WHERE ((((`status`) IN ('pending', 'ready', 'failed')))) IS FALSE
UNION ALL
SELECT 'content_retrospective_articles_topic_key_check' AS contract_name, COUNT(*) AS violations FROM `content_retrospective_articles` WHERE ((REGEXP_LIKE(`topic_key`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'content_retrospective_articles_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_retrospective_articles` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'content_semantic_candidates_check' AS contract_name, COUNT(*) AS violations FROM `content_semantic_candidates` WHERE (((((`check_number` > 0)) AND (((((`purpose`) = 'historical')) OR ((`check_number` = 1))))))) IS FALSE
UNION ALL
SELECT 'content_semantic_candidates_check1' AS contract_name, COUNT(*) AS violations FROM `content_semantic_candidates` WHERE ((((((`purpose`) = 'historical')) = ((`historical_draft_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'content_semantic_candidates_purpose_check' AS contract_name, COUNT(*) AS violations FROM `content_semantic_candidates` WHERE ((((`purpose`) IN ('generation', 'historical')))) IS FALSE
UNION ALL
SELECT 'content_semantic_candidates_response_check' AS contract_name, COUNT(*) AS violations FROM `content_semantic_candidates` WHERE (((((app_json_type(`response`) = 'object')) AND ((OCTET_LENGTH(app_json_text((`response`))) <= 131072))))) IS FALSE
UNION ALL
SELECT 'content_semantic_candidates_scoped_units_check' AS contract_name, COUNT(*) AS violations FROM `content_semantic_candidates` WHERE ((((((app_json_type(`scoped_units`) = 'array')) AND ((((JSON_LENGTH(`scoped_units`) >= 1)) AND ((JSON_LENGTH(`scoped_units`) <= 52))))) AND ((OCTET_LENGTH(app_json_text((`scoped_units`))) <= 1048576))))) IS FALSE
UNION ALL
SELECT 'content_semantic_candidates_attempt_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_semantic_candidates` child WHERE child.`attempt_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_attempts` parent WHERE parent.`id`=child.`attempt_id`)
UNION ALL
SELECT 'content_semantic_candidates_historical_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_semantic_candidates` child WHERE child.`historical_draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`historical_draft_id`)
UNION ALL
SELECT 'content_semantic_decisions_category_check' AS contract_name, COUNT(*) AS violations FROM `content_semantic_decisions` WHERE (((((`category` IS NULL)) OR (((`category`) IN ('opaque_enum', 'unsupported_suitability', 'unsupported_booking', 'unsupported_price', 'unsupported_location', 'unsupported_description', 'contradiction', 'insufficient_evidence', 'semantic_unavailable', 'semantic_malformed')))))) IS FALSE
UNION ALL
SELECT 'content_semantic_decisions_check' AS contract_name, COUNT(*) AS violations FROM `content_semantic_decisions` WHERE ((((((`verdict`) = 'passed')) = ((`category` IS NULL))))) IS FALSE
UNION ALL
SELECT 'content_semantic_decisions_unit_decisions_check' AS contract_name, COUNT(*) AS violations FROM `content_semantic_decisions` WHERE (((((app_json_type(`unit_decisions`) = 'array')) AND ((OCTET_LENGTH(app_json_text((`unit_decisions`))) <= 131072))))) IS FALSE
UNION ALL
SELECT 'content_semantic_decisions_verdict_check' AS contract_name, COUNT(*) AS violations FROM `content_semantic_decisions` WHERE ((((`verdict`) IN ('passed', 'rejected', 'unavailable')))) IS FALSE
UNION ALL
SELECT 'content_semantic_decisions_candidate_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_semantic_decisions` child WHERE child.`candidate_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_semantic_candidates` parent WHERE parent.`id`=child.`candidate_id`)
UNION ALL
SELECT 'content_semantic_remediations_candidate_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_semantic_remediations` child WHERE child.`candidate_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_semantic_candidates` parent WHERE parent.`id`=child.`candidate_id`)
UNION ALL
SELECT 'content_semantic_remediations_draft_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_semantic_remediations` child WHERE child.`draft_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_drafts` parent WHERE parent.`id`=child.`draft_id`)
UNION ALL
SELECT 'content_semantic_remediations_request_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_semantic_remediations` child WHERE child.`request_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_generation_requests` parent WHERE parent.`id`=child.`request_id`)
UNION ALL
SELECT 'content_semantic_remediations_review_event_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_semantic_remediations` child WHERE child.`review_event_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_draft_review_events` parent WHERE parent.`id`=child.`review_event_id`)
UNION ALL
SELECT 'content_studio_access_grants_check' AS contract_name, COUNT(*) AS violations FROM `content_studio_access_grants` WHERE (((((`expires_at` > `created_at`)) AND ((`expires_at` <= ((`created_at` + INTERVAL 7 DAY))))))) IS FALSE
UNION ALL
SELECT 'content_studio_access_grants_reviewer_check' AS contract_name, COUNT(*) AS violations FROM `content_studio_access_grants` WHERE (((((CHAR_LENGTH(app_trim(`reviewer`, ' ', 'BOTH')) >= 1)) AND ((CHAR_LENGTH(app_trim(`reviewer`, ' ', 'BOTH')) <= 100))))) IS FALSE
UNION ALL
SELECT 'content_studio_access_grants_can_review_boolean' AS contract_name, COUNT(*) AS violations FROM `content_studio_access_grants` WHERE (`can_review` IN (0,1)) IS FALSE
UNION ALL
SELECT 'content_studio_account_grants_account_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_studio_account_grants` child WHERE child.`account_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_studio_accounts` parent WHERE parent.`id`=child.`account_id`)
UNION ALL
SELECT 'content_studio_account_grants_grant_id_fkey' AS contract_name, COUNT(*) AS violations FROM `content_studio_account_grants` child WHERE child.`grant_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_studio_access_grants` parent WHERE parent.`id`=child.`grant_id`)
UNION ALL
SELECT 'content_studio_accounts_email_check' AS contract_name, COUNT(*) AS violations FROM `content_studio_accounts` WHERE ((((`email`) = LOWER((`email`))))) IS FALSE
UNION ALL
SELECT 'content_studio_accounts_can_review_boolean' AS contract_name, COUNT(*) AS violations FROM `content_studio_accounts` WHERE (`can_review` IN (0,1)) IS FALSE
UNION ALL
SELECT 'content_studio_invitations_check' AS contract_name, COUNT(*) AS violations FROM `content_studio_invitations` WHERE (((((`expires_at` > `created_at`)) AND ((`expires_at` <= ((`created_at` + INTERVAL 7 DAY))))))) IS FALSE
UNION ALL
SELECT 'content_studio_invitations_check1' AS contract_name, COUNT(*) AS violations FROM `content_studio_invitations` WHERE (((((`used_at` IS NULL)) = ((`used_by` IS NULL))))) IS FALSE
UNION ALL
SELECT 'content_studio_invitations_email_check' AS contract_name, COUNT(*) AS violations FROM `content_studio_invitations` WHERE (((((`email` IS NULL)) OR (((`email`) = LOWER((`email`))))))) IS FALSE
UNION ALL
SELECT 'content_studio_invitations_can_review_boolean' AS contract_name, COUNT(*) AS violations FROM `content_studio_invitations` WHERE (`can_review` IN (0,1)) IS FALSE
UNION ALL
SELECT 'content_studio_invitations_used_by_fkey' AS contract_name, COUNT(*) AS violations FROM `content_studio_invitations` child WHERE child.`used_by` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_studio_accounts` parent WHERE parent.`id`=child.`used_by`)
UNION ALL
SELECT 'destination_evidence_assessment_attempt_lease' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_attempts` WHERE (((`lease_expires_at` > `claimed_at`))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_attempt_terminal' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_attempts` WHERE ((((((((((`status`) = 'running')) AND ((`completed_at` IS NULL))) AND ((`failure_code` IS NULL)))) OR ((((((`status`) = 'completed')) AND ((`completed_at` IS NOT NULL))) AND ((`failure_code` IS NULL))))) OR (((((((`status`) IN ('failed', 'expired'))) AND ((`completed_at` IS NOT NULL))) AND ((`failure_code` IS NOT NULL))) AND (REGEXP_LIKE((`failure_code`), '^[a-z0-9_.-]{1,64}$', 'c'))))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_attempts_attempt_number_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_attempts` WHERE (((`attempt_number` > 0))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_attempts_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_attempts` WHERE ((((`status`) IN ('running', 'completed', 'failed', 'expired')))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_attempts_assessment_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_attempts` child WHERE child.`assessment_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_assessments` parent WHERE parent.`id`=child.`assessment_id`)
UNION ALL
SELECT 'destination_evidence_assessment_cl_supporting_claim_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` WHERE (((`supporting_claim_count` > 0))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_claim_method' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` WHERE (((((((((((`classification`) = 'exact_repeat')) AND (((`decision_method`) = 'exact_hash'))) AND ((`matched_prior_claim_id` IS NOT NULL)))) OR ((((((`classification`) = 'semantic_repeat')) AND (((`decision_method`) = 'model_assisted'))) AND ((`matched_prior_claim_id` IS NOT NULL))))) OR ((((((`classification`) = 'baseline_fact')) AND (((`decision_method`) = 'baseline_policy'))) AND ((`matched_prior_claim_id` IS NULL))))) OR ((((((`classification`) IN ('new_nonmeaningful', 'new_meaningful'))) AND (((`decision_method`) = 'model_assisted'))) AND ((`matched_prior_claim_id` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_claims_category_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` WHERE ((((`category`) IN ('opening', 'event', 'operating_change', 'access_update', 'destination_update', 'destination_fact')))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_claims_claim_hash_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` WHERE ((REGEXP_LIKE(`claim_hash`, '^[a-f0-9]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_claims_classification_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` WHERE ((((`classification`) IN ('exact_repeat', 'semantic_repeat', 'baseline_fact', 'new_nonmeaningful', 'new_meaningful')))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_claims_decision_method_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` WHERE ((((`decision_method`) IN ('exact_hash', 'baseline_policy', 'model_assisted')))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_claims_reason_code_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` WHERE ((REGEXP_LIKE((`reason_code`), '^[a-z0-9_.-]{1,64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_cla_matched_prior_claim_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` child WHERE child.`matched_prior_claim_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_claims` parent WHERE parent.`id`=child.`matched_prior_claim_id`)
UNION ALL
SELECT 'destination_evidence_assessment_claim_origin_fk' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` child WHERE child.`verification_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_verifications` parent WHERE parent.`id`=child.`verification_id` AND parent.`destination_id`=child.`destination_id`)
UNION ALL
SELECT 'destination_evidence_assessment_claims_assessment_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` child WHERE child.`assessment_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_assessments` parent WHERE parent.`id`=child.`assessment_id`)
UNION ALL
SELECT 'destination_evidence_assessment_claims_attempt_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` child WHERE child.`attempt_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_assessment_attempts` parent WHERE parent.`id`=child.`attempt_id`)
UNION ALL
SELECT 'destination_evidence_assessment_claims_evidence_claim_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_claims` child WHERE child.`evidence_claim_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_claims` parent WHERE parent.`id`=child.`evidence_claim_id`)
UNION ALL
SELECT 'destination_evidence_assessment_inputs_allowed_prior_ids_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_inputs` WHERE (((((app_json_type(`allowed_prior_ids`) = 'object')) AND ((OCTET_LENGTH(app_json_text((`allowed_prior_ids`))) <= 65536))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_inputs_assessor_version_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_inputs` WHERE ((REGEXP_LIKE((`assessor_version`), '^[a-zA-Z0-9_.:-]{1,100}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_inputs_input_hash_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_inputs` WHERE ((REGEXP_LIKE(`input_hash`, '^[a-f0-9]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_inputs_attempt_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_inputs` child WHERE child.`attempt_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_assessment_attempts` parent WHERE parent.`id`=child.`attempt_id`)
UNION ALL
SELECT 'destination_evidence_assessment_inputs_input_token_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessment_inputs` child WHERE child.`input_token` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_assessment_attempts` parent WHERE parent.`input_token`=child.`input_token`)
UNION ALL
SELECT 'destination_evidence_assessment_counts_nonnegative' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE (((((((((((((`verified_claim_count` IS NULL)) OR ((`verified_claim_count` >= 0)))) AND ((((`distinct_claim_count` IS NULL)) OR ((`distinct_claim_count` >= 0))))) AND ((((`exact_repeat_claim_count` IS NULL)) OR ((`exact_repeat_claim_count` >= 0))))) AND ((((`semantic_repeat_claim_count` IS NULL)) OR ((`semantic_repeat_claim_count` >= 0))))) AND ((((`baseline_claim_count` IS NULL)) OR ((`baseline_claim_count` >= 0))))) AND ((((`new_nonmeaningful_claim_count` IS NULL)) OR ((`new_nonmeaningful_claim_count` >= 0))))) AND ((((`new_meaningful_claim_count` IS NULL)) OR ((`new_meaningful_claim_count` >= 0))))) AND ((((`usable_evidence_count` IS NULL)) OR ((`usable_evidence_count` >= 0))))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_model_pair' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE (((((((`model_provider` IS NULL)) AND ((`model_name` IS NULL)))) OR ((((((`model_provider` IS NOT NULL)) AND ((`model_name` IS NOT NULL))) AND (REGEXP_LIKE((`model_provider`), '^[a-zA-Z0-9_.-]{1,50}$', 'c'))) AND (REGEXP_LIKE((`model_name`), '^[a-zA-Z0-9_.:/-]{1,100}$', 'c'))))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_ownership' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE ((((((((((((((((`status`) = 'pending')) AND ((`ownership_token` IS NULL))) AND ((`claimed_at` IS NULL))) AND ((`lease_expires_at` IS NULL))) AND ((`executing_at` IS NULL))) AND ((`retry_at` IS NULL))) AND ((`completed_at` IS NULL)))) OR ((((((((((`status`) = 'running')) AND ((`ownership_token` IS NOT NULL))) AND ((`claimed_at` IS NOT NULL))) AND ((`lease_expires_at` IS NOT NULL))) AND ((`lease_expires_at` > `claimed_at`))) AND ((`retry_at` IS NULL))) AND ((`completed_at` IS NULL))))) OR ((((((((((`status`) = 'retry_wait')) AND ((`ownership_token` IS NULL))) AND ((`claimed_at` IS NULL))) AND ((`lease_expires_at` IS NULL))) AND ((`executing_at` IS NULL))) AND ((`retry_at` IS NOT NULL))) AND ((`completed_at` IS NULL))))) OR ((((((((((`status`) = 'completed')) AND ((`ownership_token` IS NULL))) AND ((`claimed_at` IS NULL))) AND ((`lease_expires_at` IS NULL))) AND ((`executing_at` IS NULL))) AND ((`retry_at` IS NULL))) AND ((`completed_at` IS NOT NULL))))) OR (((((((((((`status`) = 'exhausted')) AND ((`ownership_token` IS NULL))) AND ((`claimed_at` IS NULL))) AND ((`lease_expires_at` IS NULL))) AND ((`executing_at` IS NULL))) AND ((`retry_at` IS NULL))) AND ((`completed_at` IS NOT NULL))) AND ((`failure_count` = 3))))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_result_accounting' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE ((((((`status`) <> 'completed')) OR (((((((`verified_claim_count` >= `distinct_claim_count`)) AND ((`distinct_claim_count` = ((((((((`exact_repeat_claim_count` + `semantic_repeat_claim_count`)) + `baseline_claim_count`)) + `new_nonmeaningful_claim_count`)) + `new_meaningful_claim_count`))))) AND ((`usable_evidence_count` = ((((`baseline_claim_count` + `new_nonmeaningful_claim_count`)) + `new_meaningful_claim_count`))))) AND ((`meaningful_change_detected` = ((`new_meaningful_claim_count` > 0))))) AND (((((((((((((((`outcome`) = 'baseline_complete')) AND (((`phase`) = 'primary'))) AND ((NOT `meaningful_change_detected`))) AND ((`exact_repeat_claim_count` = 0))) AND ((`semantic_repeat_claim_count` = 0))) AND ((`new_nonmeaningful_claim_count` = 0))) AND ((`new_meaningful_claim_count` = 0))) AND ((`baseline_claim_count` = `distinct_claim_count`)))) OR ((((((`outcome`) = 'meaningful_change')) AND `meaningful_change_detected`) AND ((`new_meaningful_claim_count` > 0))))) OR (((((((`outcome`) = 'no_meaningful_change')) AND ((NOT `meaningful_change_detected`))) AND ((`usable_evidence_count` > 0))) AND ((`baseline_claim_count` = 0))))) OR (((((((`outcome`) = 'no_usable_evidence')) AND ((NOT `meaningful_change_detected`))) AND ((`usable_evidence_count` = 0))) AND ((`baseline_claim_count` = 0))))))))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_result_shape' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE ((((((((((((((((((((((`status`) = 'completed')) AND ((`verified_claim_count` IS NOT NULL))) AND ((`distinct_claim_count` IS NOT NULL))) AND ((`exact_repeat_claim_count` IS NOT NULL))) AND ((`semantic_repeat_claim_count` IS NOT NULL))) AND ((`baseline_claim_count` IS NOT NULL))) AND ((`new_nonmeaningful_claim_count` IS NOT NULL))) AND ((`new_meaningful_claim_count` IS NOT NULL))) AND ((`usable_evidence_count` IS NOT NULL))) AND ((`meaningful_change_detected` IS NOT NULL))) AND ((`outcome` IS NOT NULL))) AND ((`evidence_references` IS NOT NULL))) AND ((app_json_type(`evidence_references`) = 'array'))) AND ((JSON_LENGTH(`evidence_references`) <= 100))) AND ((`assessor_version` IS NOT NULL))) AND (REGEXP_LIKE((`assessor_version`), '^[a-zA-Z0-9_.:-]{1,100}$', 'c')))) OR ((((((((((((((((((`status`) <> 'completed')) AND ((`verified_claim_count` IS NULL))) AND ((`distinct_claim_count` IS NULL))) AND ((`exact_repeat_claim_count` IS NULL))) AND ((`semantic_repeat_claim_count` IS NULL))) AND ((`baseline_claim_count` IS NULL))) AND ((`new_nonmeaningful_claim_count` IS NULL))) AND ((`new_meaningful_claim_count` IS NULL))) AND ((`usable_evidence_count` IS NULL))) AND ((`meaningful_change_detected` IS NULL))) AND ((`outcome` IS NULL))) AND ((`evidence_references` IS NULL))) AND ((`assessor_version` IS NULL))) AND ((`model_provider` IS NULL))) AND ((`model_name` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessments_attempt_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE (((`attempt_count` >= 0))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessments_failure_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE (((((`failure_count` >= 0)) AND ((`failure_count` <= 3))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessments_outcome_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE (((((`outcome` IS NULL)) OR (((`outcome`) IN ('baseline_complete', 'meaningful_change', 'no_meaningful_change', 'no_usable_evidence')))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessments_phase_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE ((((`phase`) IN ('primary', 'fallback')))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessments_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE ((((`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'exhausted')))) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessments_meaningful_change_detected_boolean' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` WHERE (`meaningful_change_detected` IN (0,1)) IS FALSE
UNION ALL
SELECT 'destination_evidence_assessment_destination_fk' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'destination_evidence_assessment_discovery_fk' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` child WHERE child.`discovery_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_discoveries` parent WHERE parent.`id`=child.`discovery_id`)
UNION ALL
SELECT 'destination_evidence_assessment_run_fk' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` child WHERE child.`research_run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_runs` parent WHERE parent.`id`=child.`research_run_id`)
UNION ALL
SELECT 'destination_evidence_assessment_verification_destination_fk' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_assessments` child WHERE child.`verification_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_verifications` parent WHERE parent.`id`=child.`verification_id` AND parent.`destination_id`=child.`destination_id`)
UNION ALL
SELECT 'destination_evidence_claims_category_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_claims` WHERE ((((`category`) IN ('opening', 'event', 'operating_change', 'access_update', 'destination_update', 'destination_fact')))) IS FALSE
UNION ALL
SELECT 'destination_evidence_claims_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_claims` WHERE ((((`claim_hash`) = SHA2((`statement`), 256)))) IS FALSE
UNION ALL
SELECT 'destination_evidence_claims_check1' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_claims` WHERE ((((`support_extract`) = (`statement`)))) IS FALSE
UNION ALL
SELECT 'destination_evidence_claims_check2' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_claims` WHERE ((((`support_reference`) = (CONCAT('sentence:', SHA2((`statement`), 256)))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_claims_statement_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_claims` WHERE (((((CHAR_LENGTH((`statement`)) >= 15)) AND ((CHAR_LENGTH((`statement`)) <= 240))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_claims_verification_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_claims` WHERE ((((`verification_status`) = 'verified'))) IS FALSE
UNION ALL
SELECT 'destination_evidence_claims_source_evidence_id_verificatio_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_claims` child WHERE child.`source_evidence_id` IS NOT NULL AND child.`verification_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_source_evidence` parent WHERE parent.`id`=child.`source_evidence_id` AND parent.`verification_id`=child.`verification_id` AND parent.`destination_id`=child.`destination_id`)
UNION ALL
SELECT 'destination_evidence_recoveries_reason_code_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_recoveries` WHERE (`evidence_failure_recoverable`(`reason_code`)) IS FALSE
UNION ALL
SELECT 'destination_evidence_recoveries_requested_by_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_recoveries` WHERE ((REGEXP_LIKE((`requested_by`), '^[a-zA-Z0-9_.:@-]{1,100}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_evidence_recoveries_state_before_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_recoveries` WHERE (((app_json_type(`state_before`) = 'object'))) IS FALSE
UNION ALL
SELECT 'destination_evidence_recoveri_verification_id_discovery_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_recoveries` child WHERE child.`verification_id` IS NOT NULL AND child.`discovery_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND child.`research_run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_verifications` parent WHERE parent.`id`=child.`verification_id` AND parent.`discovery_id`=child.`discovery_id` AND parent.`destination_id`=child.`destination_id` AND parent.`research_run_id`=child.`research_run_id`)
UNION ALL
SELECT 'destination_evidence_verification_attempts_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verification_attempts` WHERE (((`lease_expires_at` > `claimed_at`))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verification_attempts_check1' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verification_attempts` WHERE ((((((`status`) = 'running')) = ((`completed_at` IS NULL))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verification_attempts_check2' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verification_attempts` WHERE (((((`completed_at` IS NULL)) OR ((`completed_at` >= `claimed_at`))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verification_attempts_claim_number_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verification_attempts` WHERE (((`claim_number` > 0))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verification_attempts_error_code_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verification_attempts` WHERE ((REGEXP_LIKE((`error_code`), '^[a-z_]{1,64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verification_attempts_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verification_attempts` WHERE ((((`status`) IN ('running', 'completed', 'failed', 'expired')))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verification_attempts_verification_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verification_attempts` child WHERE child.`verification_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_verifications` parent WHERE parent.`id`=child.`verification_id`)
UNION ALL
SELECT 'destination_evidence_verifications_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE ((((((`status`) <> 'exhausted')) OR ((`failure_count` >= 3))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verifications_claim_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE (((`claim_count` >= 0))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verifications_error_code_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE ((((`error_code`) IN ('lease_expired', 'worker_failed', 'dispatch_failed', 'provider_unavailable', 'provider_configuration', 'provider_rate_limited', 'provider_request_unavailable', 'provider_upstream_unavailable', 'provider_unsafe_response', 'provider_malformed_response', 'provider_missing_provenance', 'source_fetch_unavailable', 'provider_timeout', 'provider_invalid_response', 'provider_response_too_large')))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verifications_failure_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE (((`failure_count` >= 0))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verifications_geography_context_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE (((app_json_type(`geography_context`) = 'object'))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verifications_rejected_source_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE (((`rejected_source_count` >= 0))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verifications_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE ((((`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'exhausted')))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verifications_verified_claim_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE (((`verified_claim_count` >= 0))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verifications_verified_source_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE (((`verified_source_count` >= 0))) IS FALSE
UNION ALL
SELECT 'evidence_verification_completion' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE (((((((((((`status`) = 'completed')) AND ((`completed_at` IS NOT NULL))) AND ((`verified_source_count` IS NOT NULL))) AND ((`rejected_source_count` IS NOT NULL))) AND ((`verified_claim_count` IS NOT NULL)))) OR ((((((((`status`) <> 'completed')) AND ((`completed_at` IS NULL))) AND ((`verified_source_count` IS NULL))) AND ((`rejected_source_count` IS NULL))) AND ((`verified_claim_count` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'evidence_verification_ownership' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE ((((((((((((`status`) = 'running')) AND ((`ownership_token` IS NOT NULL))) AND ((`claimed_at` IS NOT NULL))) AND ((`lease_expires_at` > `claimed_at`))) AND ((`retry_at` IS NULL))) AND ((((`executing_at` IS NULL)) OR ((`executing_at` >= `claimed_at`)))))) OR ((((((((`status`) <> 'running')) AND ((`ownership_token` IS NULL))) AND ((`claimed_at` IS NULL))) AND ((`lease_expires_at` IS NULL))) AND ((`executing_at` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'evidence_verification_retry' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` WHERE ((((((`status`) = 'retry_wait')) = ((`retry_at` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'destination_evidence_verifica_discovery_id_destination_id__fkey' AS contract_name, COUNT(*) AS violations FROM `destination_evidence_verifications` child WHERE child.`discovery_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND child.`research_run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_discoveries` parent WHERE parent.`id`=child.`discovery_id` AND parent.`destination_id`=child.`destination_id` AND parent.`research_run_id`=child.`research_run_id`)
UNION ALL
SELECT 'destination_local_evidence_category_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE ((((`category`) IN ('restaurant', 'cafe', 'medical', 'grocery', 'pharmacy', 'attraction', 'museum', 'park', 'landmark', 'shopping', 'activity', 'experience', 'food', 'destination')))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (((((`latitude` IS NULL)) = ((`longitude` IS NULL))))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_check1' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE ((((((`operating_status`) <> 'not_applicable')) OR (((`category`) IN ('food', 'destination')))))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_description_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (((((CHAR_LENGTH(`description`) >= 1)) AND ((CHAR_LENGTH(`description`) <= 1800))))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_excerpts_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE ((((((app_json_type(`excerpts`) = 'array')) AND ((((JSON_LENGTH(`excerpts`) >= 1)) AND ((JSON_LENGTH(`excerpts`) <= 8))))) AND ((OCTET_LENGTH(app_json_text((`excerpts`))) <= 16000))))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_geography_excerpt_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (((((CHAR_LENGTH(`geography_excerpt`) >= 1)) AND ((CHAR_LENGTH(`geography_excerpt`) <= 700))))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_identity_key_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (((CHAR_LENGTH((`identity_key`)) > 0))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_latitude_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (((((`latitude` >= CAST((app_integer('-90', 'integer')) AS DECIMAL(65,20)))) AND ((`latitude` <= CAST((90) AS DECIMAL(65,20))))))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_longitude_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (((((`longitude` >= CAST((app_integer('-180', 'integer')) AS DECIMAL(65,20)))) AND ((`longitude` <= CAST((180) AS DECIMAL(65,20))))))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_name_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (((CHAR_LENGTH((`name`)) > 0))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_operating_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE ((((`operating_status`) IN ('listed', 'operating', 'closed', 'permanently_closed', 'unknown', 'not_applicable')))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_rating_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (((((`rating` >= CAST((0) AS DECIMAL(65,20)))) AND ((`rating` <= CAST((5) AS DECIMAL(65,20))))))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_rating_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (((((`rating_count` >= 0)) AND ((`rating_count` <= 100000000))))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_source_authority_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE ((((`source_authority`) IN ('official_business', 'official_tourism', 'government', 'authoritative_profile', 'reputable_editorial')))) IS FALSE
UNION ALL
SELECT 'local_evidence_origin' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE ((((((((`source_evidence_id` IS NOT NULL)) AND ((`timely_check_id` IS NULL))) AND ((`timely_item_index` IS NULL)))) OR (((((`source_evidence_id` IS NULL)) AND ((`timely_check_id` IS NOT NULL))) AND ((((`timely_item_index` >= 0)) AND ((`timely_item_index` <= 5))))))))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_latitude_bounds' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (`latitude` BETWEEN -90 AND 90) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_longitude_bounds' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` WHERE (`longitude` BETWEEN -180 AND 180) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'destination_local_evidence_source_evidence_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` child WHERE child.`source_evidence_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_local_evidence_checks` parent WHERE parent.`source_evidence_id`=child.`source_evidence_id`)
UNION ALL
SELECT 'destination_local_evidence_timely_check_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence` child WHERE child.`timely_check_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_timely_checks` parent WHERE parent.`id`=child.`timely_check_id`)
UNION ALL
SELECT 'destination_local_evidence_checks_extractor_prompt_hash_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence_checks` WHERE ((REGEXP_LIKE(`extractor_prompt_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_checks_model_name_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence_checks` WHERE ((REGEXP_LIKE((`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_checks_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence_checks` WHERE ((((`status`) IN ('completed', 'unavailable', 'ineligible')))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_checks_verifier_prompt_hash_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence_checks` WHERE ((REGEXP_LIKE(`verifier_prompt_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_checks_version_check' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence_checks` WHERE ((((`version`) = 'verified-local-evidence-v1'))) IS FALSE
UNION ALL
SELECT 'destination_local_evidence_checks_source_evidence_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_local_evidence_checks` child WHERE child.`source_evidence_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_source_evidence` parent WHERE parent.`id`=child.`source_evidence_id`)
UNION ALL
SELECT 'destination_region_assignments_actor_check' AS contract_name, COUNT(*) AS violations FROM `destination_region_assignments` WHERE ((REGEXP_LIKE((`actor`), '^operator:[A-Za-z0-9._-]{1,100}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_region_assignments_region_check' AS contract_name, COUNT(*) AS violations FROM `destination_region_assignments` WHERE (((CHAR_LENGTH(app_trim((`region`), ' ', 'BOTH')) > 0))) IS FALSE
UNION ALL
SELECT 'destination_region_assignments_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_region_assignments` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'destination_discovery_shape' AS contract_name, COUNT(*) AS violations FROM `destination_research_discoveries` WHERE ((((((((((((`phase`) IN ('primary', 'fallback'))) AND (REGEXP_LIKE((`provider`), '^[a-zA-Z0-9_.-]{1,100}$', 'c'))) AND ((((`candidate_count` >= 0)) AND ((`candidate_count` <= 20))))) AND ((app_json_type(`candidates`) = 'array'))) AND ((JSON_LENGTH(`candidates`) = `candidate_count`))) AND ((OCTET_LENGTH(app_json_text((`candidates`))) <= 131072))) AND ((app_json_type(`provider_metadata`) = 'object'))) AND ((OCTET_LENGTH(app_json_text((`provider_metadata`))) <= 4096))))) IS FALSE
UNION ALL
SELECT 'discovery_fallback_identity' AS contract_name, COUNT(*) AS violations FROM `destination_research_discoveries` WHERE (((((((`fallback_execution_id` IS NULL)) AND ((`fallback_ownership_token` IS NULL)))) OR ((((((`phase`) = 'fallback')) AND ((`fallback_execution_id` IS NOT NULL))) AND ((`fallback_ownership_token` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_research_discoveries_verification_pending_boolean' AS contract_name, COUNT(*) AS violations FROM `destination_research_discoveries` WHERE (`verification_pending` IN (0,1)) IS FALSE
UNION ALL
SELECT 'destination_research_discoveries_destination_id_foreign' AS contract_name, COUNT(*) AS violations FROM `destination_research_discoveries` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'destination_research_discoveries_research_run_id_foreign' AS contract_name, COUNT(*) AS violations FROM `destination_research_discoveries` child WHERE child.`research_run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_runs` parent WHERE parent.`id`=child.`research_run_id`)
UNION ALL
SELECT 'discovery_fallback_attempt_fk' AS contract_name, COUNT(*) AS violations FROM `destination_research_discoveries` child WHERE child.`fallback_execution_id` IS NOT NULL AND child.`fallback_ownership_token` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_fallback_attempts` parent WHERE parent.`fallback_id`=child.`fallback_execution_id` AND parent.`ownership_token`=child.`fallback_ownership_token`)
UNION ALL
SELECT 'discovery_fallback_origin_fk' AS contract_name, COUNT(*) AS violations FROM `destination_research_discoveries` child WHERE child.`fallback_execution_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND child.`research_run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_fallbacks` parent WHERE parent.`id`=child.`fallback_execution_id` AND parent.`destination_id`=child.`destination_id` AND parent.`research_run_id`=child.`research_run_id`)
UNION ALL
SELECT 'destination_research_fallback_attempts_attempt_number_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallback_attempts` WHERE (((`attempt_number` > 0))) IS FALSE
UNION ALL
SELECT 'destination_research_fallback_attempts_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallback_attempts` WHERE (((`lease_expires_at` > `claimed_at`))) IS FALSE
UNION ALL
SELECT 'destination_research_fallback_attempts_check1' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallback_attempts` WHERE ((((((((((`status`) = 'running')) AND ((`completed_at` IS NULL))) AND ((`failure_code` IS NULL)))) OR (((((((`status`) = 'completed')) AND ((`completed_at` IS NOT NULL))) AND ((`executing_at` IS NOT NULL))) AND ((`failure_code` IS NULL))))) OR (((((((`status`) IN ('failed', 'expired'))) AND ((`completed_at` IS NOT NULL))) AND ((`failure_code` IS NOT NULL))) AND (REGEXP_LIKE((`failure_code`), '^[a-z0-9_.-]{1,64}$', 'c'))))))) IS FALSE
UNION ALL
SELECT 'destination_research_fallback_attempts_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallback_attempts` WHERE ((((`status`) IN ('running', 'completed', 'failed', 'expired')))) IS FALSE
UNION ALL
SELECT 'destination_research_fallback_attempts_fallback_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallback_attempts` child WHERE child.`fallback_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_fallbacks` parent WHERE parent.`id`=child.`fallback_id`)
UNION ALL
SELECT 'destination_research_fallbacks_attempt_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE (((`attempt_count` >= 0))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE (((`window_started_at` < `window_ended_at`))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_check1' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE (((((((((((`status`) = 'running')) AND ((`ownership_token` IS NOT NULL))) AND ((`claimed_at` IS NOT NULL))) AND ((`lease_expires_at` IS NOT NULL))) AND ((`lease_expires_at` > `claimed_at`)))) OR ((((((((`status`) <> 'running')) AND ((`ownership_token` IS NULL))) AND ((`claimed_at` IS NULL))) AND ((`lease_expires_at` IS NULL))) AND ((`executing_at` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_check2' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE ((((((`status`) = 'retry_wait')) = ((`retry_at` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_check3' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE ((((((`status`) IN ('completed', 'exhausted'))) = ((`completed_at` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_check4' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE ((((((`status`) = 'exhausted')) = ((`failure_count` = 3))))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_check5' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE (((((`claimed_at` IS NULL)) OR ((`claimed_at` >= `authorized_at`))))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_check6' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE (((((`executing_at` IS NULL)) OR ((((`executing_at` >= `claimed_at`)) AND ((`executing_at` < `lease_expires_at`))))))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_check7' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE (((((`completed_at` IS NULL)) OR ((`completed_at` >= `authorized_at`))))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_failure_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE (((((`failure_count` >= 0)) AND ((`failure_count` <= 3))))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` WHERE ((((`status`) IN ('pending', 'running', 'retry_wait', 'completed', 'exhausted')))) IS FALSE
UNION ALL
SELECT 'destination_research_fallbacks_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'destination_research_fallbacks_primary_assessment_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` child WHERE child.`primary_assessment_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_assessments` parent WHERE parent.`id`=child.`primary_assessment_id`)
UNION ALL
SELECT 'destination_research_fallbacks_research_run_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_fallbacks` child WHERE child.`research_run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_runs` parent WHERE parent.`id`=child.`research_run_id`)
UNION ALL
SELECT 'destination_research_finalizations_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` WHERE (((`next_research_at` = ((`completed_at` + INTERVAL 3 DAY))))) IS FALSE
UNION ALL
SELECT 'destination_research_finalizations_check1' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` WHERE (((`meaningful_change_detected` = (((`status`) = 'succeeded_changed'))))) IS FALSE
UNION ALL
SELECT 'destination_research_finalizations_evidence_references_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` WHERE (((app_json_type(`evidence_references`) = 'array'))) IS FALSE
UNION ALL
SELECT 'destination_research_finalizations_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` WHERE ((((`status`) IN ('succeeded_changed', 'succeeded_no_change')))) IS FALSE
UNION ALL
SELECT 'destination_research_finalizations_usable_evidence_count_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` WHERE (((`usable_evidence_count` >= 0))) IS FALSE
UNION ALL
SELECT 'destination_research_finalizations_meaningful_change_detected_boolean' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` WHERE (`meaningful_change_detected` IN (0,1)) IS FALSE
UNION ALL
SELECT 'destination_research_finalizations_assessment_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` child WHERE child.`assessment_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_assessments` parent WHERE parent.`id`=child.`assessment_id`)
UNION ALL
SELECT 'destination_research_finalizations_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'destination_research_finalizations_fallback_execution_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` child WHERE child.`fallback_execution_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_fallbacks` parent WHERE parent.`id`=child.`fallback_execution_id`)
UNION ALL
SELECT 'destination_research_finalizations_research_run_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` child WHERE child.`research_run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_runs` parent WHERE parent.`id`=child.`research_run_id`)
UNION ALL
SELECT 'destination_research_finalizations_verification_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_finalizations` child WHERE child.`verification_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_verifications` parent WHERE parent.`id`=child.`verification_id`)
UNION ALL
SELECT 'destination_research_recoveries_reason_check' AS contract_name, COUNT(*) AS violations FROM `destination_research_recoveries` WHERE (((((CHAR_LENGTH(`reason`) >= 10)) AND ((CHAR_LENGTH(`reason`) <= 1000))))) IS FALSE
UNION ALL
SELECT 'destination_research_recoveries_research_run_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_recoveries` child WHERE child.`research_run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_runs` parent WHERE parent.`id`=child.`research_run_id`)
UNION ALL
SELECT 'destination_research_recoveries_state_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_recoveries` child WHERE child.`state_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_states` parent WHERE parent.`id`=child.`state_id`)
UNION ALL
SELECT 'destination_research_run_handoff' AS contract_name, COUNT(*) AS violations FROM `destination_research_runs` WHERE ((((((`status`) <> 'awaiting_verification')) OR (((((((`usable_evidence_count` IS NULL)) AND ((`meaningful_change_detected` IS NULL))) AND ((`evidence_references` IS NULL))) AND ((`failure_code` IS NULL))) AND ((`failure_message` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_research_run_mode' AS contract_name, COUNT(*) AS violations FROM `destination_research_runs` WHERE ((((`research_mode`) IN ('initial', 'recurring', 'retry', 'recovery')))) IS FALSE
UNION ALL
SELECT 'destination_research_run_result' AS contract_name, COUNT(*) AS violations FROM `destination_research_runs` WHERE (((((((((((((((`primary_usable_evidence_count` IS NULL)) OR ((`primary_usable_evidence_count` >= 0)))) AND ((((`usable_evidence_count` IS NULL)) OR ((`usable_evidence_count` >= 0))))) AND ((((`meaningful_change_detected` IS NOT TRUE)) OR ((((`usable_evidence_count` IS NOT NULL)) AND ((`usable_evidence_count` > 0))))))) AND (((((((`status`) = 'running')) AND ((`completed_at` IS NULL)))) OR (((((`status`) <> 'running')) AND ((`completed_at` IS NOT NULL))))))) AND (((((`status`) NOT IN ('succeeded_changed', 'succeeded_no_change'))) OR (((((`usable_evidence_count` IS NOT NULL)) AND ((`meaningful_change_detected` IS NOT NULL))) AND ((`primary_usable_evidence_count` IS NOT NULL))))))) AND (((((`status`) <> 'succeeded_changed')) OR ((((`usable_evidence_count` > 0)) AND `meaningful_change_detected`))))) AND (((((`status`) <> 'succeeded_no_change')) OR ((NOT `meaningful_change_detected`))))) AND (((((`status`) NOT IN ('failed', 'deferred', 'expired'))) OR ((((`usable_evidence_count` IS NULL)) AND ((`meaningful_change_detected` IS NULL))))))) AND (((((((`fallback_started_at` IS NULL)) AND ((`fallback_window_started_at` IS NULL))) AND ((`fallback_window_ended_at` IS NULL)))) OR ((((((((((`fallback_started_at` IS NOT NULL)) AND ((`fallback_window_started_at` IS NOT NULL))) AND ((`fallback_window_ended_at` IS NOT NULL))) AND ((`primary_usable_evidence_count` IS NOT NULL))) AND ((`primary_usable_evidence_count` = 0))) AND ((`primary_provider` IS NOT NULL))) AND ((`fallback_window_started_at` < `window_started_at`))) AND ((`fallback_window_ended_at` = `window_ended_at`))))))) AND ((((`completed_at` IS NULL)) OR ((`completed_at` >= `started_at`))))))) IS FALSE
UNION ALL
SELECT 'destination_research_run_scope' AS contract_name, COUNT(*) AS violations FROM `destination_research_runs` WHERE (((((((((`research_scope`) = 'baseline')) AND ((`window_started_at` IS NULL))) AND ((`fallback_started_at` IS NULL)))) OR ((((((`research_scope`) = 'recent_changes')) AND ((`window_started_at` IS NOT NULL))) AND ((`window_started_at` < `window_ended_at`))))))) IS FALSE
UNION ALL
SELECT 'destination_research_run_status' AS contract_name, COUNT(*) AS violations FROM `destination_research_runs` WHERE ((((`status`) IN ('running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred', 'expired', 'awaiting_verification', 'superseded')))) IS FALSE
UNION ALL
SELECT 'destination_research_run_supersession' AS contract_name, COUNT(*) AS violations FROM `destination_research_runs` WHERE ((((((((((((((((((`status`) = 'superseded')) AND ((`superseded_by_discovery_id` IS NOT NULL))) AND ((`superseded_from_status` IS NOT NULL))) AND (((`superseded_from_status`) IN ('running', 'awaiting_verification')))) AND ((`superseded_at` IS NOT NULL))) AND ((`completed_at` IS NOT NULL))) AND ((`superseded_at` >= `completed_at`))) AND ((`usable_evidence_count` IS NULL))) AND ((`meaningful_change_detected` IS NULL))) AND ((`evidence_references` IS NULL))) AND ((`failure_code` IS NULL))) AND ((`failure_message` IS NULL)))) OR (((((((`status`) <> 'superseded')) AND ((`superseded_by_discovery_id` IS NULL))) AND ((`superseded_from_status` IS NULL))) AND ((`superseded_at` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_research_runs_meaningful_change_detected_boolean' AS contract_name, COUNT(*) AS violations FROM `destination_research_runs` WHERE (`meaningful_change_detected` IN (0,1)) IS FALSE
UNION ALL
SELECT 'destination_research_runs_destination_id_foreign' AS contract_name, COUNT(*) AS violations FROM `destination_research_runs` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'destination_research_runs_evidence_recovery_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_runs` child WHERE child.`evidence_recovery_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_recoveries` parent WHERE parent.`id`=child.`evidence_recovery_id`)
UNION ALL
SELECT 'destination_research_runs_superseded_by_discovery_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_runs` child WHERE child.`superseded_by_discovery_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_discoveries` parent WHERE parent.`id`=child.`superseded_by_discovery_id`)
UNION ALL
SELECT 'assessment_wait_releases_ownership' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` WHERE ((((((`status`) <> 'awaiting_assessment')) OR (((((`run_token` IS NULL)) AND ((`lease_expires_at` IS NULL))) AND ((`retry_at` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_research_assessment_identity' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` WHERE ((((((`status`) = 'awaiting_assessment')) = ((`assessment_verification_id` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'destination_research_attempts_nonnegative' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` WHERE (((`consecutive_unsuccessful_cycles` >= 0))) IS FALSE
UNION ALL
SELECT 'destination_research_failure_count' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` WHERE (((`failure_count` >= 0))) IS FALSE
UNION ALL
SELECT 'destination_research_fallback' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` WHERE ((((`fallback_status`) IN ('not_evaluated', 'not_eligible', 'eligible', 'executed')))) IS FALSE
UNION ALL
SELECT 'destination_research_status' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` WHERE ((((`status`) IN ('pending', 'running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred', 'awaiting_verification', 'awaiting_assessment', 'awaiting_fallback')))) IS FALSE
UNION ALL
SELECT 'destination_research_wait_releases_ownership' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` WHERE ((((((`status`) <> 'awaiting_verification')) OR (((((`run_token` IS NULL)) AND ((`lease_expires_at` IS NULL))) AND ((`retry_at` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'fallback_state_shape' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` WHERE ((((((((`status`) <> 'awaiting_fallback')) OR ((((((`fallback_execution_id` IS NOT NULL)) AND ((`run_token` IS NULL))) AND ((`lease_expires_at` IS NULL))) AND ((`retry_at` IS NULL)))))) AND ((((`fallback_execution_id` IS NULL)) OR (((`status`) IN ('awaiting_fallback', 'awaiting_verification', 'awaiting_assessment')))))))) IS FALSE
UNION ALL
SELECT 'destination_research_assessment_verification_fk' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` child WHERE child.`assessment_verification_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_verifications` parent WHERE parent.`id`=child.`assessment_verification_id` AND parent.`destination_id`=child.`destination_id`)
UNION ALL
SELECT 'destination_research_states_destination_id_foreign' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'destination_research_states_fallback_execution_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_research_states` child WHERE child.`fallback_execution_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_research_fallbacks` parent WHERE parent.`id`=child.`fallback_execution_id`)
UNION ALL
SELECT 'destination_source_evidence_candidate_index_check' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE (((`candidate_index` >= 0))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_check' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((((`url_hash`) = SHA2((`canonical_url`), 256)))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_check1' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((((((`verification_status`) = 'rejected')) = ((`rejection_reason` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_check2' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((((((`verification_status`) <> 'verified')) OR ((((((((`fetch_status`) = 'fetched')) AND ((`content_fingerprint` IS NOT NULL))) AND (((`geography_status`) = 'confirmed'))) AND ((`geography_support` IS NOT NULL))) AND (((`window_status`) IN ('baseline_current', 'within_window')))))))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_check3' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE (((((`published_at` IS NULL)) = ((`publication_support` IS NULL))))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_check4' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE (((((`source_updated_at` IS NULL)) = ((`update_support` IS NULL))))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_check5' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE (((((`published_at` IS NULL)) OR ((`published_at` <= `verified_at`))))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_check6' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE (((((`source_updated_at` IS NULL)) OR ((`source_updated_at` <= `verified_at`))))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_check7' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE (((((`fetched_at` IS NULL)) OR ((`fetched_at` <= `verified_at`))))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_content_fingerprint_check' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((REGEXP_LIKE(`content_fingerprint`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_fetch_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((((`fetch_status`) IN ('fetched', 'unsupported', 'invalid', 'unavailable')))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_geography_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((((`geography_status`) IN ('confirmed', 'probable', 'ambiguous', 'mismatch', 'unknown')))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_rejection_reason_check' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((((`rejection_reason`) IN ('empty_content', 'unsupported_source', 'fetch_url_too_long', 'geography_mismatch', 'geography_unconfirmed', 'outside_research_window', 'insufficient_event_timing', 'no_supported_atomic_claim', 'invalid_candidate', 'duplicate_source', 'duplicate_content', 'source_unavailable')))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_representation_check' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((((`representation`) IN ('persisted_web_fetch_extract', 'anthropic_web_fetch', 'invalid_candidate')))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_verification_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((((`verification_status`) IN ('verified', 'rejected')))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_verifier_version_check' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((((`verifier_version`) = 'extractive_v1'))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_window_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` WHERE ((((`window_status`) IN ('baseline_current', 'within_window', 'outside_window', 'unknown')))) IS FALSE
UNION ALL
SELECT 'destination_source_evidence_attempt_id_verification_id_own_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` child WHERE child.`attempt_id` IS NOT NULL AND child.`verification_id` IS NOT NULL AND child.`ownership_token` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_verification_attempts` parent WHERE parent.`id`=child.`attempt_id` AND parent.`verification_id`=child.`verification_id` AND parent.`ownership_token`=child.`ownership_token`)
UNION ALL
SELECT 'destination_source_evidence_verification_id_discovery_id_d_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_source_evidence` child WHERE child.`verification_id` IS NOT NULL AND child.`discovery_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND child.`research_run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_verifications` parent WHERE parent.`id`=child.`verification_id` AND parent.`discovery_id`=child.`discovery_id` AND parent.`destination_id`=child.`destination_id` AND parent.`research_run_id`=child.`research_run_id`)
UNION ALL
SELECT 'destination_timely_candidates_url_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_candidates` WHERE (((((CHAR_LENGTH(`url`) >= 12)) AND ((CHAR_LENGTH(`url`) <= 2048))))) IS FALSE
UNION ALL
SELECT 'destination_timely_candidates_observed_task_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_timely_candidates` child WHERE child.`observed_task_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_timely_tasks` parent WHERE parent.`id`=child.`observed_task_id`)
UNION ALL
SELECT 'destination_timely_candidates_run_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_timely_candidates` child WHERE child.`run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_timely_runs` parent WHERE parent.`id`=child.`run_id`)
UNION ALL
SELECT 'destination_timely_checks_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_checks` WHERE ((((((`status`) <> 'verified')) OR (((((`page_text` IS NOT NULL)) AND ((`fetched_at` IS NOT NULL))) AND ((`page_hash` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_timely_checks_items_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_checks` WHERE (((((app_json_type(`items`) = 'array')) AND ((JSON_LENGTH(`items`) <= 6))))) IS FALSE
UNION ALL
SELECT 'destination_timely_checks_page_text_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_checks` WHERE (((OCTET_LENGTH(`page_text`) <= 65536))) IS FALSE
UNION ALL
SELECT 'destination_timely_checks_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_checks` WHERE ((((`status`) IN ('verified', 'unavailable', 'rejected')))) IS FALSE
UNION ALL
SELECT 'destination_timely_checks_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_timely_checks` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'destination_timely_checks_task_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_timely_checks` child WHERE child.`task_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_timely_tasks` parent WHERE parent.`id`=child.`task_id`)
UNION ALL
SELECT 'destination_timely_editorials_attempts_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_editorials` WHERE (((((`attempts` >= 0)) AND ((`attempts` <= 2))))) IS FALSE
UNION ALL
SELECT 'destination_timely_editorials_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_editorials` WHERE ((((((`status`) = 'running')) = ((((`ownership_token` IS NOT NULL)) AND ((`lease_expires_at` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_timely_editorials_check1' AS contract_name, COUNT(*) AS violations FROM `destination_timely_editorials` WHERE ((((((((((`status`) = 'ready')) AND ((`section` IS NOT NULL))) AND ((`verification` IS NOT NULL))) AND ((`body_hash` IS NOT NULL)))) OR (((((((`status`) <> 'ready')) AND ((`section` IS NULL))) AND ((`verification` IS NULL))) AND ((`body_hash` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_timely_editorials_evidence_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_editorials` WHERE (((((app_json_type(`evidence`) = 'array')) AND ((((JSON_LENGTH(`evidence`) >= 1)) AND ((JSON_LENGTH(`evidence`) <= 3))))))) IS FALSE
UNION ALL
SELECT 'destination_timely_editorials_section_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_editorials` WHERE (((OCTET_LENGTH(app_json_text((`section`))) <= 16000))) IS FALSE
UNION ALL
SELECT 'destination_timely_editorials_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_editorials` WHERE ((((`status`) IN ('pending', 'running', 'ready', 'failed')))) IS FALSE
UNION ALL
SELECT 'destination_timely_editorials_property_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_timely_editorials` child WHERE child.`property_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id`)
UNION ALL
SELECT 'destination_timely_editorials_run_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_timely_editorials` child WHERE child.`run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_timely_runs` parent WHERE parent.`id`=child.`run_id`)
UNION ALL
SELECT 'destination_timely_runs_revision_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_runs` WHERE (((((`revision` >= 1)) AND ((`revision` <= 2))))) IS FALSE
UNION ALL
SELECT 'destination_timely_runs_scope_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_runs` WHERE (((app_json_type(`scope`) = 'object'))) IS FALSE
UNION ALL
SELECT 'destination_timely_runs_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_timely_runs` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'destination_timely_tasks_attempts_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_tasks` WHERE (((((`attempts` >= 0)) AND ((`attempts` <= 2))))) IS FALSE
UNION ALL
SELECT 'destination_timely_tasks_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_tasks` WHERE ((((((`kind`) = 'discovery')) = (((`url`) = ''))))) IS FALSE
UNION ALL
SELECT 'destination_timely_tasks_check1' AS contract_name, COUNT(*) AS violations FROM `destination_timely_tasks` WHERE ((((((`status`) = 'running')) = ((((`ownership_token` IS NOT NULL)) AND ((`lease_expires_at` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'destination_timely_tasks_kind_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_tasks` WHERE ((((`kind`) IN ('discovery', 'page')))) IS FALSE
UNION ALL
SELECT 'destination_timely_tasks_status_check' AS contract_name, COUNT(*) AS violations FROM `destination_timely_tasks` WHERE ((((`status`) IN ('pending', 'running', 'completed', 'failed')))) IS FALSE
UNION ALL
SELECT 'destination_timely_tasks_run_id_fkey' AS contract_name, COUNT(*) AS violations FROM `destination_timely_tasks` child WHERE child.`run_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_timely_runs` parent WHERE parent.`id`=child.`run_id`)
UNION ALL
SELECT 'destinations_latitude_bounds' AS contract_name, COUNT(*) AS violations FROM `destinations` WHERE (`latitude` BETWEEN -90 AND 90) IS FALSE
UNION ALL
SELECT 'destinations_longitude_bounds' AS contract_name, COUNT(*) AS violations FROM `destinations` WHERE (`longitude` BETWEEN -180 AND 180) IS FALSE
UNION ALL
SELECT 'destinations_parent_destination_id_foreign' AS contract_name, COUNT(*) AS violations FROM `destinations` child WHERE child.`parent_destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`parent_destination_id`)
UNION ALL
SELECT 'evidence_provider_cooldowns_provider_check' AS contract_name, COUNT(*) AS violations FROM `evidence_provider_cooldowns` WHERE ((((`provider`) = 'anthropic'))) IS FALSE
UNION ALL
SELECT 'property_ingestion_outcome_check' AS contract_name, COUNT(*) AS violations FROM `property_ingestion_events` WHERE ((((`ingestion_outcome`) IN ('created', 'updated', 'unchanged')))) IS FALSE
UNION ALL
SELECT 'property_ingestion_payload_hash_check' AS contract_name, COUNT(*) AS violations FROM `property_ingestion_events` WHERE ((REGEXP_LIKE(`payload_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'property_ingestion_destination_fk' AS contract_name, COUNT(*) AS violations FROM `property_ingestion_events` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'property_ingestion_snapshot_origin_fk' AS contract_name, COUNT(*) AS violations FROM `property_ingestion_events` child WHERE child.`property_snapshot_id` IS NOT NULL AND child.`source_system` IS NOT NULL AND child.`source_property_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `property_snapshots` parent WHERE parent.`id`=child.`property_snapshot_id` AND parent.`source_system`=child.`source_system` AND parent.`source_property_id`=child.`source_property_id` AND parent.`destination_id`=child.`destination_id`)
UNION ALL
SELECT 'property_location_resolution_hash_check' AS contract_name, COUNT(*) AS violations FROM `property_location_resolutions` WHERE ((REGEXP_LIKE(`source_location_hash`, '^[0-9a-f]{64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'property_location_resolution_place_id_check' AS contract_name, COUNT(*) AS violations FROM `property_location_resolutions` WHERE ((((((OCTET_LENGTH(`external_place_id`) > 0)) AND ((OCTET_LENGTH(`external_place_id`) <= 262144))) AND (NOT REGEXP_LIKE(`external_place_id`, '[[:cntrl:]]', 'c'))))) IS FALSE
UNION ALL
SELECT 'property_location_resolution_provider_check' AS contract_name, COUNT(*) AS violations FROM `property_location_resolutions` WHERE ((REGEXP_LIKE((`provider`), '^[a-z0-9_.-]{1,50}$', 'c'))) IS FALSE
UNION ALL
SELECT 'property_location_resolution_version_check' AS contract_name, COUNT(*) AS violations FROM `property_location_resolutions` WHERE ((REGEXP_LIKE((`resolver_version`), '^[a-zA-Z0-9_.-]{1,64}$', 'c'))) IS FALSE
UNION ALL
SELECT 'property_snapshots_is_current_boolean' AS contract_name, COUNT(*) AS violations FROM `property_snapshots` WHERE (`is_current` IN (0,1)) IS FALSE
UNION ALL
SELECT 'property_snapshots_latitude_bounds' AS contract_name, COUNT(*) AS violations FROM `property_snapshots` WHERE (`latitude` BETWEEN -90 AND 90) IS FALSE
UNION ALL
SELECT 'property_snapshots_longitude_bounds' AS contract_name, COUNT(*) AS violations FROM `property_snapshots` WHERE (`longitude` BETWEEN -180 AND 180) IS FALSE
UNION ALL
SELECT 'property_snapshots_destination_id_foreign' AS contract_name, COUNT(*) AS violations FROM `property_snapshots` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'provider_calls_input_tokens_check' AS contract_name, COUNT(*) AS violations FROM `provider_calls` WHERE (((`input_tokens` >= 0))) IS FALSE
UNION ALL
SELECT 'provider_calls_output_tokens_check' AS contract_name, COUNT(*) AS violations FROM `provider_calls` WHERE (((`output_tokens` >= 0))) IS FALSE
UNION ALL
SELECT 'provider_calls_reserved_tokens_check' AS contract_name, COUNT(*) AS violations FROM `provider_calls` WHERE (((`reserved_tokens` >= 0))) IS FALSE
UNION ALL
SELECT 'provider_calls_route_check' AS contract_name, COUNT(*) AS violations FROM `provider_calls` WHERE ((REGEXP_LIKE((`route`), '^[a-z_]{1,32}$', 'c'))) IS FALSE
UNION ALL
SELECT 'provider_calls_day_fkey' AS contract_name, COUNT(*) AS violations FROM `provider_calls` child WHERE child.`day` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `provider_usage_days` parent WHERE parent.`day`=child.`day`)
UNION ALL
SELECT 'provider_usage_days_calls_check' AS contract_name, COUNT(*) AS violations FROM `provider_usage_days` WHERE (((`calls` >= 0))) IS FALSE
UNION ALL
SELECT 'provider_usage_days_reserved_tokens_check' AS contract_name, COUNT(*) AS violations FROM `provider_usage_days` WHERE (((`reserved_tokens` >= 0))) IS FALSE
UNION ALL
SELECT 'provider_usage_days_used_tokens_check' AS contract_name, COUNT(*) AS violations FROM `provider_usage_days` WHERE (((`used_tokens` >= 0))) IS FALSE
UNION ALL
SELECT 'seo_attempt_reason_semantics' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` WHERE (((((((((((`status`) IN ('running', 'completed'))) AND ((`reason_code` IS NULL)))) OR (((((`status`) = 'expired')) AND (((`reason_code`) = 'lease_expired'))))) OR (((((`status`) = 'failed')) AND (((`reason_code`) IN ('worker_failed', 'dispatch_failed', 'planner_unavailable', 'planner_configuration', 'planner_rate_limited', 'planner_timeout', 'planner_invalid_response', 'planner_upstream_unavailable', 'planner_response_too_large')))))) OR (((((`status`) = 'deferred')) AND (((`reason_code`) IN ('feature_disabled', 'policy_unavailable', 'locale_policy_unavailable', 'target_locale_unavailable', 'content_type_disabled', 'inventory_unavailable', 'inventory_changed', 'policy_changed', 'destination_unavailable', 'target_unavailable', 'target_identity_changed', 'singleton_conflict', 'slug_collision', 'unsafe_source_data')))))) OR (((((`status`) = 'discarded')) AND (((`reason_code`) IN ('feature_disabled', 'inventory_changed', 'policy_changed')))))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_attempts_attempt_number_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` WHERE (((`attempt_number` > 0))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_attempts_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` WHERE (((((`lease_expires_at` > `claimed_at`)) AND ((`lease_expires_at` <= ((`claimed_at` + INTERVAL 300 SECOND))))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_attempts_check1' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` WHERE ((((((`status`) = 'running')) = ((`completed_at` IS NULL))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_attempts_check2' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` WHERE ((((((`status`) IN ('running', 'completed'))) = ((`reason_code` IS NULL))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_attempts_check3' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` WHERE (((((`executing_at` IS NULL)) = ((`input_token` IS NULL))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_attempts_check4' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` WHERE (((((`executing_at` IS NULL)) OR ((((`executing_at` >= `claimed_at`)) AND ((`executing_at` < `lease_expires_at`))))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_attempts_check5' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` WHERE (((((`completed_at` IS NULL)) OR ((`completed_at` >= COALESCE(`executing_at`, `claimed_at`)))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_attempts_status_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` WHERE ((((`status`) IN ('running', 'completed', 'failed', 'expired', 'deferred', 'discarded')))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_attempts_evaluation_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` child WHERE child.`evaluation_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plan_evaluations` parent WHERE parent.`id`=child.`evaluation_id`)
UNION ALL
SELECT 'seo_content_plan_attempts_policy_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_attempts` child WHERE child.`policy_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_planning_policies` parent WHERE parent.`id`=child.`policy_id`)
UNION ALL
SELECT 'seo_content_plan_evaluations_attempt_count_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE (((`attempt_count` >= 0))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE (((((((`max_failures` >= 1)) AND ((`max_failures` <= 5)))) AND ((`failure_count` <= `max_failures`))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_check1' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE (((((((((((`status`) = 'running')) AND ((`ownership_token` IS NOT NULL))) AND ((`claimed_at` IS NOT NULL))) AND ((`lease_expires_at` IS NOT NULL))) AND ((`lease_expires_at` > `claimed_at`)))) OR ((((((((`status`) <> 'running')) AND ((`ownership_token` IS NULL))) AND ((`claimed_at` IS NULL))) AND ((`lease_expires_at` IS NULL))) AND ((`executing_at` IS NULL))))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_check2' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE ((((((`status`) IN ('retry_wait', 'inventory_wait', 'policy_wait', 'reconciliation_required'))) = ((`retry_at` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_check3' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE ((((((`status`) IN ('completed', 'exhausted'))) = ((`completed_at` IS NOT NULL))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_check4' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE ((((((`status`) = 'exhausted')) = ((`failure_count` = `max_failures`))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_check5' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE ((((((`status`) = 'completed')) = ((NOT (NOT ((`reason_code`) <=> 'plan_created'))))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_check6' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE (((((`executing_at` IS NULL)) OR ((((`executing_at` >= `claimed_at`)) AND ((`executing_at` < `lease_expires_at`))))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_failure_count_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE (((`failure_count` >= 0))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_reason_code_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE ((((`reason_code`) IN ('plan_created', 'feature_disabled', 'policy_unavailable', 'locale_policy_unavailable', 'target_locale_unavailable', 'content_type_disabled', 'inventory_unavailable', 'inventory_changed', 'policy_changed', 'destination_unavailable', 'target_unavailable', 'target_identity_changed', 'singleton_conflict', 'slug_collision', 'unsafe_source_data', 'lease_expired', 'worker_failed', 'dispatch_failed', 'planner_unavailable', 'planner_configuration', 'planner_rate_limited', 'planner_timeout', 'planner_invalid_response', 'planner_upstream_unavailable', 'planner_response_too_large')))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_status_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` WHERE ((((`status`) IN ('pending', 'running', 'retry_wait', 'inventory_wait', 'policy_wait', 'reconciliation_required', 'completed', 'exhausted')))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_evaluations_destination_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` child WHERE child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destinations` parent WHERE parent.`id`=child.`destination_id`)
UNION ALL
SELECT 'seo_content_plan_evaluations_editorial_revision_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` child WHERE child.`editorial_revision_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_editorial_revisions` parent WHERE parent.`id`=child.`editorial_revision_id`)
UNION ALL
SELECT 'seo_content_plan_evaluations_opportunity_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` child WHERE child.`opportunity_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunities` parent WHERE parent.`id`=child.`opportunity_id`)
UNION ALL
SELECT 'seo_content_plan_evaluations_supersedes_evaluation_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` child WHERE child.`supersedes_evaluation_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plan_evaluations` parent WHERE parent.`id`=child.`supersedes_evaluation_id`)
UNION ALL
SELECT 'seo_content_plan_evaluations_waiting_policy_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` child WHERE child.`waiting_policy_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_planning_policies` parent WHERE parent.`id`=child.`waiting_policy_id`)
UNION ALL
SELECT 'seo_content_plan_evaluations_waiting_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evaluations` child WHERE child.`waiting_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_snapshots` parent WHERE parent.`id`=child.`waiting_snapshot_id`)
UNION ALL
SELECT 'seo_content_plan_evidence_assessment_decision_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evidence` child WHERE child.`assessment_decision_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `destination_evidence_assessment_claims` parent WHERE parent.`id`=child.`assessment_decision_id`)
UNION ALL
SELECT 'seo_content_plan_evidence_opportunity_id_evidence_claim_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evidence` child WHERE child.`opportunity_id` IS NOT NULL AND child.`evidence_claim_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_opportunity_evidence` parent WHERE parent.`opportunity_id`=child.`opportunity_id` AND parent.`evidence_claim_id`=child.`evidence_claim_id`)
UNION ALL
SELECT 'seo_content_plan_evidence_plan_id_opportunity_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_evidence` child WHERE child.`plan_id` IS NOT NULL AND child.`opportunity_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plans` parent WHERE parent.`id`=child.`plan_id` AND parent.`opportunity_id`=child.`opportunity_id`)
UNION ALL
SELECT 'seo_content_plan_faq_questions_evidence_claim_ids_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_faq_questions` WHERE (((app_json_type(`evidence_claim_ids`) = 'array'))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_faq_questions_position_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_faq_questions` WHERE (((((`position` >= 0)) AND ((`position` <= 7))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_faq_questions_text_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_faq_questions` WHERE (((CHAR_LENGTH((`text`)) > 0))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_faq_questions_plan_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_faq_questions` child WHERE child.`plan_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plans` parent WHERE parent.`id`=child.`plan_id`)
UNION ALL
SELECT 'seo_content_plan_sections_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_sections` WHERE (((((((`level` = 2)) AND ((`parent_position` IS NULL)))) OR (((((`level` = 3)) AND ((`parent_position` IS NOT NULL))) AND ((`parent_position` < `position`))))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_sections_evidence_claim_ids_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_sections` WHERE (((app_json_type(`evidence_claim_ids`) = 'array'))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_sections_level_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_sections` WHERE (((`level` IN (2, 3)))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_sections_position_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_sections` WHERE (((((`position` >= 0)) AND ((`position` <= 59))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_sections_text_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_sections` WHERE (((CHAR_LENGTH((`text`)) > 0))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_sections_plan_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_sections` child WHERE child.`plan_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plans` parent WHERE parent.`id`=child.`plan_id`)
UNION ALL
SELECT 'seo_content_plan_sections_plan_id_parent_position_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_sections` child WHERE child.`plan_id` IS NOT NULL AND child.`parent_position` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plan_sections` parent WHERE parent.`plan_id`=child.`plan_id` AND parent.`position`=child.`parent_position`)
UNION ALL
SELECT 'seo_content_plan_topics_evidence_claim_ids_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_topics` WHERE (((app_json_type(`evidence_claim_ids`) = 'array'))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_topics_position_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_topics` WHERE (((((`position` >= 0)) AND ((`position` <= 8))))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_topics_text_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_topics` WHERE (((CHAR_LENGTH((`text`)) > 0))) IS FALSE
UNION ALL
SELECT 'seo_content_plan_topics_plan_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plan_topics` child WHERE child.`plan_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plans` parent WHERE parent.`id`=child.`plan_id`)
UNION ALL
SELECT 'seo_content_planning_policies_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_planning_policies` WHERE ((((`fingerprint`) = SHA2(app_json_text((`payload`)), 256)))) IS FALSE
UNION ALL
SELECT 'seo_content_planning_policies_payload_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_planning_policies` WHERE (((((app_json_type(`payload`) = 'object')) AND ((OCTET_LENGTH(app_json_text((`payload`))) <= 32768))))) IS FALSE
UNION ALL
SELECT 'seo_content_planning_policy_state_id_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_planning_policy_state` WHERE (`id`) IS FALSE
UNION ALL
SELECT 'seo_content_planning_policy_state_id_boolean' AS contract_name, COUNT(*) AS violations FROM `seo_content_planning_policy_state` WHERE (`id` IN (0,1)) IS FALSE
UNION ALL
SELECT 'seo_content_planning_policy_state_policy_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_planning_policy_state` child WHERE child.`policy_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_planning_policies` parent WHERE parent.`id`=child.`policy_id`)
UNION ALL
SELECT 'seo_content_plans_action_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` WHERE ((((`action`) IN ('create', 'update')))) IS FALSE
UNION ALL
SELECT 'seo_content_plans_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` WHERE ((((`response_hash`) = SHA2(app_json_text((`response`)), 256)))) IS FALSE
UNION ALL
SELECT 'seo_content_plans_check1' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` WHERE ((((((((((`action`) = 'update')) AND ((`target_content_id` IS NOT NULL))) AND `preserve_existing_slug`) AND ((`slug_candidate` IS NULL)))) OR (((((((`action`) = 'create')) AND ((`target_content_id` IS NULL))) AND ((NOT `preserve_existing_slug`))) AND ((`slug_candidate` IS NOT NULL))))))) IS FALSE
UNION ALL
SELECT 'seo_content_plans_check2' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` WHERE ((((((((`provider`) = 'deterministic')) AND ((`model_name` IS NULL)))) OR ((((((`provider`) = 'anthropic')) AND ((`model_name` IS NOT NULL))) AND (REGEXP_LIKE((`model_name`), '^claude-[a-zA-Z0-9_.-]{1,80}$', 'c'))))))) IS FALSE
UNION ALL
SELECT 'seo_content_plans_content_type_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` WHERE ((((`content_type`) IN ('destination_guide', 'destination_page', 'article', 'faq')))) IS FALSE
UNION ALL
SELECT 'seo_content_plans_locale_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` WHERE ((REGEXP_LIKE((`locale`), '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$', 'c'))) IS FALSE
UNION ALL
SELECT 'seo_content_plans_provider_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` WHERE ((((`provider`) IN ('anthropic', 'deterministic')))) IS FALSE
UNION ALL
SELECT 'seo_content_plans_response_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` WHERE (((((app_json_type(`response`) = 'object')) AND ((OCTET_LENGTH(app_json_text((`response`))) <= 65536))))) IS FALSE
UNION ALL
SELECT 'seo_content_plans_slug_candidate_check' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` WHERE ((REGEXP_LIKE((`slug_candidate`), '^[a-z0-9]+(-[a-z0-9]+)*$', 'c'))) IS FALSE
UNION ALL
SELECT 'seo_content_plans_preserve_existing_slug_boolean' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` WHERE (`preserve_existing_slug` IN (0,1)) IS FALSE
UNION ALL
SELECT 'seo_content_plans_attempt_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` child WHERE child.`attempt_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plan_inputs` parent WHERE parent.`attempt_id`=child.`attempt_id`)
UNION ALL
SELECT 'seo_content_plans_evaluation_id_opportunity_id_destination_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` child WHERE child.`evaluation_id` IS NOT NULL AND child.`opportunity_id` IS NOT NULL AND child.`destination_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_plan_evaluations` parent WHERE parent.`id`=child.`evaluation_id` AND parent.`opportunity_id`=child.`opportunity_id` AND parent.`destination_id`=child.`destination_id`)
UNION ALL
SELECT 'seo_content_plans_inventory_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` child WHERE child.`inventory_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_snapshots` parent WHERE parent.`id`=child.`inventory_snapshot_id`)
UNION ALL
SELECT 'seo_content_plans_policy_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` child WHERE child.`policy_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `seo_content_planning_policies` parent WHERE parent.`id`=child.`policy_id`)
UNION ALL
SELECT 'seo_content_plans_target_content_id_inventory_snapshot_id_fkey' AS contract_name, COUNT(*) AS violations FROM `seo_content_plans` child WHERE child.`target_content_id` IS NOT NULL AND child.`inventory_snapshot_id` IS NOT NULL AND NOT EXISTS(SELECT 1 FROM `content_inventory_items` parent WHERE parent.`id`=child.`target_content_id` AND parent.`snapshot_id`=child.`inventory_snapshot_id`)
UNION ALL
SELECT 'unvalidated_committed_contracts' AS contract_name,COUNT(*) AS violations FROM app_deferred_contract_checks
) invalid_rows WHERE violations>0;
