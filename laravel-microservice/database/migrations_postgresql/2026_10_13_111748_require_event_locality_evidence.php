<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE FUNCTION timely_locality_matches(value text,scope jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 WITH normalized AS (
  SELECT ' '||trim(regexp_replace(translate(lower(value),'áéíóúüñàèìòùâêîôûäëïöç','aeiouunaeiouaeiouaeioc'),'[^a-z0-9]+',' ','g'))||' ' body,
   coalesce(scope->>'registry_key',lower(scope->>'city')) city
 ) SELECT coalesce(EXISTS(SELECT 1 FROM normalized,
  unnest(CASE city WHEN 'guadalajara' THEN ARRAY['guadalajara','zapopan','tlaquepaque','tlajomulco','tonala']
   WHEN 'el marques' THEN ARRAY['el marques','queretaro'] WHEN 'mexico city' THEN ARRAY['mexico city','ciudad de mexico','cdmx']
   WHEN 'tepatitlan de morelos' THEN ARRAY['tepatitlan','capilla de guadalupe'] ELSE ARRAY[city] END) locality
  WHERE locality<>'' AND position(' '||locality||' ' IN body)>0),false)
$$;
CREATE FUNCTION guard_timely_locality_items() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF EXISTS(SELECT 1 FROM destination_timely_tasks t JOIN destination_timely_runs r ON r.id=t.run_id,
  jsonb_array_elements(NEW.items) item WHERE t.id=NEW.task_id AND NOT timely_locality_matches(item->>'geography_excerpt',r.scope))
 THEN RAISE EXCEPTION 'event geography must explicitly identify the configured city or reviewed metropolitan locality'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER timely_locality_items BEFORE INSERT ON destination_timely_checks FOR EACH ROW EXECUTE FUNCTION guard_timely_locality_items();
SQL);
        $definition = DB::selectOne("SELECT pg_get_functiondef('timely_article_catalogue(bigint,timestamptz)'::regprocedure) AS definition")->definition;
        $needle = 'AND timely_primary_page(c.source_url,pr.scope)';
        if (substr_count($definition, $needle) !== 1) {
            throw new RuntimeException('Unexpected timely source policy definition.');
        }
        DB::unprepared(str_replace($needle, $needle.' AND timely_locality_matches(l.geography_excerpt,pr.scope)', $definition));
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve immutable source observations.');
    }
};
