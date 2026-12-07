# Destination candidate-to-verification handoff correction

## 1. Problem found

Successful candidate discovery previously threw
`DestinationResearchDeferred('verification_pending', 86400)`. Normal waiting therefore
consumed the unsuccessful-cycle budget and could park a destination after five retries.

## 2. Root cause

The source-discovery executor used a temporary-provider deferral to express delivery
to an asynchronous pipeline stage. Candidate persistence and lease release were
separate transactions, so a crash between them also invited lease-expiry accounting.

## 3. Corrected lifecycle

```text
owned running research
  -> bounded source discovery
  -> one transaction under state/run ownership locks:
       save immutable candidate batch
       seal source run as awaiting_verification with completed_at
       set destination state awaiting_verification
       clear run_token, lease_expires_at and retry_at
  -> return DestinationResearchHandoff(discoveryId)
  -> queue job finishes
  -> future consumer can find pending batch and immutable originating run
```

The handoff is neither a verified result nor an exception. It never enters fallback,
verified completion or unsuccessful deferral accounting. Empty raw candidate output
also remains unverified; it cannot establish verified no-change.

## 4. State-machine design

Both destination state and source-run status gain `awaiting_verification`. The source
run is operationally terminal and remains immutable. Its completed_at records the
end of source-worker ownership, not completion of verified destination research.

The existing discovery boolean is sufficient for the minimum delivery boundary:
`verification_pending=true` means awaiting delivery; `false` means acknowledged.
The database makes acknowledgment irreversible. A future consumer must atomically
change true to false using a conditional update and check that exactly one row changed.
That acknowledgment must accompany a durable consumer-owned handoff/work record in
the same transaction; it is not a substitute for evidence processing or verification.

Acknowledgment alone leaves the destination awaiting verification and does not permit
new source discovery. No processing lease, verifier, acknowledgment endpoint, or
verified-completion consumer is implemented. The concurrent acknowledgment helper is
test-only and restricted to isolated test schemas.

## 5. Database changes

Forward migration `2026_09_07_000006_make_destination_verification_handoff_a_normal_wait.php`:

- Extends state/run status constraints and enforces a released lease while waiting.
- Keeps the existing unique pending-discovery and run/phase indexes.
- Retains immutable provenance and originating run/destination consistency.
- Requires active execution ownership and correct phase for a new discovery.
- Uses a deferred constraint trigger to reject candidate commits without the atomic
  transition into waiting.
- Blocks cadence/counter changes while waiting and prevents new research claims while
  a handoff is pending or the destination is still awaiting verification.
- Makes acknowledgment final, including rejection of reopening an acknowledged batch.

Migration locks follow state, run, discovery order with a five-second lock timeout.
Existing pending destinations are moved to awaiting_verification and operational
ownership is released. Any still-running source/retry run for them is sealed without
crash accounting. Historical terminal run records and all discovery contents remain
unchanged. Pre-existing counters are preserved rather than retroactively guessing
which historical attempts should be removed.

## 6. Files created

```text
docs/05-DESTINATION-VERIFICATION-HANDOFF.md
laravel-microservice/app/Domain/LocalContentResearch/DestinationResearchHandoff.php
laravel-microservice/database/migrations/2026_09_07_000006_make_destination_verification_handoff_a_normal_wait.php
laravel-microservice/tests/Feature/DestinationVerificationHandoffTest.php
laravel-microservice/tests/Support/acknowledge_handoff_worker.php
```

## 7. Files modified

```text
laravel-microservice/app/Domain/DestinationIntelligence/ClaimDestinationResearchCycle.php
laravel-microservice/app/Domain/DestinationIntelligence/FindDestinationsDueForResearch.php
laravel-microservice/app/Domain/LocalContentResearch/DiscoverDestinationSourcesAwaitingVerification.php
laravel-microservice/app/Domain/LocalContentResearch/ExecuteDestinationResearch.php
laravel-microservice/app/Domain/LocalContentResearch/RecordDestinationResearchDiscovery.php
laravel-microservice/app/Jobs/ExecuteClaimedDestinationResearch.php
laravel-microservice/app/Models/DestinationResearchDiscovery.php
laravel-microservice/tests/Feature/DestinationSourceDiscoveryIntegrationTest.php
```

The real environment, provider adapter/parser, dependency manifests, Compose setup,
earlier migrations and the original 63 foundation/execution tests are unchanged.

## 8. Concurrency/fencing behavior

Existing transitions still lock destination state before run and enforce the run token,
execution start and unexpired lease. Recording also checks destination, scope, mode,
phase, requested windows and discovery timestamp. Persistence and ownership release
commit together. A rollback retains neither a candidate nor a partially completed run.

Due discovery excludes pending batches. Claims recheck pending output after locking
the state, before expiry/failure accounting. Duplicate queue delivery cannot begin an
already started run. After handoff, stale completion/failure/defer callbacks have no
operational token to act on. Direct database writes also face the handoff constraints.

## 9. Retry-budget behavior

Waiting neither increments nor resets failure_count or consecutive_unsuccessful_cycles.
It sets no retry timer and retains prior actual failure history. Elapsed days and late
job-failure callbacks cannot consume crash retries after a committed handoff. Actual
provider failures and crashes before persistence retain the existing bounded policy.

## 10. Cadence behavior

initial_researched_at, last_researched_at, next_research_at and
last_meaningful_change_at are preserved exactly. Candidate count is never copied to
usableEvidenceCount. Baseline/recent/fallback windows and Mexico-wide eligibility stay
owned by the existing lifecycle. No city-specific production code was added.

## 11. Tests added

Deterministic tests cover normal waiting, retained prior budgets, repeated scheduler
dispatch across 42 days, duplicate delivery during discovery, late callbacks, stale
output, atomic rollback, database commit guards, cadence/counter protection, run and
candidate immutability, pending uniqueness, future-consumer context, concurrent
acknowledgment, and migration of legacy running/deferred/retry-running handoffs.

Existing candidate integration assertions now expect normal waiting instead of a
verification_pending failure/deferral. Automated HTTP remains mocked throughout.
The 25 new cases also exercise simultaneous scheduler claims and preservation of
the exact fallback window/cadence when fallback discovery hands off candidates.

## 12. Exact test results

**Full suite: 161 passed / 776 assertions / 0 failures / 0 errors / 0 skips**, in
**213.95 seconds**. Pre-correction baseline was 136 passed / 587 assertions.

Per-class counts were read from the full run's JUnit output:

| Group | Tests | Assertions | Result |
| --- | ---: | ---: | --- |
| Original execution/foundation suites, unchanged | 63 | 318 | PASS |
| Anthropic provider tests, unchanged | 61 | 176 | PASS |
| Updated candidate integration tests | 12 | 99 | PASS |
| New verification handoff tests | 25 | 183 | PASS |
| Full suite | 161 | 776 | PASS |

Pint's final check passed all 12 changed/new PHP files. The first targeted run had
34 passed / 1 failed / 258 assertions in 71.35 seconds: the database correctly rejected
an incomplete handoff at commit, but the test caught QueryException instead of the
PDOException emitted by commit. The test was corrected, then the full suite above
passed, including the two subsequently added concurrency/fallback cases.

Verification commands actually run included:

```powershell
docker compose exec -T ai-content-api php artisan test --filter='DestinationVerificationHandoffTest|DestinationSourceDiscoveryIntegrationTest'
docker compose exec -T ai-content-api php artisan test --log-junit=storage/logs/handoff-correction-20260907.xml
docker compose exec -T ai-content-api vendor/bin/pint --test app/Domain/LocalContentResearch/DestinationResearchHandoff.php app/Domain/LocalContentResearch/ExecuteDestinationResearch.php app/Domain/LocalContentResearch/DiscoverDestinationSourcesAwaitingVerification.php app/Domain/LocalContentResearch/RecordDestinationResearchDiscovery.php app/Domain/DestinationIntelligence/FindDestinationsDueForResearch.php app/Domain/DestinationIntelligence/ClaimDestinationResearchCycle.php app/Jobs/ExecuteClaimedDestinationResearch.php app/Models/DestinationResearchDiscovery.php database/migrations/2026_09_07_000006_make_destination_verification_handoff_a_normal_wait.php tests/Feature/DestinationSourceDiscoveryIntegrationTest.php tests/Feature/DestinationVerificationHandoffTest.php tests/Support/acknowledge_handoff_worker.php
docker compose exec -T ai-content-api php artisan migrate --pretend
docker compose exec -T ai-content-api php artisan migrate --force
docker compose exec -T ai-content-api php artisan migrate:status
docker compose exec -T ai-content-horizon php artisan horizon:terminate
docker compose exec -T ai-content-api php artisan horizon:status
docker compose exec -T ai-content-api php artisan horizon:supervisors
docker compose top ai-content-scheduler
docker compose logs --tail 8 ai-content-scheduler
docker compose ps
git status --short
git diff --check
```

Read-only PostgreSQL checks inspected constraints, triggers, discovery indexes, all
five public domain table counts, and isolated test-schema cleanup. All public domain
counts were zero; no research/foundation/legacy test schemas remained. No live provider
request ran. JUnit output remains in ignored storage/logs, not the research database.

## 13. Migration status

Migration 000006 was previewed and applied successfully in **320.90 ms**, as **batch 7**.
All **11 migrations are Ran; none are pending**. Earlier migrations 000001-000005 have
not been edited. Database inspection found all 22 constraints across states/runs/
discoveries validated, all five custom triggers enabled, and all three discovery
indexes intact. The handoff constraint trigger is deferrable and initially deferred.

## 14. Horizon status

Horizon was gracefully reloaded and reported **running**. All five supervisors were
running under master `a2afa419a84c-7TTk`: research (PID 10), intelligence (9), generation
(11), enrichment (12), publishing (13). The research queues remain
local-content-research and research-evidence. The publishing supervisor's existence
does not enable automatic publishing.

## 15. Scheduler status

Scheduler PID **10524** remained `php artisan schedule:work`. Logs confirmed an
automatic destinations:dispatch-research execution at **2026-09-07 06:55:12**, completing
with **12s DONE**, after migration application. All five Compose services were running;
PostgreSQL and Redis were healthy. Compose/schedule configuration is unchanged.

## 16. git status --short

The existing staged scaffold and broadly untracked application state predate this
task. No files were staged or committed. git diff --check had no output; it does not
cover the untracked implementation files, which were checked by Pint and the suite.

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

## 17. Known limitations

There is no Evidence Verification worker or verified completion from a handoff yet.
Waiting intentionally has no timeout or failure-budget penalty. Future processing must
have its own ownership/recovery contract and must not reopen the immutable source run.
Historical retry counters are retained; no terminal audit record is rewritten to
erase pre-correction deferrals. The previously observed Anthropic billing/credits issue
is separate from this correction. No live provider call is needed or made for this work.

AUTO PUBLISH remains OFF. ADMIN APPROVAL remains REQUIRED.

## 18. Next SINGLE step

**Research Evidence Verification & Persistence**. That phase has not started.
