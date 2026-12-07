<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");

        /*
         * Exact event provenance binds a source observation to the semantic
         * snapshot and destination it produced. The composite unique key is a
         * reference target only; id remains the actual snapshot identity.
         */
        DB::statement('
            ALTER TABLE property_snapshots
            ADD CONSTRAINT property_snapshots_ingestion_reference_unique
            UNIQUE (id, source_system, source_property_id, destination_id)
        ');

        Schema::create('property_ingestion_events', function (Blueprint $table) {
            $table->id();
            $table->string('source_system', 100);
            $table->string('source_property_id', 191);
            $table->timestampTz('source_updated_at');
            $table->char('payload_hash', 64);
            $table->unsignedBigInteger('destination_id');
            $table->unsignedBigInteger('property_snapshot_id');
            $table->string('ingestion_outcome', 16);
            $table->timestampTz('received_at')->useCurrent();

            $table->unique(
                ['source_system', 'source_property_id', 'source_updated_at'],
                'property_ingestion_source_version_unique',
            );

            $table->index(
                ['source_system', 'source_property_id', 'source_updated_at'],
                'property_ingestion_latest_source_idx',
            );

            $table->index('property_snapshot_id');
            $table->index('destination_id');
        });

        DB::statement('
            ALTER TABLE property_ingestion_events
            ADD CONSTRAINT property_ingestion_payload_hash_check
            CHECK (payload_hash ~ \'^[0-9a-f]{64}$\')
        ');

        DB::statement("\n            ALTER TABLE property_ingestion_events\n            ADD CONSTRAINT property_ingestion_outcome_check\n            CHECK (ingestion_outcome IN ('created', 'updated', 'unchanged'))\n        ");

        DB::statement('
            ALTER TABLE property_ingestion_events
            ADD CONSTRAINT property_ingestion_snapshot_origin_fk
            FOREIGN KEY (
                property_snapshot_id,
                source_system,
                source_property_id,
                destination_id
            )
            REFERENCES property_snapshots (
                id,
                source_system,
                source_property_id,
                destination_id
            )
            ON DELETE RESTRICT
        ');

        DB::statement('
            ALTER TABLE property_ingestion_events
            ADD CONSTRAINT property_ingestion_destination_fk
            FOREIGN KEY (destination_id)
            REFERENCES destinations (id)
            ON DELETE RESTRICT
        ');

        DB::unprepared(<<<'SQL'
CREATE FUNCTION guard_property_ingestion_event_history()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        RAISE EXCEPTION 'Property ingestion event history is immutable';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER property_ingestion_event_immutable
BEFORE UPDATE OR DELETE ON property_ingestion_events
FOR EACH ROW EXECUTE FUNCTION guard_property_ingestion_event_history();
SQL);
    }

    public function down(): void
    {
        throw new LogicException(
            'Forward-only migration: property ingestion ordering/provenance history is immutable.',
        );
    }
};
