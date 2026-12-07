<?php

namespace Tests\Feature;

use App\Domain\ContentGeneration\EditorialCompositionPolicy;
use App\Domain\ContentGeneration\SharedEditorialWritingPolicy;
use Illuminate\Support\Facades\DB;
use Tests\Support\UsesResearchTestSchema;
use Tests\TestCase;

class EditorialCompositionV44SemanticScopeTest extends TestCase
{
    use UsesResearchTestSchema;

    public function test_v44_adds_exact_identity_sources_without_changing_v43_scope(): void
    {
        $base = config('content_generation.policy');

        $policy43 = SharedEditorialWritingPolicy::apply(
            $base,
            EditorialCompositionPolicy::COMPACT_VERSION
        );

        $policy44 = SharedEditorialWritingPolicy::apply(
            $base,
            EditorialCompositionPolicy::GROUNDED_VERSION
        );

        /*
         * Prove both immutable contracts against the fresh-schema DB
         * validator installed by the migration chain.
         */
        $valid43 = DB::selectOne(
            'SELECT (CASE WHEN `editorial_writing_policy_valid`(CAST(? AS JSON)) THEN 1 ELSE 0 END) AS `valid`',
            [
                json_encode(
                    $policy43,
                    JSON_THROW_ON_ERROR
                    | JSON_UNESCAPED_SLASHES
                    | JSON_UNESCAPED_UNICODE
                ),
            ]
        );

        $valid44 = DB::selectOne(
            'SELECT (CASE WHEN `editorial_writing_policy_valid`(CAST(? AS JSON)) THEN 1 ELSE 0 END) AS `valid`',
            [
                json_encode(
                    $policy44,
                    JSON_THROW_ON_ERROR
                    | JSON_UNESCAPED_SLASHES
                    | JSON_UNESCAPED_UNICODE
                ),
            ]
        );

        $this->assertSame(1, (int) $valid43->valid);
        $this->assertSame(1, (int) $valid44->valid);

        $forged44 = $policy44;
        $forged44['editorial_composition']['semantic_scope_version'] =
            'forged-scope';

        $forged = DB::selectOne(
            'SELECT (CASE WHEN `editorial_writing_policy_valid`(CAST(? AS JSON)) THEN 1 ELSE 0 END) AS `valid`',
            [
                json_encode(
                    $forged44,
                    JSON_THROW_ON_ERROR
                    | JSON_UNESCAPED_SLASHES
                    | JSON_UNESCAPED_UNICODE
                ),
            ]
        );

        $this->assertSame(0, (int) $forged->valid);

        /*
         * Candidate #40-shaped frozen catalogue.
         *
         * property_type / city / country intentionally do NOT appear in
         * any body paragraph's property_fact_paths.
         */
        $property = [
            'facts' => [
                [
                    'path' => 'title',
                    'value' => 'Dpto Mezquite',
                ],
                [
                    'path' => 'property_type',
                    'value' => 'Apartment',
                ],
                [
                    'path' => 'city',
                    'value' => 'El Marqués',
                ],
                [
                    'path' => 'country',
                    'value' => 'Mexico',
                ],
                [
                    'path' => 'description',
                    'value' => 'A furnished apartment with a practical interior.',
                ],
            ],
        ];

        $localGuide = [
            'status' => 'completed',
            'version' => 'verified-local-evidence-v1',
            'items' => [
                [
                    'local_evidence_id' => 77,
                    'destination_id' => 18,
                    'evidence_hash' => str_repeat('a', 64),
                    'name' => 'Presa del Diablo',
                    'category' => 'attraction',
                    'description' => 'A body of water associated with El Marqués.',
                    'distance_basis' => 'wider_city_area',
                    'distance_meters' => null,
                ],
            ],
        ];

        $response = [
            'title' => 'Dpto Mezquite, an Apartment in El Marqués, Mexico',

            'excerpt' => 'Dpto Mezquite is an Apartment in El Marqués, Mexico.',

            'sections' => [
                [
                    'heading' => 'Inside Dpto Mezquite',
                    'paragraphs' => [
                        [
                            'text' => 'Dpto Mezquite has a practical furnished interior.',
                            'property_fact_paths' => [
                                'title',
                                'description',
                            ],
                            'evidence_claim_ids' => [],
                            'local_evidence_ids' => [77],
                        ],
                    ],
                ],
            ],
        ];

        $payload43 = [
            'policy' => $policy43,
            'property' => $property,
            'claims' => [],
            'normalized_property_facts' => [],
            'local_guide' => $localGuide,
        ];

        $payload44 = [
            'policy' => $policy44,
            'property' => $property,
            'claims' => [],
            'normalized_property_facts' => [],
            'local_guide' => $localGuide,
        ];

        /*
         * V4.3 public wrapper must remain byte-semantically equivalent
         * to the frozen V3 wrapper.
         */
        $v43 = $this->units(
            'semantic_scoped_units',
            $payload43,
            $response
        );

        $v43Frozen = $this->units(
            'semantic_scoped_units_v3',
            $payload43,
            $response
        );

        $this->assertSame($v43Frozen, $v43);

        $v44 = $this->units(
            'semantic_scoped_units',
            $payload44,
            $response
        );

        /*
         * Body and heading scopes are intentionally unchanged.
         */
        $this->assertSame(
            $this->unit($v43, 'sections.0.paragraphs.0'),
            $this->unit($v44, 'sections.0.paragraphs.0')
        );

        $this->assertSame(
            $this->unit($v43, 'sections.0.heading'),
            $this->unit($v44, 'sections.0.heading')
        );

        $title43 = $this->unit($v43, 'title');
        $title44 = $this->unit($v44, 'title');

        $excerpt43 = $this->unit($v43, 'excerpt');
        $excerpt44 = $this->unit($v44, 'excerpt');

        /*
         * Historical bug reproduction:
         * V4.3 metadata scope is body-derived, therefore these identity
         * facts are absent because body did not cite them.
         */
        foreach (['property_type', 'city', 'country'] as $reference) {
            $this->assertNotContains(
                $reference,
                $this->references($title43, 'property_fact')
            );

            $this->assertNotContains(
                $reference,
                $this->references($excerpt43, 'property_fact')
            );
        }

        /*
         * V4.4 receives the direct frozen identity facts.
         */
        foreach (
            [
                'title',
                'property_type',
                'city',
                'country',
            ] as $reference
        ) {
            $this->assertContains(
                $reference,
                $this->references($title44, 'property_fact')
            );

            $this->assertContains(
                $reference,
                $this->references($excerpt44, 'property_fact')
            );
        }

        /*
         * Missing region is harmless: no source may be invented.
         */
        $this->assertNotContains(
            'region',
            $this->references($title44, 'property_fact')
        );

        $this->assertNotContains(
            'region',
            $this->references($excerpt44, 'property_fact')
        );

        /*
         * Existing body-derived property source remains available too.
         */
        $this->assertContains(
            'description',
            $this->references($title44, 'property_fact')
        );

        /*
         * title was already body-cited, so V4.4 augmentation must not
         * duplicate it.
         */
        $titlePropertyReferences =
            $this->references($title44, 'property_fact');

        $excerptPropertyReferences =
            $this->references($excerpt44, 'property_fact');

        $this->assertSame(
            count($titlePropertyReferences),
            count(array_unique($titlePropertyReferences))
        );

        $this->assertSame(
            count($excerptPropertyReferences),
            count(array_unique($excerptPropertyReferences))
        );

        /*
         * Local evidence scope remains exactly unchanged.
         */
        $this->assertSame(
            $this->references($title43, 'local_evidence'),
            $this->references($title44, 'local_evidence')
        );

        $this->assertSame(
            [77],
            $this->references($title44, 'local_evidence')
        );

        /*
         * Metadata text itself is untouched by the scoping function.
         */
        $this->assertSame(
            $response['title'],
            $title44['text']
        );

        $this->assertSame(
            $response['excerpt'],
            $excerpt44['text']
        );
    }

    private function units(
        string $function,
        array $payload,
        array $response
    ): array {
        if (! in_array(
            $function,
            [
                'semantic_scoped_units',
                'semantic_scoped_units_v3',
            ],
            true
        )) {
            $this->fail('Unexpected semantic function.');
        }

        $row = DB::selectOne(
            sprintf(
                'SELECT %s(CAST(? AS JSON), CAST(? AS JSON)) AS units',
                $function
            ),
            [
                json_encode(
                    $payload,
                    JSON_THROW_ON_ERROR
                    | JSON_UNESCAPED_SLASHES
                    | JSON_UNESCAPED_UNICODE
                ),
                json_encode(
                    $response,
                    JSON_THROW_ON_ERROR
                    | JSON_UNESCAPED_SLASHES
                    | JSON_UNESCAPED_UNICODE
                ),
            ]
        );

        return json_decode(
            $row->units,
            true,
            64,
            JSON_THROW_ON_ERROR
        );
    }

    private function unit(array $units, string $path): array
    {
        foreach ($units as $unit) {
            if (($unit['path'] ?? null) === $path) {
                return $unit;
            }
        }

        $this->fail("Missing semantic unit {$path}.");
    }

    private function references(array $unit, string $kind): array
    {
        $references = [];

        foreach (($unit['cited_sources'] ?? []) as $source) {
            if (($source['kind'] ?? null) === $kind) {
                $references[] = $source['reference'];
            }
        }

        return $references;
    }
}
