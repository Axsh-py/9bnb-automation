<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        $definition = DB::selectOne("SELECT pg_get_functiondef('local_guide_catalogue_before_evergreen_filter(bigint,timestamptz)'::regprocedure) AS definition")->definition;
        $name = 'local_guide_catalogue_before_evergreen_filter';
        $selection = 'FROM measured WHERE distance_meters IS NULL OR distance_meters<=10000';
        if (substr_count($definition, $name) !== 1 || substr_count($definition, $selection) !== 1) {
            throw new RuntimeException('Unexpected catalogue definition; preserve its source, geography and distance guards.');
        }
        $filtered = <<<'SQL'
FROM measured WHERE (distance_meters IS NULL OR distance_meters<=10000)
 AND NOT (category='activity' AND (name || ' ' || description) ~* '\m(event|evento|fair|feria|festival|concert|concierto|exhibition|exposicion|exposición|celebration|celebracion|celebración|homenaje|expo|performance)\M'
  AND local_guide_has_calendar_date(description || ' ' ||
   (SELECT string_agg(excerpt.value,' ') FROM jsonb_array_elements_text(excerpts) excerpt(value))))
SQL;
        DB::unprepared(str_replace([$name, $selection], ['local_guide_catalogue', $filtered], $definition));
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: retain evergreen eligibility before catalogue ranking.');
    }
};
