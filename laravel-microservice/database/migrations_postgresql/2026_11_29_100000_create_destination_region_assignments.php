<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    /**
     * Append-only record of a reviewed state filled in by an operator for a destination whose
     * first-party payload never carried one. Without a region no source can ever confirm geography.
     */
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE destination_region_assignments (
 id bigserial PRIMARY KEY,
 destination_id bigint NOT NULL UNIQUE REFERENCES destinations(id),
 region varchar(120) NOT NULL CHECK(length(btrim(region)) > 0),
 actor varchar(120) NOT NULL CHECK(actor ~ '^operator:[A-Za-z0-9._-]{1,100}$'),
 created_at timestamptz NOT NULL
);
CREATE TRIGGER destination_region_assignments_immutable BEFORE UPDATE OR DELETE ON destination_region_assignments FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
SQL);
    }

    public function down(): void
    {
        DB::unprepared('DROP TABLE destination_region_assignments;');
    }
};
