# Destination Research-Cycle Execution Contract

**9BNB AI Content Intelligence Platform — Blog & Destination Automation**

**AUTO PUBLISH = OFF. ADMIN APPROVAL = REQUIRED.** Research evidence never authorizes
content publication. This phase adds operational research orchestration only.

## Original execution-pass baseline (historical)

The two preceding foundation migrations were independently applied before this task.
Their previous lock blocker is resolved. Initial inspection found no execution actions,
research-run table, research jobs, provider boundary, or scheduler entry. Existing property
normalization/storage, PostGIS expressions/indexes, policy, queue groups, and timeouts
were retained. No packages or Docker/Horizon configuration changes were required.

The repository still consists largely of untracked application files and staged
scaffolding. No files were staged, committed, reset or deleted. The staged/deleted
`laravel-microservice/.gitkeep` predates this work; ordinary diff statistics exclude
untracked source files. The initial automatic approval credit rejection was resolved
on a subsequent approved read-only Docker verification; it was not bypassed.

## Operational flow

```text
Dedicated Docker ai-content-scheduler runs php artisan schedule:work
  -> every five minutes: destinations:dispatch-research
  -> find at most 100 due lifecycle state IDs, ordered by due time and ID
  -> recheck eligibility under PostgreSQL FOR UPDATE SKIP LOCKED
  -> claim state and persist research-run record in one transaction
  -> commit, then dispatch ExecuteClaimedDestinationResearch on Redis/local-content-research
  -> atomically mark execution started (only once per run)
  -> ExecuteDestinationResearch contract, explicit scope/mode/phase and run token
  -> unbounded baseline context or exact recent-change window
  -> optional policy-qualified fallback, same run token and original window end
  -> fenced success / failure / deferral
  -> preserve run audit and update independent cadence/retry state
```

The local Docker scheduler runs in the dedicated `ai-content-scheduler` service using
`php artisan schedule:work`. It shares the application mount and Redis cache with the
API and Horizon. Production deployment must also provide a scheduler process.
`withoutOverlapping(10)` prevents dispatcher overlap; `onOneServer()` uses the shared
cache to coordinate scheduler hosts. Database claims remain authoritative even when
the command is manually invoked concurrently. Configure a shared cache in production.

Polling frequency is five minutes, not research frequency. Successful research is
eligible three days after completion. The dispatcher processes one bounded batch per
poll so an outage cannot create an unbounded dispatch burst. Additional due destinations
remain eligible for later polls. Ordering uses persisted due/retry/lease times with ID
as a deterministic tie breaker; database queries do not load all destinations.

## Mexico-wide enrollment and eligibility

Only destinations with persisted `country_code = MX` and `status = active` participate.
There are no city allowlists, coordinates or city switches in production domain logic.
New destinations participate once the upstream destination workflow enrolls them by
creating their unique DestinationResearchState. Enrollment and destination resolution
remain upstream responsibilities; this scheduler does not guess destinations.

Rules:

- Pending first cycle: no initial success and no future next_research_at restriction.
- Recurring: previous successful state, initial success present, next_research_at <= now.
- Failed/deferred: retry_at <= now and fewer than five consecutive unsuccessful cycles.
- Running: valid leases are excluded; expired or missing leases can be recovered.
- Inactive/non-Mexico: excluded until scope/activation changes; no new provider work.
- Exhausted retry budget: retry_at remains null and requires operator investigation.

Research cadence uses destination intelligence age. A newly added property neither
resets destination age nor triggers additional destination research. Future evidence
fan-out/content freshness must assess individual properties downstream.

## Claims, leases, delivery and recovery

One unique lifecycle state exists per destination. Claiming locks that row using
`FOR UPDATE SKIP LOCKED` and rechecks all due/scope conditions inside the transaction.
A claim creates a UUID run token, a 900-second lease and a run audit record. The database
also enforces one running run per destination and unique non-null state tokens.

The 900-second lease includes queue wait and the 300-second job budget. A job waiting
beyond its lease becomes inert; the next dispatcher recovers it. Lease renewal is not
implemented. Queue capacity must keep ordinary waits below the lease budget. Job retries
are explicitly one, overriding the supervisor retry count for this job. The Redis
retry_after remains 360 seconds. Primary plus fallback share the same 300-second job
budget; future adapters must fit both requests within it using bounded network timeouts.

Execution start is persisted once under the state/run locks. Duplicate deliveries of
the same token cannot invoke the executor again, including duplicates before completion.
Completion, failure, deferral and fallback check both active token ownership and lease
expiry. Lock-wait elapsed time is included in the lease check. All transitions lock
state before run and commit both updates together. A rejected transition returns false;
it cannot overwrite a replacement worker's state or terminal run.

On expired-lease recovery, the old running audit is sealed `expired`, the unsuccessful
and failure counts increase, and a fresh claim gets a new token/window. The old token
is fenced out. After the fifth unsuccessful cycle, recovery seals the old run and parks
the state as failed without making another claim. Legacy running states from before
run-history support can be recovered even if no old run record exists; unavailable
historical provider details are not invented.

Dispatch occurs after the claim transaction commits. Redis failure records a fenced
failure and stops the current batch. A delivered job from an ambiguous dispatch is
fenced if failure won the race; if it already executed, completion fencing resolves
the race. A process crash between commit and dispatch is recovered by lease expiry.
This is lease-based recovery, not a transactional outbox or exactly-once external API
guarantee. The token prevents stale database completion; it cannot cancel a remote
provider operation already in flight. A future provider should honor run context and
idempotency where supported.

## Outcomes and retries

Successful result objects describe already-verified, deduplicated NEW usable evidence.
The execution layer validates shape and bounds, not the truth of evidence. Results must
explicitly declare `meaningfulChangeDetected`: true records `succeeded_changed`; false
records `succeeded_no_change`, including positive evidence without meaningful change.
Zero usable evidence cannot claim meaningful change.
This is a research outcome, not a decision to generate or publish an article.

Both successes set last_researched_at, initialize initial_researched_at only once,
schedule completion +3 days through the existing policy, clear active ownership,
and reset operational failure/retry counts. No-change preserves last_meaningful_change_at.
Neither success edits property snapshots or content.

Failed execution records failed_at and increments failure_count. Deferral is distinct
and does not increment failure_count. During deferral, failed_at retains the timestamp
of the last actual failure since the last success; failure_code describes the current
unsuccessful outcome. Run history retains each failure and deferral separately.
Both increment consecutive_unsuccessful_cycles,
clear ownership and preserve all successful-research/cadence timestamps. Failures retry
after 60, 300, 900 and 3600 seconds; the fifth unsuccessful cycle has no automatic retry.
Deferrals request a delay clamped to 60–86400 seconds, default 3600, and share the same
five-cycle stop. Crashes count toward this shared cap to prevent endless lease stealing.

Operator rearming after the underlying cause is corrected is a future admin operation:
reset the consecutive unsuccessful budget and deliberately set retry_at. Do not edit
terminal research runs or change successful timestamps to rearm work. No automatic
reset of an exhausted budget is performed by this implementation.

## Primary and conditional fallback

Initial research requests explicit baseline scope: no start-date cutoff, with the
cycle start as an as-of anchor for current/evergreen destination context. It is not
a recent-change scan and does not impose an arbitrary lookback. The unchanged
DetermineDestinationResearchWindow policy controls recurring three-day windows,
conditional seven-day fallback windows, and successful completion +3-day cadence.
Retry/recovery keeps baseline scope until initial success; afterward it uses
recent_changes scope with a fresh window anchored at the replacement claim time.

The job always attempts fallback when the existing policy permits it: successful empty
primary, initial destination intelligence at least seven days old at cycle start.
It records the primary count/provider and immutable fallback window before invoking
the fallback executor. Both windows end at the original cycle start. `executed` records
the fallback attempt; success/failure is determined by the final run status.

Under seven days, positive primary evidence, and failed/unknown primary results never
trigger fallback. A fallback failure preserves the successful primary observation in
the audit but fails the cycle; it does not advance successful cadence. Direct success
completion without requesting an otherwise eligible fallback is permitted by the
business rule's MAY; the state then records fallback_status=eligible, not executed.

## Run history and schema safety

Migration `2026_09_06_000003_create_destination_research_runs_table.php` created the audit.
Forward correction `2026_09_06_000004_distinguish_research_baseline_and_meaningful_change.php`
adds explicit scope, permits null baseline starts, separates meaningful change from
evidence count, and extends immutable claim identity to scope. Existing bounded runs
retain `recent_changes` scope and every original field; historical initial runs are not
relabeled as baselines. New claims must explicitly supply scope (no database default).
No already-applied migration is edited. Five-second migration lock timeout bounds
blocking. Both migrations are forward-only to protect audit retention.

Run history stores immutable destination/token/mode/scope, requested primary window and
claim time; one-time execution start; optional fallback request and primary result;
terminal time/status, usable counts/change flag, provider identifiers, bounded opaque
evidence references, and bounded reason fields. There is no evidence body/schema,
raw provider response, exception text, key, header or credential persistence.

Database checks constrain status, modes, counts, window relationships and successful
versus failed outcomes. A partial unique index enforces one running run per destination.
Foreign keys restrict deletion of destinations with audit history. PostgreSQL triggers
prevent changes to claim identity/windows and previously recorded execution/fallback
requests; all terminal rows are immutable and row deletion is rejected. Running rows
must remain mutable for the one-time completion transition. Administrative SQL with
schema-owner privileges is outside application immutability guarantees.

## Provider boundary and safety

ExecuteDestinationResearch receives destination and runToken plus explicit cycleMode
(initial/recurring/retry/recovery), researchScope (baseline/recent_changes), windowType
(primary/fallback), nullable windowStartedAt and required windowEndedAt. Baseline is
primary-only with a null start; recent_changes requires ordered start/end boundaries.
DestinationResearchResult requires usableEvidenceCount, meaningfulChangeDetected,
provider and optional bounded opaque evidenceReferences. Providers can
raise DestinationResearchDeferred for quota/configuration/maintenance issues; other
exceptions result in generic failure without storing exception details.

Handled provider failures/deferments return normally from the queue handler, so Horizon
may show the delivery as completed while the research run is failed/deferred. Use run
status for research outcome monitoring. Unhandled job failures/timeouts also invoke
the fenced failed-job callback; crashes remain recoverable through lease expiry.

The installed implementation is UnavailableDestinationResearchExecutor. It always
defers with provider_unavailable. Real Claude/Web Fetch/Google Places are NOT operational.
No research results are invented in production. Synthetic results exist exclusively
in tests and the explicitly rolled-back verification script.

## Verification commands

```text
docker compose exec -T ai-content-api php artisan test --filter=DestinationResearchExecutionTest
docker compose exec -T ai-content-api php artisan test
docker compose exec -T ai-content-api php artisan migrate --pretend
docker compose exec -T ai-content-api php artisan migrate --force
docker compose exec -T ai-content-api php tests/Support/verify_research_execution.php
docker compose exec -T ai-content-api php tests/Support/verify_foundation.php
docker compose exec -T ai-content-api php artisan schedule:list
docker compose exec -T ai-content-api php artisan destinations:dispatch-research
docker compose exec -T ai-content-api php artisan horizon:status
docker compose exec -T ai-content-api php artisan horizon:supervisors
```

Tests use the existing isolated PostgreSQL/PostGIS schema strategy. Each execution test
creates its own research_test_<hex> schema and removes only that schema afterward.
Property tests retain their existing isolation and remain unchanged. No migrate:fresh,
database reset, truncation or history deletion is used. The runtime simulation wraps
its fixture claims/completions/recovery in a transaction and always rolls it back.

### Original execution-pass results (historical)

Current correction-pass verification and file inventory are recorded in
[03-DESTINATION-RESEARCH-CORRECTIONS.md](03-DESTINATION-RESEARCH-CORRECTIONS.md).

- New migration applied successfully as batch 4; preceding foundation migrations
  were already batch 3. No migrations remain intentionally pending for this phase.
- PostgreSQL inspection confirmed unique active tokens, one running run per destination,
  operational/audit indexes, validated run constraints, and enabled history trigger.
- Runtime rollback simulation passed due -> claim -> audited no-change success -> +3 days.
- Runtime rollback simulation passed expiry -> recovery -> stale-token completion rejection.
- After rollback, development destinations, snapshots, lifecycle states and run counts
  were all zero, matching pre-task domain counts. No verification fixtures persisted.
- `schedule:list` displays `*/5 * * * * destinations:dispatch-research`.
- Dispatcher command safely reported zero dispatched runs on empty destination data.
- Shared cache and queue are configured as Redis; retry_after remains 360 seconds.
- Syntax verification passed for 26 files (25 task PHP files plus the unchanged policy).
  The final claim-result edit also passed a separate PHP syntax check.
- Pint passed all 25 task PHP files; final changed files are checked separately.
- Final targeted execution suite: 21 tests passed, 151 assertions, no failures/skips.
- Final full suite: **51 tests passed, 232 assertions, 0 failures, 0 skips**, 174.62 seconds.
  All original 30 foundation tests remain included and unchanged.
- Horizon was gracefully restarted from its dedicated container; restart count became
  1, with new start time 2026-09-06T11:24:53.948298474Z. All five supervisors were then
  confirmed running. The API container has no local Horizon master to terminate.
- No city-specific production-domain references were found in the application scan.

## Task file inventory

Created (paths relative to the repository root):

```text
docs/02-DESTINATION-RESEARCH-EXECUTION.md
laravel-microservice/app/Domain/DestinationIntelligence/FindDestinationsDueForResearch.php
laravel-microservice/app/Domain/DestinationIntelligence/ClaimDestinationResearchCycle.php
laravel-microservice/app/Domain/DestinationIntelligence/UpdateOwnedDestinationResearchCycle.php
laravel-microservice/app/Domain/DestinationIntelligence/BeginDestinationResearchExecution.php
laravel-microservice/app/Domain/DestinationIntelligence/BeginDestinationResearchFallback.php
laravel-microservice/app/Domain/DestinationIntelligence/CompleteDestinationResearchCycle.php
laravel-microservice/app/Domain/DestinationIntelligence/FailDestinationResearchCycle.php
laravel-microservice/app/Domain/DestinationIntelligence/DeferDestinationResearchCycle.php
laravel-microservice/app/Domain/DestinationIntelligence/ScheduleDestinationResearchRetry.php
laravel-microservice/app/Domain/DestinationIntelligence/DispatchDueDestinationResearch.php
laravel-microservice/app/Domain/LocalContentResearch/ExecuteDestinationResearch.php
laravel-microservice/app/Domain/LocalContentResearch/DestinationResearchRequest.php
laravel-microservice/app/Domain/LocalContentResearch/DestinationResearchResult.php
laravel-microservice/app/Domain/LocalContentResearch/DestinationResearchDeferred.php
laravel-microservice/app/Domain/LocalContentResearch/UnavailableDestinationResearchExecutor.php
laravel-microservice/app/Models/DestinationResearchRun.php
laravel-microservice/app/Jobs/ExecuteClaimedDestinationResearch.php
laravel-microservice/database/migrations/2026_09_06_000003_create_destination_research_runs_table.php
laravel-microservice/tests/Feature/DestinationResearchExecutionTest.php
laravel-microservice/tests/Support/UsesResearchTestSchema.php
laravel-microservice/tests/Support/claim_research_worker.php
laravel-microservice/tests/Support/verify_research_execution.php
```

Modified existing files:

```text
README.md
laravel-microservice/app/Models/DestinationResearchState.php
laravel-microservice/app/Providers/AppServiceProvider.php
laravel-microservice/routes/console.php
```

DestinationIntelligence owns scheduling, claims, fencing and lifecycle transitions.
LocalContentResearch owns the executor request/result/deferral boundary. Jobs contains
the queue delivery adapter. Models/migrations own persistence, tests own isolated
fixtures and worker simulations, and docs owns the operational contract/report.

## Deferred work and next single step

Provider integrations, evidence verification/deduplication/persistence, opportunity
planning, content generation, media/linking/quality, admin workspace, secure publisher,
analytics, and property-specific evidence relevance remain deferred. No content or
publishing path was added.

Next single step: implement a real destination web-research adapter behind
ExecuteDestinationResearch with explicit source provenance and bounded network behavior,
after independent review of this execution contract. Do not count unverified discovery
results as verified usable evidence.
