<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
CREATE OR REPLACE FUNCTION semantic_scoped_units(payload jsonb, response jsonb)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    units jsonb := '[]';
    s jsonb;
    p jsonb;
    si integer := 0;
    pi integer;
    sp jsonb;
    sc jsonb;
    ap jsonb := '[]';
    ac jsonb := '[]';
BEGIN
    FOR s IN SELECT value FROM jsonb_array_elements(response->'sections') LOOP
        sp := '[]';
        sc := '[]';
        pi := 0;

        FOR p IN SELECT value FROM jsonb_array_elements(s->'paragraphs') LOOP
            units := units || jsonb_build_array(
                jsonb_build_object(
                    'path', format('sections.%s.paragraphs.%s', si, pi),
                    'text', p->'text',
                    'cited_sources', semantic_scoped_sources(
                        payload,
                        p->'property_fact_paths',
                        p->'evidence_claim_ids'
                    )
                )
            );

            sp := sp || (p->'property_fact_paths');
            sc := sc || (p->'evidence_claim_ids');
            pi := pi + 1;
        END LOOP;

        units := units || jsonb_build_array(
            jsonb_build_object(
                'path', format('sections.%s.heading', si),
                'text', s->'heading',
                'cited_sources', semantic_scoped_sources(payload, sp, sc)
            )
        );

        ap := ap || sp;
        ac := ac || sc;
        si := si + 1;
    END LOOP;

    units := units || jsonb_build_array(
        jsonb_build_object(
            'path', 'title',
            'text', response->'title',
            'cited_sources', semantic_scoped_sources(payload, ap, ac)
        ),
        jsonb_build_object(
            'path', 'excerpt',
            'text', response->'excerpt',
            'cited_sources', semantic_scoped_sources(payload, ap, ac)
        )
    );

    RETURN units;
END
$$;
SQL);
    }

    public function down(): void
    {
        throw new RuntimeException(
            'Forward-only: semantic scoped-unit citation accumulation fix must not be reverted.'
        );
    }
};
