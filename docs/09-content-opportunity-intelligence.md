# Content Opportunity Intelligence

Implemented against the existing Laravel/PostgreSQL/PostGIS/Redis/Horizon working tree on 2026-09-08. This phase evaluates exact completed research finalizations and records immutable, evidence-bound create/update opportunities or a truthful no-action evaluation. It does not produce content or publishing payloads.

The final hardening allows distinct article subjects in one evaluation, removes CMS URLs from model inputs, and rejects conflicting source-observation replays. Verification is complete: the full Laravel suite passes with **456 tests, 3,535 assertions and zero failures/errors**, and all 13 affected PHP files pass Pint. Exact regression results are recorded in sections 19–25. The implementation uses the existing `content-planning` Horizon queue. Automatic dispatch defaults to disabled; no paid provider call, CMS synchronization, CMS write, publishing, or approval bypass was performed.

## 1. Files created

All paths below are relative to `laravel-microservice/`, except this report. The implementation now contains 40 new PHP source/test files and this report. Sections 24 and 25 separately list the previous audit correction and final hardening changes.

```text
app/Domain/ContentOpportunity/BuildContentOpportunityInput.php
app/Domain/ContentOpportunity/ClaimContentOpportunity.php
app/Domain/ContentOpportunity/ClassifyContentOpportunity.php
app/Domain/ContentOpportunity/ContentOpportunityOwnership.php
app/Domain/ContentOpportunity/DispatchContentOpportunity.php
app/Domain/ContentOpportunity/EvaluateContentOpportunity.php
app/Domain/ContentOpportunity/FinishContentOpportunityAttempt.php
app/Domain/ContentOpportunity/OpportunityClassification.php
app/Domain/ContentOpportunity/OpportunityInput.php
app/Domain/ContentOpportunity/OpportunityUnavailable.php
app/Domain/ContentOpportunity/OwnedContentOpportunity.php
app/Domain/ContentOpportunity/PersistContentOpportunity.php
app/Domain/ContentOpportunity/RecordAuthoritativeContentInventory.php
app/Domain/ContentOpportunity/ValidateContentOpportunityResponse.php
app/Infrastructure/Anthropic/AnthropicContentOpportunityClassifier.php
app/Jobs/EvaluateClaimedContentOpportunity.php
app/Models/ContentInventoryItem.php
app/Models/ContentInventoryScope.php
app/Models/ContentInventorySnapshot.php
app/Models/ContentOpportunity.php
app/Models/ContentOpportunityAttempt.php
app/Models/ContentOpportunityEvaluation.php
app/Models/ContentOpportunityEvidence.php
app/Models/ContentOpportunityInput.php
config/content_opportunity.php
database/migrations/2026_09_08_000016_create_authoritative_content_inventory.php
database/migrations/2026_09_08_000017_create_content_opportunity_evaluations.php
database/migrations/2026_09_08_000018_bind_atomic_content_opportunity_decisions.php
tests/Feature/ContentOpportunityConcurrencyTest.php
tests/Feature/ContentOpportunityDatabaseTest.php
tests/Feature/ContentOpportunityDeduplicationTest.php
tests/Feature/ContentOpportunityDurabilityTest.php
tests/Feature/ContentOpportunityEngineTest.php
tests/Feature/ContentOpportunityInventoryTest.php
tests/Feature/ContentOpportunityInventoryReplayTest.php
tests/Feature/ContentOpportunityOwnershipTest.php
tests/Feature/ContentOpportunityProviderTest.php
tests/Unit/ContentOpportunityResponseTest.php
tests/Support/ContentOpportunityFixtures.php
tests/Support/content_opportunity_worker.php
../docs/09-content-opportunity-intelligence.md
```

Ignored verification artifacts live under `storage/logs/`: the `content-opportunity-*.xml` JUnit reports, `opportunity-applied-migration-hashes.json`, and `opportunity-php-files.json`.

## 2. Files modified

- `app/Providers/AppServiceProvider.php`: binds the opportunity classifier to the Anthropic implementation.
- `routes/console.php`: adds the bounded, minutely `content:dispatch-opportunities` command.
- `.env.example`: documents activation, provider/model override, timeouts, size/count limits and inventory freshness. Real credentials and the real `.env` were not changed.

No existing research/evidence service, model, test, Horizon configuration or applied migration was edited. The 17 pre-existing `2026*` migration files, including numbered migrations 000001–000015, retain their captured SHA-256 hashes.

## 3. Forward migrations

`000016` adds authoritative inventory scopes, immutable snapshots/items and atomic snapshot sealing. Its corrected scope constraint requires `locale IS NULL`, meaning complete all-locale coverage. `000017` adds evaluations, independent attempts, immutable inputs, opportunities and evidence bindings. Its corrected historical/FIFO predicate and unique running-destination index replace research-pointer currentness; guide/page/FAQ create reservations are unique by destination/type. `000018` adds canonical input construction and provenance/atomic-completion guards, including historical completion, FAQ reservation and exact item-locale validation. These three migrations remain unapplied operationally and were corrected directly. No existing research constraint is replaced or weakened.

Final hardening changes only `000016` and `000018`; `000017` retains the verified FIFO, ownership and singleton constraints. `000016` shares exact item fingerprint normalization with an order-independent batch fingerprint for source-version replay validation. `000018` omits candidate canonical URLs, canonicalizes subjects as sorted distinct claim hashes, and permits article CREATE rows with distinct subject fingerprints while retaining exact UPDATE-target and singleton protection.

The two routines that read `research_scope` use stable PL/pgSQL functions so SQL relation/column resolution occurs when invoked. This preserves the existing legacy-correction replay test that installs later routines before adding that historical column. Actual evaluation still requires the completed schema and fails closed otherwise; no fixture or legacy migration was weakened.

Each migration is transactional and uses a five-second lock timeout. `down()` deliberately refuses destructive audit removal. Before rollout, take the normal verified backup; after populated deployment, use a reviewed forward repair or backup restoration, not trigger disabling or deleting opportunity audit.

## 4. Tables, constraints and triggers

| Table | Critical invariants |
|---|---|
| `content_inventory_scopes` | One designated authoritative source/scope per destination; scope locale constrained to NULL = all locales; immutable source; exact composite FK for current snapshot; pointer only advances to a newer complete snapshot. |
| `content_inventory_snapshots` | Unique source observation/version per scope; building→complete only; bounded validity ≤24 hours; DB-derived item count and SHA-256 fingerprint; seal and pointer advance in one transaction. |
| `content_inventory_items` | Immutable snapshot-specific inventory ID; unique external content ID within snapshot; controlled type/status; bounded nullable metadata; DB-derived fingerprint; no insertion after snapshot sealing. |
| `content_opportunity_evaluations` | One general evaluation per exact finalization; completed assessment/destination identity; chronological destination processing; one running evaluation per destination; controlled ownership/state/result shape; maximum four opportunities; immutable terminal audit. The current editorial extension permits one separately linked article intent per finalization, bounded to one decision. |
| `content_opportunity_attempts` | Unique independent UUID and attempt number; one running attempt per evaluation; ≤5-minute lease; one-shot execution/input token; immutable terminal attempt; exact parent ownership. |
| `content_opportunity_inputs` | One immutable input per exact attempt, unique input token; canonical persisted payload and DB-derived hash; ≤100 eligible claims, ≤32 candidates and ≤256 KiB JSON. |
| `content_opportunities` | Exact evaluation/finalization/destination and successful attempt; exact inventory version; update requires target and create forbids it; unique subject hash; singleton create reservation; controlled priority/reason/type; 1–100 eligible evidence IDs. |
| `content_opportunity_evidence` | Exact assessment decision and verified claim; unique binding; same assessment/destination and manifest membership; complete evidence required at commit. |

The 22 triggers are:

```text
inventory_item_insert, inventory_item_immutable
inventory_snapshot_write, inventory_snapshot_delete, inventory_snapshot_atomic
inventory_scope_write, inventory_scope_delete
opportunity_input_immutable, opportunity_immutable, opportunity_evidence_immutable
opportunity_evaluation_delete, opportunity_attempt_delete
opportunity_evaluation_guard, opportunity_attempt_guard
opportunity_input_guard, opportunity_row_guard, opportunity_evidence_guard
opportunity_evaluation_atomic, opportunity_attempt_atomic, opportunity_input_atomic
opportunity_row_atomic, opportunity_evidence_atomic
```

The deferred constraints count actual attempts/failures/opportunities/bindings, require the exact successful attempt, prohibit partial opportunity commits, and reject fabricated result counts. Tests do not weaken them to insert new opportunity fixtures.

## 5. Evaluation state machine

```text
pending → running → completed
                  → retry_wait → running
                  → inventory_wait → running
                  → exhausted (third failed/expired attempt)
```

Completed outcomes are `no_content_action` or `opportunities`. No dummy opportunity exists for no action. `inventory_wait`, `retry_wait` and `exhausted` have no content-decision outcome. Only `completed` and `exhausted` are terminal. There is no automatic supersession or evidence replacement.

Each completed research finalization is durable trusted history. Finalizations are processed by `(completed_at, id)` per destination, including historical finalizations without an evaluation row. An earlier pending, running, inventory-waiting or retry-waiting finalization blocks later content evaluations for that destination. A completed/exhausted predecessor releases the queue head. Starting or completing newer research changes neither the earlier evaluation nor its eligibility.

`content_finalization_processable` validates the exact historical finalization/run/completed-assessment/destination/verification identity, active destination, and absence of an earlier unresolved finalization. It never reads research-state scheduling pointers. Evaluation status and exact owner are separately enforced by the lifecycle guards. The predicate also supports deferred completion checks after the canonical row becomes completed; it does not authorize reclaiming a terminal evaluation.

An inactive destination retains its backlog. A live attempt encountering deactivation defers with `destination_unavailable`, without spending a failure, and can retry after reactivation. No content evaluation updates research state, run, finalization, cadence or evidence assessment.

## 6. Baseline behavior

Zero eligible baseline facts deterministically complete `baseline_zero_evidence`, including when no inventory has ever synchronized. Verified baseline facts can justify an initial `destination_guide`, `destination_page`, or focused `article` with authoritative inventory and subject deduplication. Existing guide/page/FAQ maintenance is permitted. Baseline article UPDATE and high/urgent priority remain prohibited. Baseline is never relabeled as meaningful change and does not require `meaningful_change_detected=true`. See [planned generation and editorial requests](19-HACIENDA-V7-CONTENT-STUDIO.md) for the current policy and explicit article scope.

## 7. Recurring behavior

Exact and semantic repeats are excluded from the allowed evidence set. Zero eligible NEW claims complete `repeat_only` without AI or inventory dependency. Nonmeaningful NEW permits no action or low-priority maintenance of an existing guide/page/FAQ; it cannot create any new content under v1. Meaningful NEW can justify create/update on the four controlled surfaces, with existing-target reuse preferred and at most four opportunities.

Urgent requires supporting `new_meaningful` evidence categorized as `access_update` or `operating_change`, with an explicit event date between the previous UTC day and three days after the frozen input date. Both PHP and PostgreSQL enforce this gate. A matching date does not force urgent priority; the classifier is instructed to remain conservative. Unknown dates cannot authorize urgency. High priority requires meaningful evidence.

## 8. Inventory architecture

No website/CMS connector exists in the inspected tree. `RecordAuthoritativeContentInventory` is a trusted, internal connector boundary with no public HTTP endpoint or CLI import. A future connector may call it only after successfully reading the complete destination inventory across ALL locales, including drafts, scheduled content and all paginated results. An empty successfully attested batch means confirmed absence; a failed, partial, locale-filtered or never-attempted read must not call this method.

One immutable source-system identity is designated per destination scope. Scope `locale` MUST be NULL and means all locales, not unknown coverage. Both the connector boundary and a named PostgreSQL CHECK reject non-NULL scope locales. Item-level locale remains nullable authoritative CMS metadata: NULL on an item means unknown item locale. Snapshot items retain genuine CMS IDs, nullable canonical URL/title/source-update timestamp, controlled publication status and deterministic metadata fingerprint. Current/non-current is represented by scope→snapshot membership, so historical target metadata remains reconstructable without mutable item rows. Stable external identity for dedupe is source system + external content ID.

An UPDATE opportunity inherits its exact target item's locale, checked by PostgreSQL against the immutable candidate manifest. CREATE reserves a destination surface with NULL locale; selecting a generation language belongs to later approval. This stage does not infer or generate translations. The database cannot attest whether an external connector actually fetched all pagination/locales; the future connector must satisfy the full-read contract before submitting a batch.

Typed synchronization/source timestamps are normalized to UTC; source DateTime values use an explicit offset and retain microseconds before binding. Metadata hashes use the source-update instant as an epoch value. Unknown source-update dates remain null.

The batch cap is 10,000 inventory items per destination snapshot. Overflow fails closed instead of authorizing decisions from a truncated inventory. Unsupported CMS surfaces must be explicitly mapped by the eventual connector; it must not silently omit potentially equivalent supported surfaces and claim complete coverage.

## 9. Freshness and version strategy

Snapshots are valid for at most 24 hours, configurable downward. Only a complete current snapshot whose synchronized time precedes execution and whose validity exceeds both application and DB clocks is usable.

`source_version` identifies one exact, complete authoritative inventory observation. Every new full synchronization needs a new observation/version identity and a later synchronization time, even when CMS content has not changed. An identical normalized replay of an existing observation returns its original snapshot without refreshing timestamps, validity, metadata or the current pointer. A changed item set or metadata under the same version fails with a controlled source-version conflict before snapshot/item writes. Replaying an older observation never rewinds a newer current snapshot.

PostgreSQL supplies the comparison fingerprint using the same item-hash function as persistence: external identity, type, canonical URL, title, locale, publication status and source-update epoch. Both paths aggregate sorted external identities and their metadata hashes using JSONB. Item ordering, object-field ordering, equivalent timestamp offsets and missing versus explicit nullable fields cannot create false conflicts. A new batch is also checked against its sealed persisted fingerprint before pointer advancement. Source URLs remain internal inventory metadata.

The immutable input records the exact snapshot ID, fingerprint, source and locale. Persistence locks the scope and rechecks its exact pointer and validity. Any intervening snapshot replacement, even metadata-equivalent replacement, conservatively discards output as `inventory_changed`; retry rebuilds the input. Relevant destination metadata or pending-singleton changes also invalidate the canonical input. This is intentionally stricter than accepting only materially changed snapshots.

## 10. Candidate bounds

The canonical PostgreSQL builder selects at most eight candidates per controlled type (32 total), from the exact destination snapshot across all locales. It considers published/draft/scheduled content, prefers published, then orders by inventory ID. Archived/deleted rows are excluded. No language is guessed.

Guide, page and FAQ are explicitly destination-level singleton surfaces. Create conflicts are checked against the complete current inventory in every locale, not just the top-eight candidate list. Pending guide/page/FAQ create reservations also block create. Existing FAQ maintenance uses an exact supplied UPDATE target. The AI never searches the inventory or supplies a CMS identity.

## 11. AI input

The canonical JSON object contains:

- `finalization`: exact finalization and assessment IDs, persisted `baseline`/`recent_changes` scope.
- `destination`: persisted ID, canonical key, name and status.
- `inventory`: exact snapshot ID/fingerprint, source, `coverage=all_locales`, and NULL scope locale.
- `claims`: exact claim ID, assessment-decision ID, eligible classification, category, statement, explicit event date and claim hash.
- `candidates`: allowed internal inventory ID, controlled type, nullable title/locale, publication status and metadata fingerprint.
- `policy`: version, four-opportunity hard ceiling, frozen UTC date, allowed actions/types and blocked create types.

`build_content_opportunity_input` is shared by the application and DB guards. Caller booleans, counts, destination facts, evidence IDs/URLs, CMS IDs, priorities and types never establish authority. No raw HTML, full research history or execution credential appears in the model input.

Canonical, preview and signed CMS URLs are excluded at the PostgreSQL candidate projection, so the immutable input and exact Anthropic request contain the same minimized payload. Inventory retains canonical URLs internally. The classifier rejects unexpected candidate fields before making a request, including a stale/custom projection containing `canonical_url`; it does not silently strip fields and diverge from the frozen manifest. No URL fetch was introduced. URL rotation changes inventory metadata freshness/fingerprint but not the stable update target's subject identity.

## 12. AI output

```json
{
  "decisions": [
    {
      "action": "update",
      "content_type": "destination_guide",
      "target_existing_content_id": 123,
      "priority": "low",
      "evidence_claim_ids": [456]
    }
  ]
}
```

IDs above illustrate shape only. `{"decisions":[]}` means classifier-selected no action. All objects forbid extra fields. Actions are create/update, types are guide/page/article/FAQ and priorities are low/medium/high/urgent. The entire response is rejected on invalid structure, unknown/duplicate IDs, invalid target/type/action pairing, ineligible evidence, excessive output, unsupported priority, duplicate decision, prose or code fences. Duplicate JSON object keys, including escaped equivalent keys, are rejected rather than silently overwritten.

The existing fixed Anthropic endpoint and bounded response stream are reused. The wire contract is `output_config.format.type=json_schema`. Anthropic supports only limited array constraints, so unsupported `maxItems` is omitted from the wire schema; PHP and PostgreSQL enforce the hard four/100 limits. Verified against [Anthropic's structured-output schema documentation](https://platform.claude.com/docs/en/build-with-claude/structured-outputs#json-schema-limitations).

## 13. Prompt-injection and transport protection

The system prompt explicitly labels all destination, evidence and inventory strings as untrusted data. It forbids embedded instructions, browsing, tools, URL fetching, general-knowledge evidence, invented facts/IDs, evidence reclassification, content/SEO writing and publishing. No tools or tool choice are sent.

The provider reuses the configured Anthropic key/workspace and validates provider/model configuration. TLS verification is enabled and redirects disabled. Connect timeout is bounded to 1–10 seconds, response timeout to 1–90 seconds, response body to at most 64 KiB, input to 256 KiB and generation to 4096 tokens. Only an assistant message ending with `end_turn` and exactly one final text block is accepted; bounded Sonnet 5 thinking prefixes are discarded without persistence. Tool blocks, truncation, refusal, oversized bodies, malformed JSON and credential echoes fail closed. Raw provider failures/responses are neither retained nor chained into safe exceptions.

## 14. Opportunity/evidence validation

Every opportunity binds the exact finalization→assessment→decision→verified claim. The manifest freezes the complete eligible set before classification. Each opportunity uses a nonempty unique subset of those IDs; each binding references the corresponding persisted assessment decision. The DB verifies the same destination, exact assessment, exact immutable input, current inventory version and allowed type-specific target. Controlled reason codes are calculated from persisted scope/classifications/action; model rationale is never stored as authoritative truth.

## 15. Dedupe and subject identity

The subject hash incorporates destination, normalized nullable locale, controlled type/action, stable source+external target identity for updates, and sorted DISTINCT verified claim hashes. It excludes model prose, titles and canonical URLs. The unique subject hash suppresses equivalent pending opportunities and remains stable across CMS metadata/version changes or redundant supporting claim IDs with the same hash.

Guide/page/FAQ create reservations are unique by destination/type across all locales. The input builder, prompt, PHP validator and PostgreSQL guards enforce the same singleton policy. Repeated queue deliveries cannot create another canonical evaluation or result. Each singleton type may appear at most once within an evaluation, even when several locale targets exist.

Articles are non-singleton. One evaluation may create multiple articles with distinct deterministic supporting-fact subjects, and update multiple distinct allowed article targets, within the four-opportunity total. PHP compares sorted distinct supporting claim-hash sets for CREATE and exact candidate ID for UPDATE. PostgreSQL no longer equates two article CREATEs merely because their targets are NULL: its canonical subject fingerprint and unique constraint reject equivalent creates, while row/unique guards reject repeated article UPDATE targets. Reordered or redundant copies of the same supporting facts do not create a new subject. No generated title or prose supplies identity.

Opportunities remain immutable audit facts; all created opportunities currently remain reserved pending a future explicit consumption/reconciliation lifecycle.

## 16. Ownership and concurrency

Claims accept only a finalization ID, derive all identity from persisted records and lock the destination with `FOR UPDATE SKIP LOCKED`. Lock order is destination→inventory scope→evaluation; opportunity work does not lock research state. Each claim gets an independent UUID, attempt number and finite five-minute lease. DB guards reject reuse of research, verification, assessment or fallback execution tokens. One-shot begin binds the input token and manifest before any network call.

The historical/FIFO predicate is checked by the dispatcher before its limit, and rechecked under destination locking at claim, input creation and completion. A unique partial index allows only one running evaluation per destination, retaining serialization across the transaction-free AI call. Waiting heads block their destination only; ready work on other destinations remains dispatchable. Evaluation insertion order does not alter finalization ordering. `SKIP LOCKED` may defer a contended destination until the next poll.

The exact owner, attempt, input token/hash and live lease are rechecked at persistence. Expired workers cannot persist results or fail replacement attempts, including across newer research cycles. A still-live historical owner can complete while newer research runs. Healthy running, completed and exhausted evaluations are not redispatched. Separate PHP processes test duplicate claim/completion races and races between different finalizations of the same destination.

## 17. Transaction boundaries

1. A short claim transaction creates the canonical evaluation if absent and, when it is the eligible destination head, its independent attempt. A short begin transaction validates historical finalization legitimacy, ordering and current inventory, marks one-shot execution and commits the exact immutable input.
2. Deterministic rules, optional Anthropic classification and full response validation run with DB transaction level zero.
3. A short persistence transaction re-locks/revalidates all identities and inventory, suppresses existing subject hashes, writes all opportunities/bindings, closes the exact attempt and completes the evaluation atomically.

Failed attempts may retain their immutable input for audit, but cannot leave any concrete opportunity or evidence-binding rows. An injected failure after the first valid opportunity verifies complete rollback and clean retry.

## 18. Retry and exhaustion

Failed/expired attempts consume only this evaluation's three-failure budget. Backoff is at least five minutes and increases with failures; provider rate-limit delay is bounded to five minutes–24 hours. Valid numeric `Retry-After` is honored within those bounds. Inventory unavailability and changed-input discards use operational waits without consuming the failure budget. Attempt number remains monotonic across these waits.

The third failure produces observable `exhausted`, never no action. Research success, cadence and all research/verification/assessment/fallback budgets remain unchanged. Queue delivery has one try; recovery is governed by the database lease and dispatcher. The dispatcher processes at most 25 eligible destination heads per tick and respects retry time. Waits and retries survive any number of subsequent research cycles, and delayed evaluations rebuild from CURRENT inventory while retaining their own exact historical evidence. A long delay does not promote historical evidence to current urgency: urgency is checked against the new attempt's frozen date.

## 19. Targeted verification

Executed from repository root:

```text
docker compose exec -T ai-content-api php artisan test --filter='ContentOpportunity' --log-junit storage/logs/content-opportunity-targeted.xml --compact
```

Final hardening Content Opportunity verification: **118 passed, 1,353 assertions, zero failures/errors, 185.25 seconds**. Coverage includes distinct article subjects/targets, exact and equivalent duplicate rejection, second-article rollback, model URL minimization, normalized source-version replay/conflict checks, historical inventory wait and repeat cycles, provider retry across two cycles, disabled-feature backlog, FIFO dispatch, stale-worker fencing, FAQ reservation and exact item locale.

The required explicit durability/concurrency/database command is:

```text
docker compose exec -T ai-content-api php artisan test --filter='ContentOpportunity(Durability|Concurrency|Database)Test' --log-junit storage/logs/content-opportunity-critical-regression.xml --compact
```

Explicit critical regression result: **21 passed, 460 assertions, zero failures/errors, 102.22 seconds**.

Tests use isolated PostgreSQL schemas and HTTP fakes with stray requests prevented, including subprocess workers. The new fixtures exercise real research/discovery/verification/assessment/finalization transitions. Repeat evidence outside the primary three-day window follows the real authorized seven-day fallback. No production inventory rows or fake live CMS sync were inserted, and the durability fixtures never disable provenance triggers.

Final affected-file `vendor/bin/pint --test` result: **PASS, all 13 affected PHP files**.

## 20. Regression verification

```text
docker compose exec -T ai-content-api php artisan test --filter='ResearchEvidenceAssessment|EvidenceAssessmentResponseTest' --log-junit storage/logs/content-opportunity-assessment-regression.xml --compact
```

Assessment/fallback final hardening regression: **68 passed, 773 assertions, zero failures/errors, 127.01 seconds**.

```text
docker compose exec -T ai-content-api php artisan test --filter='ResearchEvidence(Verification|Database|Legacy)Test|AnthropicResearchSourceFetcherTest|DestinationResearch(Correction|Execution|OriginReconciliation)Test|AnthropicDestinationResearchProviderTest' --log-junit storage/logs/content-opportunity-evidence-regression.xml --compact
```

Evidence/research final hardening regression: **177 passed, 787 assertions, zero failures/errors, 221.84 seconds**. This includes the existing legacy migration-order replay described in section 3.

## 21. Complete suite

```text
docker compose exec -T ai-content-api php artisan test --log-junit storage/logs/content-opportunity-full-suite.xml --compact
```

Final hardening full-suite verification: **456 passed, 3,535 assertions, zero failures/errors/skips, 519.40 seconds**. This includes all **118 Content Opportunity tests / 1,353 assertions** and the unchanged surrounding application coverage of **338 tests / 2,182 assertions**. All four required targeted/regression runs also completed with zero failures/errors/skips; the explicit critical group overlaps the full Content Opportunity group and is not an additional unique-test count.

## 22. Migration and activation status

Operational `migrate:status` verified 000013–000015 applied before implementation. New 000016–000018 run successfully in the isolated PostgreSQL test schemas and remain **pending in the operational database**, confirmed again after the final 456-test suite. All 20 pre-existing applied migration files retain their pre-hardening hashes, including numbered 000001–000015; pending 000017 is also unchanged in this pass. No live migration, worker restart, paid provider smoke or feature activation was performed. `CONTENT_OPPORTUNITY_ENABLED=false` by default.

## 23. Intentionally deferred

- Real website/CMS connector, authenticated complete-inventory synchronization and operational source configuration.
- Live migration/activation and any separately authorized paid smoke test.
- Multi-website or multiple independent locale scopes per destination; v1 requires one designated all-locale destination scope. Multilingual generation and language selection remain deferred.
- Opportunity consumption, rejection/reconciliation and reservation release, using a separate lifecycle that references immutable opportunity rows.
- SEO/content planning, all content generation, CMS writes and publishing. AUTO-PUBLISH remains off; later admin approval remains mandatory.

## 24. Previous durability audit correction scope

The previous durability/FAQ/locale correction changed **21 repository files: 20 modified, 1 added**. Ignored local JUnit/hash artifacts are not included. Its new file was `tests/Feature/ContentOpportunityDurabilityTest.php`; all other paths below existed before that audit correction. Paths are relative to `laravel-microservice/`, except the report.

```text
app/Domain/ContentOpportunity/ClaimContentOpportunity.php
app/Domain/ContentOpportunity/ContentOpportunityOwnership.php
app/Domain/ContentOpportunity/DispatchContentOpportunity.php
app/Domain/ContentOpportunity/EvaluateContentOpportunity.php
app/Domain/ContentOpportunity/FinishContentOpportunityAttempt.php
app/Domain/ContentOpportunity/PersistContentOpportunity.php
app/Domain/ContentOpportunity/RecordAuthoritativeContentInventory.php
app/Domain/ContentOpportunity/ValidateContentOpportunityResponse.php
app/Infrastructure/Anthropic/AnthropicContentOpportunityClassifier.php
database/migrations/2026_09_08_000016_create_authoritative_content_inventory.php
database/migrations/2026_09_08_000017_create_content_opportunity_evaluations.php
database/migrations/2026_09_08_000018_bind_atomic_content_opportunity_decisions.php
tests/Feature/ContentOpportunityConcurrencyTest.php
tests/Feature/ContentOpportunityDatabaseTest.php
tests/Feature/ContentOpportunityDeduplicationTest.php
tests/Feature/ContentOpportunityDurabilityTest.php
tests/Feature/ContentOpportunityInventoryTest.php
tests/Feature/ContentOpportunityOwnershipTest.php
tests/Support/ContentOpportunityFixtures.php
tests/Unit/ContentOpportunityResponseTest.php
../docs/09-content-opportunity-intelligence.md
```

Durability is chronological per destination until canonical completion/exhaustion. FAQ uses policy A: a destination-level singleton with inventory and pending-create reservation plus PostgreSQL uniqueness. Inventory uses one authoritative all-locale snapshot per destination; scope locales are structurally NULL and item locales remain authoritative. The applied migration files, including `000001–000015`, retain their pre-audit hashes. Only unapplied `000016–000018` were corrected; no operational migration or SEO/content generation was performed.

## 25. Final article, model-input and observation hardening

This pass changes **14 repository files: 13 modified, 1 added**, excluding ignored verification artifacts. Its new file is `tests/Feature/ContentOpportunityInventoryReplayTest.php`. Paths below are relative to `laravel-microservice/`, except this report.

```text
app/Domain/ContentOpportunity/RecordAuthoritativeContentInventory.php
app/Domain/ContentOpportunity/ValidateContentOpportunityResponse.php
app/Infrastructure/Anthropic/AnthropicContentOpportunityClassifier.php
database/migrations/2026_09_08_000016_create_authoritative_content_inventory.php
database/migrations/2026_09_08_000018_bind_atomic_content_opportunity_decisions.php
tests/Feature/ContentOpportunityDatabaseTest.php
tests/Feature/ContentOpportunityDeduplicationTest.php
tests/Feature/ContentOpportunityEngineTest.php
tests/Feature/ContentOpportunityInventoryReplayTest.php
tests/Feature/ContentOpportunityInventoryTest.php
tests/Feature/ContentOpportunityProviderTest.php
tests/Support/ContentOpportunityFixtures.php
tests/Unit/ContentOpportunityResponseTest.php
../docs/09-content-opportunity-intelligence.md
```

The authoritative subject fingerprint remains unique. Article CREATE identity is a sorted distinct set of exact supporting claim hashes; article UPDATE identity also binds the exact allowed target. Guide/page/FAQ remain singleton surfaces and every evaluation remains capped at four opportunities. PostgreSQL rejects duplicate article subjects/targets and a fifth opportunity, and a failure on article #2 rolls back article #1 and all evidence bindings.

Canonical CMS URLs remain in internal immutable inventory only. They are absent from the shared DB-generated input and classifier request. Tests cover normal published URLs plus draft/scheduled preview URLs with explicit fixture tokens, and prove that URL rotation preserves stable update-subject identity.

Source-version replays compare the complete normalized item set against persisted fingerprint truth. Exact/reordered deliveries retain the original snapshot and freshness; added/removed items or changed title, locale, status, URL, timestamp, type or external ID fail without any partial data or pointer change. New observations always require new source versions, including unchanged CMS content.

Only unapplied migrations `000016` and `000018` change in this pass. `000017` and applied `000001–000015` remain unchanged. Operational rollout, SEO/content generation, CMS writes and publishing remain deferred; the feature remains disabled by default.
