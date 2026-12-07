<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('destination_research_states', function (Blueprint $table) {
            $table->id();
            $table->foreignId('destination_id')->unique()->constrained()->restrictOnDelete();
            $table->string('status', 30)->default('pending');
            $table->timestampTz('initial_researched_at')->nullable();
            $table->timestampTz('last_researched_at')->nullable();
            $table->timestampTz('next_research_at')->nullable()->index();
            $table->timestampTz('last_meaningful_change_at')->nullable();
            $table->timestampTz('started_at')->nullable();
            $table->uuid('run_token')->nullable();
            $table->timestampTz('lease_expires_at')->nullable();
            $table->timestampTz('window_started_at')->nullable();
            $table->timestampTz('window_ended_at')->nullable();
            $table->string('fallback_status', 30)->default('not_evaluated');
            $table->unsignedInteger('failure_count')->default(0);
            $table->timestampTz('failed_at')->nullable();
            $table->timestampTz('retry_at')->nullable()->index();
            $table->text('failure_code')->nullable();
            $table->timestampsTz();
        });
        DB::statement("ALTER TABLE destination_research_states ADD CONSTRAINT destination_research_status CHECK (status IN ('pending', 'running', 'succeeded_changed', 'succeeded_no_change', 'failed', 'deferred'))");
        DB::statement("ALTER TABLE destination_research_states ADD CONSTRAINT destination_research_fallback CHECK (fallback_status IN ('not_evaluated', 'not_eligible', 'eligible', 'executed'))");
        DB::statement('ALTER TABLE destination_research_states ADD CONSTRAINT destination_research_failure_count CHECK (failure_count >= 0)');
    }

    public function down(): void
    {
        Schema::dropIfExists('destination_research_states');
    }
};
