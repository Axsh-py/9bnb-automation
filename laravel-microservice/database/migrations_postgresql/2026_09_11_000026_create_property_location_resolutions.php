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

        Schema::create('property_location_resolutions', function (Blueprint $table) {
            $table->id();

            $table->string('source_system', 100);
            $table->string('source_property_id', 191);
            $table->timestampTz('source_updated_at');

            /*
             * Fingerprint only of source-controlled location hints:
             * city, postal code and privacy-permitted coordinates.
             */
            $table->char('source_location_hash', 64);

            /*
             * Only durable provider identity is retained.
             * Google-derived address/region/coordinates are intentionally
             * not persisted here.
             */
            $table->string('provider', 50);
            $table->text('external_place_id');

            $table->string('resolver_version', 64);

            $table->timestampTz('resolved_at')->useCurrent();

            $table->unique(
                [
                    'source_system',
                    'source_property_id',
                    'source_updated_at',
                ],
                'property_location_resolution_source_version_unique',
            );

            $table->index(
                [
                    'source_system',
                    'source_property_id',
                    'source_location_hash',
                ],
                'property_location_resolution_reuse_idx',
            );
        });

        DB::statement("
            ALTER TABLE property_location_resolutions
            ADD CONSTRAINT property_location_resolution_hash_check
            CHECK (source_location_hash ~ '^[0-9a-f]{64}$')
        ");

        DB::statement("
            ALTER TABLE property_location_resolutions
            ADD CONSTRAINT property_location_resolution_provider_check
            CHECK (provider ~ '^[a-z0-9_.-]{1,50}$')
        ");

        DB::statement("
            ALTER TABLE property_location_resolutions
            ADD CONSTRAINT property_location_resolution_place_id_check
            CHECK (
                octet_length(external_place_id) > 0
                AND octet_length(external_place_id) <= 262144
                AND external_place_id !~ '[[:cntrl:]]'
            )
        ");

        DB::statement("
            ALTER TABLE property_location_resolutions
            ADD CONSTRAINT property_location_resolution_version_check
            CHECK (resolver_version ~ '^[a-zA-Z0-9_.-]{1,64}$')
        ");

        DB::unprepared(<<<'SQL'
CREATE FUNCTION guard_property_location_resolution_history()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        RAISE EXCEPTION 'Property location resolution history is immutable';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER property_location_resolution_immutable
BEFORE UPDATE OR DELETE ON property_location_resolutions
FOR EACH ROW EXECUTE FUNCTION guard_property_location_resolution_history();
SQL);
    }

    public function down(): void
    {
        throw new LogicException(
            'Forward-only migration: property location verification history is immutable.',
        );
    }
};