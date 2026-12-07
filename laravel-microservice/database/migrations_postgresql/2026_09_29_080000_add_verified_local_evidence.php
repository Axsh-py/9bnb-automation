<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::statement("SET LOCAL lock_timeout = '5s'");
        DB::unprepared(<<<'SQL'
CREATE TABLE destination_local_evidence_checks (
 source_evidence_id bigint PRIMARY KEY REFERENCES destination_source_evidence(id),
 status varchar(16) NOT NULL CHECK (status IN ('completed','unavailable','ineligible')),
 version varchar(64) NOT NULL CHECK (version='verified-local-evidence-v1'),
 extractor_prompt_hash char(64) NOT NULL CHECK (extractor_prompt_hash ~ '^[0-9a-f]{64}$'),
 verifier_prompt_hash char(64) NOT NULL CHECK (verifier_prompt_hash ~ '^[0-9a-f]{64}$'),
 model_name varchar(100) NOT NULL CHECK (model_name ~ '^claude-[a-zA-Z0-9_.-]{1,80}$'),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE destination_local_evidence (
 id bigserial PRIMARY KEY,
 source_evidence_id bigint NOT NULL REFERENCES destination_local_evidence_checks(source_evidence_id),
 destination_id bigint NOT NULL REFERENCES destinations(id),
 name varchar(180) NOT NULL CHECK (length(name)>0),
 identity_key varchar(255) NOT NULL CHECK (length(identity_key)>0),
 category varchar(24) NOT NULL CHECK (category IN ('restaurant','cafe','medical','grocery','pharmacy','attraction','museum','park','landmark','shopping','activity','experience','food','destination')),
 description text NOT NULL CHECK (length(description) BETWEEN 1 AND 1800),
 address varchar(500),
 operating_status varchar(24) NOT NULL CHECK (operating_status IN ('listed','operating','closed','permanently_closed','unknown','not_applicable')),
 opening_hours varchar(500),
 latitude numeric(10,7) CHECK (latitude BETWEEN -90 AND 90),
 longitude numeric(10,7) CHECK (longitude BETWEEN -180 AND 180),
 rating numeric(3,2) CHECK (rating BETWEEN 0 AND 5),
 rating_count integer CHECK (rating_count BETWEEN 0 AND 100000000),
 source_url varchar(2048) NOT NULL,
 source_authority varchar(32) NOT NULL CHECK (source_authority IN ('official_business','official_tourism','government','authoritative_profile','reputable_editorial')),
 checked_at timestamptz NOT NULL,
 geography_excerpt text NOT NULL CHECK (length(geography_excerpt) BETWEEN 1 AND 700),
 excerpts jsonb NOT NULL CHECK (jsonb_typeof(excerpts)='array' AND jsonb_array_length(excerpts) BETWEEN 1 AND 8 AND octet_length(excerpts::text)<=16000),
 evidence_hash char(64) NOT NULL,
 CHECK ((latitude IS NULL)=(longitude IS NULL)),
 CHECK (operating_status<>'not_applicable' OR category IN ('food','destination')),
 UNIQUE(source_evidence_id,identity_key,category)
);
CREATE INDEX local_evidence_destination_idx ON destination_local_evidence(destination_id,identity_key,checked_at DESC,id DESC);
CREATE TRIGGER local_checks_immutable BEFORE UPDATE OR DELETE ON destination_local_evidence_checks FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER local_evidence_immutable BEFORE UPDATE OR DELETE ON destination_local_evidence FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();

CREATE FUNCTION guard_local_source_check() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM destination_source_evidence s JOIN destination_evidence_verifications v ON v.id=s.verification_id
  JOIN destination_evidence_verification_attempts a ON a.id=s.attempt_id
  WHERE s.id=NEW.source_evidence_id AND v.status='running' AND a.status='running' AND a.ownership_token=v.ownership_token
   AND v.lease_expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'local source check requires the owned verification checkpoint'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER local_source_check_guard BEFORE INSERT ON destination_local_evidence_checks FOR EACH ROW EXECUTE FUNCTION guard_local_source_check();

CREATE FUNCTION guard_local_source_item() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE s destination_source_evidence; v destination_evidence_verifications;
BEGIN
 SELECT * INTO STRICT s FROM destination_source_evidence WHERE id=NEW.source_evidence_id;
 SELECT * INTO STRICT v FROM destination_evidence_verifications WHERE id=s.verification_id;
 IF v.status<>'running' OR v.lease_expires_at<=clock_timestamp() OR s.ownership_token IS DISTINCT FROM v.ownership_token
  OR NOT EXISTS(SELECT 1 FROM destination_evidence_verification_attempts WHERE id=s.attempt_id AND status='running')
  OR NOT EXISTS(SELECT 1 FROM destination_local_evidence_checks WHERE source_evidence_id=s.id AND status='completed')
  OR s.fetch_status<>'fetched' OR s.content_fingerprint IS NULL OR s.fetched_at IS NULL
  OR NEW.destination_id<>s.destination_id OR NEW.source_url<>s.canonical_url OR NEW.checked_at IS DISTINCT FROM s.fetched_at
  OR NEW.checked_at>s.verified_at OR NEW.checked_at<s.verified_at-interval '7 days'
 THEN RAISE EXCEPTION 'local item requires exact fetched source, destination, freshness and live ownership'; END IF;
 NEW.evidence_hash:=encode(sha256(convert_to((to_jsonb(NEW)-ARRAY['id','evidence_hash'])::text,'UTF8')),'hex');
 RETURN NEW;
END $$;
CREATE TRIGGER local_source_item_guard BEFORE INSERT ON destination_local_evidence FOR EACH ROW EXECUTE FUNCTION guard_local_source_item();

-- Cache reuse is destination-level. A fresh finalization is mandatory before use.
-- The latest observation wins even when it records a closure: never resurrect an old open record.
CREATE FUNCTION local_guide_catalogue(snapshot_id bigint, as_of timestamptz) RETURNS jsonb LANGUAGE sql STABLE AS $$
 WITH property AS (SELECT * FROM property_snapshots WHERE id=snapshot_id), latest AS (
  SELECT DISTINCT ON (l.identity_key,l.category) l.*
  FROM destination_local_evidence l JOIN destination_source_evidence s ON s.id=l.source_evidence_id
  JOIN destination_evidence_verifications v ON v.id=s.verification_id
  WHERE l.destination_id=(SELECT destination_id FROM property) AND l.checked_at<=as_of AND v.status='completed'
   AND EXISTS(SELECT 1 FROM destination_research_finalizations f WHERE f.destination_id=l.destination_id AND f.research_run_id=s.research_run_id)
  ORDER BY l.identity_key,l.category,l.checked_at DESC,l.id DESC
 ), measured AS (
  SELECT l.*, CASE WHEN p.latitude IS NOT NULL AND p.longitude IS NOT NULL AND l.latitude IS NOT NULL AND l.longitude IS NOT NULL
   THEN round(ST_Distance(ST_SetSRID(ST_MakePoint(p.longitude,p.latitude),4326)::geography,
        ST_SetSRID(ST_MakePoint(l.longitude,l.latitude),4326)::geography))::integer ELSE NULL END distance_meters
  FROM latest l CROSS JOIN property p
  WHERE l.checked_at>=as_of-interval '7 days' AND l.operating_status IN ('listed','operating','not_applicable')
   AND NOT EXISTS(SELECT 1 FROM destination_local_evidence closed WHERE closed.destination_id=l.destination_id
    AND closed.identity_key=l.identity_key AND closed.operating_status IN ('closed','permanently_closed') AND closed.checked_at>=l.checked_at)
   AND NOT EXISTS(SELECT 1 FROM destination_source_evidence newer JOIN destination_evidence_verifications nv ON nv.id=newer.verification_id
    WHERE newer.destination_id=l.destination_id AND newer.canonical_url=l.source_url AND newer.verified_at>l.checked_at
     AND newer.id>l.source_evidence_id AND nv.status='completed' AND newer.fetch_status IN ('unavailable','unsupported','invalid'))
 ), ranked AS (
  SELECT *, row_number() OVER (PARTITION BY CASE WHEN category IN ('medical','grocery','pharmacy') THEN 'essentials'
   WHEN category IN ('attraction','museum','park','landmark','shopping','activity','experience') THEN 'attractions' ELSE category END
   ORDER BY CASE source_authority WHEN 'official_business' THEN 0 WHEN 'government' THEN 1 WHEN 'official_tourism' THEN 1 WHEN 'authoritative_profile' THEN 2 ELSE 3 END,
    distance_meters NULLS LAST,checked_at DESC,id) rank
  FROM measured WHERE distance_meters IS NULL OR distance_meters<=10000
 ), selected AS (
  SELECT * FROM ranked WHERE rank<=CASE WHEN category='restaurant' THEN 4 WHEN category='cafe' THEN 2
   WHEN category IN ('medical','grocery','pharmacy') THEN 3 WHEN category IN ('food','destination') THEN 2 ELSE 6 END
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object('local_evidence_id',id,'destination_id',destination_id,'name',name,'category',category,
  'description',description,'address',address,'operating_status',operating_status,'opening_hours',opening_hours,
  'rating',rating,'rating_count',rating_count,'distance_meters',distance_meters,
  'distance_basis',CASE WHEN distance_meters IS NULL THEN 'wider_city_area' ELSE 'straight_line_geodesic' END,
  'source_url',source_url,'source_authority',source_authority,'checked_at',checked_at,'evidence_hash',evidence_hash)
  ORDER BY category,rank,id),'[]') FROM selected
$$;
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve verified local research provenance.');
    }
};
