# Content automation completion — 23 September 2026

Implemented and exercised on the existing Docker backend at `http://localhost:18000`, branch `fix/source-location-provenance`. This does not deploy or publish articles to the public 9bnb website.

## Current real properties

At the 23 September verification, all eight current source properties have a completed research/evidence/assessment cycle, property-specific SEO context, completed Claude generation, and a current unpublished draft. All eight are `needs_review`, `not_published`, and `up_to_date`. No client review decisions were submitted against these real drafts during verification.

All timestamps below are UTC. `AI detected` is the durable snapshot capture timestamp; the original source update timestamp remains separately exposed in the API.

| Snapshot | Property / destination | AI detected | Research finalized | Request | Draft | Draft generated |
|---|---|---|---|---:|---:|---|
| 18 | Designer villa by Monterrey / Monterrey | Sep 22 10:50:10 | Sep 23 07:31:40 | 12 | 11 | Sep 23 08:07:36 |
| 19 | Designer loft by Cancún / Cancún | Sep 22 11:30:29 | Sep 22 11:41:30 | 5 | 4 | Sep 22 11:59:33 |
| 20 | Bright suite with skyline views / Mexico City | Sep 22 12:39:43 | Sep 22 13:09:02 | 7 | 5 | Sep 22 13:10:07 |
| 21 | Cozy loft steps from Tijuana / Tijuana | Sep 22 12:43:32 | Sep 22 12:56:51 | 6 | 7 | Sep 22 13:32:43 |
| 22 | Designer villa by Guadalajara / Guadalajara | Sep 22 12:47:23 | Sep 23 07:02:33 | 11 | 10 | Sep 23 07:04:52 |
| 23 | Dpto Mezquite / El Marqués | Sep 22 13:02:37 | Sep 22 13:16:49 | 8 | 8 | Sep 22 13:34:56 |
| 24 | Hacienda / El Marqués | Sep 22 13:08:38 | Sep 22 13:16:49 | 9 | 6 | Sep 22 13:19:27 |
| 25 | [DEMO] Capilla de Guadalupe Local Stay / Tepatitlán de Morelos | Sep 22 13:17:22 | Sep 22 13:31:15 | 10 | 9 | Sep 22 13:50:11 |

Snapshot 25 is included because it is one of the supplied current source properties. The historical exclusion is based on `__demo` source identities and `mx/demo/` destination keys, never the display title. Runtime code does not hardcode snapshots 18–25.

**Evidence qualification:** these completed checks each have **zero verified external sources and claims**. Their articles use the recorded property facts. Completion means the verification process finished; it is not evidence that external destination claims were verified. The dashboard explicitly explains this. Property SEO is persisted in `content_property_draft_contexts.seo`; absence from `seo_content_plans` does not mean these properties lack SEO.

## Exhausted evidence recovery

Migration `2026_09_23_080000_authorize_exhausted_evidence_recovery.php` introduces an immutable `destination_evidence_recoveries` event and a unique recovery reference on the next research run.

The domain service and `destinations:recover-exhausted-evidence` command lock the destination state, then the exact discovery and verification. A database guard independently verifies all of the following: exhausted status, matching transient reason, current waiting cycle, immutable provenance relationships, no newer run, no other pending discovery, no active verification attempt, active Mexico destination, and no unrelated assessment/fallback ownership.

The event insertion atomically retires only `discovery.verification_pending` and rearms the operational state as due/deferred. The existing success guards are preserved; narrow additional branches authorize only this exact recorded transition. A normal research claim consumes the recovery once and binds its unique audit identity. It creates a fresh run/discovery/verification with fresh ownership and its normal bounded retry budget. Provider-wide cooldowns still apply.

Eligible fetcher taxonomy: `provider_timeout`, `provider_upstream_unavailable`, `provider_rate_limited`, `source_fetch_unavailable`, plus `provider_invalid_response` (migration `2026_10_23_073000`, a malformed provider tool call) and `lease_expired` (migration `2026_10_28_123000`, our own worker stopped, for example when Docker was stopped mid-verification). Missing credentials/maintenance (`provider_unavailable`), configuration, authentication/billing/request rejection, unsafe/malformed content and missing provenance are excluded.

The old verification, its failure/claim accounting, terminal attempts and old research run are not rewritten. Discovery provenance remains unchanged. The only retired historical field is the explicitly authorized operational pending flag. Recovery records cannot be updated or deleted. Repeating the command returns `recovered:false` without disturbing the newer cycle.

**Guadalajara:** original verification 16 remains `exhausted/provider_timeout`, with lifetime failure count **5** and claim count **9** (not the approximate count in the handover). Recovery event 1 authorized run 39 and verification 20. The fresh cycle completed, and draft 10 was generated normally. Next research: **Sep 26 07:02:33 UTC**.

**Monterrey:** the scheduler had already created run 38 on Sep 23 05:45:34 UTC. Verification 19 completed through normal retry/checkpoint behavior, despite six lifetime fetch failures. No manual recovery/reset was applied. Draft 11 completed normally. Next research: **Sep 26 07:31:40 UTC**.

## API and client workspace

Server API:

```text
GET /api/v1/content-automation/properties?page=1&per_page=25
GET /api/v1/content-automation/properties/{property_public_uuid}
GET /api/v1/content-automation/properties/{property_public_uuid}?version={draft_id}
```

Authentication is `Authorization: Bearer <CONTENT_AUTOMATION_API_TOKEN>`. The configuration defaults to the existing first-party ingestion token when a separate status token is not supplied. This token stays on the server/integration side; it is never embedded in the browser.

The list envelope is `schema:9bnb-content-automation-v1`, `observed_at`, `publishing_enabled:false`, `sla_days`, `summary`, `data`, `pagination`. Pages contain at most 100 records. Summary aggregation streams the same persisted-state projection instead of running per-property lookups.

Each property supplies source identity, public UUID, current snapshot, destination, source update/detection timestamps, latest AI activity, last review timestamp, research and retry times, normalized stage states, SEO completion, latest draft/version/source snapshot, review/publication state, exact snapshot/facts comparison, freshness/SLA age/deadline, safe attention text, and verified-source count (`null` until the current check completes; `0` means no verified sources).

Normalized overall states: `not_started`, `queued`, `researching`, `verifying`, `planning`, `generating`, `ready_for_review`, `approved`, `updating`, `needs_attention`, `overdue`. The backend owns precedence. A human review decision does not advance `last_ai_activity_at`.

Detail adds the selected saved article sections, provider/model, SEO, image URL if an approved listing image is available, source domains, version history and a bounded activity timeline. Every selected version identifies its original property snapshot, its own review decision, whether it is latest, and whether its facts still match the current property. The latest 100 versions are listed; an older known draft remains accessible by its `version` parameter. An old property UUID continues to resolve its current source identity.

Browser routes use independently signed relative URLs and a database access grant:

```text
GET  /content-studio/automation/{grant}
GET  /content-studio/automation/{grant}/data
GET  /content-studio/automation/{grant}/properties/{property}
POST /content-studio/automation/{grant}/properties/{property}/review
```

Only pagination and version selection are excluded from signature validation; they cannot widen grant scope. Grants last 1–168 hours, support read-only access, and can be revoked immediately. Both signature and grant expiry/revocation are checked. Responses are private/no-store/noindex with a restrictive CSP and no-referrer policy. POSTs additionally require CSRF, write permission and throttling. Ownership tokens, verification IDs, raw provider errors, prompts and credentials are not exposed.

Issue a fresh client link from the repository root:

```powershell
docker compose exec -T ai-content-api php artisan content:automation-dashboard --hours=24 --reviewer=9bnb-client
```

Optional read-only access and revocation:

```powershell
docker compose exec -T ai-content-api php artisan content:automation-dashboard --hours=24 --reviewer=auditor --read-only
docker compose exec -T ai-content-api php artisan content:automation-dashboard --revoke=<grant-uuid>
```

Treat the generated link as a private access capability. It expires; a new link is obtained with the same command. The dashboard has summary cards, a paginated property table, saved article review, actual SEO, source explanation, version selection and activity history. It refreshes on load or explicit user action, without a tight polling loop.

## Review and version contracts

Migration `2026_09_23_090000_add_content_automation_review_contract.php` adds access grants, append-only review events, an audited regeneration reference and append-only freshness observations.

Supported actions are `reviewed`, `approved`, `changes_requested`, `regenerate`. The HTTP action requires `draft_id`, `action`, `idempotency_key` (UUID), and notes of 3–2,000 characters for changes/regeneration. The action URL must belong to the same property. The database rechecks current listing, latest unpublished draft, matching property facts, valid write grant, exact snapshot and absence of conflicting active generation. Concurrent regeneration requests create one new request. Stale approvals are refused.

Approvals are projected from review events; immutable `content_drafts.review_status` and article bodies are never updated. Request Changes records feedback. Regenerate separately creates a new bounded generation request and frozen context in the same transaction as its audit event, then the existing scheduler/queue processes it. A deferred database trigger prevents an orphan regeneration event. Only this exact authorized editorial request may regenerate unchanged property facts. Ordinary automatic request uniqueness and provenance checks remain in effect.

Feedback is frozen into the input, checked against the immutable review event by PostgreSQL, and treated by the model as untrusted editorial preferences. It cannot supply new facts or override grounding. No terminal generation is reopened, no budgets are reset, and existing duplicate-content/grounding rules remain active.

A later material property update A → B creates a new snapshot and draft V2 while V1 remains reviewable as history. Photo-only/facts-equivalent updates preserve the article and can refresh approved media. The UI distinguishes exact snapshot equality from unchanged content facts. Historical-version viewing never permits approval of the old version.

## Freshness and scheduling

`CONTENT_AUTOMATION_SLA_DAYS` defaults to **3**, bounded to 1–30 days. UTC is used internally. SLA begins when AI durably receives the current property snapshot, not at an older source timestamp before ingestion.

- `up_to_date`: the latest applicable draft matches current supported property facts; exact snapshot match is reported separately.
- `updating`: newer property facts are actively processing.
- `awaiting_content`: no matching draft and no active stage yet.
- `needs_attention`: a known exhausted/blocked stage or listing pause needs attention.
- `overdue`: current facts lack a matching draft at or after the detection-based deadline, including stalled work.

The normal research cadence remains **3 days after successful finalization**. A seven-day discovery fallback window is not a seven-day retry schedule. The SLA alerts on missing property content; it does not force daily regeneration of unchanged content.

Research dispatch runs every five minutes. Evidence, assessment, finalization, opportunities, SEO and generation run every minute. Freshness observation runs every 15 minutes. Existing overlap/single-server locks remain enabled. The freshness command locks and rereads each property, appending/logging only actual status changes. Recovery remains exceptional/operator-only.

Structured logs include `content.property_detected`, `content.research_cycle_created`, `content.evidence_retry_scheduled`, `content.evidence_exhausted`, `content.evidence_recovery_requested`, `content.draft_generated`, `content.review_recorded`, `content.freshness_changed`. They include safe record identifiers/reason categories, never keys, tokens or full provider payloads.

## Validation and preservation

- Recovery regression: **36 tests / 552 assertions passed**.
- Recovery + automatic-property/client regression: **28 tests / 441 assertions passed**.
- Client workflow/security: **7 tests / 137 assertions passed**, including real two-process regeneration concurrency and the production CSRF middleware path.
- Full suite: **732 tests / 6,221 assertions passed**, zero failures, errors or skips (23 minutes 27 seconds). The subsequent targeted client run covers the final history/status refinements and two additional regression cases added after the broad run.
- Final client regression: **9 tests / 160 assertions passed**, including historical-version review state, human-review versus AI timestamps, recovery attention retirement and terminal superseded-generation reporting. Together with the broad run, all current test cases were exercised.
- Browser: HTTP 200, eight real properties, saved Hacienda article, real review controls, no console errors, no page overflow at 320/390/768/1440px. Missing CSRF → 419; unsigned/tampered links → 403; unauthenticated API → 401. Zero real approvals or regeneration requests submitted by the browser test.
- All **27 changed/new PHP files** passed Pint; JavaScript syntax, `git diff --check` and the production Vite build passed. The existing optional `fontaine` optimization warning does not affect the build or the dashboard's system fonts. Package manifests were not changed.
- Existing nine protected location-provenance files matched their original SHA-256 hashes.
- All **18** previously terminal verification rows, **188** terminal attempts and **9** historical drafts matched their saved hashes after real recovery. New records are additional history.
- A public-schema PostgreSQL custom-format backup was captured before migration at `verification/production-completion/before-recovery.dump`.
- No database reset, recreation, destructive data cleanup, trigger disabling, fabricated evidence, or public website publishing occurred.

Horizon and scheduler remain running; failed jobs are zero. The existing Horizon `maxTime=3600` rotation had already started workers after the generation-code edits, confirmed by process ages. No manual worker/container restart was required. An automatic approval rejection of a proposed reload therefore left no deployment blocker. Google Places remains **OFF**, authenticated first-party location provenance remains active, and automatic publishing remains **OFF**.

The aggregate operator status still includes one historical exhausted generation and an expired inventory scope for destination 12 (`mx/demo/el-marques-20260917-v7`). These belong to preserved older work, not the eight current properties or their destination IDs 13–19. No current provider failure blocks the eight completed drafts.

## Independent verification

Run from the repository root:

```powershell
docker compose exec -T ai-content-api php artisan content:automation-status
docker compose exec -T ai-content-api php artisan content:property-status
docker compose exec -T ai-content-api php artisan horizon:status
docker compose exec -T ai-content-api php artisan schedule:list
docker compose exec -T ai-content-api php artisan migrate:status
docker compose exec -T ai-content-api php artisan content:monitor-freshness
```

The completed Guadalajara recovery can be replayed safely to verify idempotence; it must report `recovered:false` and current successful state:

```powershell
docker compose exec -T ai-content-api php artisan destinations:recover-exhausted-evidence 16 --actor=operator:verification
```

Tests run in dedicated `research_test_*` PostgreSQL schemas, not by resetting the public/staging database:

```powershell
docker compose exec -T ai-content-api php -d memory_limit=512M vendor/bin/phpunit --filter 'ExhaustedEvidenceRecoveryTest|ContentAutomationClientTest|AutomaticPropertyDraftTest'
docker compose exec -T ai-content-api php -d memory_limit=512M vendor/bin/phpunit
node --check laravel-microservice/public/content-studio/automation.js
```

Production asset build from `laravel-microservice`:

```powershell
npm.cmd run build
```

Audit artifacts include the safe before/after state snapshots, protected-file and immutable-history comparisons, recovery command results, JUnit files under `laravel-microservice/storage/logs/production-*.xml`, and desktop/mobile screenshots under `verification/production-completion/browser/`.

## Implementation files

New migrations: the two `2026_09_23_*` migrations described above.

New backend files:

- `app/Domain/ResearchEvidence/RecoverExhaustedEvidence.php`
- `app/Domain/ContentAutomation/PropertyContentStatus.php`
- `app/Domain/ContentAutomation/ReviewPropertyDraft.php`
- `app/Console/Commands/RecoverExhaustedEvidence.php`
- `app/Console/Commands/ContentAutomationDashboard.php`
- `app/Console/Commands/ContentPropertyStatus.php`
- `app/Console/Commands/MonitorContentFreshness.php`
- `app/Http/Controllers/ContentAutomationController.php`
- `app/Http/Middleware/AuthenticateContentAutomation.php`
- `app/Http/Middleware/RequireContentStudioGrant.php`
- `config/content_automation.php`

New UI: `resources/views/content-studio/automation.blade.php`, `public/content-studio/automation.js`, `public/content-studio/automation.css`.

New tests: `tests/Feature/ExhaustedEvidenceRecoveryTest.php`, `tests/Feature/ContentAutomationClientTest.php`, and isolated-process helpers `tests/Support/recover_evidence_worker.php`, `tests/Support/review_property_worker.php`.

The repeatable browser audit is `verification/tools/check-content-automation.cjs`, accepting a UTF-8 access-command JSON file and an output directory; it requires Playwright on the Node module path. It performs only reads and deliberately invalid security requests against the real properties.

Existing files extended: `ContentAutomationStatus`, `ClaimDestinationResearchCycle`, `FinishEvidenceVerificationAttempt`, `BuildContentGenerationInput`, `PersistContentDraft`, `AnthropicContentDraftGenerator`, `PropertySnapshot`, and the API/web/console route files. None of the user's protected location-provenance changes were edited.
