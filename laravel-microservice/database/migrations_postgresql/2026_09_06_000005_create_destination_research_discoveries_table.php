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
        Schema::create('destination_research_discoveries', function (Blueprint $table) {
            $table->id();
            $table->foreignId('research_run_id')->constrained('destination_research_runs')->restrictOnDelete();
            $table->foreignId('destination_id')->constrained()->restrictOnDelete();
            $table->string('provider', 100);
            $table->string('phase', 10);
            $table->timestampTz('discovered_at');
            $table->smallInteger('candidate_count');
            $table->jsonb('candidates');
            $table->jsonb('provider_metadata');
            $table->boolean('verification_pending')->default(true);
            $table->timestampTz('created_at')->useCurrent();
            $table->unique(['research_run_id', 'phase'], 'destination_discovery_run_phase_unique');
        });
        DB::statement('CREATE UNIQUE INDEX destination_discovery_pending_unique ON destination_research_discoveries (destination_id) WHERE verification_pending');
        DB::statement("ALTER TABLE destination_research_discoveries ADD CONSTRAINT destination_discovery_shape CHECK (
            phase IN ('primary', 'fallback') AND provider ~ '^[a-zA-Z0-9_.-]{1,100}$'
            AND candidate_count BETWEEN 0 AND 20
            AND jsonb_typeof(candidates) = 'array' AND jsonb_array_length(candidates) = candidate_count
            AND octet_length(candidates::text) <= 131072
            AND jsonb_typeof(provider_metadata) = 'object' AND octet_length(provider_metadata::text) <= 4096)");
        DB::unprepared(<<<'SQL'
CREATE FUNCTION guard_destination_research_discovery() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NOT EXISTS (SELECT 1 FROM destination_research_runs WHERE id = NEW.research_run_id AND destination_id = NEW.destination_id) THEN
            RAISE EXCEPTION 'Research discovery must match its run destination';
        END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Research discovery provenance cannot be deleted';
    END IF;
    IF ROW(NEW.research_run_id, NEW.destination_id, NEW.provider, NEW.phase, NEW.discovered_at, NEW.candidate_count, NEW.candidates, NEW.provider_metadata, NEW.created_at)
        IS DISTINCT FROM ROW(OLD.research_run_id, OLD.destination_id, OLD.provider, OLD.phase, OLD.discovered_at, OLD.candidate_count, OLD.candidates, OLD.provider_metadata, OLD.created_at) THEN
        RAISE EXCEPTION 'Research discovery provenance is immutable';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_destination_research_discovery BEFORE INSERT OR UPDATE OR DELETE ON destination_research_discoveries
FOR EACH ROW EXECUTE FUNCTION guard_destination_research_discovery();
SQL);
    }

    public function down(): void
    {
        throw new LogicException('Forward-only migration: preserve source discovery provenance.');
    }
};
