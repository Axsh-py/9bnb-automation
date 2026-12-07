# 9bnb content backend: production deployment and operations

Prepared for an approved always-on Linux host. **No remote server is selected or deployed.** This stack is separate from the existing local Compose project and its database. Website publishing remains unimplemented/off; successful automation creates unpublished drafts for review.

## Files and services

`compose.yaml` builds immutable PHP-FPM and Nginx images. Horizon consumes the existing queues; the scheduler runs the existing heartbeat watchdog. MySQL 8.0 (InnoDB), Redis AOF, application storage and database backups use distinct persistent volumes. Only Nginx binds a host port, on `127.0.0.1:18080`. Database and Redis have no host ports. The runtime role has SELECT/INSERT/UPDATE/DELETE/EXECUTE only. A separate migration role owns schema changes. Only the database and explicit restore tool receive the administrator credential. Backups use a separate SELECT/SHOW VIEW role. Runtime services receive neither migration nor backup credentials.

Use a unique release tag and retain the previous images. Build dependencies come from `composer.lock`; no development dependencies, `.env`, local storage, database dumps or host caches enter the build context. The PHP Redis extension is pinned to the locally verified 6.3.0 version. Record base-image digests for each approved release and scan images before deploying; floating base tags require rebuilding and retesting when updated.

## Before the first deployment

1. Obtain the approved server, DNS name, HTTPS reverse proxy, access method and external monitoring destination. Do not expose port 18080 directly. Configure the proxy to preserve the original Host; this Nginx configuration tells PHP that requests arrived over HTTPS. Verify secure session cookies, signed links and redirects through the real proxy. Horizon's default production dashboard gate denies access; keep it private and use its CLI status until an operator access policy is approved.
2. Install a supported Docker Engine and Compose plugin; enable Docker at boot, time synchronization and host disk monitoring. Size RAM from measured worker usage: production Horizon allows up to 17 child workers, each up to 192–256 MB, plus MySQL, Redis, FPM and the OS. Start with capacity testing, not an assumed small VPS. Do not enable swap-driven overload or silent OOM loops.
3. Copy `.env.example` to `deployment/production/.env` on the approved host with owner-only access (`chmod 600`). Fill the release tag, real HTTPS APP_URL, a persistent Laravel APP_KEY, unique database/app/admin/Redis credentials and the approved Anthropic model/key. Use a secret manager to supply the file if available. Docker administrators can inspect environment variables; never share `docker compose config`, container inspect output or this file. Use `config --quiet` for validation. Do not rotate APP_KEY during routine releases.
4. Set integration tokens only after the main website integration is approved. Leave the template's paid automation switches off during infrastructure checks. Never copy local development passwords. Pass the protected configuration file explicitly with `--env-file`. Compose passes an explicit application environment allowlist; the app and workers do not receive the database administrator or backup password.
5. Backups in a volume on the same host protect against accidental changes, not host loss. Arrange encrypted off-host backup storage with an approved provider and retention policy before calling the deployment production-ready. No backup upload destination has been assumed or configured.

The commands below run from the repository root on the approved host. A shell helper avoids accidentally using the local development Compose project:

```sh
dc() { docker compose --env-file deployment/production/.env -f deployment/production/compose.yaml "$@"; }
dc config --quiet
dc build app web backup
dc up -d --wait database redis
dc run --rm migrator
dc up -d --wait app web horizon scheduler backup
dc exec -T app php artisan migrate:status
dc exec -T horizon php artisan horizon:status
dc exec -T app php artisan content:automation-status
```

The database role initialization runs only on a new volume. Changing password values in `.env` does not rotate existing MySQL accounts; rotate them through an approved administrator session, update the secret file and recreate application services together. Never remove production volumes to fix credentials. Database migrations run explicitly, never in each worker's entrypoint. Runtime config caches contain secrets and stay inside the container; do not copy them into release artifacts.

## Activate the already approved unpublished automation

After migrations, restore/import validation and source property verification, set these values in the protected environment file:

```dotenv
DESTINATION_RESEARCH_MAINTENANCE=false
CONTENT_GENERATION_ENABLED=true
CONTENT_GENERATION_SCOPE=full
CONTENT_GENERATION_CREATE_LOCALE=en
CONTENT_GENERATION_POLICY_VERSION=content-generation-v4.6-developed-editorial
LOCAL_GUIDE_ENABLED=true
PROPERTY_ARTICLES_ENABLED=true
TIMELY_RESEARCH_ENABLED=true
TIMELY_EDITORIAL_ENABLED=true
```

Enable property ingestion only when its caller and authentication token are configured. The event sources remain reviewed per destination. Do not enable a new source host simply to bypass a blocked page. Keep SEO/opportunity rollout at its existing approved state; these files do not authorize website publication.

```sh
dc stop scheduler horizon
dc run --rm app php artisan content:configure-generation-policy
dc up -d --force-recreate --wait app horizon scheduler
dc exec -T app php artisan content:automation-status
dc exec -T app php artisan schedule:list
```

The immutable generation policy must be activated after changing its configuration. The scheduler checks daily events/news at 00:00 and articles from 01:00 in each property's Mexico timezone (09:00–12:00 in Dubai, during office hours); set TIMELY_RESEARCH_DAILY_HOUR and PROPERTY_ARTICLES_DAILY_HOUR to change this. The existing general destination research remains every 3 days with a 7-day fallback search window. No catch-up dates or historical article results are fabricated. Sufficient new evidence is required; daily checking does not promise one new article every day.

### Editor-chosen daily articles

With `PROPERTY_ARTICLES_ADMIN_CHOICE=true` (the default), the daily article check no longer writes an article automatically. It proposes up to four verified topic options per property and local day, never padded. Each shows its evidence (names, dates, venues, official source links), how recently it was verified and the expected article length. An editor with review rights chooses one in the dashboard; only then is the article written and fact-checked. An option can be chosen only on its own local day, and only while its evidence is still current. An approved daily article appears on the demo website only; 9bnb.com publishing remains off. Daily-article approvals are stored separately from property-guide reviews (`content_article_reviews`), which keep their existing rules.

With `PROPERTY_ARTICLES_AI_ADVICE=true` (the default), an AI assistant compares the proposed options for the editor: a recommendation, strengths, cautions and a suggested headline per option. It is advisory only. Every number in its text must already exist in the verified evidence, and URLs, markup and superlative headlines are rejected; a rejected answer is not shown and is not retried. Each property day allows at most two advice requests, so a few small paid calls per day at most. Set either switch to `false` to restore the previous fully automatic behaviour or to turn advice off.

Since 28 Oct 2026 the local laptop deployment runs with `PROPERTY_ARTICLES_ADMIN_CHOICE=false` in `laravel-microservice/.env`: each property day the bot picks the highest-priority verified topic itself (events, then news, then dated updates, then place themes, skipping evidence already used) and writes at most one article. The editor reviews afterwards; only approved articles reach the demo website. AI advice does not run in this mode because no options are proposed. The production Compose default remains `true` until deliberately changed.

## Monitoring and recovery

```sh
dc ps
dc exec -T horizon php artisan horizon:status
dc exec -T app php artisan content:automation-status
dc exec -T app php artisan content:production-audit --days=8
dc logs --since=30m --tail=100 scheduler horizon
dc exec -T app php artisan content:readiness   # exit 1 when automation cannot produce work
```

### Readiness and alerts

`/up` and the scheduler heartbeat show only that the processes are alive. `content:readiness` is read-only: it never runs migrations and never calls a paid provider, so monitoring can poll it.

| Category | What it reports | Effect |
| --- | --- | --- |
| Problems | Pending migrations, a missing or disabled generation policy, a blank or invalid model or key, inconsistent flags | Exit code 1 |
| Warnings | Maintenance mode is on | Reported only |
| Alerts | Research stopped for a destination, an exhausted evidence verification, the day's provider budget spent | Reported only |

Migrations are run manually on purpose, so this check only reports them.

Wire `content:readiness` (exit code) and its `alerts` to the external monitor.

**Still needs operator details:**

- the monitoring service and alert destination;
- an Anthropic workspace spend limit;
- an off-host backup bucket, with credentials, for `BACKUP_S3_URI`;
- the reverse-proxy addresses for `TRUSTED_PROXIES`.

### Restart workers after migrating

After running migrations, restart the workers with `php artisan horizon:terminate`, and the scheduler too. Long-running workers keep each model's column list from before the migration.

### Provider failures and recovery

- **Maintenance, credentials, configuration, rate limits and outages** defer research with a backoff that doubles up to 24 hours. They never stop research permanently.
- **Evidence verification** counts only failures about the current source. After two, that source is recorded as unavailable and the batch continues.
- **Exhaustion** still happens after three source failures or twelve consecutive failures of any kind, and readiness raises it as an alert.
- **Audited, once-only recovery:**
  - `destinations:recover-exhausted-evidence` covers operational reasons and unprovable fetches. Unsafe, malformed or oversized replies stay excluded.
  - `destinations:recover-research` covers every operational failure reason.

The daily budget is `ANTHROPIC_DAILY_CALL_LIMIT` / `ANTHROPIC_DAILY_TOKEN_LIMIT`, counted per UTC day. When it is spent, work defers until 00:00 UTC. It never fails content.

The audit is read-only and returns exit 1 for gaps or holds, 0 for observed checks clear, and 2 for invalid arguments. It shows actual local dates, per-property article IDs/titles, generation outcomes and research failures. An audit read never refreshes the heartbeat or queues paid work. Missing historical records remain missing. `failed_jobs=0` alone does not prove generation succeeded: inspect exhausted evaluations and source/semantic holds too.

Configure external checks for HTTPS `/up`, scheduler heartbeat older than 180 seconds, stopped/paused Horizon, failed tasks, overdue local-day records, queue age and backlog, MySQL/Redis health, disk capacity and backups older than 25 hours. `/up` proves application boot, not successful AI research. The scheduler exits after a stalled heartbeat so `restart: always` can recover it. Docker marks other failing health checks unhealthy but does **not** automatically restart a still-running unhealthy process; external monitoring and an operator response remain necessary. Restart policies recover process exits and Docker restarts, not a powered-off laptop or failed host.

Redis uses AOF with `appendfsync everysec` and `noeviction`, retaining locks and queues instead of evicting them under memory pressure. Monitor memory/disk and queue latency. Queue `retry_after=600s` exceeds the longest configured Horizon timeout (480s); graceful stop is 660s. Application leases, ownership checks and bounded attempts suppress repeated paid processing. Do not flush Redis, run unrestricted `queue:retry all`, reset exhausted counters or edit immutable research history to make statuses green.

Source recovery tries at most two observed, approved alternative pages, with eight page tasks maximum per destination run. Each normal source has at most two attempts. Unsupported representations stop immediately; rate limits respect the provider delay. A fallback never trusts an unreviewed host, an AI-invented URL, or unsupported event dates. No-evidence outcomes are valid and visible.

Container logs rotate at 10 MB × 5 files; Laravel logs to stderr. Nginx access logs omit query strings so signed links are not logged there. Restrict log access and inspect exception logs for sensitive request material before sharing them.

## Backup and restore

The backup service waits up to five minutes for MySQL, takes an InnoDB consistent snapshot on startup and every 24 hours, and atomically writes a completed `content-*.tar.gz` archive. The archive contains the data/schema dump, exact release guard SQL, release tag and SHA-256 checksums. The backup account cannot write data or alter the schema. All application tables must remain InnoDB. Do not run DDL concurrently with a dump.

Failed or interrupted dumps remove their own partials; restart policies retry failed processes. Default retention is 14 days. Partials older than two days are pruned only inside the dedicated backup volume. The recovery-point objective is up to 24 hours; configure tested binary-log/PITR retention separately if a smaller window is required. Encrypted off-host storage, environment/APP_KEY and required application storage backups still need an approved destination.

```sh
dc run --rm --no-deps backup once
dc exec -T backup sh -c 'cat /backups/last-success; ls -lh /backups/content-*.tar.gz'
dc run --rm -e RESTORE_DATABASE=9bnb_restore_drill_YYYYMMDD -e RESTORE_FILE=content-YYYYMMDDTHHMMSSZ.tar.gz restore-drill
```

Restore accepts only a new database prefixed `9bnb_restore_`, never an existing database. It validates archive paths/types and checksums, imports the data, installs the bundled release functions/triggers/views, checks every row constraint and foreign key, and compares the complete re-dumped SQL SHA-256 after normalizing only the redundant MySQL column CHARACTER SET declaration (stored values remain byte-exact). It never drops a database. Prefer a separate MySQL 8.0 host for large drills. Keep all paid switches off. Record the backup filename, release tag, result and duration. Do not call an archive usable before its restore passes.

### PostgreSQL to MySQL cutover

1. Keep the original PostgreSQL database, volume, application release and protected environment backup. Do not use `down -v`, `migrate:fresh` or an in-place destructive restore.
2. Stop ingestion and the scheduler, then drain/stop Horizon gracefully. Freeze other writes and record queued jobs. Take a PostgreSQL backup and a consistent export with `database/export/postgresql-to-mysql.sql` using `psql -X -q -A -t --set=ON_ERROR_STOP=1`. Save stdout directly to a protected UTF-8 NDJSON file; never copy it through a terminal transcript. Calculate its SHA-256. The export is read-only and validates the source column contract; it requires this release's fully migrated source schema.
3. Create a new empty MySQL target with this release's separate migrator role. **Do not run the empty-schema migration before importing historical data.** Privately mount the export into the migrator container and run:

```sh
php artisan database:import-postgresql /secure/source.ndjson --sha256=ACTUAL_SHA256 --target=ACTUAL_DATABASE --connection=mysql_migrator
php artisan database:import-postgresql /secure/source.ndjson --sha256=ACTUAL_SHA256 --target=ACTUAL_DATABASE --connection=mysql_migrator --verify-only
```

4. Require success for all 91 source tables: counts, every value/ID, Unicode, JSON canonical fingerprints, generated coordinates/text, relationships and source sequence checkpoints. The importer adds one MySQL baseline migration record after preserving all PostgreSQL migration history. A failed target remains unapproved and is never reused automatically. Source data is untouched. Reports live in protected `storage/app/private/mysql-migration/`.
5. Point only the application database settings to MySQL; preserve APP_KEY, provider configuration and business schedules. Clear configuration cache, restart app/Horizon/scheduler with the matching release, and verify readiness, authenticated previews, ingestion, queue processing and the new MySQL backup/restore. Do not enable website publishing.
6. Before MySQL receives new writes, rollback can restore the old code/settings and resume the retained PostgreSQL database. **After new writes, switching back would lose those changes.** Pause writes and reconcile/export them through an approved recovery plan first. Old Redis jobs retain original IDs; never flush the queue as a migration shortcut.

### MySQL contract boundary and tests

Native triggers preserve row validation, provenance and immutable history. MySQL does not implement PostgreSQL deferred constraint triggers. Cross-row checks therefore run before commit through the registered `ContentMySqlConnection`; failed checks roll back the whole transaction. All application writers, jobs and query builders must use this connection. Runtime SQL via raw PDO, manual SQL clients or a different driver is unsupported and can bypass commit checks. Migration/restore credentials must never be exposed to application users. Pending committed rows in `app_deferred_contract_checks` indicate a bypass and must be investigated.

Native schema artifacts are reproducible with `node verification/tools/mysql-migration/build.cjs`. The checked-in input is a schema-only export with no data or provider credentials; the compiler rejects unsupported contracts. The hand-reviewed JSON/time/geometry primitives, transaction adapter and event identity routine remain separate. Do not run the builder or schema DDL while workers are processing work.

The source PostgreSQL migrations remain unchanged under `database/migrations_postgresql` for audit/rollback; only the native baseline runs on MySQL. MySQL uses WGS84 spatial points and canonical JSON compatibility functions to preserve existing data/fingerprints. A source value that cannot be represented exactly causes import verification to fail, rather than being silently changed.

Run the complete native application suite against the isolated MySQL validation stack with `--exclude-group postgresql-migration-history`. The marked tests retain the old PostgreSQL DDL migration-chain fixtures; they are historical coverage, not a claim that PostgreSQL DDL executes on MySQL. All current behavior, provenance, concurrency, safety and import tests remain in the native suite. The optional `compose.tests.yaml` uses a disposable in-memory database only for tests; it must never hold imports or production data. Production data stays on durable volumes with flush-at-commit and binlog sync enabled.

## Release, rollback and acceptance

Build/test the new tagged images before the maintenance window. Stop scheduler and Horizon gracefully; take and verify a fresh backup; apply the forward migrations once; recreate app/web/workers with the same tag; verify health and resume the scheduler. Retain both image digests and the migration list. Code rollback is allowed only when the previous image supports the current schema. Short timely articles cannot be rolled back to the former 500-character constraint once such articles exist; use a forward correction or an approved restore, never delete valid articles to force rollback.

Before production sign-off, demonstrate: secure HTTPS/login, one scheduler, active Horizon, protected 3-day/7-day rules, all listed property locations correct, primary links and local event dates spot-checked, bounded failure recovery, no duplicate paid delivery, unpublished output, a successful restore drill, alerts received through the approved channel, and seven real consecutive local days of audit records. Save daily audit JSON on the approved secure host, not in the repository or a synced personal folder. Future uptime and model correctness cannot be certified by today's unit tests.

## Verification record: 5 December 2026 (MySQL, local only)

The complete local backend now uses MySQL 8.0.46. All 91 PostgreSQL source tables / 15,627 historical rows passed import comparison and a second read-only check after restart. This includes 42 drafts and 33 property-draft review events; publishing remains off. The 82 original migration records are preserved, with one additional native baseline record. All 1,145 selected native application tests passed (11,404 assertions), plus five retained prototype tests; 12 PostgreSQL-only DDL replay cases are excluded and require the original PostgreSQL release.

The isolated production-image stack passed all seven service health checks. Runtime credentials cannot create schema objects and do not receive admin, migration or backup credentials. The fresh local archive `content-20261205T114228Z.tar.gz` restored on a separate validation server, passed row/FK checks, installed the bundled guards and matched the canonical dump SHA-256. Test containers/networks are cleaned up without deleting named volumes.

The real local API health and login pages return 200, Horizon is running, and the scheduler heartbeat is healthy. APP_KEY, provider credentials and all non-database application settings were retained, including the 3-day/7-day rules. PostgreSQL is stopped under its rollback profile with its original volume preserved. Existing provider-authentication and exhausted-evidence alerts remain visible; they are separate from database readiness. See `docs/30-MYSQL-MIGRATION-STATUS.md` for the complete evidence and rollback boundary. Remote hosting, HTTPS, external alerts and encrypted off-host storage remain unconfigured.
## Verification record: 15 October 2026 (local only)

Recorded from the operator's Windows laptop with Docker Desktop. Nothing was deployed remotely; no HTTPS proxy, alerting destination or off-host backup exists yet.

Isolated production-style stack (`-p 9bnb-content-smoketest`, synthetic secrets, automation and paid flags off):

- Resolved `config` checked privately, only booleans recorded: `app`, `horizon` and `scheduler` receive 60 allowlisted variables and none of `DB_ADMIN_PASSWORD`, `DB_BACKUP_PASSWORD`, `POSTGRES_PASSWORD` or `PGPASSWORD`; `APP_ENV=production`, `APP_DEBUG=false`, research maintenance on, every generation/research/editorial/ingestion/SEO/opportunity switch off. Exit-only checks inside the running `app`, `horizon`, `scheduler` and `web` containers confirmed the same secrets are absent. Only Nginx publishes a port (`127.0.0.1:18080`); database and Redis publish none.
- All seven services healthy; `/up` returned 200; Horizon running; scheduler heartbeat healthy; 71 migrations ran, none pending.
- Defect found and fixed: after a Docker restart the backup started before PostgreSQL finished recovery, crash-looped (6 restarts) and left one unverified `.partial` per failure (20 found in the test volume). `backup.sh` now waits for readiness and removes its own partial. Verified: a deliberate authentication failure left no partial; a backup started while the database was stopped waited and then completed; `TERM` exited 0; the stack stayed healthy after a database restart.
- The restore proof from 14 October (all 71 migrations restored into a new `9bnb_restore_smoke_20261014` database from a synthetic empty database) was reused; the dump format did not change. The smoke containers and network were removed with `down` without `-v`; its volumes and test backups were kept.

Existing local backend (read-only checks at 05:29–05:31 UTC):

- Containers up, database/Redis/scheduler healthy, Horizon running, heartbeat 4 seconds old; articles, timely research and editorials enabled; publishing not implemented (drafts only); 71 migrations ran including both 14 October migrations; `failed_jobs=0`.
- Original 36 drafts and 33 review events unchanged (hashes match the 14 October record). The 3-day/7-day schedule files match their recorded SHA-256 hashes.
- `content:production-audit --days=8` returned `needs_attention` (exit 1), correctly. Two standalone daily articles exist (#35 El Marqués, 10 Oct; #36 Monterrey, 12 Oct), both unpublished and still under editorial holds. 16 historical exhausted generations remain unreset. Days with `no_record` remain missing.
- The laptop/Docker was not running from about 13:40 UTC on 14 October until 05:23 UTC on 15 October. The scheduler created the missed 14 October local-day research runs (16–21) after restart, still within that Mexican local day.
- **Blocker:** the configured Anthropic API key returns `401 authentication_error` (checked against the free models endpoint; the key was not displayed). All research from 14 October failed or is pending for this reason, with bounded attempts. No new research or articles can succeed until an operator installs a valid key; this is not a code defect.

Credential recovery later on 15 October: the operator saved the replacement key in the application's actual `laravel-microservice/.env` at 06:27 UTC. The saved key and loaded configuration matched, the models endpoint returned HTTP 200, and one minimal Messages API request using the configured `claude-sonnet-5` model returned HTTP 200 with the expected response. No credential value was displayed. The local API, Horizon and scheduler were restarted to load the replacement key. This resolves the authentication blocker observed above; it does not establish a completed research run or a new article. Existing exhausted attempts, editorial holds and the 3-day/7-day rules were preserved.

Still outstanding before production sign-off: approved always-on host, DNS/HTTPS proxy, external monitoring/alerts, encrypted off-host backups, successful scheduled research/content outcomes with the restored credentials, and seven real consecutive local days of audit records.

Implementation follows the [Laravel deployment guidance](https://laravel.com/framework/docs/13.x/deployment) and [Horizon timeout guidance](https://laravel.com/framework/docs/13.x/horizon). This runbook and image build validation do not mean the remote production deployment has happened.
