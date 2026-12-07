# Verified Evidence Assessment and Research Finalization

Date: 2026-09-08. Scope: verified evidence assessment, meaningful change, controlled fallback, and exact research-cycle finalization.

Implementation and validation are complete: **338 tests passed, 2,182 assertions, zero failures/errors** in the complete suite. No paid provider calls were made. Existing operational migrations through 000012 remain unchanged; 000013–000015 are pending on the operational database and were exercised in isolated PostgreSQL test schemas.

## 1. Files created

- [app/Domain/ResearchEvidence/AdvanceAssessedResearchCycle.php](../laravel-microservice/app/Domain/ResearchEvidence/AdvanceAssessedResearchCycle.php)
- [app/Domain/ResearchEvidence/AssessOwnedResearchEvidence.php](../laravel-microservice/app/Domain/ResearchEvidence/AssessOwnedResearchEvidence.php)
- [app/Domain/ResearchEvidence/BuildAssessmentPriorCandidates.php](../laravel-microservice/app/Domain/ResearchEvidence/BuildAssessmentPriorCandidates.php)
- [app/Domain/ResearchEvidence/ClassifyVerifiedEvidence.php](../laravel-microservice/app/Domain/ResearchEvidence/ClassifyVerifiedEvidence.php)
- [app/Domain/ResearchEvidence/ClaimAssessedResearchFallback.php](../laravel-microservice/app/Domain/ResearchEvidence/ClaimAssessedResearchFallback.php)
- [app/Domain/ResearchEvidence/DispatchAssessedResearchLifecycle.php](../laravel-microservice/app/Domain/ResearchEvidence/DispatchAssessedResearchLifecycle.php)
- [app/Domain/ResearchEvidence/DispatchEvidenceAssessment.php](../laravel-microservice/app/Domain/ResearchEvidence/DispatchEvidenceAssessment.php)
- [app/Domain/ResearchEvidence/EvidenceAssessmentClassification.php](../laravel-microservice/app/Domain/ResearchEvidence/EvidenceAssessmentClassification.php)
- [app/Domain/ResearchEvidence/EvidenceAssessmentInput.php](../laravel-microservice/app/Domain/ResearchEvidence/EvidenceAssessmentInput.php)
- [app/Domain/ResearchEvidence/EvidenceAssessmentUnavailable.php](../laravel-microservice/app/Domain/ResearchEvidence/EvidenceAssessmentUnavailable.php)
- [app/Domain/ResearchEvidence/ExecuteAssessedResearchFallback.php](../laravel-microservice/app/Domain/ResearchEvidence/ExecuteAssessedResearchFallback.php)
- [app/Domain/ResearchEvidence/FinishAssessedResearchFallbackAttempt.php](../laravel-microservice/app/Domain/ResearchEvidence/FinishAssessedResearchFallbackAttempt.php)
- [app/Domain/ResearchEvidence/OwnedEvidenceAssessment.php](../laravel-microservice/app/Domain/ResearchEvidence/OwnedEvidenceAssessment.php)
- [app/Domain/ResearchEvidence/PersistEvidenceAssessment.php](../laravel-microservice/app/Domain/ResearchEvidence/PersistEvidenceAssessment.php)
- [app/Domain/ResearchEvidence/ValidateEvidenceAssessmentResponse.php](../laravel-microservice/app/Domain/ResearchEvidence/ValidateEvidenceAssessmentResponse.php)
- [app/Infrastructure/Anthropic/AnthropicVerifiedEvidenceClassifier.php](../laravel-microservice/app/Infrastructure/Anthropic/AnthropicVerifiedEvidenceClassifier.php)
- [app/Models/DestinationResearchFallback.php](../laravel-microservice/app/Models/DestinationResearchFallback.php)
- [app/Models/DestinationResearchFinalization.php](../laravel-microservice/app/Models/DestinationResearchFinalization.php)
- [app/Jobs/AssessClaimedResearchEvidence.php](../laravel-microservice/app/Jobs/AssessClaimedResearchEvidence.php)
- [app/Jobs/AdvanceCompletedEvidenceAssessment.php](../laravel-microservice/app/Jobs/AdvanceCompletedEvidenceAssessment.php)
- [app/Jobs/DiscoverClaimedResearchFallback.php](../laravel-microservice/app/Jobs/DiscoverClaimedResearchFallback.php)
- [database/migrations/2026_09_08_000013_fence_atomic_evidence_assessment.php](../laravel-microservice/database/migrations/2026_09_08_000013_fence_atomic_evidence_assessment.php)
- [database/migrations/2026_09_08_000014_create_assessed_research_lifecycle.php](../laravel-microservice/database/migrations/2026_09_08_000014_create_assessed_research_lifecycle.php)
- [database/migrations/2026_09_08_000015_bind_assessed_lifecycle_transitions.php](../laravel-microservice/database/migrations/2026_09_08_000015_bind_assessed_lifecycle_transitions.php)
- [tests/Feature/ResearchEvidenceAssessmentEngineTest.php](../laravel-microservice/tests/Feature/ResearchEvidenceAssessmentEngineTest.php)
- [tests/Feature/ResearchEvidenceAssessmentLifecycleTest.php](../laravel-microservice/tests/Feature/ResearchEvidenceAssessmentLifecycleTest.php)
- [tests/Feature/ResearchEvidenceAssessmentProviderTest.php](../laravel-microservice/tests/Feature/ResearchEvidenceAssessmentProviderTest.php)
- [tests/Feature/ResearchEvidenceAssessmentConcurrencyTest.php](../laravel-microservice/tests/Feature/ResearchEvidenceAssessmentConcurrencyTest.php)
- [tests/Feature/ResearchEvidenceAssessmentDatabaseTest.php](../laravel-microservice/tests/Feature/ResearchEvidenceAssessmentDatabaseTest.php)
- [tests/Feature/ResearchEvidenceAssessmentCandidatesTest.php](../laravel-microservice/tests/Feature/ResearchEvidenceAssessmentCandidatesTest.php)
- [tests/Feature/ResearchEvidenceAssessmentDispatchTest.php](../laravel-microservice/tests/Feature/ResearchEvidenceAssessmentDispatchTest.php)
- [tests/Support/EvidenceAssessmentFixtures.php](../laravel-microservice/tests/Support/EvidenceAssessmentFixtures.php)
- [tests/Support/assessment_lifecycle_worker.php](../laravel-microservice/tests/Support/assessment_lifecycle_worker.php)
- [tests/Unit/EvidenceAssessmentResponseTest.php](../laravel-microservice/tests/Unit/EvidenceAssessmentResponseTest.php)
- This report: `docs/08-verified-evidence-assessment-lifecycle.md`.

## 2. Files modified

- [app/Domain/ResearchEvidence/BuildDeterministicEvidenceAssessmentPlan.php](../laravel-microservice/app/Domain/ResearchEvidence/BuildDeterministicEvidenceAssessmentPlan.php)
- [app/Domain/ResearchEvidence/FinishEvidenceAssessmentAttempt.php](../laravel-microservice/app/Domain/ResearchEvidence/FinishEvidenceAssessmentAttempt.php)
- [app/Domain/ResearchEvidence/VerifyOwnedResearchEvidence.php](../laravel-microservice/app/Domain/ResearchEvidence/VerifyOwnedResearchEvidence.php)
- [app/Providers/AppServiceProvider.php](../laravel-microservice/app/Providers/AppServiceProvider.php)
- [config/destination_research.php](../laravel-microservice/config/destination_research.php)
- [routes/console.php](../laravel-microservice/routes/console.php)
- [tests/Feature/ResearchEvidenceAssessmentPlannerTest.php](../laravel-microservice/tests/Feature/ResearchEvidenceAssessmentPlannerTest.php)
- [.env.example](../laravel-microservice/.env.example)

The planner fixtures now create recurring runs through the existing production claim/discovery/verification path. Repeated current hashes come from distinct valid source rows. Historical fixtures use an internally consistent earlier run, discovery, verification, independent verification attempt, source timestamps, September 19 event date, and window status. Only historical test fixture construction temporarily disables USER triggers, restores them in finally, and leaves FK/CHECK constraints enabled.

## 3. Forward migrations

| Migration | Purpose |
| --- | --- |
| 000013 | Immutable assessment input identity and manifest, per-current prior-ID bounds, controlled reasons, atomic decision completion, database-derived source references, and historical lookup indexes. |
| 000014 | Independent fallback authorization/attempt audits and immutable assessment-derived research finalizations. |
| 000015 | Narrow, exact authorized state/discovery transition branches and fallback verification window binding. |

All three are forward-only. They do not edit or reopen terminal source research runs. Migration 000015 preserves the installed guard bodies after the new exact authorization branches, and aborts if the expected evidence-window expressions are missing. It does not disable runtime triggers.

SHA-256 of the applied migrations remained:

| Migration | SHA-256 |
| --- | --- |
| 000009 | `024627CD32B324911D4D325BEE6C27065C1A21A71EAEEC491F7961451ED26DCC` |
| 000010 | `3F6C24AE3CCCDF3AC2ADB098E9042354DED9A84DD252933A8D30C30AFE073B8C` |
| 000011 | `F10C396C477F4D20FF58D779264D49460363A85DB5CF438CC2A504C769601A70` |
| 000012 | `B8AD6A2C688BFA806A2E7A3FA7FF467DC9CD822AB74A9DBCA625CB338066EE98` |

Operational rollout must apply the complete 000013–000015 batch before restarting workers with this implementation. The assessment command checks for its input table; the lifecycle command checks for its finalization table. Those commands are registered but currently do not activate these pending lifecycle stages. Index creation in 000013 is transactional; deployment should account for the size of existing evidence tables.

## 4. Database invariants

Existing 000012 exact provenance, independent ownership, terminal immutability, exact-repeat rules, representative/minimum-ID checks, support counts, and aggregate accounting remain active.

Additional guards enforce:

- One immutable input UUID binds at the exact attempt's one-shot execution start.
- A successful attempt has an immutable input hash, assessor version, and bounded map of current claim IDs to supplied prior IDs.
- Historical manifest IDs must resolve to verified, earlier completed, same-destination, different-hash claims.
- Semantic repeat must use the prior allow-list for that exact current claim.
- Reason codes map to application-defined classifications.
- Decision rows and input manifests cannot commit without their exact completed attempt and completed assessment. Partial deterministic checkpoints are rejected at commit.
- Evidence references must equal the sorted distinct verified source URLs for the exact verification. Deterministic completion cannot claim model provenance.
- Fallback authorization requires the exact current completed primary zero-new assessment, recent scope, existing seven-day age policy, and matching cycle start.
- One fallback authorization and one finalization may exist per research run.
- Fallback attempts have independent ownership and failure accounting tied to persisted attempt audits.
- Old research tokens cannot create bridge fallback discoveries. Every bridge discovery references its exact authorization and attempt token.
- Primary and fallback assessment pointers cannot be interchanged.
- Finalization and destination cadence changes commit together and derive from the exact completed assessment.

## 5. Assessment execution architecture

Phase A is a short transaction: lock current state, exact completed verification, assessment, and running attempt; validate both application and database lease clocks; stamp executing_at once; bind a new immutable input UUID to the attempt.

Phase B runs outside any database transaction. Build the deterministic plan and bounded historical input. Baseline, empty, and exact-repeat-only plans skip the provider. Mixed decisions remain entirely in memory while unresolved claims are classified and the complete response is validated.

Phase C locks and revalidates the exact state/verification/assessment/attempt/token/input identity and live lease. It inserts the input manifest and all distinct decisions, derives totals from persisted decisions, derives references from verified source data, closes the attempt, and completes the assessment in one transaction. Lost ownership discards results.

Queue routing remains Redis / research-evidence under the existing Horizon research supervisor. Assessment and fallback jobs use one queue attempt, a 120-second worker timeout, and database-managed retries; leases are 300 seconds.

Scheduled commands:

- `destinations:dispatch-assessments`: up to 25 assessment claims per minute.
- `destinations:advance-assessed-research`: bounded completed-assessment finalizers and independently claimed fallback executions per minute.

A completed assessment remains discoverable after a dispatch/finalization interruption. Database ownership, rather than queue uniqueness, provides correctness.

## 6. Model input/output contract

The classifier receives only unresolved current distinct verified claims: evidence_claim_id, claim_hash, category, statement, event_date, and prior_claims. Prior entries contain only evidence_claim_id, category, statement, and event_date. No raw pages, source URLs, destination IDs, run tokens, or credentials are placed in the model message.

The response is one JSON object with a decisions array. Every supplied current ID must occur exactly once. Each row has evidence_claim_id, classification, and matched_prior_claim_id:

| Classification | Prior ID | Controlled reason |
| --- | --- | --- |
| semantic_repeat | Required; from that current claim's supplied prior set | semantic_prior_match |
| new_nonmeaningful | null | new_low_materiality |
| new_meaningful | null | new_material_change |

Baseline and exact_repeat are never model outputs. Unknown fields/IDs/classes, missing rows, extra rows, duplicate rows, malformed JSON, partial results, invented/foreign prior IDs, and new classifications carrying a prior ID all fail the attempt.

The HTTP request uses Anthropic's JSON-schema output format and no tools, following the [official structured outputs contract](https://platform.claude.com/docs/en/build-with-claude/structured-outputs). Provider and model come from destination_research.assessment configuration; the key/workspace reuse the existing Anthropic configuration. The optional EVIDENCE_ASSESSMENT_MODEL override otherwise falls back to ANTHROPIC_MODEL.

Bounds: fixed Anthropic endpoint, TLS verification, no redirects, 5-second connect timeout, 60-second response timeout, 8192 output tokens, 1 MiB input JSON, 256 KiB response stream/body, bounded JSON nesting. Non-200 responses, truncation/refusal/tool blocks, malformed responses, timeouts, and credential echoes fail closed. Error fields contain controlled codes, never raw response bodies or exception chains.

## 7. Prompt-injection protections

Claim statements are explicitly labelled untrusted data. Instructions embedded in statements have no authority to change policy, use tools, output other IDs, or reveal secrets. The system prompt prohibits research, fact generation, claim strengthening, inferred dates/locations, general-knowledge evidence, and SEO/marketing criteria.

No tools are supplied. Exact-repeat/baseline decisions never enter the model input. Strict response validation and database provenance/allow-list checks restrict persistence even if model text violates the prompt. No chain-of-thought, private reasoning, arbitrary reason prose, or raw provider payload is persisted.

These are enforceable input/output restrictions; semantic judgment itself remains a bounded model decision.

## 8. Historical candidate bounds

Only claims from the same destination and completed verifications earlier under (completed_at, id) are eligible. Semantic candidates exclude the current hash.

Per unresolved claim, indexed queries fetch at most 32 recent same-category rows, 32 cross-category rows, and 32 rows with the same event date. In-memory ranking prefers event-date relevance, then verification completion/ID; duplicate hashes collapse. The model receives at most eight same-category and four cross-category candidates.

The current-input hard cap is 100 distinct claims; the existing verified-source pipeline independently bounds source and claim volume. No unbounded destination history is materialized or sent to the model. Exact-repeat planning now returns one row per matching hash using PostgreSQL DISTINCT ON, backed by the new destination/hash index and existing hash lookup.

Semantic novelty is assessed against the bounded supplied history; it is not a claim of exhaustive comparison against every historical fact.

## 9. Retry and concurrency behavior

Assessment errors consume only the existing independent assessment budget (maximum three failures), with bounded backoff and a fresh ownership token on retry. Exhaustion leaves destination research unresolved at awaiting_assessment. It does not advance cadence, fabricate no-change, consume research failure budget, or authorize fallback.

Provider cooldown does not block assessment dispatch or deterministic execution. Model rate limits retry only the affected assessment; no new global assessment cooldown was introduced.

Process tests prove one winner for duplicate assessment execution, concurrent finalizers, fallback initiators, and fallback claims. Existing two-process assessment ownership tests remain unchanged. Expired/stale workers cannot persist or fail replacement ownership. Injected model/persistence failures leave no decisions or input manifests; clean retry succeeds.

## 10. Exact fallback authorization

AdvanceAssessedResearchCycle evaluates DetermineDestinationResearchWindow only after the exact current primary assessment completes. An eligible result creates a unique destination_research_fallbacks authorization and moves state to awaiting_fallback atomically.

The authorization records exact destination, original cycle/run, primary assessment, authorization time, and immutable seven-day window. It has its own token, lease, attempt rows, retry accounting, and one-shot execution marker. The original source run_token is never restored.

Fallback discovery references the authorization and exact attempt token through composite foreign keys and live-ownership guards. It enters the existing verification pipeline, which uses the authorization's window and retains all source/claim checks. Verification creates the exact fallback assessment handoff, followed by a separate assessment audit.

Fallback provider failure/expiry retries this authorization and never becomes success. Provider deferral codes and Retry-After are preserved with bounded delays. Exhaustion remains observable at awaiting_fallback. The same cycle cannot authorize another fallback.

## 11. Research finalization

destination_research_finalizations is the authoritative assessed cycle-result audit, uniquely linked by research_run_id and exact assessment_id. destination_research_states stores the resulting successful status/cadence.

The original destination_research_runs row remains a truthful terminal source-execution handoff audit. Its original status, completed_at, token, requested windows, and provider/source history are not rewritten. Consumers of assessed results should use the finalization audit, not interpret that historical handoff status as current destination lifecycle status.

| Assessment result | Action |
| --- | --- |
| Baseline, including zero claims | No meaningful change; establish initial_researched_at and next successful cadence once; no fallback |
| Recurring new_meaningful > 0 | succeeded_changed; usable count includes both types of new evidence; no fallback |
| Recurring only new_nonmeaningful > 0 | succeeded_no_change with positive usable count; no fallback |
| Recurring primary zero new | Evaluate existing fallback age policy; authorize once if eligible, otherwise finalize no-change |
| Fallback completed assessment | Finalize its assessed meaningful / nonmeaningful / zero-new result; never start another fallback |

Successful completion schedules the existing three-day cadence. Only meaningful evidence advances last_meaningful_change_at. Counts and source references come from the exact completed assessment; no caller-owned DestinationResearchResult boolean/count can finalize a waiting verified cycle.

Existing inline source-executor contracts remain for legacy pre-handoff behavior. Released source ownership and the exact waiting-state guards prevent those contracts from bypassing this verified lifecycle.

## 12. Targeted commands and exact results

Commands executed through `docker compose exec -T ai-content-api`:

- Mandatory first gate: `php artisan test --filter=ResearchEvidenceAssessmentPlannerTest` — **5 passed, 78 assertions**, after fixing fixtures and before implementing the lifecycle.
- Assessment foundation/engine/planner checkpoint — **16 passed, 264 assertions**.
- Lifecycle checkpoint — **5 passed, 156 assertions**.
- Expanded provider/concurrency checkpoint — **57 passed, 584 assertions**.
- Database/lifecycle rejection checkpoint — **9 passed, 195 assertions**.
- Combined target: `php artisan test --filter='ResearchEvidenceAssessment|EvidenceAssessmentResponseTest'` — **67 passed, 760 assertions**, 91.78 seconds, zero failures.
- Final fallback provider-deferral check: `php artisan test --filter=ResearchEvidenceAssessmentLifecycleTest` — **6 passed, 175 assertions**, 32.43 seconds, after adding the Retry-After integration test.
- Scoped `vendor/bin/pint --test`: **41 files passed**; all applied migrations excluded.

All HTTP interactions in tests were faked, with stray requests prevented, including subprocesses.

## 13. Existing regression results

Command: `php artisan test --filter='ResearchEvidence(Verification|Database|Legacy)Test|AnthropicResearchSourceFetcherTest|DestinationResearch(Correction|Execution|OriginReconciliation)Test|AnthropicDestinationResearchProviderTest'`.

Result: **177 passed, 787 assertions**, 161.51 seconds, zero failures. Existing verification atomicity, acknowledgement order, exact current verification identity, provenance, immutable claims, source-history reconciliation, research scheduling, provider parsing, and process ownership tests pass.

## 14. Complete test-suite result

Command: `docker compose exec -T ai-content-api php artisan test --log-junit storage/logs/assessment-lifecycle-full-suite.xml`.

Result: **338 passed, 2,182 assertions, zero failures, zero errors**, 281.86 seconds. The JUnit report independently confirms these totals: [complete-suite XML](../laravel-microservice/storage/logs/assessment-lifecycle-full-suite.xml).

Within that complete run, the assessment-related test classes contain **68 tests and 773 assertions**, including the final fallback Retry-After test; all pass.

The new lifecycle is implemented and tested. Operational activation remains a separate rollout step; this report does not assert that the pending migrations or a real paid provider request have been exercised on the operational database.

## 15. Intentionally deferred work

No Content Opportunity Intelligence, SEO planning, blog/FAQ/media generation, or publishing work was started.

Live migration activation, worker rollout, and a paid Anthropic smoke request were not performed. Operational migration status was read only: 000009–000012 Ran; 000013–000015 Pending. No API key values were read into output or modified. The existing key is reused after controlled rollout.
