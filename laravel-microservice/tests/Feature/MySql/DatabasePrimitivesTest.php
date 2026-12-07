<?php

namespace Tests\Feature\MySql;

use App\Infrastructure\Database\SqlMigrationScript;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Tests\Support\UsesMySqlTestDatabase;
use Tests\TestCase;

class DatabasePrimitivesTest extends TestCase
{
    use UsesMySqlTestDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->createMySqlTestDatabase();
        app(SqlMigrationScript::class)->run(database_path('schema/mysql-primitives.sql'));
        app(SqlMigrationScript::class)->run(database_path('schema/mysql-expression-functions.sql'));
    }

    protected function tearDown(): void
    {
        try {
            $this->dropMySqlTestDatabase();
        } finally {
            parent::tearDown();
        }
    }

    public function test_canonical_json_preserves_historical_key_order_unicode_nulls_and_fingerprints(): void
    {
        $input = '{"title":"Querétaro","aa":[true,null,{"y":"a\\nb","x":2}],"b":false,"á":"México"}';
        $expected = '{"b": false, "aa": [true, null, {"x": 2, "y": "a\\nb"}], "á": "México", "title": "Querétaro"}';

        $result = DB::selectOne('SELECT app_json_text(CAST(? AS JSON)) AS canonical, SHA2(app_json_text(CAST(? AS JSON)),256) AS fingerprint', [$input, $input]);

        $this->assertSame($expected, $result->canonical);
        $this->assertSame(hash('sha256', $expected), $result->fingerprint);
        $this->assertNull(DB::selectOne('SELECT app_json_text(NULL) AS value')->value);
        $this->assertSame('{}', DB::selectOne('SELECT app_json_text(JSON_OBJECT()) AS value')->value);
    }

    public function test_json_merging_retains_explicit_null_and_array_duplicates(): void
    {
        $merged = DB::selectOne('SELECT app_json_concat(CAST(? AS JSON),CAST(? AS JSON)) AS object_value, app_json_concat(JSON_ARRAY(1,2),JSON_ARRAY(2,3)) AS array_value', ['{"a":1,"b":2}', '{"a":null}']);

        $this->assertSame(['a' => null, 'b' => 2], json_decode($merged->object_value, true));
        $this->assertSame([1, 2, 2, 3], json_decode($merged->array_value, true));
    }

    public function test_json_paths_distinguish_missing_values_null_values_and_quoted_keys(): void
    {
        $document = json_encode(['a.b"c' => [null, 'last'], 'literal' => 'null'], JSON_THROW_ON_ERROR);

        $result = DB::selectOne('SELECT app_json_scalar_text(app_json_path(CAST(? AS JSON),JSON_ARRAY(?,?))) AS item, app_json_scalar_text(app_json_get(CAST(? AS JSON),?)) AS literal_value, app_json_has_keys(CAST(? AS JSON),JSON_ARRAY(?),TRUE) AS present', [$document, 'a.b"c', '-1', $document, 'literal', $document, 'a.b"c']);

        $this->assertSame('last', $result->item);
        $this->assertSame('null', $result->literal_value);
        $this->assertSame(1, (int) $result->present);
        $this->assertNull(DB::selectOne('SELECT app_json_scalar_text(CAST(? AS JSON)) AS value', ['null'])->value);
    }

    public function test_full_structure_preserves_current_snapshot_uniqueness_and_geographic_distance(): void
    {
        app(SqlMigrationScript::class)->run(database_path('schema/mysql-tables.sql'));
        $destination = DB::table('destinations')->insertGetId(['public_id' => (string) Str::uuid(), 'canonical_key' => 'mx/cdmx', 'name' => 'Mexico City', 'slug' => 'mexico-city', 'location_type' => 'city', 'country' => 'Mexico', 'country_code' => 'MX', 'latitude' => 19.4326, 'longitude' => -99.1332]);
        $snapshot = ['destination_id' => $destination, 'source_system' => '9bnb', 'source_property_id' => 'one', 'title' => 'A test property', 'raw_source_payload' => '{}', 'snapshot_hash' => str_repeat('a', 64), 'snapshot_captured_at' => '2026-12-05 00:00:00'];
        foreach ([false, false, true] as $current) {
            DB::table('property_snapshots')->insert($snapshot + ['public_id' => (string) Str::uuid(), 'is_current' => $current]);
        }

        $distance = DB::selectOne('SELECT ROUND(ST_Distance(ST_SRID(POINT(longitude,latitude),4326),ST_SRID(POINT(-99.0379,19.4326),4326))) AS meters FROM destinations WHERE id=?', [$destination]);

        $this->assertSame(10008, (int) $distance->meters);
        $this->assertSame(3, DB::table('property_snapshots')->count());
        $this->expectException(QueryException::class);
        DB::table('property_snapshots')->insert($snapshot + ['public_id' => (string) Str::uuid(), 'is_current' => true]);
    }

    public function test_native_editorial_helpers_keep_date_detection_and_source_text_restrictions(): void
    {
        $result = DB::selectOne('SELECT local_guide_has_calendar_date(?) AS dated, local_guide_has_calendar_date(?) AS undated, seo_public_text(?) AS clean_text, seo_public_text(?) AS rejected_text, seo_json_keys(CAST(? AS JSON),JSON_ARRAY(?)) AS exact_keys', ['Concierto el 18 de diciembre', 'A park with walking paths', 'A  quiet local museum', 'Open https://fake.example/test', '{"name":"Museum"}', 'name']);

        $this->assertSame(1, (int) $result->dated);
        $this->assertSame(0, (int) $result->undated);
        $this->assertSame('A quiet local museum', $result->clean_text);
        $this->assertNull($result->rejected_text);
        $this->assertSame(1, (int) $result->exact_keys);
    }

    public function test_timestamp_normalization_preserves_mexican_offsets_and_fractional_seconds(): void
    {
        foreach ([
            '2026-12-05T23:59:00.123456-06:00' => '2026-12-06 05:59:00.123456',
            '2026-12-05T23:59:00.123456-08:00' => '2026-12-06 07:59:00.123456',
            '2026-12-05T00:15:00.123456+05:30' => '2026-12-04 18:45:00.123456',
            '2026-12-05T23:59:00.123456Z' => '2026-12-05 23:59:00.123456',
        ] as $input => $expected) {
            $this->assertSame($expected, DB::selectOne('SELECT app_timestamp(?) AS normalized', [$input])->normalized);
        }
    }
}
