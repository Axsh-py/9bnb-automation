<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        // Laravel runs PostgreSQL migrations transactionally. Fail promptly if
        // another session holds the table, rather than blocking application reads.
        DB::statement("SET LOCAL lock_timeout = '5s'");
        // A -> B -> A must remain three historical observations.
        DB::statement('ALTER TABLE property_snapshots DROP CONSTRAINT property_snapshots_source_hash_unique');
        DB::statement('CREATE INDEX property_snapshots_source_hash_idx ON property_snapshots (source_system, source_property_id, snapshot_hash)');
        // NOT VALID preserves legacy rows while enforcing safety for new writes.
        foreach (['destinations', 'property_snapshots'] as $table) {
            DB::statement("ALTER TABLE {$table} ADD CONSTRAINT {$table}_coordinate_bounds CHECK ((latitude IS NULL OR latitude BETWEEN -90 AND 90) AND (longitude IS NULL OR longitude BETWEEN -180 AND 180)) NOT VALID");
        }
        DB::statement("ALTER TABLE property_snapshots ADD CONSTRAINT property_snapshots_valid_content CHECK (btrim(source_system) <> '' AND btrim(source_property_id) <> '' AND snapshot_hash ~ '^[a-fA-F0-9]{64}$' AND (bedrooms IS NULL OR bedrooms >= 0) AND (bathrooms IS NULL OR bathrooms >= 0) AND (guest_capacity IS NULL OR guest_capacity >= 0) AND (nightly_price IS NULL OR nightly_price >= 0)) NOT VALID");
    }

    public function down(): void
    {
        // Restoring uniqueness may require destroying valid recurrence history.
        throw new LogicException('Forward-only migration: preserve snapshot recurrence history.');
    }
};
