# 9BNB backend: developer verification report

**Updated: 5 December 2026 · Local Docker backend · Easy-English handoff**

**Result: the MySQL migration is complete locally. Full production sign-off is still pending.**

This report updates the earlier developer-fix review after the MySQL work. It replaces that review's “MySQL incomplete” and “local port bindings not applied” findings. Other open findings remain open unless explicitly marked complete below. Website integration and publishing are excluded by agreement.

## 1. What is complete now

- **MySQL 8.0.46 is the active database.** The API, Horizon worker and scheduler were restarted successfully against it. PostgreSQL is stopped; its original volume is retained for rollback.
- **All historical data was checked:** 91 source tables and 15,627 rows. The import compared every source value and ID, and verification passed again after MySQL restarted.
- **Content history is preserved:** 42 drafts, 33 property-draft review events and zero published drafts. These are existing records, not new articles produced by this migration. Two old failed-job records were retained.
- **Tests passed:** 1,145 current application tests with 11,404 assertions; zero skipped current tests. Five separate prototype regression tests also passed, with 20 assertions.
- **Backup and local restore passed:** a fresh MySQL backup was restored into a separate validation database. The canonical SQL dump checksum matched, data constraints passed and release guards were installed.
- **Local access is restricted:** the API binds to localhost on port 18000; Redis binds to localhost on 16379. MySQL has no published host port. The old PostgreSQL service is stopped.
- **Agreed behaviour is preserved:** the three-day research cadence, seven-day fallback search window, automatic topic selection, existing business flags and unpublished content history were not changed.

## 2. What is not working yet

**The saved Anthropic credential was rejected with HTTP 401 / `authentication_error` on 5 December at 15:50 Asia/Dubai.** This was one unpaid models-list request; no paid generation was triggered for the verification. The migration did not change the provider key. New AI research and writing cannot be accepted as working until provider access is restored and an actual successful run is checked.

Mexico City verification **#186** and El Marqués verification **#190** also remain exhausted. Replacing the key does not itself recover those records. They need investigation and the existing audited recovery process.

The local web health endpoint and login page returned HTTP 200, the protected dashboard redirected to login, Horizon was running and the scheduler heartbeat was healthy at the 15:47 check. **Healthy services do not prove successful AI output.** No remote production server has been deployed.

<!-- page -->

## 3. Developer requirements: core backend

The numbers below follow the earlier independent verification report. “Verified” means the code and stated tests support the result; it does not mean remote production approval.

| Item | Current result | Plain-English explanation |
| --- | --- | --- |
| 1. Move to MySQL 8 | Complete locally | The five-table prototype is replaced by the full native schema, application queries, data guards, historical import and MySQL deployment configuration. Local cutover and full current test coverage passed. |
| 2. Handle blank model settings | Verified | Model settings are centralised, blank values fall back and generation policy validates settings. A valid model name still needs access through the provider account. |
| 3. Retry general research safely | Verified improvement | Configuration/provider deferrals use increasing waits, capped at 24 hours. Maintenance checks and audited recovery exist. Worker crashes or lost leases can still require an operator. |
| 4. Keep source/provider outages from blocking a destination | Partial | A repeatedly failing source can be rejected so checking continues. However, 12 consecutive operational failures can still exhaust verification. The two current exhausted destinations remain unresolved. |
| 5. Correct missing Mexican states | Verified | All 32 states and aliases are supported. Missing state can be added with an audit record; a contradictory state is rejected. All seven current destinations have states. |
| 6. Trusted proxies and Studio request limits | Code verified | Explicit trusted proxies and per-editor/per-grant limits are implemented and tested. Actual proxy behaviour must still be verified on the approved production host. |
| 7. Backups, encryption and off-host restore | Local restore verified; off-host pending | The active production backup format includes the data, exact release SQL and checksums. Restore to a new isolated database passed. Encrypted off-host storage and an off-host restore have not been demonstrated. Older encryption/S3 scripts are prototype tools. |
| 8. Configurable model behaviour | Partial | Thinking, effort and token settings are configurable; returned model IDs are recorded. The developer-requested model upgrade has no successful live-call proof in this verification because API access is rejected. |

## 4. MySQL rules the developer must preserve

MySQL does not support PostgreSQL's deferred constraint triggers. The registered **`ContentMySqlConnection`** checks cross-row rules before commit and rolls back invalid changes. Every application writer must use that connection. Raw PDO, manual SQL or another driver can bypass those checks. Committed rows in `app_deferred_contract_checks` indicate a bypass; the verified count was zero.

Runtime database users cannot change the schema. Migration, backup and administrator credentials must remain separate from the API, scheduler and Horizon. Geography uses native WGS84 points and ellipsoidal distance; the existing 10 km policy was tested, including its boundary.

<!-- page -->

## 5. Developer requirements: operations and access

| Item | Current result | Plain-English explanation |
| --- | --- | --- |
| 9. Control AI spending and retries | Partial | Shared call limits and concurrent reservations are tested. Token estimates are not a strict cost ceiling: the earlier ledger audit found 357 of 632 successful calls exceeded reservations, by up to 92,391 tokens. Unknown usage can settle as zero. This was not fixed by MySQL migration. |
| 10. Reduce repeated paragraph checks | Partial | Default concurrency is three per verifier, and a throttled paragraph is retried separately. This is not a global three-call limit across workers. Whole-job retry reuse and batching remain incomplete. |
| 11. Detect blocked automation | Partial | Readiness reports useful alerts, but can return `ready: true` and exit 0 while API access is rejected and verification is exhausted. Monitoring must inspect alerts; the boolean alone is not a production gate. |
| 12. Revoke preview access | Verified | Revoking a Studio access grant invalidates previews tied to that grant. Separately issued command-line signed links keep their own expiry behaviour. |
| 13. Equalise failed-login timing | Needs verification | A dummy password check exists, but the earlier review found it outside Laravel's timed login block for unknown users. Equivalent timing has not been measured or proven; the migration did not change this code. |
| 14. Bind local ports to localhost | Applied and verified | The running API and Redis now bind to 127.0.0.1; MySQL publishes no host port. The old PostgreSQL service is stopped. This closes the earlier configuration-versus-runtime mismatch. |
| 15. Fair dispatch across destinations | Verified | Dispatch avoids already-busy destinations and limits repeatedly selecting the same destination. Relevant tests passed. |
| 16. Fix old failing tests | Current suite passed | 1,145 native application tests and five retained prototype tests passed. Twelve historical PostgreSQL-only DDL replay cases are explicitly excluded, not counted as MySQL passes. Use the original PostgreSQL release for those historical replays. |
| 17. Keep scope and schedules | Preserved | The three-day cadence and seven-day fallback search window are unchanged. Topic selection remains automatic. Website integration and live publishing remain outside this work. |

## 6. What passing tests do and do not prove

The tests cover current application behaviour, database rules, ownership/leases, evidence handling, budgets, geography, content history and import safety. Some tests deliberately verify the existing bounded-exhaustion behaviour; passing those tests does not close the operational limitation in item 4.

The earlier independent review ran 188 focused tests with 1,856 assertions. That is a separate historical check and must not be added to the current full-suite count. No fresh paid AI article was generated for this verification. A successful login with the user's password, live model compatibility, off-host restore and several days of unattended production output were not demonstrated here.

<!-- page -->

## 7. Next actions and acceptance evidence

1. **Operator: restore provider access.** Save a valid Anthropic credential privately, refresh the affected runtime configuration and verify access without logging the key. Then record a successful controlled research/article run with its source dates, article ID, title and unpublished content.
2. **Backend developer: recover blocked work safely.** Inspect Mexico City #186 and El Marqués #190; use audited recovery where eligible. Keep the original drafts and failure history. Do not bulk-reset jobs or run blanket queue retries.
3. **Backend developer: close operational gaps.** Separate temporary provider failures from source failures, prevent indefinite destination blocking, and make active blockers produce an unambiguous monitoring failure. Verify outage and recovery behaviour with regression tests.
4. **Backend developer: close cost and efficiency gaps.** Handle usage above the reservation and unknown usage conservatively; define and test the actual spend limit. Add bounded global concurrency or reusable paragraph checks where appropriate.
5. **Backend developer: verify access and model behaviour.** Measure known/unknown-account login timing, test the final proxy configuration and record a successful call using the intended model and settings.
6. **Deployment owner: finish production hosting.** Provide the approved always-on server, HTTPS, external alerts and encrypted off-host backup destination. Perform an off-host restore and retain at least seven real days of automation audit results before full production sign-off.

## 8. Handoff references and rollback

| Reference | Purpose |
| --- | --- |
| GitHub target: `ai-content-automation-backend` | `Corp9bnb/staging_9bnb`. Update the existing branch without a force-push; no remote deployment is implied. |
| Commit `c1f20d0` | Full native MySQL implementation, tests, import tooling and deployment changes. |
| Commit `49fda5c` | Verified local cutover record and retained PostgreSQL rollback setup. |
| `docs/30-MYSQL-MIGRATION-STATUS.md` | Detailed schema, migration, test and local-runtime verification. |
| `deployment/production/RUNBOOK.md` | Installation, migration, backups, restore and rollback operations. |
| `verification/tools/mysql-migration/build.cjs` | Rebuilds schema artifacts from the retained schema-only source. |

The pre-cutover PostgreSQL code revision is `a6a6af2514c9a043cac3566488ddfa542f499058`. The original database volume and protected source archives remain local. A compatible PostgreSQL runtime was rebuilt and boot/read-tested because the original image metadata was unavailable; it is not claimed to be the identical original image.

**Rollback after new MySQL writes requires reconciliation.** Merely pointing the application back at PostgreSQL would omit those new changes. Do not use destructive reset or volume deletion commands as a rollback method.

The verified backup was `content-20261205T114228Z.tar.gz`, restored into `9bnb_restore_cutover_20261205` on a separate validation server. Source snapshot SHA-256: `fe2f100b2193e8fa313a9c4ea21388d60d59809bed7e0645f8e9f3ac9da00b2e`. Test/smoke containers were removed without deleting their retained data/backup volumes.

**GitHub publication:** publish the reviewed current files as one commit on the existing remote branch, without adding intermediate local history. A legacy PostgreSQL password already exists in older remote commits. **Rotate that credential:** removing it from current files does not remove the earlier exposure. Keep environment files, database exports and full private evidence excluded. Source commit IDs above refer to the retained local history on `fix/review-backend-hardening`. This handoff is not security certification or confirmation of remote deployment.
