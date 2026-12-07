<?php

use Illuminate\Contracts\Console\Kernel;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;

require __DIR__.'/../../vendor/autoload.php';

$app = require __DIR__.'/../../bootstrap/app.php';

$app->make(Kernel::class)->bootstrap();

$schema = $argv[1] ?? '';

if (config('database.default') === 'mysql') {
    if (! preg_match('/^mysql_test_[a-f0-9]{24}$/D', $schema) || ! getenv('MYSQL_TEST_ADMIN_USERNAME')) {
        throw new InvalidArgumentException('Dedicated isolated MySQL test database required.');
    }
    $connection = config('database.connections.mysql');
    $connection['url'] = null;
    $connection['database'] = $schema;
    $connection['username'] = getenv('MYSQL_TEST_ADMIN_USERNAME');
    $connection['password'] = getenv('MYSQL_TEST_ADMIN_PASSWORD');
    $connection['enforce_content_contracts'] = true;
} else {
    if (! preg_match('/^research_test_[a-f0-9]{16}$/D', $schema)) {
        throw new InvalidArgumentException(
            'Dedicated research test schema required.',
        );
    }

    $connection = config('database.connections.pgsql');

    $connection['database'] =
        getenv('FOUNDATION_TEST_DATABASE') ?: '9bnb_ai_content';

    $connection['url'] = null;
    $connection['search_path'] = $schema.',public';
}

config([
    'database.connections.handoff_worker' => $connection,
    'database.default' => 'handoff_worker',
]);

/*
 * Test-only concurrent acknowledgement probe.
 *
 * A discovery may no longer be acknowledged directly.
 * The Evidence -> Assessment contract requires:
 *
 * completed exact verification
 * + exact assessment_verification_id
 * + awaiting_assessment state
 *
 * before acknowledgement becomes legal.
 *
 * Therefore concurrent legacy/direct consumers must fail closed rather
 * than bypass evidence verification.
 */
try {
    $updated = DB::transaction(function () use ($argv) {
        $discovery = DB::table('destination_research_discoveries')
            ->find((int) $argv[2]);

        if ($discovery === null) {
            throw new RuntimeException(
                'Research discovery does not exist.',
            );
        }

        DB::table('destination_research_states')
            ->where(
                'destination_id',
                $discovery->destination_id,
            )
            ->lockForUpdate()
            ->first();

        return DB::table('destination_research_discoveries')
            ->where('id', $discovery->id)
            ->where('verification_pending', true)
            ->update([
                'verification_pending' => false,
            ]);
    });

    echo (string) $updated;
} catch (QueryException $error) {
    /*
     * This is the expected production-safe result for a consumer attempting
     * to acknowledge before the exact verification handoff exists.
     */
    if (
        str_contains(
            $error->getMessage(),
            'Research discovery must be handed off before acknowledgement',
        )
    ) {
        echo 'blocked';

        exit(0);
    }

    throw $error;
}
