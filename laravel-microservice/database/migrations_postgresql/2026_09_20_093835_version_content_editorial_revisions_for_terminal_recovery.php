<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
ALTER TABLE content_editorial_revisions
    ADD COLUMN revision_number integer DEFAULT 1;

UPDATE content_editorial_revisions
SET revision_number = 1
WHERE revision_number IS NULL;

ALTER TABLE content_editorial_revisions
    ALTER COLUMN revision_number SET NOT NULL;

ALTER TABLE content_editorial_revisions
    ADD CONSTRAINT content_editorial_revisions_revision_number_check
    CHECK (revision_number >= 1);

ALTER TABLE content_editorial_revisions
    DROP CONSTRAINT content_editorial_revisions_parent_draft_id_key;

ALTER TABLE content_editorial_revisions
    ADD CONSTRAINT content_editorial_revisions_parent_revision_key
    UNIQUE (parent_draft_id, revision_number);

CREATE OR REPLACE FUNCTION guard_content_editorial_revision()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    parent content_drafts%ROWTYPE;
    previous_revision content_editorial_revisions%ROWTYPE;
    expected_revision integer;
BEGIN
    SELECT *
    INTO STRICT parent
    FROM content_drafts
    WHERE id = NEW.parent_draft_id;

    PERFORM 1
    FROM destinations
    WHERE id = parent.destination_id
    FOR UPDATE;

    IF parent.opportunity_id IS NULL
        OR parent.publication_status <> 'not_published'
        OR parent.review_status <> 'needs_review'
        OR NEW.created_at < parent.created_at
        OR NOT EXISTS (
            SELECT 1
            FROM content_generation_evaluations
            WHERE id = parent.evaluation_id
              AND status = 'completed'
        )
        OR NOT EXISTS (
            SELECT 1
            FROM content_generation_contexts
            WHERE request_id = parent.request_id
        )
        OR EXISTS (
            SELECT 1
            FROM content_drafts
            WHERE opportunity_id = parent.opportunity_id
              AND id > parent.id
        )
    THEN
        RAISE EXCEPTION
            'revision requires the latest completed unpublished planned draft';
    END IF;

    SELECT COALESCE(MAX(revision_number), 0) + 1
    INTO expected_revision
    FROM content_editorial_revisions
    WHERE parent_draft_id = NEW.parent_draft_id;

    IF NEW.revision_number <> expected_revision THEN
        RAISE EXCEPTION
            'editorial revision number must be the next sequential version';
    END IF;

    IF NEW.revision_number > 1 THEN
        SELECT *
        INTO STRICT previous_revision
        FROM content_editorial_revisions
        WHERE parent_draft_id = NEW.parent_draft_id
          AND revision_number = NEW.revision_number - 1;

        IF NOT EXISTS (
            SELECT 1
            FROM content_generation_requests r
            JOIN content_generation_evaluations e
              ON e.request_id = r.id
            WHERE r.editorial_revision_id = previous_revision.id
              AND e.status = 'exhausted'
              AND e.reason_code = 'thin_content'
        )
        THEN
            RAISE EXCEPTION
                'new editorial revision requires prior thin-content generation exhaustion';
        END IF;
    END IF;

    RETURN NEW;
END
$$;
SQL);
    }

    public function down(): void
    {
        $hasVersionedHistory = DB::table('content_editorial_revisions')
            ->where('revision_number', '>', 1)
            ->exists();

        if ($hasVersionedHistory) {
            throw new RuntimeException(
                'Cannot restore one-revision-per-draft policy while versioned editorial history exists.'
            );
        }

        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION guard_content_editorial_revision()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    parent content_drafts%ROWTYPE;
BEGIN
    SELECT *
    INTO STRICT parent
    FROM content_drafts
    WHERE id = NEW.parent_draft_id;

    PERFORM 1
    FROM destinations
    WHERE id = parent.destination_id
    FOR UPDATE;

    IF parent.opportunity_id IS NULL
        OR parent.publication_status <> 'not_published'
        OR parent.review_status <> 'needs_review'
        OR NEW.created_at < parent.created_at
        OR NOT EXISTS (
            SELECT 1
            FROM content_generation_evaluations
            WHERE id = parent.evaluation_id
              AND status = 'completed'
        )
        OR NOT EXISTS (
            SELECT 1
            FROM content_generation_contexts
            WHERE request_id = parent.request_id
        )
        OR EXISTS (
            SELECT 1
            FROM content_drafts
            WHERE opportunity_id = parent.opportunity_id
              AND id > parent.id
        )
    THEN
        RAISE EXCEPTION
            'revision requires the latest completed unpublished planned draft';
    END IF;

    RETURN NEW;
END
$$;

ALTER TABLE content_editorial_revisions
    DROP CONSTRAINT content_editorial_revisions_parent_revision_key;

ALTER TABLE content_editorial_revisions
    DROP CONSTRAINT content_editorial_revisions_revision_number_check;

ALTER TABLE content_editorial_revisions
    DROP COLUMN revision_number;

ALTER TABLE content_editorial_revisions
    ADD CONSTRAINT content_editorial_revisions_parent_draft_id_key
    UNIQUE (parent_draft_id);
SQL);
    }
};
