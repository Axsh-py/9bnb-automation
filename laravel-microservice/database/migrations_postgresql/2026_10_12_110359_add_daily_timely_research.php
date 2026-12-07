<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE destination_timely_runs (
 id bigserial PRIMARY KEY, destination_id bigint NOT NULL REFERENCES destinations(id),
 scheduled_date date NOT NULL, scope jsonb NOT NULL CHECK(jsonb_typeof(scope)='object'),
 created_at timestamptz NOT NULL, UNIQUE(destination_id,scheduled_date)
);
CREATE TRIGGER timely_runs_immutable BEFORE UPDATE OR DELETE ON destination_timely_runs FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TABLE destination_timely_tasks (
 id bigserial PRIMARY KEY, run_id bigint NOT NULL REFERENCES destination_timely_runs(id),
 kind varchar(12) NOT NULL CHECK(kind IN ('discovery','page')), url varchar(2048) NOT NULL,
 status varchar(12) NOT NULL CHECK(status IN ('pending','running','completed','failed')),
 attempts smallint NOT NULL DEFAULT 0 CHECK(attempts BETWEEN 0 AND 2), ownership_token uuid,
 lease_expires_at timestamptz, execution_started_at timestamptz, retry_at timestamptz, reason varchar(64),
 created_at timestamptz NOT NULL, finished_at timestamptz,
 UNIQUE(run_id,url), CHECK((kind='discovery')=(url='')),
 CHECK((status='running')=(ownership_token IS NOT NULL AND lease_expires_at IS NOT NULL))
);
CREATE INDEX timely_tasks_due ON destination_timely_tasks(status,retry_at,lease_expires_at);
CREATE FUNCTION guard_timely_task_identity() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'timely task history cannot be deleted'; END IF;
 IF NEW.run_id<>OLD.run_id OR NEW.kind<>OLD.kind OR NEW.url<>OLD.url OR NEW.created_at<>OLD.created_at
  OR NEW.attempts<OLD.attempts OR NEW.attempts>OLD.attempts+1 OR OLD.status IN ('completed','failed')
 THEN RAISE EXCEPTION 'timely task identity, terminal results and attempt budgets are immutable'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER timely_task_identity_guard BEFORE UPDATE OR DELETE ON destination_timely_tasks FOR EACH ROW EXECUTE FUNCTION guard_timely_task_identity();
CREATE TABLE destination_timely_checks (
 id bigserial PRIMARY KEY, task_id bigint NOT NULL REFERENCES destination_timely_tasks(id),
 destination_id bigint NOT NULL REFERENCES destinations(id), ownership_token uuid NOT NULL,
 source_url varchar(2048) NOT NULL, source_title varchar(500), source_authority varchar(32) NOT NULL,
 status varchar(16) NOT NULL CHECK(status IN ('verified','unavailable','rejected')),
 page_text text, page_hash char(64), fetched_at timestamptz, checked_at timestamptz NOT NULL,
 items jsonb NOT NULL CHECK(jsonb_typeof(items)='array' AND jsonb_array_length(items)<=6),
 policy_hash char(64) NOT NULL, model_name varchar(100) NOT NULL,
 CHECK(status<>'verified' OR (page_text IS NOT NULL AND fetched_at IS NOT NULL AND page_hash IS NOT NULL)),
 CHECK(octet_length(page_text)<=65536), UNIQUE(task_id,ownership_token)
);
CREATE INDEX timely_checks_source ON destination_timely_checks(destination_id,source_url,id DESC);
CREATE TRIGGER timely_checks_immutable BEFORE UPDATE OR DELETE ON destination_timely_checks FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE FUNCTION guard_timely_check() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE item jsonb; excerpt text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM destination_timely_tasks t JOIN destination_timely_runs r ON r.id=t.run_id
  WHERE t.id=NEW.task_id AND t.kind='page' AND t.url=NEW.source_url AND r.destination_id=NEW.destination_id
   AND t.status='running' AND t.ownership_token=NEW.ownership_token AND t.lease_expires_at>clock_timestamp()
   AND NEW.source_authority IS NOT DISTINCT FROM r.scope->'hosts'->>substring(NEW.source_url from '^https://([^/]+)'))
 THEN RAISE EXCEPTION 'timely check requires the exact owned source task'; END IF;
 IF NEW.status='verified' AND (NEW.fetched_at>NEW.checked_at OR NEW.fetched_at<NEW.checked_at-interval '36 hours')
 THEN RAISE EXCEPTION 'timely check requires a fresh fetched document'; END IF;
 IF NEW.status<>'verified' AND NEW.items<>'[]' THEN RAISE EXCEPTION 'unavailable sources cannot supply facts'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(NEW.items) LOOP
  IF jsonb_typeof(item) IS DISTINCT FROM 'object' OR coalesce(item->>'kind','') NOT IN ('event','news')
   OR coalesce(item->>'status','') NOT IN ('scheduled','cancelled','postponed')
   OR coalesce(item->>'identity','') !~ '^[0-9a-f]{64}$'
   OR NOT EXISTS(SELECT 1 FROM pg_timezone_names WHERE name=item->>'timezone')
   OR jsonb_typeof(item->'excerpts') IS DISTINCT FROM 'array'
   OR jsonb_array_length(item->'excerpts') NOT BETWEEN 1 AND 8
   OR coalesce(length(item->>'geography_excerpt'),0) NOT BETWEEN 1 AND 700
   OR position(item->>'geography_excerpt' in NEW.page_text)=0
  THEN RAISE EXCEPTION 'timely facts require exact page fragments and valid geographic/calendar metadata'; END IF;
  FOR excerpt IN SELECT jsonb_array_elements_text(item->'excerpts') LOOP
   IF length(excerpt)=0 OR position(excerpt in NEW.page_text)=0 THEN RAISE EXCEPTION 'timely excerpt is not in fetched page'; END IF;
  END LOOP;
  IF item->>'kind'='event' THEN
   IF coalesce(item->>'starts_on','') !~ '^\d{4}-\d{2}-\d{2}$' OR coalesce(item->>'ends_on','') !~ '^\d{4}-\d{2}-\d{2}$'
    OR (item->>'ends_on')::date<(item->>'starts_on')::date OR (item->>'ends_on')::date>(item->>'starts_on')::date+120
   THEN RAISE EXCEPTION 'event requires a valid explicit calendar range'; END IF;
  ELSE
   IF coalesce(item->>'published_on','') !~ '^\d{4}-\d{2}-\d{2}$'
    OR (item->>'published_on')::date NOT BETWEEN (NEW.checked_at AT TIME ZONE (item->>'timezone'))::date-7
     AND (NEW.checked_at AT TIME ZONE (item->>'timezone'))::date
   THEN RAISE EXCEPTION 'news requires a recent explicit publication date'; END IF;
  END IF;
 END LOOP;
 NEW.page_hash:=CASE WHEN NEW.page_text IS NULL THEN NULL ELSE encode(sha256(convert_to(NEW.page_text,'UTF8')),'hex') END;
 RETURN NEW;
END $$;
CREATE TRIGGER timely_check_guard BEFORE INSERT ON destination_timely_checks FOR EACH ROW EXECUTE FUNCTION guard_timely_check();
ALTER TABLE destination_local_evidence ALTER COLUMN source_evidence_id DROP NOT NULL;
ALTER TABLE destination_local_evidence ADD COLUMN timely_check_id bigint REFERENCES destination_timely_checks(id);
ALTER TABLE destination_local_evidence ADD COLUMN timely_item_index smallint;
ALTER TABLE destination_local_evidence ADD CONSTRAINT local_evidence_origin CHECK
 ((source_evidence_id IS NOT NULL AND timely_check_id IS NULL AND timely_item_index IS NULL)
 OR (source_evidence_id IS NULL AND timely_check_id IS NOT NULL AND timely_item_index BETWEEN 0 AND 5));
CREATE UNIQUE INDEX timely_local_item ON destination_local_evidence(timely_check_id,timely_item_index) WHERE timely_check_id IS NOT NULL;
SQL);
        $original = DB::selectOne("SELECT pg_get_functiondef('guard_local_source_item()'::regprocedure) AS definition")->definition;
        $branch = <<<'SQL'
 IF NEW.timely_check_id IS NOT NULL THEN
  IF NOT EXISTS(SELECT 1 FROM destination_timely_checks c JOIN destination_timely_tasks t ON t.id=c.task_id
   CROSS JOIN LATERAL (SELECT c.items->NEW.timely_item_index item) x
   WHERE c.id=NEW.timely_check_id AND c.status='verified' AND c.destination_id=NEW.destination_id
    AND t.status='running' AND t.ownership_token=c.ownership_token AND t.lease_expires_at>clock_timestamp()
    AND NEW.source_url=c.source_url AND NEW.source_authority=c.source_authority AND NEW.checked_at=c.fetched_at
    AND NEW.name=x.item->>'name' AND NEW.identity_key='timely:'||(x.item->>'identity')
    AND NEW.description=x.item->>'description' AND NEW.address IS NOT DISTINCT FROM x.item->>'venue'
    AND NEW.category=CASE WHEN x.item->>'kind'='event' THEN 'activity' ELSE 'destination' END
    AND NEW.geography_excerpt=x.item->>'geography_excerpt' AND NEW.excerpts=x.item->'excerpts'
    AND NEW.operating_status=CASE WHEN x.item->>'kind'='event' THEN 'listed' ELSE 'not_applicable' END
    AND NEW.latitude IS NULL AND NEW.longitude IS NULL AND NEW.rating IS NULL AND NEW.rating_count IS NULL AND NEW.opening_hours IS NULL)
  THEN RAISE EXCEPTION 'timely local evidence must exactly match independently verified source facts'; END IF;
  NEW.evidence_hash:=encode(sha256(convert_to((to_jsonb(NEW)-ARRAY['id','evidence_hash'])::text,'UTF8')),'hex');
  RETURN NEW;
 END IF;
SQL;
        if (substr_count($original, "BEGIN\n") !== 1) {
            throw new RuntimeException('Unexpected local evidence guard.');
        }
        DB::unprepared(str_replace("BEGIN\n", "BEGIN\n".$branch."\n", $original));
        DB::unprepared(<<<'SQL'
ALTER FUNCTION property_article_catalogue(bigint,timestamptz) RENAME TO property_article_evergreen_catalogue;
CREATE FUNCTION timely_article_catalogue(snapshot_id bigint,as_of timestamptz) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT coalesce(jsonb_agg(item ORDER BY checked_at DESC,id),'[]') FROM (
  SELECT l.id,l.checked_at,jsonb_build_object('local_evidence_id',l.id,'destination_id',l.destination_id,
   'name',l.name,'identity_key',l.identity_key,'category',l.category,'description',l.description,'address',l.address,
   'operating_status',l.operating_status,'opening_hours',NULL,'rating',NULL,'rating_count',NULL,'distance_meters',NULL,
   'distance_basis','wider_city_area','source_url',l.source_url,'source_authority',l.source_authority,
   'checked_at',l.checked_at,'evidence_hash',l.evidence_hash,'timely',(c.items->l.timely_item_index)-ARRAY['description','excerpts','geography_excerpt']) item
  FROM destination_local_evidence l JOIN destination_timely_checks c ON c.id=l.timely_check_id
  WHERE l.destination_id=(SELECT destination_id FROM property_snapshots WHERE id=snapshot_id)
   AND c.status='verified' AND c.checked_at<=as_of AND l.checked_at BETWEEN as_of-interval '36 hours' AND as_of
   AND NOT EXISTS(SELECT 1 FROM destination_timely_checks newer WHERE newer.destination_id=c.destination_id
    AND newer.source_url=c.source_url AND newer.id>c.id AND newer.checked_at<=as_of)
   AND NOT EXISTS(SELECT 1 FROM destination_timely_tasks failed JOIN destination_timely_runs fr ON fr.id=failed.run_id
    WHERE fr.destination_id=c.destination_id AND failed.url=c.source_url AND failed.status='failed' AND failed.finished_at BETWEEN c.checked_at AND as_of)
   AND NOT EXISTS(SELECT 1 FROM destination_local_evidence cancelled JOIN destination_timely_checks cc ON cc.id=cancelled.timely_check_id
    WHERE cancelled.destination_id=l.destination_id AND cancelled.identity_key=l.identity_key
     AND cc.checked_at<=as_of AND cc.items->cancelled.timely_item_index->>'status' IN ('cancelled','postponed'))
   AND (c.items->l.timely_item_index->>'status')='scheduled'
   AND CASE WHEN c.items->l.timely_item_index->>'kind'='event' THEN
     (c.items->l.timely_item_index->>'ends_on')::date >= (as_of AT TIME ZONE (c.items->l.timely_item_index->>'timezone'))::date
     AND (c.items->l.timely_item_index->>'starts_on')::date <= (as_of AT TIME ZONE (c.items->l.timely_item_index->>'timezone'))::date+30
    ELSE (c.items->l.timely_item_index->>'published_on')::date BETWEEN (as_of AT TIME ZONE (c.items->l.timely_item_index->>'timezone'))::date-7
     AND (as_of AT TIME ZONE (c.items->l.timely_item_index->>'timezone'))::date END
  ORDER BY l.checked_at DESC,l.id LIMIT 12
 ) selected
$$;
CREATE FUNCTION property_article_catalogue(snapshot_id bigint,as_of timestamptz) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT timely_article_catalogue(snapshot_id,as_of)||property_article_evergreen_catalogue(snapshot_id,as_of)
$$;
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve event observations, evidence and article history.');
    }
};
