# Destination research execution: correction pass

This report covers only the baseline, meaningful-change, and local scheduler corrections.
AUTO PUBLISH remains OFF. ADMIN APPROVAL remains REQUIRED. Real web research remains
NOT IMPLEMENTED. The preceding execution-pass results in document 02 are historical.

## Baseline and provider request

Every new run explicitly persists `research_scope`. Until `initial_researched_at` is
set by successful research, scope is `baseline`: `window_started_at` is null and
`window_ended_at` is an as-of anchor for current/evergreen destination context, not
an instruction to search only recently published material. No fabricated baseline
lookback is introduced. After first success, scope is `recent_changes` and primary
research requests the existing three-day window ending at claim time.

`DestinationResearchRequest` carries:

| Field | Meaning |
| --- | --- |
| `destination`, `runToken` | Persisted destination and fenced run identity |
| `cycleMode` | `initial`, `recurring`, `retry`, or `recovery` |
| `researchScope` | `baseline` or `recent_changes`, independent of operational mode |
| `windowType` | Request phase: `primary` or `fallback` |
| `windowStartedAt` | Null for baseline; required for recent changes |
| `windowEndedAt` | Baseline as-of anchor or recent-change window end |

Retry/recovery remains separately recorded in run history. It retains baseline scope
until first success; afterward it uses recent_changes. As before, each replacement
claim receives a fresh token and anchor/window. The request rejects baseline cutoffs,
baseline fallback requests, invalid strategies, and absent/reversed recent windows.

## Evidence and meaningful change

`DestinationResearchResult` now requires an explicit `meaningfulChangeDetected` boolean.
The executor contract still describes VERIFIED, NEW usable evidence. Validation of
the underlying evidence and judging meaningfulness remain future adapter/downstream work.

| Usable evidence | Meaningful | Result |
| --- | --- | --- |
| 0 | false | `succeeded_no_change` |
| positive | false | `succeeded_no_change` |
| positive | true | `succeeded_changed` |
| 0 | true | Rejected by result contract and PostgreSQL constraint |

Only explicit true updates `last_meaningful_change_at`. Both success outcomes record
research completion and schedule next research at completion +3 days. The final run
audit stores both count and boolean. The unavailable executor still defers without
returning evidence or inventing meaningfulness.

## Fallback and failure timestamps

Fallback eligibility is unchanged: successful primary research, exactly zero usable
new evidence, and initial successful destination intelligence at least seven days old
at cycle start. Fallback covers the existing seven-day window ending at that same
cycle start. Positive evidence with meaningful=false does not trigger fallback.

`fallback_status=executed` means the fallback attempt was started, as also recorded by
`fallback_started_at`. It does not promise successful completion; final run status
records the outcome. Failed/deferred fallback keeps that attempt auditable.

During deferral, `failed_at` retains the most recent actual failure timestamp since
the last success. Deferral does not increment failure_count. `failure_code` describes
the current unsuccessful outcome; immutable run history retains each failure/deferral.
Successful completion still clears operational failure fields as before.

## Scheduler and business cadence

`compose.override.yaml` adds `ai-content-scheduler` using the existing Laravel build,
bind mount, working directory, healthy PostgreSQL/Redis dependencies, and
`restart: unless-stopped`. Its command is `php artisan schedule:work`; it exposes no
HTTP port and does not run Horizon or consume queue jobs. The shared app configuration
preserves the Redis cache used by `onOneServer()` and `withoutOverlapping()`.

The scheduler polls due work every five minutes. A successful destination remains
scheduled at completion +3 days; polling never makes every destination due every five
minutes. Dedicated API, Horizon, database and Redis services retain their responsibilities.

## Forward migration

`2026_09_06_000004_distinguish_research_baseline_and_meaningful_change.php`:

- Adds non-null `research_scope`; existing rows inherit `recent_changes` because their
  recorded windows really were bounded. The temporary default is then removed so new
  inserts must explicitly choose scope. Historical initial rows are never relabeled.
- Allows nullable baseline starts and checks the two scope/window shapes.
- Permits positive evidence with meaningful=false while rejecting zero evidence with true.
- Extends immutable run identity to scope and preserves terminal-history, execution,
  fallback, token and one-running-run safeguards.
- Uses a five-second lock timeout and refuses destructive rollback.

Migrations 000001, 000002, and 000003 were not edited; their SHA256 hashes match the
pre-correction values. The migration performs no history UPDATE/DELETE or data reset.
A regression test applies it over a completed legacy initial run in an isolated
transaction and checks that every original field and terminal immutability survive.

## Files in this correction pass

Created:

```text
docs/03-DESTINATION-RESEARCH-CORRECTIONS.md
laravel-microservice/database/migrations/2026_09_06_000004_distinguish_research_baseline_and_meaningful_change.php
laravel-microservice/tests/Feature/DestinationResearchCorrectionTest.php
```

Modified:

```text
compose.override.yaml
docs/02-DESTINATION-RESEARCH-EXECUTION.md
laravel-microservice/app/Domain/DestinationIntelligence/ClaimDestinationResearchCycle.php
laravel-microservice/app/Domain/DestinationIntelligence/CompleteDestinationResearchCycle.php
laravel-microservice/app/Domain/LocalContentResearch/DestinationResearchRequest.php
laravel-microservice/app/Domain/LocalContentResearch/DestinationResearchResult.php
laravel-microservice/app/Jobs/ExecuteClaimedDestinationResearch.php
laravel-microservice/tests/Feature/DestinationResearchExecutionTest.php
laravel-microservice/tests/Support/verify_research_execution.php
```

Original foundation tests and the pure research-window policy are unchanged. Existing
execution tests now supply explicit meaningfulness, assert baseline claims, and check
fallback request scope/mode. The correction suite covers initial-to-recurring behavior,
baseline/recent retry and recovery, all evidence/meaningfulness combinations, fallback
eligibility, audit constraints/immutability, failure-to-deferral timestamps, and legacy
migration preservation. Tests use isolated PostgreSQL schemas; runtime fixtures are
explicitly rolled back.

## Verification results and exact commands

Observed results:

- Targeted execution/correction suite: **33 passed, 237 assertions, 0 failures, 0 skips**
  in 190.10 seconds (21 existing execution cases plus 12 correction cases).
- Original foundation suite: **30 passed, 81 assertions, 0 failures, 0 skips** in
  99.18 seconds. All original foundation test files remain unchanged.
- Full suite rerun: **63 passed, 318 assertions, 0 failures, 0 skips** in 172.02 seconds.
- PHP syntax passed for 28 files, covering all nine changed PHP files. Pint passed
  all nine changed PHP files. The syntax-only option was subsequently added to the
  verification helper and passed syntax verification and a separate Pint --test check.
- Migration preview was inspected before application. Migration 000004 applied in
  465.02 ms as batch 5; all nine application migrations are Ran, none pending.
- PostgreSQL confirmed nullable window_started_at, required window_ended_at and scope,
  no scope default, all seven run constraints validated, all eleven state/run indexes,
  and an enabled history trigger whose definition protects scope.
- Runtime rollback simulation passed baseline claim/success -> +3-day recurring
  window, expired lease -> recovery, and rejection of stale completion. After rollback,
  development destinations, snapshots, research states, and runs each remained zero.
  A final check after the full suite again confirmed all four counts zero and no
  remaining research_test_* or research_legacy_* schemas.
- Compose services include api, database, redis, horizon and scheduler. `compose ps`
  showed scheduler Up; `compose top ai-content-scheduler` showed PID 95866 executing
  **php artisan schedule:work**, with no port mapping. Database and Redis were healthy.
- `schedule:list` inside scheduler showed `*/5 * * * * php artisan destinations:dispatch-research`.
  The scheduler's application configuration reported cache=redis and queue=redis.
- Horizon gracefully reloaded from its own container and reported running. All five
  supervisors reported running: intelligence, research, generation, enrichment and
  publishing. Research includes `redis:local-content-research (1)`.
- Scheduler logs confirmed an automatic dispatch at **2026-09-06 12:30:21**, reporting
  `Running ['artisan' destinations:dispatch-research] 26s DONE`. This was driven by the
  scheduler process; no manual dispatch was needed in this correction pass. Final
  runtime inspection showed scheduler Up 5 minutes, PID 95866 still schedule:work,
  and Horizon Up 4 minutes. Both use image SHA256 046af847932b709501be8974e1709cec4ad8243af2dee9e93055ec4238c0bb61.
- Production-domain scan found no references to the fixture cities.

Environment issues encountered:

1. `docker compose build ai-content-scheduler` failed with `invalid file request Dockerfile`.
   The existing Dockerfile has a Windows ReparsePoint attribute in this OneDrive workspace.
   The scheduler was started using the already-running Horizon Laravel image, tagged
   under the scheduler image name. Both services use the same Dockerfile and mounted
   application. A fresh Docker build remains unverified; no Dockerfile or dependency
   changes were made to work around this host/build issue.
2. The first full-suite command stopped before tests during Laravel bootstrap with
   permission denied reading vendor EventServiceProvider.php through the Docker mount.
   A subsequent direct PHP syntax/read check succeeded without editing vendor files.
   The unchanged full-suite command was rerun successfully: 63 tests, 318 assertions.

Exact application checks and runtime commands (from the repository root):

```powershell
docker compose exec -T ai-content-api vendor/bin/pint app/Domain/DestinationIntelligence/ClaimDestinationResearchCycle.php app/Domain/DestinationIntelligence/CompleteDestinationResearchCycle.php app/Domain/LocalContentResearch/DestinationResearchRequest.php app/Domain/LocalContentResearch/DestinationResearchResult.php app/Jobs/ExecuteClaimedDestinationResearch.php database/migrations/2026_09_06_000004_distinguish_research_baseline_and_meaningful_change.php tests/Feature/DestinationResearchExecutionTest.php tests/Feature/DestinationResearchCorrectionTest.php tests/Support/verify_research_execution.php
docker compose exec -T ai-content-api php tests/Support/verify_research_execution.php --syntax-only
docker compose exec -T ai-content-api vendor/bin/pint --test tests/Support/verify_research_execution.php
docker compose exec -T ai-content-api php artisan test --filter='DestinationResearchExecutionTest|DestinationResearchCorrectionTest'
docker compose exec -T ai-content-api php artisan test --filter='PropertyNormalizationTest|DestinationResearchWindowTest|PropertySnapshotPersistenceTest|ExampleTest'
docker compose exec -T ai-content-api php artisan test
docker compose exec -T ai-content-api php -l vendor/laravel/framework/src/Illuminate/Foundation/Support/Providers/EventServiceProvider.php
docker compose exec -T ai-content-api php artisan test
docker compose exec -T ai-content-api php artisan migrate --pretend
docker compose exec -T ai-content-api php artisan migrate --force
docker compose exec -T ai-content-api php artisan migrate:status
docker compose exec -T ai-content-api php tests/Support/verify_research_execution.php
docker compose build ai-content-scheduler
docker inspect --format '{{.Image}}' 9bnb-ai-content-horizon
docker inspect --format '{{.Name}} {{.Image}} {{.State.Status}} {{.State.StartedAt}} {{.RestartCount}}' 9bnb-ai-content-horizon 9bnb-ai-content-scheduler
docker image tag sha256:046af847932b709501be8974e1709cec4ad8243af2dee9e93055ec4238c0bb61 9bnb-ai-automation-backend_clean-ai-content-scheduler:latest
docker compose up -d --no-deps --no-build ai-content-scheduler
docker compose exec -T ai-content-horizon php artisan horizon:terminate
docker compose exec -T ai-content-api php artisan horizon:status
docker compose exec -T ai-content-api php artisan horizon:supervisors
docker compose exec -T ai-content-scheduler php artisan schedule:list
docker compose exec -T ai-content-scheduler php artisan tinker --execute="dump(['cache' => config('cache.default'), 'queue' => config('queue.default')]);"
docker compose config --services
docker compose ps
docker compose top ai-content-api
docker compose top ai-content-scheduler
docker compose logs --tail 30 ai-content-scheduler
docker compose logs --tail 40 ai-content-scheduler
Get-FileHash laravel-microservice/database/migrations/2026_09_06_00000[123]* -Algorithm SHA256 | Format-List Path,Hash
git diff --check
git status --short
```

Exact PostgreSQL schema, rollback-data and lock checks:

```powershell
docker compose exec -T ai-content-database psql -U 9bnb_ai_content -d 9bnb_ai_content -c "SELECT column_name, is_nullable, column_default FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'destination_research_runs' AND column_name IN ('research_scope', 'window_started_at', 'window_ended_at'); SELECT conname, convalidated, pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid = 'public.destination_research_runs'::regclass; SELECT indexname, indexdef FROM pg_indexes WHERE schemaname = 'public' AND tablename IN ('destination_research_runs', 'destination_research_states'); SELECT tgname, tgenabled FROM pg_trigger WHERE tgrelid = 'public.destination_research_runs'::regclass AND NOT tgisinternal; SELECT migration, batch FROM migrations WHERE migration LIKE '2026_09_06%';"
docker compose exec -T ai-content-database psql -U 9bnb_ai_content -d 9bnb_ai_content -c "SELECT (SELECT count(*) FROM destinations) AS destinations, (SELECT count(*) FROM property_snapshots) AS snapshots, (SELECT count(*) FROM destination_research_states) AS states, (SELECT count(*) FROM destination_research_runs) AS runs; SELECT position('NEW.research_scope' IN pg_get_functiondef('public.guard_destination_research_run_history()'::regprocedure)) > 0 AS scope_is_immutable;"
docker compose exec -T ai-content-database psql -U 9bnb_ai_content -d 9bnb_ai_content -c "SELECT state, wait_event_type, wait_event, left(query, 160) AS query FROM pg_stat_activity WHERE datname = current_database() AND state <> 'idle';"
docker compose exec -T ai-content-database psql -U 9bnb_ai_content -d 9bnb_ai_content -c "SELECT (SELECT count(*) FROM destinations) AS destinations, (SELECT count(*) FROM property_snapshots) AS snapshots, (SELECT count(*) FROM destination_research_states) AS states, (SELECT count(*) FROM destination_research_runs) AS runs; SELECT nspname FROM pg_namespace WHERE nspname LIKE 'research_test_%' OR nspname LIKE 'research_legacy_%';"
```

`git status --short` (the existing staged scaffolding and untracked application tree
predate this correction; none was staged, committed, reset, or deleted by this pass):

```text
A  .gitignore
A  control-console/.gitkeep
A  deployment/.gitkeep
A  docs/.gitkeep
A  integration/.gitkeep
AD laravel-microservice/.gitkeep
A  verification/.gitkeep
?? README.md
?? compose.override.yaml
?? compose.yaml
?? compose.yaml.before-horizon
?? deployment/local-development/
?? docs/00-PROJECT-BLUEPRINT.md
?? docs/01-FOUNDATION-AUDIT.md
?? docs/02-DESTINATION-RESEARCH-EXECUTION.md
?? docs/03-DESTINATION-RESEARCH-CORRECTIONS.md
?? laravel-microservice/.editorconfig
?? laravel-microservice/.env.example
?? laravel-microservice/.gitattributes
?? laravel-microservice/.gitignore
?? laravel-microservice/.npmrc
?? laravel-microservice/AGENTS.md
?? laravel-microservice/CLAUDE.md
?? laravel-microservice/README.md
?? laravel-microservice/app/
?? laravel-microservice/artisan
?? laravel-microservice/bootstrap/
?? laravel-microservice/composer.json
?? laravel-microservice/composer.lock
?? laravel-microservice/config/
?? laravel-microservice/database/
?? laravel-microservice/package.json
?? laravel-microservice/phpunit.xml
?? laravel-microservice/public/
?? laravel-microservice/resources/
?? laravel-microservice/routes/
?? laravel-microservice/storage/
?? laravel-microservice/tests/
?? laravel-microservice/vite.config.js
```

## Capability, limitations, and next step

The local system can discover due active Mexico destinations, claim and queue bounded
work, pass an explicit baseline/recent request contract, and fence/audit lifecycle
outcomes. The installed executor returns provider_unavailable deferrals. No real
research, evidence assessment, content planning, generation, Admin UI, or publishing
was added. New destination enrollment remains an upstream responsibility.

Existing operational limits remain: 900-second lease including queue wait, 300-second
job budget shared by primary/fallback, five unsuccessful cycles before operator rearm,
and no transactional outbox or cancellation of already-running external calls.

Next SINGLE step: after independent approval of this correction pass, implement the
real destination web-research adapter behind ExecuteDestinationResearch. That phase
has not started.
