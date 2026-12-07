<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('destinations', function (Blueprint $table) {
            $table->id();
            $table->uuid('public_id')->unique();

            $table->foreignId('parent_destination_id')
                ->nullable()
                ->constrained('destinations')
                ->nullOnDelete();

            $table->string('canonical_key')->unique();
            $table->string('name');
            $table->string('slug');
            $table->string('location_type', 50);

            $table->string('city')->nullable();
            $table->string('region')->nullable();
            $table->string('country');
            $table->char('country_code', 2);
            $table->string('timezone')->nullable();

            $table->decimal('latitude', 10, 7)->nullable();
            $table->decimal('longitude', 10, 7)->nullable();

            $table->string('status', 30)->default('active');
            $table->jsonb('metadata')->nullable();

            $table->timestamps();

            $table->index(['country_code', 'slug']);
            $table->index(['location_type', 'status']);
            $table->index('parent_destination_id');
        });

        DB::statement(
            'ALTER TABLE destinations ADD COLUMN location geography(Point, 4326) GENERATED ALWAYS AS (CASE WHEN latitude IS NULL OR longitude IS NULL THEN NULL ELSE ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)::geography END) STORED'
        );

        DB::statement(
            'CREATE INDEX destinations_location_gist_idx
             ON destinations
             USING GIST (location)'
        );
    }

    public function down(): void
    {
        Schema::dropIfExists('destinations');
    }
};
