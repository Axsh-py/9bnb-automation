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

        /*
         * Preserve the exact V4.3 validator before adding V4.4.
         */
        $validatorBackup = DB::selectOne("
            SELECT to_regprocedure(
                format(
                    '%I.editorial_writing_policy_valid_v43(jsonb)',
                    current_schema()
                )
            ) AS oid
        ")->oid;

        if ($validatorBackup !== null) {
            throw new RuntimeException(
                'Unexpected V4.3 validator backup already exists.'
            );
        }

        /*
         * Preserve the exact current local-guide semantic scope wrapper
         * before introducing V4.4-only identity scoping.
         */
        $semanticBackup = DB::selectOne("
            SELECT to_regprocedure(
                format(
                    '%I.semantic_scoped_units_v3(jsonb,jsonb)',
                    current_schema()
                )
            ) AS oid
        ")->oid;

        if ($semanticBackup !== null) {
            throw new RuntimeException(
                'Unexpected semantic scoped-units V3 backup already exists.'
            );
        }

        $validator = DB::selectOne("
            SELECT pg_get_functiondef(
                to_regprocedure(
                    format(
                        '%I.editorial_writing_policy_valid(jsonb)',
                        current_schema()
                    )
                )
            ) AS definition
        ")->definition;

        if (
            ! is_string($validator)
            || substr_count(
                $validator,
                'content-generation-v4.3-editorial-composition'
            ) !== 1
            || str_contains(
                $validator,
                'content-generation-v4.4-editorial-composition'
            )
            || ! str_contains(
                $validator,
                'hospitality-editorial-v1.2'
            )
            || ! str_contains(
                $validator,
                'editorial-composition-v2'
            )
        ) {
            throw new RuntimeException(
                'Unexpected editorial validator; no V4.4 support applied.'
            );
        }

        $semantic = DB::selectOne("
            SELECT pg_get_functiondef(
                to_regprocedure(
                    format(
                        '%I.semantic_scoped_units(jsonb,jsonb)',
                        current_schema()
                    )
                )
            ) AS definition
        ")->definition;

        if (
            ! is_string($semantic)
            || ! str_contains(
                $semantic,
                'semantic_scoped_units_v2(payload,response)'
            )
            || ! str_contains(
                $semantic,
                'local_guide_scoped_sources(payload,ids)'
            )
            || str_contains(
                $semantic,
                'content-generation-v4.4-editorial-composition'
            )
        ) {
            throw new RuntimeException(
                'Unexpected semantic scope wrapper; no V4.4 scope applied.'
            );
        }

        /*
         * V4.4 immutable policy validator.
         *
         * Semantic verifier policy intentionally remains
         * closed-world-local-guide-v1. The new semantic_scope_version
         * changes only which exact property facts are made available
         * to title/excerpt verification.
         */
        DB::unprepared(<<<'SQL'
ALTER FUNCTION editorial_writing_policy_valid(jsonb)
    RENAME TO editorial_writing_policy_valid_v43;

CREATE FUNCTION editorial_writing_policy_valid(policy jsonb)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
AS $$
 SELECT CASE
  WHEN policy->>'version'=
       'content-generation-v4.4-editorial-composition'
  THEN
   coalesce(
    policy->'editorial_writing'=
      '{
        "version":"hospitality-editorial-v1.3",
        "prompt_sha256":"95571d3636bf7f1297959f3a6750a573e822c8d74278cfbc6342e8aae8ade08a"
      }'::jsonb

    AND (
        (policy->'editorial_composition') - 'max_rewrites'
    )=
      '{
        "version":"editorial-composition-v3",
        "writer_timeout_seconds":120,
        "plan_version":"fact-allocation-v2",
        "quality_version":"explicit-findings-v2",
        "semantic_scope_version":"identity-location-v2",
        "prompt_sha256":"fff388b858db2ec5099a72d9f960b97da92201576fb8b1f6aee0d6ab4f6d6d26"
      }'::jsonb

    AND policy->'editorial_composition'->'max_rewrites'
      IN ('0'::jsonb, '1'::jsonb)

    AND policy->'local_guide'->>'version'=
      'verified-local-evidence-v1'

    AND policy->'semantic_grounding'->>'version'=
      'closed-world-local-guide-v1',

    false
   )

  ELSE editorial_writing_policy_valid_v43(policy)
 END
$$;
SQL);

        /*
         * Permit V4.4 through the two existing local-guide persistence
         * guards without altering their other requirements.
         */
        $before =
            "'content-generation-v3-local-guide'," .
            "'content-generation-v4-editorial-experience'," .
            "'content-generation-v4.1-editorial-experience'," .
            "'content-generation-v4.2-editorial-composition'," .
            "'content-generation-v4.3-editorial-composition'";

        $after =
            $before .
            ",'content-generation-v4.4-editorial-composition'";

        foreach (
            [
                'guard_local_guide_input()',
                'guard_local_guide_upgrade()',
            ] as $signature
        ) {
            $definition = DB::selectOne("
                SELECT pg_get_functiondef(
                    to_regprocedure(
                        format(
                            '%I.{$signature}',
                            current_schema()
                        )
                    )
                ) AS definition
            ")->definition;

            if (! is_string($definition) || $definition === '') {
                throw new RuntimeException(
                    "Missing required guard {$signature}."
                );
            }

            if (
                substr_count($definition, $before) !== 1
                || str_contains(
                    $definition,
                    'content-generation-v4.4-editorial-composition'
                )
            ) {
                throw new RuntimeException(
                    "Unexpected {$signature}; no V4.4 support applied."
                );
            }

            DB::unprepared(
                str_replace(
                    $before,
                    $after,
                    $definition
                )
            );
        }

        /*
         * Freeze the existing semantic behavior as V3.
         *
         * For every historical policy, the new public wrapper immediately
         * returns that exact V3 output unchanged.
         *
         * Only V4.4 + identity-location-v2 receives narrow metadata
         * identity support.
         */
        DB::unprepared(<<<'SQL'
ALTER FUNCTION semantic_scoped_units(jsonb,jsonb)
    RENAME TO semantic_scoped_units_v3;

CREATE FUNCTION semantic_scoped_units(
    payload jsonb,
    response jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    units jsonb :=
        semantic_scoped_units_v3(payload, response);

    identity_sources jsonb;
    source jsonb;
    ui integer;
BEGIN
    /*
     * Historical V2/V3/V4/V4.1/V4.2/V4.3 requests retain the
     * exact previous semantic scoped-unit result.
     */
    IF coalesce(payload->'policy'->>'version', '') <>
       'content-generation-v4.4-editorial-composition'
    THEN
        RETURN units;
    END IF;

    IF (
        payload
            ->'policy'
            ->'editorial_composition'
            ->>'semantic_scope_version'
    ) IS DISTINCT FROM 'identity-location-v2'
    THEN
        RAISE EXCEPTION
            'V4.4 semantic scope contract mismatch';
    END IF;

    /*
     * These are direct frozen property identity facts only.
     * Missing paths simply contribute no source.
     *
     * No local proximity, destination inference, route,
     * accessibility or travel fact is created here.
     */
    identity_sources := semantic_scoped_sources(
        payload,
        '[
            "title",
            "property_type",
            "city",
            "region",
            "country"
        ]'::jsonb,
        '[]'::jsonb
    );

    /*
     * Add those exact identity sources only to metadata units.
     * Existing body/heading/local-guide scope remains unchanged.
     */
    IF jsonb_array_length(units) > 0 THEN
        FOR ui IN 0..jsonb_array_length(units) - 1 LOOP
            IF (units->ui->>'path') IN ('title', 'excerpt') THEN
                FOR source IN
                    SELECT value
                    FROM jsonb_array_elements(identity_sources)
                LOOP
                    IF NOT (
                        coalesce(
                            units->ui->'cited_sources',
                            '[]'::jsonb
                        )
                        @> jsonb_build_array(source)
                    ) THEN
                        units := jsonb_set(
                            units,
                            ARRAY[
                                ui::text,
                                'cited_sources'
                            ],
                            coalesce(
                                units->ui->'cited_sources',
                                '[]'::jsonb
                            )
                            || jsonb_build_array(source)
                        );
                    END IF;
                END LOOP;
            END IF;
        END LOOP;
    END IF;

    RETURN units;
END
$$;
SQL);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        throw new RuntimeException(
            'Forward-only: retain immutable editorial policy, semantic candidate and draft history.'
        );
    }
};