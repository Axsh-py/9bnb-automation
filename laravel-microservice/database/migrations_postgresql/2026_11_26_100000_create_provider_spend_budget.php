<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    /**
     * One shared daily budget for every paid provider call, plus an append-only call ledger that keeps
     * the model ID the provider actually returned.
     */
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE provider_usage_days (
 day date PRIMARY KEY,
 calls integer NOT NULL DEFAULT 0 CHECK(calls >= 0),
 reserved_tokens bigint NOT NULL DEFAULT 0 CHECK(reserved_tokens >= 0),
 used_tokens bigint NOT NULL DEFAULT 0 CHECK(used_tokens >= 0),
 updated_at timestamptz NOT NULL
);
CREATE TABLE provider_calls (
 id bigserial PRIMARY KEY,
 day date NOT NULL REFERENCES provider_usage_days(day),
 route varchar(32) NOT NULL CHECK(route ~ '^[a-z_]{1,32}$'),
 configured_model varchar(100) NOT NULL,
 response_model varchar(100),
 http_status smallint,
 reserved_tokens integer NOT NULL CHECK(reserved_tokens >= 0),
 input_tokens integer CHECK(input_tokens >= 0),
 output_tokens integer CHECK(output_tokens >= 0),
 created_at timestamptz NOT NULL
);
CREATE INDEX provider_calls_day_route ON provider_calls(day, route);
CREATE TRIGGER provider_calls_immutable BEFORE UPDATE OR DELETE ON provider_calls FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
SQL);
    }

    public function down(): void
    {
        DB::unprepared('DROP TABLE provider_calls; DROP TABLE provider_usage_days;');
    }
};
