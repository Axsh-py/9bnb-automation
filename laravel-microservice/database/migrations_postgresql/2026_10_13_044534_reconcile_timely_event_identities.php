<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE FUNCTION timely_identity_text(value text) RETURNS text LANGUAGE sql IMMUTABLE STRICT AS $$
 SELECT trim(regexp_replace(regexp_replace(
  translate(lower(value),'áéíóúüñàèìòùâêîôûäëïöç','aeiouunaeiouaeiouaeioc'),
  '[^a-z0-9]+',' ','g'),'\m(de|del|la|el|los|las|en|con|at|in|the|and|with|a|an)\M\s*','','g'))
$$;
CREATE FUNCTION timely_one_edit_apart(a text,b text) RETURNS boolean LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE i integer:=1; j integer:=1; edits integer:=0; al integer:=length(a); bl integer:=length(b);
BEGIN
 IF a=b THEN RETURN true; END IF;
 IF abs(al-bl)>1 OR least(al,bl)<8 THEN RETURN false; END IF;
 WHILE i<=al AND j<=bl LOOP
  IF substr(a,i,1)=substr(b,j,1) THEN i:=i+1; j:=j+1;
  ELSE
   edits:=edits+1;
   IF edits>1 THEN RETURN false; END IF;
   IF al>=bl THEN i:=i+1; END IF;
   IF bl>=al THEN j:=j+1; END IF;
  END IF;
 END LOOP;
 RETURN edits+(al-i+1)+(bl-j+1)<=1;
END $$;
CREATE FUNCTION timely_same_event(a jsonb,b jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE STRICT AS $$
 WITH tokens AS (
  SELECT ARRAY(SELECT DISTINCT word FROM regexp_split_to_table(timely_identity_text(a->>'name'),'\s+') word
    WHERE length(word)>1 AND word !~ '^\d+$' AND word NOT IN ('event','evento','concert','concierto','live','tour')) an,
   ARRAY(SELECT DISTINCT word FROM regexp_split_to_table(timely_identity_text(b->>'name'),'\s+') word
    WHERE length(word)>1 AND word !~ '^\d+$' AND word NOT IN ('event','evento','concert','concierto','live','tour')) bn
 ), matching AS (SELECT *,cardinality(ARRAY(SELECT unnest(an) INTERSECT SELECT unnest(bn))) hits FROM tokens)
 SELECT coalesce(a->>'kind'='event' AND b->>'kind'='event' AND a->>'starts_on'=b->>'starts_on'
  AND a->>'ends_on'=b->>'ends_on' AND a->>'timezone'=b->>'timezone'
  AND timely_one_edit_apart(timely_identity_text(a->>'venue'),timely_identity_text(b->>'venue'))
  AND (a->>'identity'=b->>'identity' OR (hits>=2 AND hits*3>=least(cardinality(an),cardinality(bn))*2)),false)
 FROM matching
$$;
CREATE INDEX timely_local_destination ON destination_local_evidence(destination_id,id) WHERE timely_check_id IS NOT NULL;
CREATE FUNCTION timely_event_group(destination bigint,item jsonb,as_of timestamptz) RETURNS text LANGUAGE sql STABLE AS $$
 SELECT coalesce((SELECT candidate.identity_key FROM destination_local_evidence candidate
  JOIN destination_timely_checks observation ON observation.id=candidate.timely_check_id
  WHERE candidate.destination_id=destination AND observation.status='verified' AND observation.checked_at<=as_of
   AND (candidate.identity_key='timely:'||(item->>'identity') OR timely_same_event(observation.items->candidate.timely_item_index,item))
  ORDER BY candidate.id LIMIT 1),'timely:'||(item->>'identity'))
$$;
SQL);
        $definition = DB::selectOne("SELECT pg_get_functiondef('timely_article_catalogue(bigint,timestamptz)'::regprocedure) AS definition")->definition;
        $replacements = [
            "'identity_key',l.identity_key" => "'identity_key',timely_event_group(l.destination_id,c.items->l.timely_item_index,as_of)",
            'cancelled.identity_key=l.identity_key' => '(cancelled.identity_key=l.identity_key OR timely_same_event(cc.items->cancelled.timely_item_index,c.items->l.timely_item_index))',
        ];
        foreach ($replacements as $old => $new) {
            if (substr_count($definition, $old) !== 1) {
                throw new RuntimeException('Unexpected event catalogue definition.');
            }
            $definition = str_replace($old, $new, $definition);
        }
        DB::unprepared($definition);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve independently observed event history.');
    }
};
