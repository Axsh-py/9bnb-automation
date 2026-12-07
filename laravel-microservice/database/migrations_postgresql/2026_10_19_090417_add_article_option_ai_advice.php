<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
-- Advisory AI comparison of one day's proposed topic options. It never chooses, writes or publishes anything.
CREATE TABLE content_article_option_advice (
 id bigserial PRIMARY KEY,
 day_id bigint NOT NULL REFERENCES content_article_days(id),
 fingerprint char(64) NOT NULL CHECK (fingerprint ~ '^[0-9a-f]{64}$'),
 status varchar(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','running','ready','failed')),
 attempts smallint NOT NULL DEFAULT 0 CHECK (attempts BETWEEN 0 AND 2),
 ownership_token uuid,
 lease_expires_at timestamptz,
 execution_started_at timestamptz,
 retry_at timestamptz,
 reason varchar(64),
 model_name varchar(100) NOT NULL,
 advice jsonb CHECK (advice IS NULL OR jsonb_typeof(advice) = 'object'),
 created_at timestamptz NOT NULL,
 finished_at timestamptz,
 UNIQUE(day_id, fingerprint),
 CHECK ((status = 'running') = (ownership_token IS NOT NULL AND lease_expires_at IS NOT NULL)),
 CHECK ((status = 'ready') = (advice IS NOT NULL))
);
CREATE INDEX content_article_option_advice_status ON content_article_option_advice(status, retry_at);
CREATE FUNCTION guard_content_article_option_advice() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'article option advice history cannot be deleted'; END IF;
 IF TG_OP = 'UPDATE' AND (OLD.status IN ('ready','failed') OR NEW.day_id <> OLD.day_id OR NEW.fingerprint <> OLD.fingerprint
   OR NEW.model_name <> OLD.model_name OR NEW.created_at <> OLD.created_at OR NEW.attempts < OLD.attempts)
 THEN RAISE EXCEPTION 'finished advice and advice identity are immutable'; END IF;
 IF TG_OP = 'INSERT' AND (SELECT count(*) FROM content_article_option_advice WHERE day_id = NEW.day_id) >= 2
 THEN RAISE EXCEPTION 'at most two advice requests per daily article day'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER content_article_option_advice_guard BEFORE INSERT OR UPDATE OR DELETE ON content_article_option_advice
FOR EACH ROW EXECUTE FUNCTION guard_content_article_option_advice();
SQL);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        DB::unprepared('DROP TABLE content_article_option_advice; DROP FUNCTION guard_content_article_option_advice();');
    }
};
