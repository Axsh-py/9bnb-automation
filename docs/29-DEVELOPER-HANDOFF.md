# Developer handoff: 28 October 2026

**Read the [5 December 2026 developer verification report](31-DEVELOPER-VERIFICATION-REPORT-2026-12-05.md) for the current requirement-by-requirement verdict.** The historical implementation claims below are not a statement that all review findings are closed; the current report identifies the remaining retry, budget, monitoring, login-timing and deployment limitations.

**Current database update — 5 December 2026:** the full MySQL migration and local cutover are complete. MySQL 8.0.46 is active; PostgreSQL is stopped and retained for rollback. All 91 source tables and 15,627 historical rows were verified. See [the current migration verification](30-MYSQL-MIGRATION-STATUS.md). The dated operational notes below are historical.

## Update: review fixes, 26–27 November 2026 (branch `fix/review-backend-hardening`)

This update implements the backend items from the 9BNB engineering review. Website integration, inventory export, the website-side sender and publishing were excluded on purpose.

| Review item | What changed |
| --- | --- |
| 1. Blank model variables | `config/anthropic.php` is the only model setting, and blank values fall back. `content:configure-generation-policy` refuses a blank or invalid model. |
| 7. Model hard-coded | Writer thinking, effort and max_tokens are explicit settings. A capability list blocks settings that a model rejects: Sonnet 5.5 rejects disabled thinking and forced tool choice. The model ID the API returns is recorded in `provider_calls`, not compared with the configured alias. |
| 2. Research stops after 5 transient failures | The dispatcher claims nothing during maintenance or with a broken configuration. Deferrals back off from 5 minutes, doubling to a 24-hour cap, and never exhaust research. Audited recovery now covers every operational reason. |
| 3. Exhausted verification blocks a destination | Only source failures count towards exhaustion. After two, that one source is recorded as unavailable and the batch continues. Provider and infrastructure failures defer, bounded at 12 attempts. |
| 4. Null region | The trusted first-party region is kept as a reviewed state (`config/mexico_regions.php`, all 32 states plus aliases). A NULL region is filled once, and a contradictory region is still rejected. |
| 5. Proxy and rate limits | Proxies are trusted only from `TRUSTED_PROXIES`. Studio routes are limited per editor account and per grant. |
| 8. Spend | A shared daily call and token budget is enforced in the database and is safe under concurrent workers. Grounding concurrency is 3. A throttled paragraph is rechecked alone and never passed unchecked. |
| 9. Silent incomplete deployment | `content:readiness` is read-only. It reports pending migrations, the generation policy, keys, models, flag problems and stuck research. |
| Medium/low items | Revoking a grant ends its preview links. Login timing is equalised. Dev ports are bound to localhost. A busy destination no longer starves dispatch. |
| Legacy test | It was a fixture problem (a stale Eloquent column cache in one process), not a production bug. Fixed. |
| MySQL | The November prototype is superseded by the complete native migration. See `docs/30-MYSQL-MIGRATION-STATUS.md` for current verification and cutover status. |
| Backups | MySQL backup and restore scripts with encryption and optional off-host S3 copies, verified in isolation. Off-host storage needs operator details. |

**Region backfill, 29 November 2026.** The website has never sent a state, so every destination had `region = NULL`. With a NULL region no source can confirm geography, so every source was rejected as `geography_unconfirmed` and research found nothing. `destinations:assign-region <id> "<state>" --actor=operator:<name>` sets a missing region once:
- It accepts only reviewed state names and never overwrites a region that is already set.
- It writes an append-only row to `destination_region_assignments`.
- Geography checks stay strict: a source must still name the locality, the state and the country.

On the local deployment it was applied to all seven destinations (Nuevo León, Quintana Roo, Ciudad de México, Baja California, Jalisco, Querétaro and Jalisco). The website should still send the state with each property.

**Recovery, 29 November 2026 (done):** the seven exhausted evidence verifications were recovered with the audited command after a fresh backup and a new API key. The paragraph below records the state before that.

**Operator action pending on the local deployment:** all seven current destinations have an evidence verification that has been exhausted since late October. Run `php artisan content:readiness` to list them. Each is eligible for one audited `destinations:recover-exhausted-evidence <id> --actor=operator:<name>`. That starts one normal research cycle per destination.

This is the state of the local Docker deployment at handoff. It covers the current setup and what still needs attention. For full operations, see `deployment/production/RUNBOOK.md` and `docs/23-CONTENT-AUTOMATION-COMPLETION.md`.

## What this repository is

This is the standalone AI content automation backend. It is separate from the 9bnb website application. Its parts:

- `compose.yaml` and `compose.override.yaml` now define API (`:18000`), MySQL 8, Redis, Horizon and the scheduler. PostgreSQL/PostGIS is retained only in the explicit `postgres-rollback` profile; it is not the default database for new starts.
- `laravel-microservice/` is the Laravel 13 / PHP 8.4 application.
- `deployment/production/` holds the production Compose file, Dockerfile, backup and restore scripts, and the runbook. **It has never been deployed.**

Publishing to the live website is **not implemented**. The system only creates drafts, and an editor approves them in Content Studio.

## What runs automatically

All times below are in each property's local timezone.

| Cadence | What happens |
| --- | --- |
| Every 3 days, with a 7-day fallback window | Destination research: discover sources, verify them, assess them, then finalize. Finalized places feed the evergreen catalogue, which keeps places checked within the last 7 days and ≤10 km from the property. |
| Daily at 00:00 | Timely research covers events within 36 hours and visitor news within 7 days. Each run uses up to 6 sources, at most 12 page tasks, and 2 attempts per task. |
| Daily at 01:00 | Daily articles. Since 28 Oct, `PROPERTY_ARTICLES_ADMIN_CHOICE=false`: the bot picks the topic itself, writes at most one article per property per day, and an editor reviews it afterwards. Generation allows 3 attempts, 15 minutes apart. |

## Health checks

```sh
docker compose exec -T ai-content-api php artisan content:automation-status
docker compose exec -T ai-content-api php artisan content:production-audit --days=8
docker compose exec -T ai-content-api php artisan horizon:status
```

## State on 28 October 2026

- The scheduler and Horizon are healthy. Today's timely research completed 47 tasks and failed 10.
- Two articles were created automatically today and are awaiting review: Cancún ("Janal Pixan 2026") and Mexico City.
- Two properties did not get an article today:
  - **Monterrey:** generation exhausted with `thin_content` because the evidence could not support a full article.
  - **Guadalajara:** the article went `stale` with `source_changed`. Its selected places were checked on 21 Oct, so they passed the 7-day limit between the first attempt and the retry.
- The 3-day research for Tijuana (verification 160), Guadalajara (162) and El Marqués (163) was stuck as exhausted. Guadalajara and El Marqués stopped when Docker was stopped mid-run on 26 Oct, and their leases expired. All three were recovered on 28 Oct with the audited one-time `destinations:recover-exhausted-evidence` command. Migration `2026_10_28_123000` added `lease_expired` to the recoverable reasons; a database backup was taken first.

## Open items

1. **Capilla de Guadalupe (Tepatitlán), verification 152:** exhausted with `provider_missing_provenance`, apparently because the source site does not resolve. By design this reason is not recoverable, and it was left unchanged.
2. **Region is null for all destinations.** As a result, most fetched sources are rejected as `geography_unconfirmed`. This is a known design choice, but it limits evidence.
3. **Exhausted verifications never retry by themselves.** Check `content:production-audit` regularly and recover only transient reasons.
4. **Laptop hosting is fragile.** Sleep or a Docker shutdown interrupts work. A Windows scheduled task, "9bnb - Start Docker Desktop", restarts Docker at logon. For production, use a real server with monitoring as described in the runbook.
5. **`failed_jobs` id 1** (15 Oct, timely check guard) is historical. Do not run `queue:retry all`.

## Testing

Full suite run (28 Oct to 1 Nov 2026, file by file, excluding `SchedulerHealthTest`): 1062 passed and 5 failed.

- 1 failure is fixed: `TimelyResearchTest` assumed Tijuana is always UTC−7. On 1 Nov 2026 Tijuana's daylight saving time ended, so the test now derives Tijuana's local time.
- 4 failures are **pre-existing and still open**: `ResearchEvidenceLegacyTest` fails with "Primary and fallback assessment handoffs cannot be interchanged". They fail the same way with the October migrations removed. The test replays a pre-September database shape through every migration, so a later local-evidence migration most likely conflicts with that legacy fixture. Live verifications on the current schema reach assessment normally. Please investigate.

The test counts above are historical PostgreSQL results. Run current tests only in the isolated MySQL validation stack; they create and drop their own `mysql_test_*` databases. Exclude the archived `postgresql-migration-history` group. Never run database or scheduler tests against the live application.

```sh
docker compose -f deployment/mysql-validation/compose.yaml exec -T runner php artisan test --compact --exclude-group postgresql-migration-history tests/Feature/<File>Test.php
```
