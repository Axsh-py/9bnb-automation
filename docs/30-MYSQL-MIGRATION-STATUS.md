# MySQL migration — 5 December 2026

The previous work was a five-table feasibility prototype. It did not include the remaining application tables, PostgreSQL-specific queries, database guards or historical-data cutover. This release replaces that prototype with the complete native MySQL implementation.

**Status: COMPLETE for the local backend. MySQL 8.0.46 is active.** API, Horizon and scheduler have restarted successfully. The original PostgreSQL service is stopped and its volume is retained. No remote production deployment was performed.

## What is implemented

| Area | Result |
| --- | --- |
| Full schema | All 91 source tables, including migration history, are covered. The MySQL baseline installs the current schema; the 82 original PostgreSQL migration files are retained unchanged for audit and rollback. |
| Database rules | 61 callable routines, 301 original trigger-event bindings, 176 foreign keys, 368 original row checks, and additional strict boolean/coordinate guards are ported. Partial uniqueness uses generated nullable columns. |
| Atomic work | Row locks, ownership tokens, leases, audit immutability and provenance checks are retained. The Laravel MySQL connection validates deferred cross-row rules before commit and rolls back failures. |
| Geography | WGS84 spatial points and ellipsoidal distance replace PostGIS. Coordinate ordering and the existing 10 km policy are tested. Boundary calculations can differ by less than 1 metre between engines. |
| Application | Research, evidence, opportunities, SEO planning, article generation, inventory, reviews, demo search and status queries use MySQL-compatible SQL. The three-day research cadence and seven-day fallback window remain unchanged. |
| Historical data | A consistent read-only PostgreSQL export preserves IDs, values, timestamps, JSON, coordinates, foreign keys and sequence checkpoints. Import refuses a non-empty target and verifies every source row. |
| Access | App workers have DML and routine execution only. Schema changes use a separate migrator. Backup has read access only; administrator credentials are not passed to the app, scheduler or Horizon. |
| Deployment | Local and production images use PDO MySQL. MySQL data uses a durable volume. Production Compose includes Nginx, Redis, Horizon, scheduler, health checks, restart policies and bounded logs. PostgreSQL is retained only behind the local rollback profile. |
| Recovery | Production backups bundle the data and exact release SQL. Restore uses a new database, checks archive hashes, reinstalls guards, validates constraints and compares the restored data dump. |

## Verification evidence

- An isolated copy imported and verified **91 tables / 15,627 historical rows**, including original drafts and review history.
- A backup of that full historical copy restored successfully into a separate `9bnb_restore_...` database. No source database was overwritten.
- An isolated production-style stack passed health, scheduler and Horizon checks with all paid work disabled. Runtime credentials were denied schema creation; privileged credentials were absent from the app.
- **1,145 native application tests passed (11,404 assertions, zero skipped current tests).** Five retained MySQL prototype regression tests also passed (20 assertions). The 12 PostgreSQL-only DDL migration replay cases are excluded explicitly, not counted as MySQL passes; use the retained original PostgreSQL release for those historical replays. Interrupted or failed attempts were rerun successfully.

## Local cutover verification

Verified on 5 December 2026, with the running service checks at 15:47 Asia/Dubai:

- Writers were stopped before the fresh PostgreSQL custom-format backup and read-only export. The archive was readable. **91 tables and 15,627 source rows** imported with every value/ID checked; a second read-only comparison passed after MySQL restarted.
- **42 drafts, 33 property-draft review events and 83 migration records** are present. The extra migration row records the MySQL baseline. No draft is published. The two existing failed-job records were preserved, not reset or presented as new migration failures.
- The runtime account has no schema privileges; privileged database credentials are absent from its environment. The managed transaction checks are enabled and the committed deferred-check queue is empty.
- `/up` and `/login` returned HTTP 200; an unauthenticated dashboard request correctly redirects to login. Horizon is running; scheduler heartbeat was healthy at 11 seconds old. Existing login secrets and sessions were retained.
- Only six application database settings changed. APP_KEY, provider credentials, business flags and research schedules were preserved. The research configuration and schedule file are unchanged from the original release.
- Backup `content-20261205T114228Z.tar.gz` restored into a new database on the separate validation MySQL server. Its canonical SQL dump SHA-256 matched; all row/FK checks passed and release guards installed. The original and restored databases were never overwritten.
- The original PostgreSQL code revision is `a6a6af2514c9a043cac3566488ddfa542f499058`. A compatible PostgreSQL rollback runtime was rebuilt and boot/read-tested because Docker no longer had the old running-image metadata. Protected environment copies, source archives, import reports and backup volumes are retained locally.
- Test/smoke containers are removed after verification with `down` without `-v`; their persistent evidence/backup volumes remain.

The readiness check has no configuration problems or warnings, but its existing operational alerts still need attention: recent Anthropic HTTP 401/403 responses, and exhausted evidence verification for Mexico City (186) and El Marqués (190). The existing saved key was checked once against the Anthropic models endpoint, with no paid generation call: HTTP 401 `authentication_error`. A valid key is required for new AI research/generation. The migration did not change that key or reset those histories.
## Important operational boundaries

MySQL has no PostgreSQL-style deferred constraint triggers. All runtime writes must use the registered `ContentMySqlConnection`; raw PDO, manual SQL writes or another driver can bypass the before-commit checks. Committed rows in `app_deferred_contract_checks` indicate a bypass. Do not share runtime or migration credentials with editors.

The previous five-table prototype and its rollback fixture remain test-only. The full native baseline refuses destructive rollback of application history. Never use `migrate:fresh`, `down -v`, or a destructive restore to complete this migration.

The retained PostgreSQL database is a rollback source only until MySQL starts accepting new writes. After that point, switching back requires reconciling the new writes; simply changing `.env` would lose them.

Run current application tests with `--exclude-group postgresql-migration-history` on the isolated validation stack. The excluded tests replay historical PostgreSQL DDL, which is archived, not executed on MySQL. Current behaviour and import safety remain covered by native tests. Use at most two bounded test database services on a laptop; each concurrent DDL test worker needs a separate MySQL server.

Schema artifacts can be reproduced with `node verification/tools/mysql-migration/build.cjs`. The source is schema-only, with no application data or provider credentials. Review generated SQL changes before running a migration.

Website integration and publishing remain off. No remote server has been deployed. An approved always-on host, HTTPS, external monitoring and encrypted off-host backup destination still require deployment configuration. The production release-bundle backup is local; the older `deployment/mysql/` encryption/S3 scripts are prototype tools, not evidence that off-host backups are active.

See [the production runbook](../deployment/production/RUNBOOK.md) for installation, cutover, backups and rollback.
