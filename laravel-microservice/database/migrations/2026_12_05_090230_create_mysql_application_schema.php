<?php

use App\Infrastructure\Database\MySqlApplicationSchema;
use Illuminate\Database\Migrations\Migration;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        app(MySqlApplicationSchema::class)->install();
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        throw new LogicException('The application baseline contains immutable history. Restore the verified backup into a separate database to roll back safely.');
    }
};
