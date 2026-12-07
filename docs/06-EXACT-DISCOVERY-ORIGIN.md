# Exact originating-run reconciliation

## 1. Exact root cause

Applied migration 000006 matched pending discoveries to running research runs only
by destination_id. If discovery belonged to terminal source Run A while later Run B
was running, the migration gave B the false terminal label awaiting_verification.
Destination identity does not establish source-run provenance.

## 2. Why the existing legacy test missed it

The retry_running fixture reproduced the shape but asserted only that no runs remained
running. It did not require the waiting run's ID to equal discovery.research_run_id,
nor inspect the obsolete retry's terminal meaning. The strengthened fixture now first
demonstrates the erroneous 000006 label, then checks the exact correction by 000007.
Historical schema setup also now stops at the migration boundary instead of executing
later migrations out of order while skipping an earlier migration.

## 3. Forward migration added

`2026_09_07_000007_reconcile_exact_discovery_origin.php` corrects already-migrated
environments and the complete clean-install migration chain. Migration 000006 is
unchanged; its SHA-256 remains:

```text
4C862FFA4A481C389061D0D65D4AB2D354FBEB5AB653A99CBEEC33159A710E09
```

The correction adds a descriptive terminal run status, superseded, with three fields:
superseded_by_discovery_id, superseded_from_status and superseded_at. These explain
which exact persisted discovery made the later run obsolete and retain its prior
label. Supersession is neither verified success nor provider/crash failure.

Created:

```text
docs/06-EXACT-DISCOVERY-ORIGIN.md
laravel-microservice/database/migrations/2026_09_07_000007_reconcile_exact_discovery_origin.php
laravel-microservice/tests/Feature/DestinationResearchOriginReconciliationTest.php
```

Modified:

```text
laravel-microservice/app/Models/DestinationResearchRun.php
laravel-microservice/tests/Feature/DestinationVerificationHandoffTest.php
```

## 4. Historical reconciliation semantics

| Historical shape | Reconciled meaning |
| --- | --- |
| Pending discovery's exact source run remains running | That source run becomes awaiting_verification |
| Source run is already terminal, including legacy deferred | Preserve all existing source-run fields and outcome |
| Later retry/recovery remains running | Superseded with exact discovery reference; operational completion recorded |
| 000006 incorrectly labeled a non-source run awaiting_verification | Correct that label to superseded; retain prior label and original completion time |
| Genuine terminal source handoff already owns its discovery | Preserve its truthful terminal audit, including acknowledged batches |

Discovery contents and research_run_id never change. Existing terminal source rows
receive only the new nullable schema fields; their historical values remain intact.
For the erroneous B label, the repair preserves claim identity, scope/windows,
execution start, result/error fields and any existing completed_at. Its updated_at
and explicit supersession metadata record the correction.

Destination state is awaiting_verification and run_token, lease_expires_at and retry_at
are cleared. Failure/unsuccessful counters and all verified cadence timestamps are
unchanged. Late jobs for B cannot acquire operational ownership or invoke research.

## 5. Exact originating-run invariant

`discovery.research_run_id` is authoritative. A new transition into awaiting_verification
requires a pending discovery with BOTH research_run_id = run.id and matching
destination_id. Another run's batch never satisfies this requirement.

The migration also checks that every retained awaiting run owns an actual discovery.
A truthful historical source handoff may retain its already-acknowledged batch; it
is not relabeled merely because acknowledgment occurred. Future verification retrieves
the original source through the discovery's researchRun relation, including a legacy
terminal source whose original status is deferred.

## 6. Runtime behavior unchanged/changed

Normal owned-run persistence, atomic handoff, lease release, scheduler suppression,
stale-worker fencing, retry accounting and cadence behavior are unchanged. The model
adds casts and a supersedingDiscovery relation for the correction metadata.

The database now additionally rejects wrong-origin waiting transitions and invalid
supersession references. No provider adapter, scheduler configuration, real environment,
dependency, or Evidence Verification implementation changed.

## 7. Database protections

The migration runs transactionally with a five-second lock timeout and exclusive
table locks in state/run/discovery order. These locks also block concurrent ownership
claims during repair.

Because 000006 made B's incorrect label terminal, a narrowly constrained history-guard
replacement is used only inside the repair transaction. It permits only the declared
supersession tied to another exact pending source, verifies unchanged audit fields,
and preserves an existing completion timestamp. The original function definition is
captured and restored before commit. There is no permanent terminal-history exception.
Any migration error rolls the entire correction back.

Permanent protections include the exact-origin trigger, restricted discovery foreign
key, allowed prior-status/metadata constraints, null verified-result/error fields for
superseded runs, and existing terminal immutability. Discovery provenance, unique
pending handoffs and atomic handoff commit guards remain intact. Acknowledgment is
still an irreversible conditional transition and never changes the originating run.

## 8. Tests added/updated

Nine new tests cover exact new-runtime identity, wrong-origin INSERT/UPDATE attempts
for the same destination, invalid supersession destination/prior status, immutable
correction metadata and true source history, forbidden provenance relinking, and
fail-closed rollback for unattributable orphan waiting history.

The legacy dataset now covers six shapes: running source, deferred source, retry and
recovery mislabeled by 000006, and still-active unreconciled retry/recovery ownership.
Assertions check unchanged discovery/source values, B's superseded meaning and
metadata, original completion time, restored history guard, released ownership,
unchanged counters/cadence, stale-job inactivity, claim suppression and exactly-once
acknowledgment. Legacy-only fixture setup temporarily bypasses separate claim/state
guards inside isolated test schemas; the tested exact-origin/history guards remain
enabled for negative runtime tests. No production trigger is disabled.

## 9. Exact full-suite result

**Full suite: 173 passed / 983 assertions / 0 failures / 0 errors / 0 skips**, in
**232.69 seconds**. Targeted verification passed 37 tests / 390 assertions in
71.64 seconds, also without failures or skips. Pre-correction baseline was
161 tests / 776 assertions. Both verification runs passed on their first run.

Counts verified from the full suite's JUnit output:

| Group | Passed | Assertions |
| --- | ---: | ---: |
| Original execution/foundation suites, unchanged | 63 | 318 |
| Anthropic provider tests, unchanged | 61 | 176 |
| Candidate integration tests, unchanged | 12 | 99 |
| Strengthened handoff/legacy suite | 28 | 356 |
| New exact-origin suite | 9 | 34 |
| Full suite | 173 | 983 |

Pint's final check passed all four PHP files changed for this task. All provider HTTP
in automated tests was mocked. JUnit output is in ignored storage/logs.

Commands actually run included:

```powershell
docker compose exec -T ai-content-api php artisan test --filter='DestinationVerificationHandoffTest|DestinationResearchOriginReconciliationTest'
docker compose exec -T ai-content-api php artisan test --log-junit=storage/logs/exact-origin-correction-20260907.xml
docker compose exec -T ai-content-api vendor/bin/pint --test app/Models/DestinationResearchRun.php database/migrations/2026_09_07_000007_reconcile_exact_discovery_origin.php tests/Feature/DestinationVerificationHandoffTest.php tests/Feature/DestinationResearchOriginReconciliationTest.php
docker compose exec -T ai-content-api php artisan migrate --pretend
docker compose exec -T ai-content-api php artisan migrate --force
docker compose exec -T ai-content-api php artisan migrate:status
docker compose exec -T ai-content-horizon php artisan horizon:terminate
docker compose exec -T ai-content-api php artisan horizon:status
docker compose exec -T ai-content-api php artisan horizon:supervisors
docker compose top ai-content-scheduler
docker compose logs --tail 16 ai-content-scheduler
git status --short
git diff --check
```

## 10. Migration status

000007 was applied successfully as batch 8 in 290.00 milliseconds after the complete
regression suite passed. All 12 migrations are Ran; none are pending. 000006 remains
applied as batch 7 and its file is unchanged.

The public history-guard function's MD5 before and after migration is identical:
`b7f9d40a186395be91fb48766529db38`. All 10 run-table constraints are validated and
all six custom workflow triggers are enabled. Read-only integrity queries found zero
awaiting runs without their own discovery and zero invalid supersession references.

The local public destination, snapshot, state, run and discovery tables were empty
before and after migration. Historical repair was therefore verified through the
isolated regression fixtures, rather than by repairing existing local public rows.
No temporary regression schemas remain.

## 11. Horizon status

Horizon was gracefully reloaded and reports running. All five supervisors are running
under master `a2afa419a84c-FywW`: publishing (13), research (10), intelligence (9),
generation (11), and enrichment (12). Research queues remain local-content-research
and research-evidence.

## 12. Scheduler status

The scheduler's `php artisan schedule:work` process is running (PID 10524). The latest
observed automatic destinations:dispatch-research invocation at 2026-09-07 07:30:23
completed with `25s DONE`. This is the latest observed dispatch, not evidence that
the invocation occurred after migration. Mexico-wide dispatch configuration is
unchanged.

## 13. git status --short

Existing staged scaffold and broadly untracked application files predate this task.
No staging or commit was performed. `git diff --check` passed; because task files are
within the untracked application/docs tree, their PHP formatting was also checked
explicitly with Pint. Final short status:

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
?? docs/04-DESTINATION-WEB-RESEARCH-PROVIDER.md
?? docs/05-DESTINATION-VERIFICATION-HANDOFF.md
?? docs/06-EXACT-DISCOVERY-ORIGIN.md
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

## 14. Known limitations

An orphan awaiting row with no authoritative originating discovery and no identifiable
pending batch cannot be truthfully reconciled automatically. The migration fails
atomically for that shape instead of guessing provenance; its historical data needs
investigation. Migration lock contention also fails within the configured timeout.

Evidence Verification and verified completion from a handoff remain unimplemented.
No live provider request ran during this correction. AUTO PUBLISH remains OFF and
ADMIN APPROVAL remains REQUIRED.

## 15. Next SINGLE step

**Research Evidence Verification & Persistence**. That phase has not started.
