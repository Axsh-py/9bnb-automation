# 9BNB foundation audit — 2026-09-06

Product: **9BNB AI Content Intelligence Platform — Blog & Destination Automation**.
**AUTO PUBLISH = OFF. ADMIN APPROVAL = REQUIRED.** This also governs future refreshes.

**Deployment status:** code and isolated PostgreSQL tests pass, but both new migrations
remain PENDING in the development database. A pre-existing idle transaction (PID 29306,
started 2026-09-06 09:28:03 UTC) holds a conflicting property_snapshots lock. The first
application attempt was cancelled by this task; the second verified the new five-second
lock timeout (SQLSTATE 55P03). Both rolled back. The other session was not terminated.
Its owner must commit/roll back before `php artisan migrate --force` can succeed.
Do not enable the new storage/lifecycle foundation against the old schema.

## Repository audit

Before edits, the repository consisted largely of untracked application files and
staged scaffolding. `laravel-microservice/.gitkeep` was already staged then deleted
in the working tree. No user file was removed, staged, committed, or reset. Ordinary
`git diff --stat` does not describe this task because application files are untracked.

Verified Docker PHP 8.4.25 and Composer 2.10.2. Lockfile versions: Laravel 13.30.1,
Horizon 5.48.3, PHPUnit 12.5.34. PostgreSQL/PostGIS, Redis, API and Horizon services
already existed and were running. PostGIS reports 3.5.2. All five original migrations
were already applied. Existing destinations and property snapshot counts were zero.

Reviewed Compose/Dockerfile, Composer manifests, Laravel bootstrap/providers/routes,
database/queue/Horizon configuration, models, migrations, tests and all Domain files.
All eleven requested domain folders exist; only PropertyIntelligence contained
implementation. Original automated coverage consisted of two skeleton tests.
No scheduled tasks or research integrations were registered. Non-vendor route list
contained only the welcome route. Health and Horizon routes are framework-provided.

Already correct: destination hierarchy, data-driven geography, UUID public IDs,
source identity scopes, semantic SHA-256 hashing at database decimal precision,
raw payload preservation, PostGIS generated nullable locations/GiST indexes, and
the partial unique current-snapshot index. Naming matches the action/domain rule.
No prohibited geography assumptions were found in the searched project files.

Gaps corrected: missing transactional snapshot writer; A -> B -> A history blocked
by lifetime hash uniqueness; order-sensitive amenity display spelling; code validation
accepting numeric ISO-like strings; blank explicit source system silently defaulting;
database coordinate/nonnegative-value validation; missing destination lifecycle schema
and deterministic three-day/conditional seven-day policy.

## Implemented property contract and assumptions

`StorePropertySnapshot::handle($payload, $destinationId)` normalizes, hashes,
serializes on the source-system/property-ID tuple using a PostgreSQL transaction
advisory lock, re-reads current state, and returns the current row on no material
change. It rotates the current flag and creates a new row in one transaction on
change. The database partial index remains the final protection. Transaction failure
rolls back the rotation. Concurrent identical deliveries create one current snapshot.
All writers must use this action; standalone detection is advisory, not a write lock.
The normal PostgreSQL READ COMMITTED isolation level is assumed.

Destination IDs are resolved upstream, not guessed from geographic text. Omitting
the second argument preserves an existing destination. Explicit null clears it through
a new historical snapshot. A changed destination creates a new observation even if
property content hash is unchanged; the hash's existing content semantics are retained.
Source systems and IDs remain case-sensitive, trimmed strings; omitted source system
retains the existing `9bnb_main_website` default. Arrays describe complete snapshots,
not partial patches. Currency and location remain data-driven; tests use Mexico.

Known source timestamps reject older or equal-timestamp conflicting material versions.
This is not an integration delivery ledger: unchanged observations do not update a
high-water timestamp, and payloads without reliable versions cannot establish source
ordering. An old, nonconsecutive unversioned payload is indistinguishable from a real
return to historical content. The future website adapter must establish event identity,
ordering and replay handling before external ingestion is enabled. No ingress was added.

Historical snapshots retain their content; only previous current flags and Eloquent
updated timestamps change. The new nonunique hash index permits genuine recurrence.
No original migration, hashing algorithm, generated location expression, or spatial
index was changed. New CHECK constraints use NOT VALID to preserve legacy rows while
enforcing future writes. Legacy constraint validation is a separate deployment step.
The recurrence migration refuses rollback rather than deleting history to restore
the old uniqueness constraint. Use forward migrations for subsequent corrections.
The recurrence migration has a five-second local lock timeout so an existing open
transaction cannot cause an indefinite migration wait and block queued table readers.

## Destination lifecycle readiness (not operational research)

One `destination_research_states` row per destination, with a unique foreign key,
stores initial/last successful research, next due time, last meaningful change,
status, run token/lease, latest window, fallback status, failure count/code/time,
and independent retry time. Research state does not live on property snapshots.
Destination deletion is restricted when state exists to preserve lifecycle linkage.

`DetermineDestinationResearchWindow` is a pure policy:

- Initial success defines the intelligence age, independent of later no-change checks.
- Next normal check is successful completion + three days, using supplied immutable time.
- A successfully researched destination is due at or after its next due time.
- The primary window ends at cycle start and begins three days earlier.
- Successful primary result + zero usable NEW verified evidence + age >= seven days
  permits a seven-day window ending at the same cycle start.
- Age < seven days, positive new evidence, failed primary, and unknown results do not
  permit fallback. Running, failed, deferred and pending states are not normal cadence.

The policy neither changes state nor calls providers. Initial research, atomic claims,
lease fencing/recovery, result recording, per-run audit history, backoff, rate limits,
provider adapters, and scheduling remain deferred. Lease columns alone do not implement
concurrency control for research. No row is seeded with pretend success, no job marks
research complete, and no scheduler makes expensive duplicate calls.

Evidence persistence, canonical source identity/deduplication, freshness verification,
geographic fan-out and opportunity decisions are deferred. The policy accepts a count
of already-verified and already-deduplicated evidence; it does not verify that count.
There is deliberately no claim that previously seen evidence is operationally filtered
today. The future engine must persist evidence identity before calculating that count.
No provider data, event, business, distance or article is fabricated.

Future successful no-change completion must update last/next research times without
editing content. Failed/deferred results must preserve successful timestamps and use
retry fields. These transition contracts need tests with the real execution layer.

## Tests and verification

Run from the repository root with the existing Docker services:

```text
docker compose exec -T ai-content-api php artisan test
docker compose exec -T ai-content-api php artisan test --filter=PropertySnapshotPersistenceTest
docker compose exec -T ai-content-api php artisan migrate --pretend
docker compose exec -T ai-content-api php tests/Support/verify_foundation.php
docker compose exec -T ai-content-api php artisan horizon:status
```

Unit tests cover normalization, Mexico data, numeric/code/coordinate validation,
semantic hashes and deterministic lifecycle boundaries. PostgreSQL tests exercise
history, recurrence, idempotency, rollback, source separation, current-row uniqueness,
two independent PHP workers, nullable/generated geography, destination state uniqueness,
and stale timestamp handling.

Integration tests require PostgreSQL and installed PostGIS. They use fresh random
`foundation_test_<hex>` schemas and a dedicated connection, execute domain migration
`up()` methods only inside that schema, and drop only their own schema afterward.
No RefreshDatabase, migrate:fresh or public-data cleanup occurs. `FOUNDATION_TEST_DATABASE`
can select a separate test database with the same configured connection credentials.
Default Docker development database is `9bnb_ai_content`. Abrupt process termination
can leave a test schema to inspect and remove manually. There are no silent skips.

`tests/Support/verify_foundation.php` checks syntax of this task's PHP files and reads
resolved Laravel/Horizon configuration, without printing credentials or changing config.

### Final observed results

- Full `php artisan test`: **30 passed, 81 assertions, 0 failed, 0 skipped**, 45.69s.
- Targeted persistence run: **9 passed, 32 assertions**; the final full suite additionally
  verifies both independent workers actually wait on the same advisory lock (33 persistence assertions).
- Syntax checks: **13 PHP files passed** after the final change.
- Pint: **13 files passed**; the final two modified files also passed a separate check.
- Final `migrate --pretend`: succeeded for both pending forward migrations.
- Both new migrations executed successfully in isolated PostgreSQL/PostGIS test schemas.
- Development application: **blocked by existing transaction**, no new migrations applied.
- PostgreSQL inspection after rollback: 0 destinations, 0 snapshots, no lifecycle table,
  no new migration records; the original unique/current/spatial indexes remain intact.
- Horizon running; all five supervisors running. Redis retry_after **360**;
  intelligence/publishing timeout **120**, research/generation **300**, enrichment **180**.
- Scheduler: no scheduled tasks. Non-vendor route list: one welcome route.
- No prohibited geography references found in the searched README/docs/application/config/tests/migrations.

### Task file inventory

Created:

```text
docs/01-FOUNDATION-AUDIT.md
laravel-microservice/app/Domain/PropertyIntelligence/StorePropertySnapshot.php
laravel-microservice/app/Domain/DestinationIntelligence/DetermineDestinationResearchWindow.php
laravel-microservice/app/Models/DestinationResearchState.php
laravel-microservice/database/migrations/2026_09_06_000001_allow_property_snapshot_recurrence.php
laravel-microservice/database/migrations/2026_09_06_000002_create_destination_research_states_table.php
laravel-microservice/tests/Unit/PropertyNormalizationTest.php
laravel-microservice/tests/Unit/DestinationResearchWindowTest.php
laravel-microservice/tests/Feature/PropertySnapshotPersistenceTest.php
laravel-microservice/tests/Support/store_snapshot_worker.php
laravel-microservice/tests/Support/verify_foundation.php
```

Modified existing files:

```text
README.md
docs/00-PROJECT-BLUEPRINT.md
laravel-microservice/app/Domain/PropertyIntelligence/NormalizeIncomingProperty.php
laravel-microservice/app/Domain/PropertyIntelligence/DetectPropertySnapshotChange.php
laravel-microservice/app/Models/Destination.php
```

## Deferred product capabilities and next step

Still missing: website payload adapter and authenticated ingestion, destination resolver,
real web/Places research, persisted verified evidence, content opportunities, generation,
media, internal links, quality control, admin review workspace, secure versioned publisher,
and analytics/refresh recommendations. Local Compose is a development setup with exposed
development service ports; production deployment hardening is not implemented here.
Existing Horizon settings and Docker architecture are unchanged.

Current end-to-end scope is an internally callable property normalization/storage path
plus destination research state/policy readiness. It is not a research or publishing app.

Next single step: implement the destination research cycle execution contract with
atomic claims, fenced completion, failure/deferred transitions and persisted run history,
before connecting a real provider. Do not mark any cycle successful without a real result.
