<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
-- A request to the existing destination scheduler, not a second research queue.
CREATE TABLE content_local_research_demands (
 property_snapshot_id bigint PRIMARY KEY REFERENCES property_snapshots(id),
 destination_id bigint NOT NULL REFERENCES destinations(id),
 requested_at timestamptz NOT NULL,
 fallback_after timestamptz NOT NULL CHECK (fallback_after=requested_at+interval '45 minutes')
);
CREATE INDEX local_research_demands_destination_idx ON content_local_research_demands(destination_id,requested_at);
CREATE TRIGGER local_research_demand_immutable BEFORE UPDATE OR DELETE ON content_local_research_demands FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE FUNCTION guard_local_research_demand() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM property_snapshots WHERE id=NEW.property_snapshot_id AND destination_id=NEW.destination_id AND is_current AND property_status='listed')
 THEN RAISE EXCEPTION 'local research demand requires current listed property'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER local_research_demand_guard BEFORE INSERT ON content_local_research_demands FOR EACH ROW EXECUTE FUNCTION guard_local_research_demand();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve local research request history.');
    }
};
