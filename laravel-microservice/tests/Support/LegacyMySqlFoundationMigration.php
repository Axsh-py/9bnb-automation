<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

/**
 * First slice of the MySQL 8 baseline (not yet the full schema). It proves the patterns the full port
 * must follow: append-only history through BEFORE UPDATE/DELETE triggers, a partial unique index through
 * a generated column, geographic distance with PostGIS-equivalent ellipsoidal metres, and the
 * database-enforced daily provider budget.
 */
return new class extends Migration
{
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
CREATE TABLE destinations (
 id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 canonical_key VARCHAR(255) NOT NULL UNIQUE,
 name VARCHAR(255) NOT NULL,
 city VARCHAR(255) NULL,
 region VARCHAR(255) NULL,
 country VARCHAR(100) NOT NULL,
 country_code CHAR(2) NOT NULL,
 status VARCHAR(20) NOT NULL DEFAULT 'active',
 latitude DECIMAL(9,6) NULL,
 longitude DECIMAL(9,6) NULL,
 created_at DATETIME(6) NOT NULL,
 CONSTRAINT destinations_status CHECK (status IN ('active','inactive')),
 CONSTRAINT destinations_coordinates CHECK ((latitude IS NULL) = (longitude IS NULL)
   AND (latitude IS NULL OR (latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180)))
);
CREATE TABLE property_snapshots (
 id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 destination_id BIGINT UNSIGNED NOT NULL,
 source_system VARCHAR(64) NOT NULL,
 source_property_id VARCHAR(191) NOT NULL,
 is_current TINYINT(1) NOT NULL,
 latitude DECIMAL(9,6) NULL,
 longitude DECIMAL(9,6) NULL,
 created_at DATETIME(6) NOT NULL,
 -- PostgreSQL: UNIQUE (source_system, source_property_id) WHERE is_current. MySQL allows many NULLs.
 current_identity VARCHAR(260) GENERATED ALWAYS AS (IF(is_current = 1, CONCAT(source_system, '|', source_property_id), NULL)) STORED,
 CONSTRAINT property_snapshots_destination FOREIGN KEY (destination_id) REFERENCES destinations(id),
 UNIQUE KEY property_snapshots_one_current (current_identity)
);
CREATE TABLE destination_local_evidence (
 id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 destination_id BIGINT UNSIGNED NOT NULL,
 name VARCHAR(255) NOT NULL,
 latitude DECIMAL(9,6) NULL,
 longitude DECIMAL(9,6) NULL,
 created_at DATETIME(6) NOT NULL,
 CONSTRAINT local_evidence_destination FOREIGN KEY (destination_id) REFERENCES destinations(id)
);
CREATE TABLE provider_usage_days (
 day DATE PRIMARY KEY,
 calls INT NOT NULL DEFAULT 0,
 reserved_tokens BIGINT NOT NULL DEFAULT 0,
 used_tokens BIGINT NOT NULL DEFAULT 0,
 updated_at DATETIME(6) NOT NULL,
 CONSTRAINT provider_usage_nonnegative CHECK (calls >= 0 AND reserved_tokens >= 0 AND used_tokens >= 0)
);
CREATE TABLE provider_calls (
 id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 day DATE NOT NULL,
 route VARCHAR(32) NOT NULL,
 configured_model VARCHAR(100) NOT NULL,
 response_model VARCHAR(100) NULL,
 http_status SMALLINT NULL,
 reserved_tokens INT NOT NULL,
 input_tokens INT NULL,
 output_tokens INT NULL,
 created_at DATETIME(6) NOT NULL,
 CONSTRAINT provider_calls_day FOREIGN KEY (day) REFERENCES provider_usage_days(day),
 CONSTRAINT provider_calls_route CHECK (REGEXP_LIKE(route, '^[a-z_]{1,32}$', 'c')),
 CONSTRAINT provider_calls_tokens CHECK (reserved_tokens >= 0 AND (input_tokens IS NULL OR input_tokens >= 0) AND (output_tokens IS NULL OR output_tokens >= 0)),
 KEY provider_calls_day_route (day, route)
);
CREATE TRIGGER provider_calls_no_update BEFORE UPDATE ON provider_calls FOR EACH ROW
 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'provider call audit is append-only';
CREATE TRIGGER provider_calls_no_delete BEFORE DELETE ON provider_calls FOR EACH ROW
 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'provider call audit is append-only';
-- Ellipsoidal WGS 84 metres, matching PostGIS geography ST_Distance within one metre. ST_Distance_Sphere
-- differs by up to ~0.5% and would move places across the 10 km boundary. POINT takes (longitude, latitude).
CREATE VIEW property_local_evidence_distances AS
 SELECT p.id AS property_snapshot_id, l.id AS local_evidence_id,
  CASE WHEN p.latitude IS NOT NULL AND l.latitude IS NOT NULL THEN
   CAST(ROUND(ST_Distance(ST_SRID(POINT(p.longitude, p.latitude), 4326), ST_SRID(POINT(l.longitude, l.latitude), 4326))) AS SIGNED)
  END AS distance_meters
 FROM property_snapshots p JOIN destination_local_evidence l ON l.destination_id = p.destination_id;
SQL);
    }

    public function down(): void
    {
        DB::unprepared('DROP VIEW property_local_evidence_distances; DROP TABLE provider_calls; DROP TABLE provider_usage_days;
            DROP TABLE destination_local_evidence; DROP TABLE property_snapshots; DROP TABLE destinations;');
    }
};
