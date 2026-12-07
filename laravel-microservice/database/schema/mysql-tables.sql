-- Empty-database schema creation; forward and circular references are resolved before any data is inserted.
SET SESSION FOREIGN_KEY_CHECKS=0;
CREATE TABLE `seo_content_plan_inputs` (
  `attempt_id` BIGINT NOT NULL,
  `evaluation_id` BIGINT NOT NULL,
  `input_token` CHAR(36) NOT NULL,
  `policy_id` BIGINT NOT NULL,
  `inventory_snapshot_id` BIGINT NOT NULL,
  `frozen_at` DATETIME(6) NOT NULL,
  `payload` JSON NOT NULL,
  `input_hash` CHAR(64) NOT NULL,
  UNIQUE KEY `seo_content_plan_inputs_input_token_key` (`input_token`),
  PRIMARY KEY (`attempt_id`),
  CONSTRAINT `seo_content_plan_inputs_attempt_id_evaluation_id_fkey` FOREIGN KEY (`attempt_id`, `evaluation_id`) REFERENCES `seo_content_plan_attempts` (`id`, `evaluation_id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_inputs_input_token_fkey` FOREIGN KEY (`input_token`) REFERENCES `seo_content_plan_attempts` (`input_token`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_inputs_inventory_snapshot_id_fkey` FOREIGN KEY (`inventory_snapshot_id`) REFERENCES `content_inventory_snapshots` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_inputs_policy_id_fkey` FOREIGN KEY (`policy_id`) REFERENCES `seo_content_planning_policies` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `cache` (
  `key` VARCHAR(255) NOT NULL,
  `value` LONGTEXT NOT NULL,
  `expiration` BIGINT NOT NULL,
  PRIMARY KEY (`key`),
  KEY `cache_expiration_index` (`expiration`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `cache_locks` (
  `key` VARCHAR(255) NOT NULL,
  `owner` VARCHAR(255) NOT NULL,
  `expiration` BIGINT NOT NULL,
  PRIMARY KEY (`key`),
  KEY `cache_locks_expiration_index` (`expiration`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_article_days` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `property_snapshot_id` BIGINT NOT NULL,
  `source_system` VARCHAR(100) NOT NULL,
  `source_property_id` VARCHAR(255) NOT NULL,
  `scheduled_date` DATE NOT NULL,
  `timezone` VARCHAR(64) NOT NULL,
  `status` VARCHAR(24) NOT NULL,
  `reason` VARCHAR(64) NOT NULL,
  `checked_at` DATETIME(6) NOT NULL,
  `next_check_at` DATETIME(6),
  `request_id` BIGINT,
  `created_at` DATETIME(6) NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_article_days_request_id_key` (`request_id`),
  UNIQUE KEY `content_article_days_source_system_source_property_id_sched_key` (`source_system`, `source_property_id`, `scheduled_date`),
  CONSTRAINT `content_article_days_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`),
  CONSTRAINT `content_article_days_request_id_fkey` FOREIGN KEY (`request_id`) REFERENCES `content_generation_requests` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_article_editorial_requests` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `parent_evaluation_id` BIGINT NOT NULL,
  `finalization_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `requested_content_type` LONGTEXT NOT NULL DEFAULT ('article'),
  `requested_action` LONGTEXT NOT NULL DEFAULT ('create'),
  `reason_code` LONGTEXT NOT NULL DEFAULT ('editorial_article_review'),
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `content_article_editorial_requests_finalization_id_key` (`finalization_id`),
  UNIQUE KEY `content_article_editorial_requests_parent_evaluation_id_key` (`parent_evaluation_id`),
  PRIMARY KEY (`id`),
  CONSTRAINT `content_article_editorial_req_parent_evaluation_id_finaliz_fkey` FOREIGN KEY (`parent_evaluation_id`, `finalization_id`, `destination_id`) REFERENCES `content_opportunity_evaluations` (`id`, `finalization_id`, `destination_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_article_option_advice` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `day_id` BIGINT NOT NULL,
  `fingerprint` CHAR(64) NOT NULL,
  `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
  `attempts` SMALLINT NOT NULL DEFAULT 0,
  `ownership_token` CHAR(36),
  `lease_expires_at` DATETIME(6),
  `execution_started_at` DATETIME(6),
  `retry_at` DATETIME(6),
  `reason` VARCHAR(64),
  `model_name` VARCHAR(100) NOT NULL,
  `advice` JSON,
  `created_at` DATETIME(6) NOT NULL,
  `finished_at` DATETIME(6),
  UNIQUE KEY `content_article_option_advice_day_id_fingerprint_key` (`day_id`, `fingerprint`),
  PRIMARY KEY (`id`),
  KEY `content_article_option_advice_status` (`status`, `retry_at`),
  CONSTRAINT `content_article_option_advice_day_id_fkey` FOREIGN KEY (`day_id`) REFERENCES `content_article_days` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_article_options` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `day_id` BIGINT NOT NULL,
  `position` SMALLINT NOT NULL,
  `topic_key` CHAR(64) NOT NULL,
  `theme` VARCHAR(40) NOT NULL,
  `title_hint` LONGTEXT NOT NULL,
  `explanation` JSON NOT NULL,
  `status` VARCHAR(20) NOT NULL DEFAULT 'proposed',
  `request_id` BIGINT,
  `chosen_by` CHAR(36),
  `chosen_at` DATETIME(6),
  `created_at` DATETIME(6) NOT NULL,
  `updated_at` DATETIME(6) NOT NULL,
  UNIQUE KEY `content_article_options_day_id_topic_key_key` (`day_id`, `topic_key`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_article_options_request_id_key` (`request_id`),
  KEY `content_article_options_day_status` (`day_id`, `status`),
  CONSTRAINT `content_article_options_day_id_fkey` FOREIGN KEY (`day_id`) REFERENCES `content_article_days` (`id`),
  CONSTRAINT `content_article_options_request_id_fkey` FOREIGN KEY (`request_id`) REFERENCES `content_generation_requests` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_article_reviews` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `draft_id` BIGINT NOT NULL,
  `grant_id` CHAR(36) NOT NULL,
  `action` VARCHAR(20) NOT NULL,
  `notes` LONGTEXT NOT NULL DEFAULT (''),
  `idempotency_key` CHAR(36) NOT NULL,
  `created_at` DATETIME(6) NOT NULL,
  UNIQUE KEY `content_article_reviews_idempotency_key_key` (`idempotency_key`),
  PRIMARY KEY (`id`),
  KEY `content_article_reviews_draft` (`draft_id`, `id`),
  CONSTRAINT `content_article_reviews_draft_id_fkey` FOREIGN KEY (`draft_id`) REFERENCES `content_drafts` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_article_topics` (
  `request_id` BIGINT NOT NULL,
  `day_id` BIGINT NOT NULL,
  `property_snapshot_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `source_system` VARCHAR(100) NOT NULL,
  `source_property_id` VARCHAR(255) NOT NULL,
  `topic_key` CHAR(64) NOT NULL,
  `theme` VARCHAR(40) NOT NULL,
  `brief` JSON NOT NULL,
  `local_items` JSON NOT NULL,
  `claims` JSON NOT NULL,
  `entity_keys` JSON NOT NULL,
  `created_at` DATETIME(6) NOT NULL,
  UNIQUE KEY `content_article_topics_day_id_key` (`day_id`),
  PRIMARY KEY (`request_id`),
  UNIQUE KEY `content_article_topics_source_system_source_property_id_top_key` (`source_system`, `source_property_id`, `topic_key`),
  KEY `article_topics_destination` (`destination_id`, `created_at` DESC),
  CONSTRAINT `content_article_topics_day_id_fkey` FOREIGN KEY (`day_id`) REFERENCES `content_article_days` (`id`),
  CONSTRAINT `content_article_topics_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`),
  CONSTRAINT `content_article_topics_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`),
  CONSTRAINT `content_article_topics_request_id_fkey` FOREIGN KEY (`request_id`) REFERENCES `content_generation_requests` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_draft_groundings` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `draft_id` BIGINT NOT NULL,
  `section_position` INT NOT NULL,
  `paragraph_position` INT NOT NULL,
  `source_kind` VARCHAR(20) NOT NULL,
  `evidence_claim_id` BIGINT,
  `property_fact_path` VARCHAR(100),
  PRIMARY KEY (`id`),
  `_idx_content_draft_grounding_claim_uq_0` BIGINT GENERATED ALWAYS AS (IF(((`evidence_claim_id` IS NOT NULL)), `draft_id`, NULL)) STORED INVISIBLE,
  `_idx_content_draft_grounding_claim_uq_1` INT GENERATED ALWAYS AS (IF(((`evidence_claim_id` IS NOT NULL)), `section_position`, NULL)) STORED INVISIBLE,
  `_idx_content_draft_grounding_claim_uq_2` INT GENERATED ALWAYS AS (IF(((`evidence_claim_id` IS NOT NULL)), `paragraph_position`, NULL)) STORED INVISIBLE,
  `_idx_content_draft_grounding_claim_uq_3` BIGINT GENERATED ALWAYS AS (IF(((`evidence_claim_id` IS NOT NULL)), `evidence_claim_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `content_draft_grounding_claim_uq` (`_idx_content_draft_grounding_claim_uq_0`, `_idx_content_draft_grounding_claim_uq_1`, `_idx_content_draft_grounding_claim_uq_2`, `_idx_content_draft_grounding_claim_uq_3`),
  `_idx_content_draft_grounding_fact_uq_0` BIGINT GENERATED ALWAYS AS (IF(((`property_fact_path` IS NOT NULL)), `draft_id`, NULL)) STORED INVISIBLE,
  `_idx_content_draft_grounding_fact_uq_1` INT GENERATED ALWAYS AS (IF(((`property_fact_path` IS NOT NULL)), `section_position`, NULL)) STORED INVISIBLE,
  `_idx_content_draft_grounding_fact_uq_2` INT GENERATED ALWAYS AS (IF(((`property_fact_path` IS NOT NULL)), `paragraph_position`, NULL)) STORED INVISIBLE,
  `_idx_content_draft_grounding_fact_uq_3` VARCHAR(100) GENERATED ALWAYS AS (IF(((`property_fact_path` IS NOT NULL)), `property_fact_path`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `content_draft_grounding_fact_uq` (`_idx_content_draft_grounding_fact_uq_0`, `_idx_content_draft_grounding_fact_uq_1`, `_idx_content_draft_grounding_fact_uq_2`, `_idx_content_draft_grounding_fact_uq_3`),
  CONSTRAINT `content_draft_groundings_draft_id_fkey` FOREIGN KEY (`draft_id`) REFERENCES `content_drafts` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_draft_groundings_draft_id_section_position_fkey` FOREIGN KEY (`draft_id`, `section_position`) REFERENCES `content_draft_sections` (`draft_id`, `position`) ON DELETE RESTRICT,
  CONSTRAINT `content_draft_groundings_evidence_claim_id_fkey` FOREIGN KEY (`evidence_claim_id`) REFERENCES `destination_evidence_claims` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_draft_link_intents` (
  `draft_id` BIGINT NOT NULL,
  `position` INT NOT NULL,
  `target_kind` VARCHAR(24) NOT NULL,
  `property_snapshot_id` BIGINT,
  `inventory_item_id` BIGINT,
  `relation_reason` VARCHAR(48) NOT NULL,
  PRIMARY KEY (`draft_id`, `position`),
  CONSTRAINT `content_draft_link_intents_draft_id_fkey` FOREIGN KEY (`draft_id`) REFERENCES `content_drafts` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_draft_link_intents_inventory_item_id_fkey` FOREIGN KEY (`inventory_item_id`) REFERENCES `content_inventory_items` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_draft_link_intents_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_draft_local_groundings` (
  `draft_id` BIGINT NOT NULL,
  `section_position` INT NOT NULL,
  `paragraph_position` INT NOT NULL,
  `local_evidence_id` BIGINT NOT NULL,
  PRIMARY KEY (`draft_id`, `section_position`, `paragraph_position`, `local_evidence_id`),
  CONSTRAINT `content_draft_local_groundings_draft_id_fkey` FOREIGN KEY (`draft_id`) REFERENCES `content_drafts` (`id`),
  CONSTRAINT `content_draft_local_groundings_draft_id_section_position_fkey` FOREIGN KEY (`draft_id`, `section_position`) REFERENCES `content_draft_sections` (`draft_id`, `position`),
  CONSTRAINT `content_draft_local_groundings_local_evidence_id_fkey` FOREIGN KEY (`local_evidence_id`) REFERENCES `destination_local_evidence` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_draft_review_events` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `draft_id` BIGINT NOT NULL,
  `property_snapshot_id` BIGINT NOT NULL,
  `grant_id` CHAR(36) NOT NULL,
  `action` VARCHAR(24) NOT NULL,
  `notes` LONGTEXT NOT NULL DEFAULT (''),
  `idempotency_key` CHAR(36) NOT NULL,
  `created_at` DATETIME(6) NOT NULL,
  UNIQUE KEY `content_draft_review_events_idempotency_key_key` (`idempotency_key`),
  PRIMARY KEY (`id`),
  KEY `content_review_draft_latest` (`draft_id`, `id` DESC),
  CONSTRAINT `content_draft_review_events_draft_id_fkey` FOREIGN KEY (`draft_id`) REFERENCES `content_drafts` (`id`),
  CONSTRAINT `content_draft_review_events_grant_id_fkey` FOREIGN KEY (`grant_id`) REFERENCES `content_studio_access_grants` (`id`),
  CONSTRAINT `content_draft_review_events_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_draft_sections` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `draft_id` BIGINT NOT NULL,
  `position` INT NOT NULL,
  `heading` VARCHAR(160) NOT NULL,
  `paragraphs` JSON NOT NULL,
  UNIQUE KEY `content_draft_sections_draft_id_position_key` (`draft_id`, `position`),
  PRIMARY KEY (`id`),
  CONSTRAINT `content_draft_sections_draft_id_fkey` FOREIGN KEY (`draft_id`) REFERENCES `content_drafts` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_drafts` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `request_id` BIGINT NOT NULL,
  `evaluation_id` BIGINT NOT NULL,
  `attempt_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `property_snapshot_id` BIGINT,
  `opportunity_id` BIGINT,
  `target_content_id` BIGINT,
  `locale` VARCHAR(35) NOT NULL,
  `action` VARCHAR(8) NOT NULL,
  `content_type` VARCHAR(24) NOT NULL,
  `generation_mode` VARCHAR(20) NOT NULL,
  `title` VARCHAR(140) NOT NULL,
  `excerpt` VARCHAR(320) NOT NULL,
  `body_markdown` LONGTEXT NOT NULL,
  `body_hash` CHAR(64) NOT NULL,
  `word_count` INT NOT NULL,
  `max_prior_similarity` DECIMAL(5,4) NOT NULL DEFAULT 0,
  `provider` VARCHAR(30) NOT NULL,
  `model_name` VARCHAR(100) NOT NULL,
  `review_status` VARCHAR(16) NOT NULL DEFAULT 'draft',
  `publication_status` VARCHAR(16) NOT NULL DEFAULT 'not_published',
  `created_at` DATETIME(6) NOT NULL,
  UNIQUE KEY `content_drafts_attempt_id_key` (`attempt_id`),
  UNIQUE KEY `content_drafts_body_hash_key` (`body_hash`),
  UNIQUE KEY `content_drafts_evaluation_id_key` (`evaluation_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_drafts_request_id_key` (`request_id`),
  KEY `content_drafts_destination_idx` (`destination_id`, `created_at`, `id`),
  KEY `content_drafts_property_idx` (`property_snapshot_id`, `id`),
  CONSTRAINT `content_drafts_attempt_id_fkey` FOREIGN KEY (`attempt_id`) REFERENCES `content_generation_inputs` (`attempt_id`) ON DELETE RESTRICT,
  CONSTRAINT `content_drafts_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_drafts_evaluation_id_request_id_destination_id_fkey` FOREIGN KEY (`evaluation_id`, `request_id`, `destination_id`) REFERENCES `content_generation_evaluations` (`id`, `request_id`, `destination_id`) ON DELETE RESTRICT,
  CONSTRAINT `content_drafts_opportunity_id_fkey` FOREIGN KEY (`opportunity_id`) REFERENCES `content_opportunities` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_drafts_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_drafts_request_id_fkey` FOREIGN KEY (`request_id`) REFERENCES `content_generation_requests` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_drafts_target_content_id_fkey` FOREIGN KEY (`target_content_id`) REFERENCES `content_inventory_items` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_editorial_revisions` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `parent_draft_id` BIGINT NOT NULL,
  `reason_code` LONGTEXT NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `revision_number` INT NOT NULL DEFAULT 1,
  UNIQUE KEY `content_editorial_revisions_parent_revision_key` (`parent_draft_id`, `revision_number`),
  PRIMARY KEY (`id`),
  CONSTRAINT `content_editorial_revisions_parent_draft_id_fkey` FOREIGN KEY (`parent_draft_id`) REFERENCES `content_drafts` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_generation_attempts` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `evaluation_id` BIGINT NOT NULL,
  `ownership_token` CHAR(36) NOT NULL,
  `attempt_number` INT NOT NULL,
  `status` VARCHAR(16) NOT NULL,
  `claimed_at` DATETIME(6) NOT NULL,
  `lease_expires_at` DATETIME(6) NOT NULL,
  `executing_at` DATETIME(6),
  `input_token` CHAR(36),
  `completed_at` DATETIME(6),
  `reason_code` VARCHAR(48),
  UNIQUE KEY `content_generation_attempts_evaluation_id_attempt_number_key` (`evaluation_id`, `attempt_number`),
  UNIQUE KEY `content_generation_attempts_id_evaluation_id_key` (`id`, `evaluation_id`),
  UNIQUE KEY `content_generation_attempts_input_token_key` (`input_token`),
  UNIQUE KEY `content_generation_attempts_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  `_idx_content_generation_one_running_attempt_0` BIGINT GENERATED ALWAYS AS (IF((((`status`) = 'running')), `evaluation_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `content_generation_one_running_attempt` (`_idx_content_generation_one_running_attempt_0`),
  CONSTRAINT `content_generation_attempts_evaluation_id_fkey` FOREIGN KEY (`evaluation_id`) REFERENCES `content_generation_evaluations` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_generation_contexts` (
  `request_id` BIGINT NOT NULL,
  `seo_plan_id` BIGINT NOT NULL,
  `property_snapshot_id` BIGINT,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`request_id`),
  UNIQUE KEY `content_generation_contexts_seo_plan_id_key` (`seo_plan_id`),
  CONSTRAINT `content_generation_contexts_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_contexts_request_id_fkey` FOREIGN KEY (`request_id`) REFERENCES `content_generation_requests` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_contexts_seo_plan_id_fkey` FOREIGN KEY (`seo_plan_id`) REFERENCES `seo_content_plans` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_generation_evaluations` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `request_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
  `ownership_token` CHAR(36),
  `claimed_at` DATETIME(6),
  `lease_expires_at` DATETIME(6),
  `executing_at` DATETIME(6),
  `attempt_count` INT NOT NULL DEFAULT 0,
  `failure_count` INT NOT NULL DEFAULT 0,
  `retry_at` DATETIME(6),
  `completed_at` DATETIME(6),
  `reason_code` VARCHAR(48),
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `content_generation_evaluations_id_request_id_destination_id_key` (`id`, `request_id`, `destination_id`),
  UNIQUE KEY `content_generation_evaluations_id_request_id_key` (`id`, `request_id`),
  UNIQUE KEY `content_generation_evaluations_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_generation_evaluations_request_id_key` (`request_id`),
  KEY `content_generation_dispatch_idx` (`status`, `retry_at`, `id`),
  `_idx_content_generation_one_running_destination_0` BIGINT GENERATED ALWAYS AS (IF((((`status`) = 'running')), `destination_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `content_generation_one_running_destination` (`_idx_content_generation_one_running_destination_0`),
  CONSTRAINT `content_generation_evaluations_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_evaluations_request_id_fkey` FOREIGN KEY (`request_id`) REFERENCES `content_generation_requests` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_generation_inputs` (
  `attempt_id` BIGINT NOT NULL,
  `evaluation_id` BIGINT NOT NULL,
  `request_id` BIGINT NOT NULL,
  `input_token` CHAR(36) NOT NULL,
  `policy_id` BIGINT NOT NULL,
  `property_snapshot_id` BIGINT,
  `opportunity_id` BIGINT,
  `frozen_at` DATETIME(6) NOT NULL,
  `payload` JSON NOT NULL,
  `input_hash` CHAR(64) NOT NULL,
  UNIQUE KEY `content_generation_inputs_input_token_key` (`input_token`),
  PRIMARY KEY (`attempt_id`),
  CONSTRAINT `content_generation_inputs_attempt_id_evaluation_id_fkey` FOREIGN KEY (`attempt_id`, `evaluation_id`) REFERENCES `content_generation_attempts` (`id`, `evaluation_id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_inputs_evaluation_id_request_id_fkey` FOREIGN KEY (`evaluation_id`, `request_id`) REFERENCES `content_generation_evaluations` (`id`, `request_id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_inputs_input_token_fkey` FOREIGN KEY (`input_token`) REFERENCES `content_generation_attempts` (`input_token`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_inputs_opportunity_id_fkey` FOREIGN KEY (`opportunity_id`) REFERENCES `content_opportunities` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_inputs_policy_id_fkey` FOREIGN KEY (`policy_id`) REFERENCES `content_generation_policies` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_inputs_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_generation_policies` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `fingerprint` CHAR(64) NOT NULL,
  `version` VARCHAR(80) NOT NULL,
  `provider` VARCHAR(30) NOT NULL,
  `model_name` VARCHAR(100) NOT NULL,
  `create_locale` VARCHAR(35),
  `policy` JSON NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `content_generation_policies_fingerprint_key` (`fingerprint`),
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_generation_policy_state` (
  `singleton` TINYINT(1) NOT NULL DEFAULT TRUE,
  `policy_id` BIGINT NOT NULL,
  `activated_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`singleton`),
  CONSTRAINT `content_generation_policy_state_policy_id_fkey` FOREIGN KEY (`policy_id`) REFERENCES `content_generation_policies` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_generation_requests` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `request_kind` VARCHAR(16) NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `property_snapshot_id` BIGINT,
  `property_source_system` VARCHAR(80),
  `property_source_id` VARCHAR(200),
  `opportunity_id` BIGINT,
  `target_content_id` BIGINT,
  `locale` VARCHAR(35) NOT NULL,
  `action` VARCHAR(8) NOT NULL,
  `content_type` VARCHAR(24) NOT NULL,
  `generation_mode` VARCHAR(20) NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `editorial_revision_id` BIGINT,
  `property_review_event_id` BIGINT,
  UNIQUE KEY `content_generation_requests_editorial_revision_id_key` (`editorial_revision_id`),
  UNIQUE KEY `content_generation_requests_id_destination_id_key` (`id`, `destination_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_generation_requests_property_review_event_id_key` (`property_review_event_id`),
  `_idx_content_generation_one_opportunity_0` BIGINT GENERATED ALWAYS AS (IF((((((`request_kind`) = 'opportunity')) AND ((`editorial_revision_id` IS NULL)))), `opportunity_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `content_generation_one_opportunity` (`_idx_content_generation_one_opportunity_0`),
  `_idx_content_generation_one_property_snapshot_0` BIGINT GENERATED ALWAYS AS (IF((((((`request_kind`) = 'property')) AND ((`property_review_event_id` IS NULL)))), `property_snapshot_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `content_generation_one_property_snapshot` (`_idx_content_generation_one_property_snapshot_0`),
  KEY `content_generation_property_identity` (`property_source_system`, `property_source_id`, `id`),
  CONSTRAINT `content_generation_requests_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_requests_editorial_revision_id_fkey` FOREIGN KEY (`editorial_revision_id`) REFERENCES `content_editorial_revisions` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_requests_opportunity_id_fkey` FOREIGN KEY (`opportunity_id`) REFERENCES `content_opportunities` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_requests_property_review_event_id_fkey` FOREIGN KEY (`property_review_event_id`) REFERENCES `content_draft_review_events` (`id`),
  CONSTRAINT `content_generation_requests_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_generation_requests_target_content_id_fkey` FOREIGN KEY (`target_content_id`) REFERENCES `content_inventory_items` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_inventory_items` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `snapshot_id` BIGINT NOT NULL,
  `external_content_id` VARCHAR(200) NOT NULL,
  `content_type` VARCHAR(24) NOT NULL,
  `canonical_url` VARCHAR(2048),
  `title` VARCHAR(300),
  `locale` VARCHAR(35),
  `publication_status` VARCHAR(16) NOT NULL,
  `source_updated_at` DATETIME(6),
  `metadata_fingerprint` CHAR(64) NOT NULL,
  UNIQUE KEY `content_inventory_items_id_snapshot_id_key` (`id`, `snapshot_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_inventory_items_snapshot_id_external_content_id_key` (`snapshot_id`, `external_content_id`),
  KEY `inventory_candidates_idx` (`snapshot_id`, `content_type`, `publication_status`, `id`),
  CONSTRAINT `content_inventory_items_snapshot_id_fkey` FOREIGN KEY (`snapshot_id`) REFERENCES `content_inventory_snapshots` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_inventory_scopes` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `destination_id` BIGINT NOT NULL,
  `source_system` VARCHAR(80) NOT NULL,
  `locale` VARCHAR(35),
  `current_snapshot_id` BIGINT,
  UNIQUE KEY `content_inventory_scopes_destination_id_key` (`destination_id`),
  UNIQUE KEY `content_inventory_scopes_id_destination_id_key` (`id`, `destination_id`),
  PRIMARY KEY (`id`),
  CONSTRAINT `content_inventory_scopes_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `inventory_current_snapshot_fk` FOREIGN KEY (`current_snapshot_id`, `id`) REFERENCES `content_inventory_snapshots` (`id`, `scope_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_inventory_snapshots` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `scope_id` BIGINT NOT NULL,
  `source_version` VARCHAR(200) NOT NULL,
  `status` VARCHAR(16) NOT NULL DEFAULT 'building',
  `synchronized_at` DATETIME(6) NOT NULL,
  `valid_until` DATETIME(6) NOT NULL,
  `item_count` INT,
  `fingerprint` CHAR(64),
  UNIQUE KEY `content_inventory_snapshots_id_scope_id_key` (`id`, `scope_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_inventory_snapshots_scope_id_source_version_key` (`scope_id`, `source_version`),
  CONSTRAINT `content_inventory_snapshots_scope_id_fkey` FOREIGN KEY (`scope_id`) REFERENCES `content_inventory_scopes` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_local_guide_upgrade_results` (
  `upgrade_id` BIGINT NOT NULL,
  `status` VARCHAR(24) NOT NULL,
  `request_id` BIGINT,
  `completed_at` DATETIME(6) NOT NULL,
  PRIMARY KEY (`upgrade_id`),
  UNIQUE KEY `content_local_guide_upgrade_results_request_id_key` (`request_id`),
  CONSTRAINT `content_local_guide_upgrade_results_request_id_fkey` FOREIGN KEY (`request_id`) REFERENCES `content_generation_requests` (`id`),
  CONSTRAINT `content_local_guide_upgrade_results_upgrade_id_fkey` FOREIGN KEY (`upgrade_id`) REFERENCES `content_local_guide_upgrades` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_local_guide_upgrades` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `property_snapshot_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `parent_draft_id` BIGINT NOT NULL,
  `policy_id` BIGINT NOT NULL,
  `idempotency_key` CHAR(36) NOT NULL,
  `requested_by` VARCHAR(100) NOT NULL,
  `requested_at` DATETIME(6) NOT NULL,
  `fallback_after` DATETIME(6) NOT NULL,
  UNIQUE KEY `content_local_guide_upgrades_idempotency_key_key` (`idempotency_key`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_local_guide_upgrades_property_snapshot_id_policy_id_key` (`property_snapshot_id`, `policy_id`),
  KEY `local_guide_upgrades_destination` (`destination_id`, `requested_at`),
  CONSTRAINT `content_local_guide_upgrades_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`),
  CONSTRAINT `content_local_guide_upgrades_parent_draft_id_fkey` FOREIGN KEY (`parent_draft_id`) REFERENCES `content_drafts` (`id`),
  CONSTRAINT `content_local_guide_upgrades_policy_id_fkey` FOREIGN KEY (`policy_id`) REFERENCES `content_generation_policies` (`id`),
  CONSTRAINT `content_local_guide_upgrades_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_local_research_demands` (
  `property_snapshot_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `requested_at` DATETIME(6) NOT NULL,
  `fallback_after` DATETIME(6) NOT NULL,
  PRIMARY KEY (`property_snapshot_id`),
  KEY `local_research_demands_destination_idx` (`destination_id`, `requested_at`),
  CONSTRAINT `content_local_research_demands_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`),
  CONSTRAINT `content_local_research_demands_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_opportunities` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `evaluation_id` BIGINT NOT NULL,
  `finalization_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `attempt_id` BIGINT NOT NULL,
  `inventory_snapshot_id` BIGINT NOT NULL,
  `locale` VARCHAR(35),
  `action` VARCHAR(8) NOT NULL,
  `content_type` VARCHAR(24) NOT NULL,
  `target_existing_content_id` BIGINT,
  `priority` VARCHAR(8) NOT NULL,
  `reason_code` VARCHAR(48) NOT NULL,
  `subject_fingerprint` CHAR(64) NOT NULL,
  `evidence_claim_ids` JSON NOT NULL,
  `created_at` DATETIME(6) NOT NULL,
  UNIQUE KEY `content_opportunities_evaluation_id_content_type_target_exi_key` (`evaluation_id`, `content_type`, `target_existing_content_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_opportunities_subject_fingerprint_key` (`subject_fingerprint`),
  KEY `opportunity_destination_idx` (`destination_id`, `content_type`, `id`),
  `_idx_opportunity_singleton_reservation_0` BIGINT GENERATED ALWAYS AS (IF((((((`action`) = 'create')) AND (((`content_type`) IN ('destination_guide', 'destination_page', 'faq'))))), `destination_id`, NULL)) STORED INVISIBLE,
  `_idx_opportunity_singleton_reservation_1` VARCHAR(24) GENERATED ALWAYS AS (IF((((((`action`) = 'create')) AND (((`content_type`) IN ('destination_guide', 'destination_page', 'faq'))))), `content_type`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `opportunity_singleton_reservation` (`_idx_opportunity_singleton_reservation_0`, `_idx_opportunity_singleton_reservation_1`),
  CONSTRAINT `content_opportunities_attempt_id_evaluation_id_fkey` FOREIGN KEY (`attempt_id`, `evaluation_id`) REFERENCES `content_opportunity_attempts` (`id`, `evaluation_id`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunities_attempt_id_fkey` FOREIGN KEY (`attempt_id`) REFERENCES `content_opportunity_inputs` (`attempt_id`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunities_evaluation_id_finalization_id_destin_fkey` FOREIGN KEY (`evaluation_id`, `finalization_id`, `destination_id`) REFERENCES `content_opportunity_evaluations` (`id`, `finalization_id`, `destination_id`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunities_inventory_snapshot_id_fkey` FOREIGN KEY (`inventory_snapshot_id`) REFERENCES `content_inventory_snapshots` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunities_target_existing_content_id_inventory_fkey` FOREIGN KEY (`target_existing_content_id`, `inventory_snapshot_id`) REFERENCES `content_inventory_items` (`id`, `snapshot_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_opportunity_attempts` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `evaluation_id` BIGINT NOT NULL,
  `ownership_token` CHAR(36) NOT NULL,
  `attempt_number` INT NOT NULL,
  `status` VARCHAR(16) NOT NULL,
  `claimed_at` DATETIME(6) NOT NULL,
  `lease_expires_at` DATETIME(6) NOT NULL,
  `executing_at` DATETIME(6),
  `input_token` CHAR(36),
  `completed_at` DATETIME(6),
  `reason_code` VARCHAR(48),
  UNIQUE KEY `content_opportunity_attempts_evaluation_id_attempt_number_key` (`evaluation_id`, `attempt_number`),
  UNIQUE KEY `content_opportunity_attempts_id_evaluation_id_key` (`id`, `evaluation_id`),
  UNIQUE KEY `content_opportunity_attempts_input_token_key` (`input_token`),
  UNIQUE KEY `content_opportunity_attempts_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  `_idx_opportunity_one_running_attempt_0` BIGINT GENERATED ALWAYS AS (IF((((`status`) = 'running')), `evaluation_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `opportunity_one_running_attempt` (`_idx_opportunity_one_running_attempt_0`),
  CONSTRAINT `content_opportunity_attempts_evaluation_id_fkey` FOREIGN KEY (`evaluation_id`) REFERENCES `content_opportunity_evaluations` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_opportunity_evaluations` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `finalization_id` BIGINT NOT NULL,
  `assessment_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
  `ownership_token` CHAR(36),
  `claimed_at` DATETIME(6),
  `lease_expires_at` DATETIME(6),
  `executing_at` DATETIME(6),
  `attempt_count` INT NOT NULL DEFAULT 0,
  `failure_count` INT NOT NULL DEFAULT 0,
  `retry_at` DATETIME(6),
  `completed_at` DATETIME(6),
  `reason_code` VARCHAR(48),
  `outcome` VARCHAR(24),
  `opportunity_count` INT,
  `policy_version` VARCHAR(40),
  `provider` VARCHAR(30),
  `model_name` VARCHAR(100),
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `editorial_request_id` BIGINT,
  UNIQUE KEY `content_opportunity_evaluatio_id_finalization_id_destinatio_key` (`id`, `finalization_id`, `destination_id`),
  UNIQUE KEY `content_opportunity_evaluations_editorial_request_id_key` (`editorial_request_id`),
  UNIQUE KEY `content_opportunity_evaluations_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  KEY `opportunity_dispatch_idx` (`status`, `retry_at`, `id`),
  `_idx_opportunity_one_general_evaluation_0` BIGINT GENERATED ALWAYS AS (IF(((`editorial_request_id` IS NULL)), `finalization_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `opportunity_one_general_evaluation` (`_idx_opportunity_one_general_evaluation_0`),
  `_idx_opportunity_one_running_destination_0` BIGINT GENERATED ALWAYS AS (IF((((`status`) = 'running')), `destination_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `opportunity_one_running_destination` (`_idx_opportunity_one_running_destination_0`),
  CONSTRAINT `content_opportunity_evaluations_assessment_id_fkey` FOREIGN KEY (`assessment_id`) REFERENCES `destination_evidence_assessments` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunity_evaluations_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunity_evaluations_editorial_request_id_fkey` FOREIGN KEY (`editorial_request_id`) REFERENCES `content_article_editorial_requests` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunity_evaluations_finalization_id_fkey` FOREIGN KEY (`finalization_id`) REFERENCES `destination_research_finalizations` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_opportunity_evidence` (
  `opportunity_id` BIGINT NOT NULL,
  `assessment_decision_id` BIGINT NOT NULL,
  `evidence_claim_id` BIGINT NOT NULL,
  UNIQUE KEY `content_opportunity_evidence_opportunity_id_assessment_deci_key` (`opportunity_id`, `assessment_decision_id`),
  PRIMARY KEY (`opportunity_id`, `evidence_claim_id`),
  CONSTRAINT `content_opportunity_evidence_assessment_decision_id_fkey` FOREIGN KEY (`assessment_decision_id`) REFERENCES `destination_evidence_assessment_claims` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunity_evidence_evidence_claim_id_fkey` FOREIGN KEY (`evidence_claim_id`) REFERENCES `destination_evidence_claims` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunity_evidence_opportunity_id_fkey` FOREIGN KEY (`opportunity_id`) REFERENCES `content_opportunities` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_opportunity_inputs` (
  `attempt_id` BIGINT NOT NULL,
  `evaluation_id` BIGINT NOT NULL,
  `input_token` CHAR(36) NOT NULL,
  `inventory_snapshot_id` BIGINT,
  `frozen_at` DATETIME(6) NOT NULL,
  `payload` JSON NOT NULL,
  `input_hash` CHAR(64) NOT NULL,
  UNIQUE KEY `content_opportunity_inputs_input_token_key` (`input_token`),
  PRIMARY KEY (`attempt_id`),
  CONSTRAINT `content_opportunity_inputs_attempt_id_evaluation_id_fkey` FOREIGN KEY (`attempt_id`, `evaluation_id`) REFERENCES `content_opportunity_attempts` (`id`, `evaluation_id`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunity_inputs_input_token_fkey` FOREIGN KEY (`input_token`) REFERENCES `content_opportunity_attempts` (`input_token`) ON DELETE RESTRICT,
  CONSTRAINT `content_opportunity_inputs_inventory_snapshot_id_fkey` FOREIGN KEY (`inventory_snapshot_id`) REFERENCES `content_inventory_snapshots` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_property_draft_contexts` (
  `request_id` BIGINT NOT NULL,
  `research_finalization_id` BIGINT NOT NULL,
  `parent_draft_id` BIGINT,
  `facts_hash` CHAR(64) NOT NULL,
  `seo` JSON NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`request_id`),
  CONSTRAINT `content_property_draft_contexts_parent_draft_id_fkey` FOREIGN KEY (`parent_draft_id`) REFERENCES `content_drafts` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_property_draft_contexts_request_id_fkey` FOREIGN KEY (`request_id`) REFERENCES `content_generation_requests` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `content_property_draft_contexts_research_finalization_id_fkey` FOREIGN KEY (`research_finalization_id`) REFERENCES `destination_research_finalizations` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_property_freshness_events` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `property_snapshot_id` BIGINT NOT NULL,
  `freshness_status` VARCHAR(24) NOT NULL,
  `observed_at` DATETIME(6) NOT NULL,
  PRIMARY KEY (`id`),
  KEY `content_freshness_latest` (`property_snapshot_id`, `id` DESC),
  CONSTRAINT `content_property_freshness_events_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_retrospective_articles` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `property_snapshot_id` BIGINT NOT NULL,
  `source_system` VARCHAR(100) NOT NULL,
  `source_property_id` VARCHAR(255) NOT NULL,
  `edition_date` DATE NOT NULL,
  `timezone` VARCHAR(64) NOT NULL,
  `evidence_as_of` DATETIME(6) NOT NULL,
  `theme` VARCHAR(40) NOT NULL,
  `topic_key` CHAR(64) NOT NULL,
  `entity_keys` JSON NOT NULL,
  `evidence` JSON NOT NULL,
  `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
  `reason` VARCHAR(64),
  `title` LONGTEXT,
  `excerpt` LONGTEXT,
  `sections` JSON,
  `word_count` INT,
  `semantic_decisions` JSON,
  `model_name` VARCHAR(100) NOT NULL,
  `created_at` DATETIME(6) NOT NULL,
  `finished_at` DATETIME(6),
  `attempt` SMALLINT NOT NULL DEFAULT 1,
  UNIQUE KEY `content_retrospective_articles_day_attempt` (`source_system`, `source_property_id`, `edition_date`, `attempt`),
  PRIMARY KEY (`id`),
  `_idx_content_retrospective_articles_one_ready_0` VARCHAR(100) GENERATED ALWAYS AS (IF((((`status`) = 'ready')), `source_system`, NULL)) STORED INVISIBLE,
  `_idx_content_retrospective_articles_one_ready_1` VARCHAR(255) GENERATED ALWAYS AS (IF((((`status`) = 'ready')), `source_property_id`, NULL)) STORED INVISIBLE,
  `_idx_content_retrospective_articles_one_ready_2` DATE GENERATED ALWAYS AS (IF((((`status`) = 'ready')), `edition_date`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `content_retrospective_articles_one_ready` (`_idx_content_retrospective_articles_one_ready_0`, `_idx_content_retrospective_articles_one_ready_1`, `_idx_content_retrospective_articles_one_ready_2`),
  CONSTRAINT `content_retrospective_articles_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_semantic_candidates` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `attempt_id` BIGINT NOT NULL,
  `historical_draft_id` BIGINT,
  `purpose` VARCHAR(16) NOT NULL,
  `check_number` INT NOT NULL DEFAULT 1,
  `input_hash` CHAR(64) NOT NULL,
  `response` JSON NOT NULL,
  `response_hash` CHAR(64) NOT NULL,
  `verifier_policy` JSON NOT NULL,
  `scoped_units` JSON NOT NULL,
  `scoped_input_hash` CHAR(64) NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `content_semantic_candidates_attempt_id_purpose_check_number_key` (`attempt_id`, `purpose`, `check_number`),
  PRIMARY KEY (`id`),
  CONSTRAINT `content_semantic_candidates_attempt_id_fkey` FOREIGN KEY (`attempt_id`) REFERENCES `content_generation_attempts` (`id`),
  CONSTRAINT `content_semantic_candidates_historical_draft_id_fkey` FOREIGN KEY (`historical_draft_id`) REFERENCES `content_drafts` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_semantic_decisions` (
  `candidate_id` BIGINT NOT NULL,
  `verdict` VARCHAR(16) NOT NULL,
  `category` VARCHAR(40),
  `unit_decisions` JSON NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`candidate_id`),
  CONSTRAINT `content_semantic_decisions_candidate_id_fkey` FOREIGN KEY (`candidate_id`) REFERENCES `content_semantic_candidates` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_semantic_remediations` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `draft_id` BIGINT NOT NULL,
  `candidate_id` BIGINT NOT NULL,
  `verifier_version` VARCHAR(64) NOT NULL,
  `review_event_id` BIGINT NOT NULL,
  `request_id` BIGINT NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `content_semantic_remediations_draft_id_verifier_version_key` (`draft_id`, `verifier_version`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_semantic_remediations_request_id_key` (`request_id`),
  UNIQUE KEY `content_semantic_remediations_review_event_id_key` (`review_event_id`),
  CONSTRAINT `content_semantic_remediations_candidate_id_fkey` FOREIGN KEY (`candidate_id`) REFERENCES `content_semantic_candidates` (`id`),
  CONSTRAINT `content_semantic_remediations_draft_id_fkey` FOREIGN KEY (`draft_id`) REFERENCES `content_drafts` (`id`),
  CONSTRAINT `content_semantic_remediations_request_id_fkey` FOREIGN KEY (`request_id`) REFERENCES `content_generation_requests` (`id`),
  CONSTRAINT `content_semantic_remediations_review_event_id_fkey` FOREIGN KEY (`review_event_id`) REFERENCES `content_draft_review_events` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_studio_access_grants` (
  `id` CHAR(36) NOT NULL,
  `reviewer` VARCHAR(100) NOT NULL,
  `can_review` TINYINT(1) NOT NULL DEFAULT FALSE,
  `created_at` DATETIME(6) NOT NULL,
  `expires_at` DATETIME(6) NOT NULL,
  `revoked_at` DATETIME(6),
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_studio_account_grants` (
  `grant_id` CHAR(36) NOT NULL,
  `account_id` BIGINT NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`grant_id`),
  KEY `studio_grants_account_idx` (`account_id`),
  CONSTRAINT `content_studio_account_grants_account_id_fkey` FOREIGN KEY (`account_id`) REFERENCES `content_studio_accounts` (`id`),
  CONSTRAINT `content_studio_account_grants_grant_id_fkey` FOREIGN KEY (`grant_id`) REFERENCES `content_studio_access_grants` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_studio_accounts` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `name` VARCHAR(80) NOT NULL,
  `email` VARCHAR(254) NOT NULL,
  `password` VARCHAR(255) NOT NULL,
  `can_review` TINYINT(1) NOT NULL DEFAULT FALSE,
  `revoked_at` DATETIME(6),
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `updated_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `content_studio_accounts_email_key` (`email`),
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `content_studio_invitations` (
  `id` CHAR(36) NOT NULL,
  `token_hash` CHAR(64) NOT NULL,
  `email` VARCHAR(254),
  `can_review` TINYINT(1) NOT NULL DEFAULT FALSE,
  `created_at` DATETIME(6) NOT NULL,
  `expires_at` DATETIME(6) NOT NULL,
  `used_at` DATETIME(6),
  `used_by` BIGINT,
  `revoked_at` DATETIME(6),
  PRIMARY KEY (`id`),
  UNIQUE KEY `content_studio_invitations_token_hash_key` (`token_hash`),
  CONSTRAINT `content_studio_invitations_used_by_fkey` FOREIGN KEY (`used_by`) REFERENCES `content_studio_accounts` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_evidence_assessment_attempts` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `assessment_id` BIGINT NOT NULL,
  `ownership_token` CHAR(36) NOT NULL,
  `attempt_number` INT NOT NULL,
  `status` VARCHAR(20) NOT NULL,
  `claimed_at` DATETIME(6) NOT NULL,
  `lease_expires_at` DATETIME(6) NOT NULL,
  `executing_at` DATETIME(6),
  `completed_at` DATETIME(6),
  `failure_code` VARCHAR(64),
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `input_token` CHAR(36),
  UNIQUE KEY `destination_evidence_assessmen_assessment_id_attempt_number_key` (`assessment_id`, `attempt_number`),
  UNIQUE KEY `destination_evidence_assessment_attempts_input_token_key` (`input_token`),
  UNIQUE KEY `destination_evidence_assessment_attempts_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  KEY `destination_evidence_assessment_attempt_idx` (`assessment_id`, `status`),
  CONSTRAINT `destination_evidence_assessment_attempts_assessment_id_fkey` FOREIGN KEY (`assessment_id`) REFERENCES `destination_evidence_assessments` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_evidence_assessment_claims` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `assessment_id` BIGINT NOT NULL,
  `verification_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `evidence_claim_id` BIGINT NOT NULL,
  `claim_hash` CHAR(64) NOT NULL,
  `category` VARCHAR(30) NOT NULL,
  `classification` VARCHAR(30) NOT NULL,
  `matched_prior_claim_id` BIGINT,
  `supporting_claim_count` INT NOT NULL,
  `decision_method` VARCHAR(30) NOT NULL,
  `reason_code` VARCHAR(64) NOT NULL,
  `attempt_id` BIGINT NOT NULL,
  `ownership_token` CHAR(36) NOT NULL,
  `assessed_at` DATETIME(6) NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `destination_evidence_assessment_cl_assessment_id_claim_hash_key` (`assessment_id`, `claim_hash`),
  PRIMARY KEY (`id`),
  KEY `destination_evidence_assessment_claim_classification_idx` (`assessment_id`, `classification`),
  KEY `destination_evidence_assessment_claim_verification_idx` (`verification_id`, `claim_hash`),
  CONSTRAINT `destination_evidence_assessment_cla_matched_prior_claim_id_fkey` FOREIGN KEY (`matched_prior_claim_id`) REFERENCES `destination_evidence_claims` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_evidence_assessment_claim_origin_fk` FOREIGN KEY (`verification_id`, `destination_id`) REFERENCES `destination_evidence_verifications` (`id`, `destination_id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_evidence_assessment_claims_assessment_id_fkey` FOREIGN KEY (`assessment_id`) REFERENCES `destination_evidence_assessments` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_evidence_assessment_claims_attempt_id_fkey` FOREIGN KEY (`attempt_id`) REFERENCES `destination_evidence_assessment_attempts` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_evidence_assessment_claims_evidence_claim_id_fkey` FOREIGN KEY (`evidence_claim_id`) REFERENCES `destination_evidence_claims` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_evidence_assessment_inputs` (
  `attempt_id` BIGINT NOT NULL,
  `input_token` CHAR(36) NOT NULL,
  `input_hash` CHAR(64) NOT NULL,
  `allowed_prior_ids` JSON NOT NULL,
  `assessor_version` VARCHAR(100) NOT NULL,
  UNIQUE KEY `destination_evidence_assessment_inputs_input_token_key` (`input_token`),
  PRIMARY KEY (`attempt_id`),
  CONSTRAINT `destination_evidence_assessment_inputs_attempt_id_fkey` FOREIGN KEY (`attempt_id`) REFERENCES `destination_evidence_assessment_attempts` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_evidence_assessment_inputs_input_token_fkey` FOREIGN KEY (`input_token`) REFERENCES `destination_evidence_assessment_attempts` (`input_token`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_evidence_assessments` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `verification_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `discovery_id` BIGINT NOT NULL,
  `research_run_id` BIGINT NOT NULL,
  `phase` VARCHAR(20) NOT NULL,
  `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
  `ownership_token` CHAR(36),
  `claimed_at` DATETIME(6),
  `lease_expires_at` DATETIME(6),
  `executing_at` DATETIME(6),
  `retry_at` DATETIME(6),
  `failure_count` INT NOT NULL DEFAULT 0,
  `attempt_count` INT NOT NULL DEFAULT 0,
  `verified_claim_count` INT,
  `distinct_claim_count` INT,
  `exact_repeat_claim_count` INT,
  `semantic_repeat_claim_count` INT,
  `baseline_claim_count` INT,
  `new_nonmeaningful_claim_count` INT,
  `new_meaningful_claim_count` INT,
  `usable_evidence_count` INT,
  `meaningful_change_detected` TINYINT(1),
  `outcome` VARCHAR(40),
  `evidence_references` JSON,
  `assessor_version` VARCHAR(100),
  `model_provider` VARCHAR(50),
  `model_name` VARCHAR(100),
  `completed_at` DATETIME(6),
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `updated_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `destination_evidence_assessments_discovery_id_key` (`discovery_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `destination_evidence_assessments_verification_id_key` (`verification_id`),
  KEY `destination_evidence_assessment_destination_idx` (`destination_id`, `created_at`),
  KEY `destination_evidence_assessment_dispatch_idx` (`status`, `retry_at`, `created_at`),
  `_idx_destination_evidence_one_running_assessment_idx_0` BIGINT GENERATED ALWAYS AS (IF((((`status`) = 'running')), `destination_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `destination_evidence_one_running_assessment_idx` (`_idx_destination_evidence_one_running_assessment_idx_0`),
  CONSTRAINT `destination_evidence_assessment_destination_fk` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_evidence_assessment_discovery_fk` FOREIGN KEY (`discovery_id`) REFERENCES `destination_research_discoveries` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_evidence_assessment_run_fk` FOREIGN KEY (`research_run_id`) REFERENCES `destination_research_runs` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_evidence_assessment_verification_destination_fk` FOREIGN KEY (`verification_id`, `destination_id`) REFERENCES `destination_evidence_verifications` (`id`, `destination_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_evidence_claims` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `source_evidence_id` BIGINT NOT NULL,
  `verification_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `statement` VARCHAR(240) NOT NULL,
  `category` VARCHAR(30) NOT NULL,
  `claim_hash` CHAR(64) NOT NULL,
  `support_extract` VARCHAR(240) NOT NULL,
  `support_reference` VARCHAR(80) NOT NULL,
  `event_date` DATE,
  `verified_at` DATETIME(6) NOT NULL,
  `verification_status` VARCHAR(20) NOT NULL DEFAULT 'verified',
  PRIMARY KEY (`id`),
  UNIQUE KEY `destination_evidence_claims_source_evidence_id_claim_hash_key` (`source_evidence_id`, `claim_hash`),
  KEY `evidence_claim_hash` (`claim_hash`),
  KEY `evidence_destination_hash_idx` (`destination_id`, `claim_hash`, `verification_id`, `id`),
  KEY `evidence_history_category_recency_idx` (`destination_id`, `category`, `verified_at` DESC, `id` DESC),
  KEY `evidence_history_event_idx` (`destination_id`, `event_date`, `verified_at` DESC, `id` DESC),
  KEY `evidence_history_recency_idx` (`destination_id`, `verified_at` DESC, `id` DESC),
  CONSTRAINT `destination_evidence_claims_source_evidence_id_verificatio_fkey` FOREIGN KEY (`source_evidence_id`, `verification_id`, `destination_id`) REFERENCES `destination_source_evidence` (`id`, `verification_id`, `destination_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_evidence_recoveries` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `verification_id` BIGINT NOT NULL,
  `discovery_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `research_run_id` BIGINT NOT NULL,
  `reason_code` LONGTEXT NOT NULL,
  `requested_by` VARCHAR(100) NOT NULL,
  `state_before` JSON NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `destination_evidence_recoveries_discovery_id_key` (`discovery_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `destination_evidence_recoveries_verification_id_key` (`verification_id`),
  CONSTRAINT `destination_evidence_recoveri_verification_id_discovery_id_fkey` FOREIGN KEY (`verification_id`, `discovery_id`, `destination_id`, `research_run_id`) REFERENCES `destination_evidence_verifications` (`id`, `discovery_id`, `destination_id`, `research_run_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_evidence_verification_attempts` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `verification_id` BIGINT NOT NULL,
  `ownership_token` CHAR(36) NOT NULL,
  `claim_number` INT NOT NULL,
  `status` VARCHAR(20) NOT NULL,
  `claimed_at` DATETIME(6) NOT NULL,
  `lease_expires_at` DATETIME(6) NOT NULL,
  `executing_at` DATETIME(6),
  `completed_at` DATETIME(6),
  `error_code` VARCHAR(64),
  UNIQUE KEY `destination_evidence_verifica_id_verification_id_ownership__key` (`id`, `verification_id`, `ownership_token`),
  UNIQUE KEY `destination_evidence_verificat_verification_id_claim_number_key` (`verification_id`, `claim_number`),
  UNIQUE KEY `destination_evidence_verification_attempts_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  `_idx_evidence_one_active_attempt_0` BIGINT GENERATED ALWAYS AS (IF((((`status`) = 'running')), `verification_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `evidence_one_active_attempt` (`_idx_evidence_one_active_attempt_0`),
  CONSTRAINT `destination_evidence_verification_attempts_verification_id_fkey` FOREIGN KEY (`verification_id`) REFERENCES `destination_evidence_verifications` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_evidence_verifications` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `discovery_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `research_run_id` BIGINT NOT NULL,
  `geography_context` JSON NOT NULL,
  `status` VARCHAR(24) NOT NULL DEFAULT 'pending',
  `ownership_token` CHAR(36),
  `claimed_at` DATETIME(6),
  `lease_expires_at` DATETIME(6),
  `executing_at` DATETIME(6),
  `retry_at` DATETIME(6),
  `failure_count` INT NOT NULL DEFAULT 0,
  `claim_count` INT NOT NULL DEFAULT 0,
  `error_code` VARCHAR(64),
  `verified_source_count` INT,
  `rejected_source_count` INT,
  `verified_claim_count` INT,
  `completed_at` DATETIME(6),
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `updated_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `destination_evidence_verifica_id_discovery_id_destination_i_key` (`id`, `discovery_id`, `destination_id`, `research_run_id`),
  UNIQUE KEY `destination_evidence_verifications_discovery_id_key` (`discovery_id`),
  UNIQUE KEY `destination_evidence_verifications_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `evidence_verification_id_destination_unique` (`id`, `destination_id`),
  KEY `evidence_history_completion_idx` (`destination_id`, `completed_at` DESC, `id` DESC),
  KEY `evidence_verification_due` (`status`, `retry_at`, `lease_expires_at`),
  CONSTRAINT `destination_evidence_verifica_discovery_id_destination_id__fkey` FOREIGN KEY (`discovery_id`, `destination_id`, `research_run_id`) REFERENCES `destination_research_discoveries` (`id`, `destination_id`, `research_run_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_local_evidence` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `source_evidence_id` BIGINT,
  `destination_id` BIGINT NOT NULL,
  `name` VARCHAR(180) NOT NULL,
  `identity_key` VARCHAR(255) NOT NULL,
  `category` VARCHAR(24) NOT NULL,
  `description` LONGTEXT NOT NULL,
  `address` VARCHAR(500),
  `operating_status` VARCHAR(24) NOT NULL,
  `opening_hours` VARCHAR(500),
  `latitude` DECIMAL(10,7),
  `longitude` DECIMAL(10,7),
  `rating` DECIMAL(3,2),
  `rating_count` INT,
  `source_url` VARCHAR(2048) NOT NULL,
  `source_authority` VARCHAR(32) NOT NULL,
  `checked_at` DATETIME(6) NOT NULL,
  `geography_excerpt` LONGTEXT NOT NULL,
  `excerpts` JSON NOT NULL,
  `evidence_hash` CHAR(64) NOT NULL,
  `timely_check_id` BIGINT,
  `timely_item_index` SMALLINT,
  PRIMARY KEY (`id`),
  UNIQUE KEY `destination_local_evidence_source_evidence_id_identity_key__key` (`source_evidence_id`, `identity_key`, `category`),
  KEY `local_evidence_destination_idx` (`destination_id`, `identity_key`, `checked_at` DESC, `id` DESC),
  KEY `timely_local_destination` (`destination_id`, `id`),
  `_idx_timely_local_item_0` BIGINT GENERATED ALWAYS AS (IF(((`timely_check_id` IS NOT NULL)), `timely_check_id`, NULL)) STORED INVISIBLE,
  `_idx_timely_local_item_1` SMALLINT GENERATED ALWAYS AS (IF(((`timely_check_id` IS NOT NULL)), `timely_item_index`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `timely_local_item` (`_idx_timely_local_item_0`, `_idx_timely_local_item_1`),
  CONSTRAINT `destination_local_evidence_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`),
  CONSTRAINT `destination_local_evidence_source_evidence_id_fkey` FOREIGN KEY (`source_evidence_id`) REFERENCES `destination_local_evidence_checks` (`source_evidence_id`),
  CONSTRAINT `destination_local_evidence_timely_check_id_fkey` FOREIGN KEY (`timely_check_id`) REFERENCES `destination_timely_checks` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_local_evidence_checks` (
  `source_evidence_id` BIGINT NOT NULL,
  `status` VARCHAR(16) NOT NULL,
  `version` VARCHAR(64) NOT NULL,
  `extractor_prompt_hash` CHAR(64) NOT NULL,
  `verifier_prompt_hash` CHAR(64) NOT NULL,
  `model_name` VARCHAR(100) NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`source_evidence_id`),
  CONSTRAINT `destination_local_evidence_checks_source_evidence_id_fkey` FOREIGN KEY (`source_evidence_id`) REFERENCES `destination_source_evidence` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_region_assignments` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `destination_id` BIGINT NOT NULL,
  `region` VARCHAR(120) NOT NULL,
  `actor` VARCHAR(120) NOT NULL,
  `created_at` DATETIME(6) NOT NULL,
  UNIQUE KEY `destination_region_assignments_destination_id_key` (`destination_id`),
  PRIMARY KEY (`id`),
  CONSTRAINT `destination_region_assignments_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_research_discoveries` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `research_run_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `provider` VARCHAR(100) NOT NULL,
  `phase` VARCHAR(10) NOT NULL,
  `discovered_at` DATETIME(0) NOT NULL,
  `candidate_count` SMALLINT NOT NULL,
  `candidates` JSON NOT NULL,
  `provider_metadata` JSON NOT NULL,
  `verification_pending` TINYINT(1) NOT NULL DEFAULT TRUE,
  `created_at` DATETIME(0) NOT NULL DEFAULT CURRENT_TIMESTAMP(0),
  `fallback_execution_id` BIGINT,
  `fallback_ownership_token` CHAR(36),
  UNIQUE KEY `destination_discovery_run_phase_unique` (`research_run_id`, `phase`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `discovery_exact_evidence_origin` (`id`, `destination_id`, `research_run_id`),
  `_idx_destination_discovery_pending_unique_0` BIGINT GENERATED ALWAYS AS (IF(`verification_pending`, `destination_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `destination_discovery_pending_unique` (`_idx_destination_discovery_pending_unique_0`),
  `_idx_discovery_fallback_execution_unique_0` BIGINT GENERATED ALWAYS AS (IF(((`fallback_execution_id` IS NOT NULL)), `fallback_execution_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `discovery_fallback_execution_unique` (`_idx_discovery_fallback_execution_unique_0`),
  CONSTRAINT `destination_research_discoveries_destination_id_foreign` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_discoveries_research_run_id_foreign` FOREIGN KEY (`research_run_id`) REFERENCES `destination_research_runs` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `discovery_fallback_attempt_fk` FOREIGN KEY (`fallback_execution_id`, `fallback_ownership_token`) REFERENCES `destination_research_fallback_attempts` (`fallback_id`, `ownership_token`) ON DELETE RESTRICT,
  CONSTRAINT `discovery_fallback_origin_fk` FOREIGN KEY (`fallback_execution_id`, `destination_id`, `research_run_id`) REFERENCES `destination_research_fallbacks` (`id`, `destination_id`, `research_run_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_research_fallback_attempts` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `fallback_id` BIGINT NOT NULL,
  `ownership_token` CHAR(36) NOT NULL,
  `attempt_number` INT NOT NULL,
  `status` VARCHAR(20) NOT NULL,
  `claimed_at` DATETIME(6) NOT NULL,
  `lease_expires_at` DATETIME(6) NOT NULL,
  `executing_at` DATETIME(6),
  `completed_at` DATETIME(6),
  `failure_code` VARCHAR(64),
  UNIQUE KEY `destination_research_fallback_a_fallback_id_ownership_token_key` (`fallback_id`, `ownership_token`),
  UNIQUE KEY `destination_research_fallback_at_fallback_id_attempt_number_key` (`fallback_id`, `attempt_number`),
  UNIQUE KEY `destination_research_fallback_attempts_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  CONSTRAINT `destination_research_fallback_attempts_fallback_id_fkey` FOREIGN KEY (`fallback_id`) REFERENCES `destination_research_fallbacks` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_research_fallbacks` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `destination_id` BIGINT NOT NULL,
  `research_run_id` BIGINT NOT NULL,
  `primary_assessment_id` BIGINT NOT NULL,
  `authorized_at` DATETIME(6) NOT NULL,
  `window_started_at` DATETIME(6) NOT NULL,
  `window_ended_at` DATETIME(6) NOT NULL,
  `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
  `ownership_token` CHAR(36),
  `claimed_at` DATETIME(6),
  `lease_expires_at` DATETIME(6),
  `executing_at` DATETIME(6),
  `attempt_count` INT NOT NULL DEFAULT 0,
  `failure_count` INT NOT NULL DEFAULT 0,
  `retry_at` DATETIME(6),
  `completed_at` DATETIME(6),
  UNIQUE KEY `destination_research_fallback_id_destination_id_research_ru_key` (`id`, `destination_id`, `research_run_id`),
  UNIQUE KEY `destination_research_fallbacks_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `destination_research_fallbacks_primary_assessment_id_key` (`primary_assessment_id`),
  UNIQUE KEY `destination_research_fallbacks_research_run_id_key` (`research_run_id`),
  KEY `research_fallback_dispatch_idx` (`status`, `retry_at`, `id`),
  CONSTRAINT `destination_research_fallbacks_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_fallbacks_primary_assessment_id_fkey` FOREIGN KEY (`primary_assessment_id`) REFERENCES `destination_evidence_assessments` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_fallbacks_research_run_id_fkey` FOREIGN KEY (`research_run_id`) REFERENCES `destination_research_runs` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_research_finalizations` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `destination_id` BIGINT NOT NULL,
  `research_run_id` BIGINT NOT NULL,
  `assessment_id` BIGINT NOT NULL,
  `verification_id` BIGINT NOT NULL,
  `fallback_execution_id` BIGINT,
  `status` VARCHAR(30) NOT NULL,
  `usable_evidence_count` INT NOT NULL,
  `meaningful_change_detected` TINYINT(1) NOT NULL,
  `evidence_references` JSON NOT NULL,
  `completed_at` DATETIME(6) NOT NULL,
  `initial_researched_at` DATETIME(6) NOT NULL,
  `next_research_at` DATETIME(6) NOT NULL,
  `last_meaningful_change_at` DATETIME(6),
  UNIQUE KEY `destination_research_finalizations_assessment_id_key` (`assessment_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `destination_research_finalizations_research_run_id_key` (`research_run_id`),
  KEY `opportunity_finalization_order` (`destination_id`, `completed_at`, `id`),
  CONSTRAINT `destination_research_finalizations_assessment_id_fkey` FOREIGN KEY (`assessment_id`) REFERENCES `destination_evidence_assessments` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_finalizations_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_finalizations_fallback_execution_id_fkey` FOREIGN KEY (`fallback_execution_id`) REFERENCES `destination_research_fallbacks` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_finalizations_research_run_id_fkey` FOREIGN KEY (`research_run_id`) REFERENCES `destination_research_runs` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_finalizations_verification_id_fkey` FOREIGN KEY (`verification_id`) REFERENCES `destination_evidence_verifications` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_research_recoveries` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `state_id` BIGINT NOT NULL,
  `research_run_id` BIGINT NOT NULL,
  `requested_by` VARCHAR(100) NOT NULL,
  `reason` LONGTEXT NOT NULL,
  `state_before` JSON NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (`id`),
  UNIQUE KEY `destination_research_recoveries_research_run_id_key` (`research_run_id`),
  CONSTRAINT `destination_research_recoveries_research_run_id_fkey` FOREIGN KEY (`research_run_id`) REFERENCES `destination_research_runs` (`id`),
  CONSTRAINT `destination_research_recoveries_state_id_fkey` FOREIGN KEY (`state_id`) REFERENCES `destination_research_states` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_research_runs` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `destination_id` BIGINT NOT NULL,
  `run_token` CHAR(36) NOT NULL,
  `status` VARCHAR(30) NOT NULL DEFAULT 'running',
  `research_mode` VARCHAR(20) NOT NULL,
  `window_started_at` DATETIME(0),
  `window_ended_at` DATETIME(0) NOT NULL,
  `started_at` DATETIME(0) NOT NULL,
  `executing_at` DATETIME(0),
  `completed_at` DATETIME(0),
  `primary_usable_evidence_count` INT,
  `primary_provider` VARCHAR(100),
  `fallback_started_at` DATETIME(0),
  `fallback_window_started_at` DATETIME(0),
  `fallback_window_ended_at` DATETIME(0),
  `fallback_provider` VARCHAR(100),
  `usable_evidence_count` INT,
  `meaningful_change_detected` TINYINT(1),
  `evidence_references` JSON,
  `failure_code` VARCHAR(64),
  `failure_message` VARCHAR(255),
  `created_at` DATETIME(0),
  `updated_at` DATETIME(0),
  `research_scope` VARCHAR(20) NOT NULL,
  `superseded_by_discovery_id` BIGINT,
  `superseded_from_status` VARCHAR(30),
  `superseded_at` DATETIME(6),
  `evidence_recovery_id` BIGINT,
  UNIQUE KEY `destination_research_runs_evidence_recovery_id_key` (`evidence_recovery_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `destination_research_runs_run_token_unique` (`run_token`),
  `_idx_destination_research_one_running_idx_0` BIGINT GENERATED ALWAYS AS (IF((((`status`) = 'running')), `destination_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `destination_research_one_running_idx` (`_idx_destination_research_one_running_idx_0`),
  KEY `destination_research_runs_destination_id_started_at_index` (`destination_id`, `started_at`),
  KEY `destination_research_runs_status_started_at_index` (`status`, `started_at`),
  CONSTRAINT `destination_research_runs_destination_id_foreign` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_runs_evidence_recovery_id_fkey` FOREIGN KEY (`evidence_recovery_id`) REFERENCES `destination_evidence_recoveries` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_runs_superseded_by_discovery_id_fkey` FOREIGN KEY (`superseded_by_discovery_id`) REFERENCES `destination_research_discoveries` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_research_states` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `destination_id` BIGINT NOT NULL,
  `status` VARCHAR(30) NOT NULL DEFAULT 'pending',
  `initial_researched_at` DATETIME(0),
  `last_researched_at` DATETIME(0),
  `next_research_at` DATETIME(0),
  `last_meaningful_change_at` DATETIME(0),
  `started_at` DATETIME(0),
  `run_token` CHAR(36),
  `lease_expires_at` DATETIME(0),
  `window_started_at` DATETIME(0),
  `window_ended_at` DATETIME(0),
  `fallback_status` VARCHAR(30) NOT NULL DEFAULT 'not_evaluated',
  `failure_count` INT NOT NULL DEFAULT 0,
  `failed_at` DATETIME(0),
  `retry_at` DATETIME(0),
  `failure_code` LONGTEXT,
  `created_at` DATETIME(0),
  `updated_at` DATETIME(0),
  `consecutive_unsuccessful_cycles` INT NOT NULL DEFAULT 0,
  `assessment_verification_id` BIGINT,
  `fallback_execution_id` BIGINT,
  UNIQUE KEY `destination_research_states_destination_id_unique` (`destination_id`),
  PRIMARY KEY (`id`),
  `_idx_destination_research_active_token_idx_0` CHAR(36) GENERATED ALWAYS AS (IF(((`run_token` IS NOT NULL)), `run_token`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `destination_research_active_token_idx` (`_idx_destination_research_active_token_idx_0`),
  KEY `destination_research_assessment_verification_idx` (`assessment_verification_id`),
  KEY `destination_research_lease_idx` (`status`, `lease_expires_at`),
  KEY `destination_research_states_next_research_at_index` (`next_research_at`),
  KEY `destination_research_states_retry_at_index` (`retry_at`),
  CONSTRAINT `destination_research_assessment_verification_fk` FOREIGN KEY (`assessment_verification_id`, `destination_id`) REFERENCES `destination_evidence_verifications` (`id`, `destination_id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_states_destination_id_foreign` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `destination_research_states_fallback_execution_id_fkey` FOREIGN KEY (`fallback_execution_id`) REFERENCES `destination_research_fallbacks` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_source_evidence` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `verification_id` BIGINT NOT NULL,
  `discovery_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `research_run_id` BIGINT NOT NULL,
  `attempt_id` BIGINT NOT NULL,
  `ownership_token` CHAR(36) NOT NULL,
  `candidate_index` INT NOT NULL,
  `canonical_url` VARCHAR(2048) NOT NULL,
  `url_hash` CHAR(64) NOT NULL,
  `content_fingerprint` CHAR(64),
  `site_name` VARCHAR(253) NOT NULL,
  `source_title` VARCHAR(500),
  `publisher` VARCHAR(255),
  `representation` VARCHAR(40) NOT NULL,
  `fetch_status` VARCHAR(20) NOT NULL,
  `fetched_at` DATETIME(6),
  `verified_at` DATETIME(6) NOT NULL,
  `published_at` DATETIME(6),
  `source_updated_at` DATETIME(6),
  `publication_support` VARCHAR(160),
  `update_support` VARCHAR(160),
  `geography_status` VARCHAR(20) NOT NULL,
  `geography_support` VARCHAR(240),
  `window_status` VARCHAR(24) NOT NULL,
  `verification_status` VARCHAR(20) NOT NULL,
  `rejection_reason` VARCHAR(64),
  `verifier_version` VARCHAR(30) NOT NULL,
  UNIQUE KEY `destination_source_evidence_id_verification_id_destination__key` (`id`, `verification_id`, `destination_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `destination_source_evidence_verification_id_candidate_index_key` (`verification_id`, `candidate_index`),
  KEY `evidence_source_fingerprint` (`content_fingerprint`),
  KEY `evidence_source_url_hash` (`url_hash`),
  CONSTRAINT `destination_source_evidence_attempt_id_verification_id_own_fkey` FOREIGN KEY (`attempt_id`, `verification_id`, `ownership_token`) REFERENCES `destination_evidence_verification_attempts` (`id`, `verification_id`, `ownership_token`) ON DELETE RESTRICT,
  CONSTRAINT `destination_source_evidence_verification_id_discovery_id_d_fkey` FOREIGN KEY (`verification_id`, `discovery_id`, `destination_id`, `research_run_id`) REFERENCES `destination_evidence_verifications` (`id`, `discovery_id`, `destination_id`, `research_run_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_timely_candidates` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `run_id` BIGINT NOT NULL,
  `observed_task_id` BIGINT NOT NULL,
  `ownership_token` CHAR(36) NOT NULL,
  `url` LONGTEXT NOT NULL,
  `observed_at` DATETIME(6) NOT NULL,
  PRIMARY KEY (`id`),
  `_key_destination_timely_candidates_run_id_url_key_url` CHAR(64) GENERATED ALWAYS AS (SHA2(`url`,256)) STORED INVISIBLE,
  UNIQUE KEY `destination_timely_candidates_run_id_url_key` (`run_id`, `_key_destination_timely_candidates_run_id_url_key_url`),
  CONSTRAINT `destination_timely_candidates_observed_task_id_fkey` FOREIGN KEY (`observed_task_id`) REFERENCES `destination_timely_tasks` (`id`),
  CONSTRAINT `destination_timely_candidates_run_id_fkey` FOREIGN KEY (`run_id`) REFERENCES `destination_timely_runs` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_timely_checks` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `task_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `ownership_token` CHAR(36) NOT NULL,
  `source_url` VARCHAR(2048) NOT NULL,
  `source_title` VARCHAR(500),
  `source_authority` VARCHAR(32) NOT NULL,
  `status` VARCHAR(16) NOT NULL,
  `page_text` LONGTEXT,
  `page_hash` CHAR(64),
  `fetched_at` DATETIME(6),
  `checked_at` DATETIME(6) NOT NULL,
  `items` JSON NOT NULL,
  `policy_hash` CHAR(64) NOT NULL,
  `model_name` VARCHAR(100) NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `destination_timely_checks_task_id_ownership_token_key` (`task_id`, `ownership_token`),
  KEY `timely_checks_source` (`destination_id`, `source_url`(500), `id` DESC),
  CONSTRAINT `destination_timely_checks_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`),
  CONSTRAINT `destination_timely_checks_task_id_fkey` FOREIGN KEY (`task_id`) REFERENCES `destination_timely_tasks` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_timely_editorials` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `run_id` BIGINT NOT NULL,
  `property_snapshot_id` BIGINT NOT NULL,
  `evidence` JSON NOT NULL,
  `policy_hash` CHAR(64) NOT NULL,
  `model_name` VARCHAR(100) NOT NULL,
  `status` VARCHAR(12) NOT NULL,
  `attempts` SMALLINT NOT NULL DEFAULT 0,
  `ownership_token` CHAR(36),
  `lease_expires_at` DATETIME(6),
  `execution_started_at` DATETIME(6),
  `retry_at` DATETIME(6),
  `reason` VARCHAR(64),
  `section` JSON,
  `verification` JSON,
  `body_hash` CHAR(64),
  `created_at` DATETIME(6) NOT NULL,
  `finished_at` DATETIME(6),
  PRIMARY KEY (`id`),
  UNIQUE KEY `timely_editorial_policy_version` (`run_id`, `policy_hash`),
  KEY `timely_editorials_due` (`status`, `retry_at`, `lease_expires_at`),
  CONSTRAINT `destination_timely_editorials_property_snapshot_id_fkey` FOREIGN KEY (`property_snapshot_id`) REFERENCES `property_snapshots` (`id`),
  CONSTRAINT `destination_timely_editorials_run_id_fkey` FOREIGN KEY (`run_id`) REFERENCES `destination_timely_runs` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_timely_runs` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `destination_id` BIGINT NOT NULL,
  `scheduled_date` DATE NOT NULL,
  `scope` JSON NOT NULL,
  `created_at` DATETIME(6) NOT NULL,
  `revision` SMALLINT NOT NULL DEFAULT 1,
  PRIMARY KEY (`id`),
  UNIQUE KEY `timely_daily_revision` (`destination_id`, `scheduled_date`, `revision`),
  `_idx_timely_daily_scope_2` CHAR(32) GENERATED ALWAYS AS (MD5(CAST(`scope` AS CHAR CHARACTER SET utf8mb4))) STORED INVISIBLE,
  UNIQUE KEY `timely_daily_scope` (`destination_id`, `scheduled_date`, `_idx_timely_daily_scope_2`),
  CONSTRAINT `destination_timely_runs_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destination_timely_tasks` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `run_id` BIGINT NOT NULL,
  `kind` VARCHAR(12) NOT NULL,
  `url` VARCHAR(2048) NOT NULL,
  `status` VARCHAR(12) NOT NULL,
  `attempts` SMALLINT NOT NULL DEFAULT 0,
  `ownership_token` CHAR(36),
  `lease_expires_at` DATETIME(6),
  `execution_started_at` DATETIME(6),
  `retry_at` DATETIME(6),
  `reason` VARCHAR(64),
  `created_at` DATETIME(6) NOT NULL,
  `finished_at` DATETIME(6),
  PRIMARY KEY (`id`),
  `_key_destination_timely_tasks_run_id_url_key_url` CHAR(64) GENERATED ALWAYS AS (SHA2(`url`,256)) STORED INVISIBLE,
  UNIQUE KEY `destination_timely_tasks_run_id_url_key` (`run_id`, `_key_destination_timely_tasks_run_id_url_key_url`),
  KEY `timely_tasks_due` (`status`, `retry_at`, `lease_expires_at`),
  CONSTRAINT `destination_timely_tasks_run_id_fkey` FOREIGN KEY (`run_id`) REFERENCES `destination_timely_runs` (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `destinations` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `public_id` CHAR(36) NOT NULL,
  `parent_destination_id` BIGINT,
  `canonical_key` VARCHAR(255) NOT NULL,
  `name` VARCHAR(255) NOT NULL,
  `slug` VARCHAR(255) NOT NULL,
  `location_type` VARCHAR(50) NOT NULL,
  `city` VARCHAR(255),
  `region` VARCHAR(255),
  `country` VARCHAR(255) NOT NULL,
  `country_code` CHAR(2) NOT NULL,
  `timezone` VARCHAR(255),
  `latitude` DECIMAL(10,7),
  `longitude` DECIMAL(10,7),
  `status` VARCHAR(30) NOT NULL DEFAULT 'active',
  `metadata` JSON,
  `created_at` DATETIME(0),
  `updated_at` DATETIME(0),
  `location` POINT NULL SRID 4326,
  UNIQUE KEY `destinations_canonical_key_unique` (`canonical_key`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `destinations_public_id_unique` (`public_id`),
  KEY `destinations_country_code_slug_index` (`country_code`, `slug`),
  KEY `destinations_location_coordinates_idx` (`latitude`, `longitude`),
  KEY `destinations_location_type_status_index` (`location_type`, `status`),
  KEY `destinations_parent_destination_id_index` (`parent_destination_id`),
  CONSTRAINT `destinations_parent_destination_id_foreign` FOREIGN KEY (`parent_destination_id`) REFERENCES `destinations` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `evidence_provider_cooldowns` (
  `provider` VARCHAR(30) NOT NULL,
  `paused_until` DATETIME(6) NOT NULL,
  PRIMARY KEY (`provider`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `failed_jobs` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `uuid` VARCHAR(255) NOT NULL,
  `connection` VARCHAR(255) NOT NULL,
  `queue` VARCHAR(255) NOT NULL,
  `payload` LONGTEXT NOT NULL,
  `exception` LONGTEXT NOT NULL,
  `failed_at` DATETIME(0) NOT NULL DEFAULT CURRENT_TIMESTAMP(0),
  PRIMARY KEY (`id`),
  UNIQUE KEY `failed_jobs_uuid_unique` (`uuid`),
  KEY `failed_jobs_connection_queue_failed_at_index` (`connection`, `queue`, `failed_at`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `job_batches` (
  `id` VARCHAR(255) NOT NULL,
  `name` VARCHAR(255) NOT NULL,
  `total_jobs` INT NOT NULL,
  `pending_jobs` INT NOT NULL,
  `failed_jobs` INT NOT NULL,
  `failed_job_ids` LONGTEXT NOT NULL,
  `options` LONGTEXT,
  `cancelled_at` INT,
  `created_at` INT NOT NULL,
  `finished_at` INT,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `jobs` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `queue` VARCHAR(255) NOT NULL,
  `payload` LONGTEXT NOT NULL,
  `attempts` SMALLINT NOT NULL,
  `reserved_at` INT,
  `available_at` INT NOT NULL,
  `created_at` INT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `jobs_queue_index` (`queue`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `password_reset_tokens` (
  `email` VARCHAR(255) NOT NULL,
  `token` VARCHAR(255) NOT NULL,
  `created_at` DATETIME(0),
  PRIMARY KEY (`email`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `property_ingestion_events` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `source_system` VARCHAR(100) NOT NULL,
  `source_property_id` VARCHAR(191) NOT NULL,
  `source_updated_at` DATETIME(0) NOT NULL,
  `payload_hash` CHAR(64) NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `property_snapshot_id` BIGINT NOT NULL,
  `ingestion_outcome` VARCHAR(16) NOT NULL,
  `received_at` DATETIME(0) NOT NULL DEFAULT CURRENT_TIMESTAMP(0),
  PRIMARY KEY (`id`),
  UNIQUE KEY `property_ingestion_source_version_unique` (`source_system`, `source_property_id`, `source_updated_at`),
  KEY `property_ingestion_events_destination_id_index` (`destination_id`),
  KEY `property_ingestion_events_property_snapshot_id_index` (`property_snapshot_id`),
  KEY `property_ingestion_latest_source_idx` (`source_system`, `source_property_id`, `source_updated_at`),
  CONSTRAINT `property_ingestion_destination_fk` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `property_ingestion_snapshot_origin_fk` FOREIGN KEY (`property_snapshot_id`, `source_system`, `source_property_id`, `destination_id`) REFERENCES `property_snapshots` (`id`, `source_system`, `source_property_id`, `destination_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `property_location_resolutions` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `source_system` VARCHAR(100) NOT NULL,
  `source_property_id` VARCHAR(191) NOT NULL,
  `source_updated_at` DATETIME(0) NOT NULL,
  `source_location_hash` CHAR(64) NOT NULL,
  `provider` VARCHAR(50) NOT NULL,
  `external_place_id` LONGTEXT NOT NULL,
  `resolver_version` VARCHAR(64) NOT NULL,
  `resolved_at` DATETIME(0) NOT NULL DEFAULT CURRENT_TIMESTAMP(0),
  UNIQUE KEY `property_location_resolution_source_version_unique` (`source_system`, `source_property_id`, `source_updated_at`),
  PRIMARY KEY (`id`),
  KEY `property_location_resolution_reuse_idx` (`source_system`, `source_property_id`, `source_location_hash`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `property_snapshots` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `public_id` CHAR(36) NOT NULL,
  `destination_id` BIGINT,
  `source_system` VARCHAR(100) NOT NULL DEFAULT '9bnb_main_website',
  `source_property_id` VARCHAR(191) NOT NULL,
  `source_property_slug` VARCHAR(255),
  `source_property_url` LONGTEXT,
  `title` VARCHAR(255) NOT NULL,
  `description` LONGTEXT,
  `property_type` VARCHAR(100),
  `listing_type` VARCHAR(50),
  `property_status` VARCHAR(50),
  `address` VARCHAR(255),
  `city` VARCHAR(255),
  `region` VARCHAR(255),
  `country` VARCHAR(255),
  `country_code` CHAR(2),
  `bedrooms` SMALLINT,
  `bathrooms` DECIMAL(4,1),
  `guest_capacity` SMALLINT,
  `currency` CHAR(3),
  `nightly_price` DECIMAL(14,2),
  `latitude` DECIMAL(10,7),
  `longitude` DECIMAL(10,7),
  `amenities` JSON,
  `features` JSON,
  `images` JSON,
  `raw_source_payload` JSON NOT NULL,
  `snapshot_hash` CHAR(64) NOT NULL,
  `is_current` TINYINT(1) NOT NULL DEFAULT TRUE,
  `source_updated_at` DATETIME(0),
  `snapshot_captured_at` DATETIME(0) NOT NULL,
  `created_at` DATETIME(0),
  `updated_at` DATETIME(0),
  `location` POINT NULL SRID 4326,
  UNIQUE KEY `property_snapshots_ingestion_reference_unique` (`id`, `source_system`, `source_property_id`, `destination_id`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `property_snapshots_public_id_unique` (`public_id`),
  KEY `property_snapshots_destination_current_idx` (`destination_id`, `is_current`),
  KEY `property_snapshots_location_coordinates_idx` (`latitude`, `longitude`),
  `_idx_property_snapshots_one_current_per_source_idx_0` VARCHAR(100) GENERATED ALWAYS AS (IF(((`is_current` = TRUE)), `source_system`, NULL)) STORED INVISIBLE,
  `_idx_property_snapshots_one_current_per_source_idx_1` VARCHAR(191) GENERATED ALWAYS AS (IF(((`is_current` = TRUE)), `source_property_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `property_snapshots_one_current_per_source_idx` (`_idx_property_snapshots_one_current_per_source_idx_0`, `_idx_property_snapshots_one_current_per_source_idx_1`),
  KEY `property_snapshots_snapshot_captured_at_index` (`snapshot_captured_at`),
  KEY `property_snapshots_source_hash_idx` (`source_system`, `source_property_id`, `snapshot_hash`),
  KEY `property_snapshots_source_property_idx` (`source_system`, `source_property_id`),
  CONSTRAINT `property_snapshots_destination_id_foreign` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `provider_calls` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `day` DATE NOT NULL,
  `route` VARCHAR(32) NOT NULL,
  `configured_model` VARCHAR(100) NOT NULL,
  `response_model` VARCHAR(100),
  `http_status` SMALLINT,
  `reserved_tokens` INT NOT NULL,
  `input_tokens` INT,
  `output_tokens` INT,
  `created_at` DATETIME(6) NOT NULL,
  PRIMARY KEY (`id`),
  KEY `provider_calls_day_route` (`day`, `route`),
  CONSTRAINT `provider_calls_day_fkey` FOREIGN KEY (`day`) REFERENCES `provider_usage_days` (`day`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `provider_usage_days` (
  `day` DATE NOT NULL,
  `calls` INT NOT NULL DEFAULT 0,
  `reserved_tokens` BIGINT NOT NULL DEFAULT 0,
  `used_tokens` BIGINT NOT NULL DEFAULT 0,
  `updated_at` DATETIME(6) NOT NULL,
  PRIMARY KEY (`day`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `seo_content_plan_attempts` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `evaluation_id` BIGINT NOT NULL,
  `policy_id` BIGINT NOT NULL,
  `ownership_token` CHAR(36) NOT NULL,
  `attempt_number` INT NOT NULL,
  `status` VARCHAR(16) NOT NULL,
  `claimed_at` DATETIME(6) NOT NULL,
  `lease_expires_at` DATETIME(6) NOT NULL,
  `executing_at` DATETIME(6),
  `input_token` CHAR(36),
  `completed_at` DATETIME(6),
  `reason_code` VARCHAR(48),
  UNIQUE KEY `seo_content_plan_attempts_evaluation_id_attempt_number_key` (`evaluation_id`, `attempt_number`),
  UNIQUE KEY `seo_content_plan_attempts_id_evaluation_id_key` (`id`, `evaluation_id`),
  UNIQUE KEY `seo_content_plan_attempts_input_token_key` (`input_token`),
  UNIQUE KEY `seo_content_plan_attempts_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  `_idx_seo_plan_one_running_attempt_0` BIGINT GENERATED ALWAYS AS (IF((((`status`) = 'running')), `evaluation_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `seo_plan_one_running_attempt` (`_idx_seo_plan_one_running_attempt_0`),
  CONSTRAINT `seo_content_plan_attempts_evaluation_id_fkey` FOREIGN KEY (`evaluation_id`) REFERENCES `seo_content_plan_evaluations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_attempts_policy_id_fkey` FOREIGN KEY (`policy_id`) REFERENCES `seo_content_planning_policies` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `seo_content_plan_evaluations` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `opportunity_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `status` VARCHAR(28) NOT NULL DEFAULT 'pending',
  `ownership_token` CHAR(36),
  `claimed_at` DATETIME(6),
  `lease_expires_at` DATETIME(6),
  `executing_at` DATETIME(6),
  `attempt_count` INT NOT NULL DEFAULT 0,
  `failure_count` INT NOT NULL DEFAULT 0,
  `max_failures` INT NOT NULL,
  `retry_at` DATETIME(6),
  `completed_at` DATETIME(6),
  `reason_code` VARCHAR(48),
  `waiting_policy_id` BIGINT,
  `waiting_snapshot_id` BIGINT,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `editorial_revision_id` BIGINT,
  `supersedes_evaluation_id` BIGINT,
  UNIQUE KEY `seo_content_plan_evaluations_id_opportunity_id_destination__key` (`id`, `opportunity_id`, `destination_id`),
  UNIQUE KEY `seo_content_plan_evaluations_ownership_token_key` (`ownership_token`),
  PRIMARY KEY (`id`),
  UNIQUE KEY `seo_content_plan_evaluations_supersedes_evaluation_id_key` (`supersedes_evaluation_id`),
  `_idx_seo_one_initial_evaluation_0` BIGINT GENERATED ALWAYS AS (IF(((`editorial_revision_id` IS NULL)), `opportunity_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `seo_one_initial_evaluation` (`_idx_seo_one_initial_evaluation_0`),
  `_idx_seo_one_original_revision_evaluation_0` BIGINT GENERATED ALWAYS AS (IF(((`supersedes_evaluation_id` IS NULL)), `editorial_revision_id`, NULL)) STORED INVISIBLE,
  UNIQUE KEY `seo_one_original_revision_evaluation` (`_idx_seo_one_original_revision_evaluation_0`),
  KEY `seo_plan_dispatch_idx` (`status`, `retry_at`, `destination_id`, `opportunity_id`),
  CONSTRAINT `seo_content_plan_evaluations_destination_id_fkey` FOREIGN KEY (`destination_id`) REFERENCES `destinations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_evaluations_editorial_revision_id_fkey` FOREIGN KEY (`editorial_revision_id`) REFERENCES `content_editorial_revisions` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_evaluations_opportunity_id_fkey` FOREIGN KEY (`opportunity_id`) REFERENCES `content_opportunities` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_evaluations_supersedes_evaluation_id_fkey` FOREIGN KEY (`supersedes_evaluation_id`) REFERENCES `seo_content_plan_evaluations` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_evaluations_waiting_policy_id_fkey` FOREIGN KEY (`waiting_policy_id`) REFERENCES `seo_content_planning_policies` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_evaluations_waiting_snapshot_id_fkey` FOREIGN KEY (`waiting_snapshot_id`) REFERENCES `content_inventory_snapshots` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `seo_content_plan_evidence` (
  `plan_id` BIGINT NOT NULL,
  `opportunity_id` BIGINT NOT NULL,
  `field_path` VARCHAR(100) NOT NULL,
  `evidence_claim_id` BIGINT NOT NULL,
  `assessment_decision_id` BIGINT NOT NULL,
  PRIMARY KEY (`plan_id`, `field_path`, `evidence_claim_id`),
  CONSTRAINT `seo_content_plan_evidence_assessment_decision_id_fkey` FOREIGN KEY (`assessment_decision_id`) REFERENCES `destination_evidence_assessment_claims` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_evidence_opportunity_id_evidence_claim_id_fkey` FOREIGN KEY (`opportunity_id`, `evidence_claim_id`) REFERENCES `content_opportunity_evidence` (`opportunity_id`, `evidence_claim_id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_evidence_plan_id_opportunity_id_fkey` FOREIGN KEY (`plan_id`, `opportunity_id`) REFERENCES `seo_content_plans` (`id`, `opportunity_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `seo_content_plan_faq_questions` (
  `plan_id` BIGINT NOT NULL,
  `position` INT NOT NULL,
  `text` VARCHAR(160) NOT NULL,
  `normalized_text` LONGTEXT,
  `evidence_claim_ids` JSON NOT NULL,
  PRIMARY KEY (`plan_id`, `position`),
  `_key_seo_content_plan_faq_questions_plan_id_nor_a64b2d221271514f` CHAR(64) GENERATED ALWAYS AS (SHA2(`normalized_text`,256)) STORED INVISIBLE,
  UNIQUE KEY `seo_content_plan_faq_questions_plan_id_normalized_text_key` (`plan_id`, `_key_seo_content_plan_faq_questions_plan_id_nor_a64b2d221271514f`),
  CONSTRAINT `seo_content_plan_faq_questions_plan_id_fkey` FOREIGN KEY (`plan_id`) REFERENCES `seo_content_plans` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `seo_content_plan_sections` (
  `plan_id` BIGINT NOT NULL,
  `position` INT NOT NULL,
  `parent_position` INT,
  `level` INT NOT NULL,
  `text` VARCHAR(160) NOT NULL,
  `evidence_claim_ids` JSON NOT NULL,
  PRIMARY KEY (`plan_id`, `position`),
  CONSTRAINT `seo_content_plan_sections_plan_id_fkey` FOREIGN KEY (`plan_id`) REFERENCES `seo_content_plans` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plan_sections_plan_id_parent_position_fkey` FOREIGN KEY (`plan_id`, `parent_position`) REFERENCES `seo_content_plan_sections` (`plan_id`, `position`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `seo_content_plan_topics` (
  `plan_id` BIGINT NOT NULL,
  `position` INT NOT NULL,
  `text` VARCHAR(120) NOT NULL,
  `normalized_text` LONGTEXT,
  `evidence_claim_ids` JSON NOT NULL,
  PRIMARY KEY (`plan_id`, `position`),
  `_key_seo_content_plan_topics_plan_id_normalized_22d5fcbe7ca04772` CHAR(64) GENERATED ALWAYS AS (SHA2(`normalized_text`,256)) STORED INVISIBLE,
  UNIQUE KEY `seo_content_plan_topics_plan_id_normalized_text_key` (`plan_id`, `_key_seo_content_plan_topics_plan_id_normalized_22d5fcbe7ca04772`),
  CONSTRAINT `seo_content_plan_topics_plan_id_fkey` FOREIGN KEY (`plan_id`) REFERENCES `seo_content_plans` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `seo_content_planning_policies` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `fingerprint` CHAR(64) NOT NULL,
  `payload` JSON NOT NULL,
  `created_at` DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  UNIQUE KEY `seo_content_planning_policies_fingerprint_key` (`fingerprint`),
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `seo_content_planning_policy_state` (
  `id` TINYINT(1) NOT NULL DEFAULT TRUE,
  `policy_id` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  CONSTRAINT `seo_content_planning_policy_state_policy_id_fkey` FOREIGN KEY (`policy_id`) REFERENCES `seo_content_planning_policies` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `seo_content_plans` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `evaluation_id` BIGINT NOT NULL,
  `opportunity_id` BIGINT NOT NULL,
  `destination_id` BIGINT NOT NULL,
  `attempt_id` BIGINT NOT NULL,
  `inventory_snapshot_id` BIGINT NOT NULL,
  `policy_id` BIGINT NOT NULL,
  `locale` VARCHAR(35) NOT NULL,
  `action` VARCHAR(8) NOT NULL,
  `content_type` VARCHAR(24) NOT NULL,
  `target_content_id` BIGINT,
  `preserve_existing_slug` TINYINT(1) NOT NULL,
  `slug_candidate` VARCHAR(100),
  `provider` VARCHAR(30) NOT NULL,
  `model_name` VARCHAR(100),
  `response` JSON NOT NULL,
  `response_hash` CHAR(64) NOT NULL,
  `created_at` DATETIME(6) NOT NULL,
  `created_txid` BIGINT NOT NULL DEFAULT 0,
  UNIQUE KEY `seo_content_plans_attempt_id_key` (`attempt_id`),
  UNIQUE KEY `seo_content_plans_evaluation_id_key` (`evaluation_id`),
  UNIQUE KEY `seo_content_plans_id_opportunity_id_key` (`id`, `opportunity_id`),
  PRIMARY KEY (`id`),
  KEY `seo_plan_destination_order` (`destination_id`, `opportunity_id`),
  CONSTRAINT `seo_content_plans_attempt_id_fkey` FOREIGN KEY (`attempt_id`) REFERENCES `seo_content_plan_inputs` (`attempt_id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plans_evaluation_id_opportunity_id_destination_fkey` FOREIGN KEY (`evaluation_id`, `opportunity_id`, `destination_id`) REFERENCES `seo_content_plan_evaluations` (`id`, `opportunity_id`, `destination_id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plans_inventory_snapshot_id_fkey` FOREIGN KEY (`inventory_snapshot_id`) REFERENCES `content_inventory_snapshots` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plans_policy_id_fkey` FOREIGN KEY (`policy_id`) REFERENCES `seo_content_planning_policies` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `seo_content_plans_target_content_id_inventory_snapshot_id_fkey` FOREIGN KEY (`target_content_id`, `inventory_snapshot_id`) REFERENCES `content_inventory_items` (`id`, `snapshot_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `sessions` (
  `id` VARCHAR(255) NOT NULL,
  `user_id` BIGINT,
  `ip_address` VARCHAR(45),
  `user_agent` LONGTEXT,
  `payload` LONGTEXT NOT NULL,
  `last_activity` INT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `sessions_last_activity_index` (`last_activity`),
  KEY `sessions_user_id_index` (`user_id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;

CREATE TABLE `users` (
  `id` BIGINT NOT NULL AUTO_INCREMENT,
  `name` VARCHAR(255) NOT NULL,
  `email` VARCHAR(255) NOT NULL,
  `email_verified_at` DATETIME(0),
  `password` VARCHAR(255) NOT NULL,
  `remember_token` VARCHAR(100),
  `created_at` DATETIME(0),
  `updated_at` DATETIME(0),
  UNIQUE KEY `users_email_unique` (`email`),
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;
SET SESSION FOREIGN_KEY_CHECKS=1;
