<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('property_snapshots', function (Blueprint $table) {
            $table->id();
            $table->uuid('public_id')->unique();

            $table->foreignId('destination_id')
                ->nullable()
                ->constrained('destinations')
                ->nullOnDelete();

            $table->string('source_system', 100)
                ->default('9bnb_main_website');

            $table->string('source_property_id', 191);
            $table->string('source_property_slug')->nullable();
            $table->text('source_property_url')->nullable();

            $table->string('title');
            $table->text('description')->nullable();

            $table->string('property_type', 100)->nullable();
            $table->string('listing_type', 50)->nullable();
            $table->string('property_status', 50)->nullable();

            $table->string('address')->nullable();
            $table->string('city')->nullable();
            $table->string('region')->nullable();
            $table->string('country')->nullable();
            $table->char('country_code', 2)->nullable();

            $table->unsignedSmallInteger('bedrooms')->nullable();
            $table->decimal('bathrooms', 4, 1)->nullable();
            $table->unsignedSmallInteger('guest_capacity')->nullable();

            $table->char('currency', 3)->nullable();
            $table->decimal('nightly_price', 14, 2)->nullable();

            $table->decimal('latitude', 10, 7)->nullable();
            $table->decimal('longitude', 10, 7)->nullable();

            $table->jsonb('amenities')->nullable();
            $table->jsonb('features')->nullable();
            $table->jsonb('images')->nullable();

            $table->jsonb('raw_source_payload');

            $table->char('snapshot_hash', 64);
            $table->boolean('is_current')->default(true);

            $table->timestampTz('source_updated_at')->nullable();
            $table->timestampTz('snapshot_captured_at');

            $table->timestamps();

            $table->unique(
                ['source_system', 'source_property_id', 'snapshot_hash'],
                'property_snapshots_source_hash_unique'
            );

            $table->index(
                ['source_system', 'source_property_id'],
                'property_snapshots_source_property_idx'
            );

            $table->index(
                ['destination_id', 'is_current'],
                'property_snapshots_destination_current_idx'
            );

            $table->index('snapshot_captured_at');
        });

        DB::statement(
            'ALTER TABLE property_snapshots
             ADD COLUMN location geography(Point, 4326) GENERATED ALWAYS AS (CASE WHEN latitude IS NULL OR longitude IS NULL THEN NULL ELSE ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography END) STORED'
        );

        DB::statement(
            'CREATE INDEX property_snapshots_location_gist_idx
             ON property_snapshots
             USING GIST (location)'
        );

        DB::statement(
            'CREATE UNIQUE INDEX property_snapshots_one_current_per_source_idx
             ON property_snapshots (source_system, source_property_id)
             WHERE is_current = true'
        );
    }

    public function down(): void
    {
        Schema::dropIfExists('property_snapshots');
    }
};
