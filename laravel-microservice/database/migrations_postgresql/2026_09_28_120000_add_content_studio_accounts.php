<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
CREATE TABLE content_studio_accounts (
 id bigserial PRIMARY KEY,
 name varchar(80) NOT NULL,
 email varchar(254) NOT NULL UNIQUE CHECK (email=lower(email)),
 password varchar(255) NOT NULL,
 can_review boolean NOT NULL DEFAULT false,
 revoked_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE content_studio_invitations (
 id uuid PRIMARY KEY,
 token_hash char(64) NOT NULL UNIQUE,
 email varchar(254) CHECK (email IS NULL OR email=lower(email)),
 can_review boolean NOT NULL DEFAULT false,
 created_at timestamptz NOT NULL,
 expires_at timestamptz NOT NULL CHECK (expires_at>created_at AND expires_at<=created_at+interval '7 days'),
 used_at timestamptz,
 used_by bigint REFERENCES content_studio_accounts(id),
 revoked_at timestamptz,
 CHECK ((used_at IS NULL)=(used_by IS NULL))
);
CREATE TABLE content_studio_account_grants (
 grant_id uuid PRIMARY KEY REFERENCES content_studio_access_grants(id),
 account_id bigint NOT NULL REFERENCES content_studio_accounts(id),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX studio_grants_account_idx ON content_studio_account_grants(account_id);
CREATE TRIGGER studio_account_grant_immutable BEFORE UPDATE OR DELETE ON content_studio_account_grants
FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();

CREATE FUNCTION guard_studio_invitation() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'studio invitation history is retained'; END IF;
 IF (to_jsonb(NEW)-ARRAY['used_at','used_by','revoked_at']) IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['used_at','used_by','revoked_at'])
  OR OLD.used_at IS NOT NULL OR OLD.revoked_at IS NOT NULL
 THEN RAISE EXCEPTION 'studio invitation identity and terminal state are immutable'; END IF;
 IF NEW.used_at IS NOT NULL AND (NEW.used_at>=OLD.expires_at OR OLD.expires_at<=clock_timestamp())
 THEN RAISE EXCEPTION 'expired studio invitation'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER studio_invitation_guard BEFORE UPDATE OR DELETE ON content_studio_invitations
FOR EACH ROW EXECUTE FUNCTION guard_studio_invitation();

CREATE FUNCTION guard_studio_account_review() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE account bigint;
BEGIN
 SELECT account_id INTO account FROM content_studio_account_grants WHERE grant_id=NEW.grant_id;
 IF account IS NOT NULL THEN
  PERFORM 1 FROM content_studio_accounts WHERE id=account AND can_review AND revoked_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'studio account review access is unavailable'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER studio_account_review_guard BEFORE INSERT ON content_draft_review_events
FOR EACH ROW EXECUTE FUNCTION guard_studio_account_review();
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException('Forward-only: preserve Content Studio account and access history.');
    }
};
