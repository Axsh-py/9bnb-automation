<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
CREATE FUNCTION local_guide_has_calendar_date(value text) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 SELECT value ~* $date$(\m[0-9]{1,2}[[:space:]]+(de[[:space:]]+)?(enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre|january|february|march|april|may|june|july|august|september|october|november|december)\M|\m(january|february|march|april|may|june|july|august|september|october|november|december)[[:space:]]+[0-9]{1,2}\M|\m20[0-9]{2}[-/][0-9]{1,2}[-/][0-9]{1,2}\M|\m[0-9]{1,2}[-/.][0-9]{1,2}[-/.]20[0-9]{2}\M)$date$
$$;
ALTER FUNCTION local_guide_catalogue(bigint,timestamptz) RENAME TO local_guide_catalogue_before_evergreen_filter;
CREATE FUNCTION local_guide_catalogue(snapshot_id bigint, as_of timestamptz) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT coalesce(jsonb_agg(item.value ORDER BY item.ordinality),'[]'::jsonb)
 FROM jsonb_array_elements(local_guide_catalogue_before_evergreen_filter(snapshot_id,as_of)) WITH ORDINALITY item(value,ordinality)
 JOIN destination_local_evidence evidence ON evidence.id=(item.value->>'local_evidence_id')::bigint
 WHERE NOT (evidence.category='activity' AND (evidence.name || ' ' || evidence.description) ~* '\m(event|evento|fair|feria|festival|concert|concierto|exhibition|exposicion|exposición|celebration|celebracion|celebración|homenaje|expo|performance)\M'
 AND local_guide_has_calendar_date(evidence.description || ' ' ||
  (SELECT string_agg(excerpt.value,' ') FROM jsonb_array_elements_text(evidence.excerpts) excerpt(value))))
$$;
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: do not restore dated activities to evergreen guide inputs.');
    }
};
