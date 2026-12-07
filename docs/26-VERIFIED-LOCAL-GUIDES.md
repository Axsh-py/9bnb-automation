# Verified local guides

This phase extends existing property articles with reusable destination evidence. It does not publish content, regenerate historical articles in bulk, or rerun semantic remediation.

## Implementation audit (before changes)

The September 29 read-only audit found 19 unpublished drafts, 8 current source properties, no failed queue jobs, and active `content-generation-v2-semantic` / `closed-world-entailment-v1` policies. All current source properties lacked precise coordinates. There were 275 source rejections for unconfirmed geography; the existing extractive verifier required locality/region patterns that often could not match the supplied geography.

1. Generation uses `BuildContentGenerationInput`, `EvaluateContentGeneration`, `ValidateContentDraftResponse`, `VerifyContentGrounding`, `PersistContentDraft` and the Anthropic adapters.
2. Research reuses destination discovery, bounded server-side `web_fetch`, `PublicWebSourceUrl`, exact verification ownership/checkpoints and assessment finalizations.
3. The existing input freezes property facts, destination claims, SEO context and immutable policy. V3 adds `local_guide` from a canonical database projection.
4. The strict JSON response retains title/excerpt/sections/paragraphs. V3 adds `local_evidence_ids` to every paragraph. Models never author links or HTML.
5. Paragraph, heading and metadata semantic checks remain independently scoped to exact citations. PostgreSQL binds the approved response to the final article and source links.
6. The dashboard/detail projection, JavaScript article, signed Blade preview and source inspector are extended. Login, review, versions, SEO and timeline remain available.
7. Three forward migrations add local research checks/items, local paragraph citations, canonical input/rendering and demands on the existing destination scheduler. Existing exact property coordinates already originate in the approved location-hints path; they do not need a second coordinate store.
8. A new immutable generation policy and a separate local-guide semantic prompt preserve the old policy definitions. Retry count, delays, leases, worker timeouts and unpublished state remain unchanged.
9. Tests cover source extraction/independent approval, provenance, radius/freshness, input isolation, structured output, long/short articles, source links, review state, revision history, retries, legacy login and dashboard behavior.
10. Work sequence: preserve baseline; structured evidence; frozen inputs/semantic binding; generator; Studio; automated and real-model checks; explicit activation; one controlled real-property E2E.

## Contracts

`destination_local_evidence_checks` and `destination_local_evidence` extend each existing owned source checkpoint. Local extraction and independent approval are separate bounded requests. Models select numbered page fragments; the server copies the exact original excerpts, including source formatting, instead of trusting model-rewritten quotations. Unknown fragment IDs fail closed. URLs contained in verbatim quotations are displayed as escaped text; only the verified source URL becomes a clickable link. Source fetching and both enrichment calls share a 105-second deadline inside the unchanged 120-second job. Unknown source dates stay unknown; `checked_at` is the observed fetch timestamp, not a publication date or live opening guarantee. Failed optional enrichment records an unavailable state and a sanitized phase/host log without manufacturing claims.

`local_guide_catalogue(snapshot_id, as_of)` reuses finalized destination evidence for seven days, selects a bounded category mix, suppresses closed/stale observations and sources subsequently found unavailable, and computes straight-line distances with PostGIS. Measurable places beyond 10 km are excluded. Missing property or venue coordinates produce wider-city wording, with no distance. Neither property nor venue coordinates enter generation manifests or public article projections.

New/materially changed eligible properties reuse recent completed research. Without it, an immutable demand makes the existing destination scheduler perform a check. No second queue or parallel research lifecycle is introduced. After 45 minutes, a provider outage may fall back to a factual property draft. Normal recurring checks remain three days apart, with the existing seven-day change-search fallback.

Rich catalogues (at least eight selected items and 400 descriptive evidence words) allow 600–1300 body words; the writer targets approximately 750–1000. Intermediate and sparse catalogues use shorter ranges. A property-only draft retains its existing short range. There is no blanket 600-word minimum.

V3 uses `closed-world-local-guide-v1`, which includes every original property/enum restriction and explicitly checks local identity, status, proximity and planning assertions. Optional ordering of verified places is allowed; it never supplies missing travel time, suitability, safety, transport or opening information. The original `closed-world-entailment-v1` definition remains intact.

Links are deterministically rendered from paragraph evidence IDs. Generated URLs are rejected. Stored Markdown, Studio links and the signed preview derive from the same frozen catalogue; anchors use `noopener noreferrer`. Historical evidence remains inspectable with its original checked date and a freshness notice.

## Activation

After migrations and validation, configure the application environment:

```dotenv
LOCAL_GUIDE_ENABLED=true
CONTENT_GENERATION_POLICY_VERSION=content-generation-v3-local-guide
CONTENT_GENERATION_TIMEOUT=120
```

Then, from the repository root:

```powershell
docker compose exec -T ai-content-api php artisan migrate --force
docker compose exec -T ai-content-api php artisan config:clear
docker compose exec -T ai-content-api php artisan content:configure-generation-policy
docker compose exec -T ai-content-api php artisan horizon:terminate
```

Ensure the scheduler reloads its configuration too. The policy command creates/activates an immutable policy record; it does not rewrite V2 or enqueue historical drafts. The existing provider timeout supports up to 120 seconds; this installation uses that bound after the real richer request exceeded 90 seconds. The 270-second generation job, 300-second lease, 900-second retry and three-failure budget are unchanged. Publishing remains disabled at both application and database levels. Google Places remains off.

## Validation evidence

Artifacts are retained in the ignored `verification/local-guide/` directory. The initial production history snapshot and file hashes are captured before implementation. Validation results and the controlled E2E outcome are recorded below after execution.

- Initial catalogue checks: 2 tests, 28 assertions passed.
- Generation/catalogue phase checks: 4 tests, 60 assertions passed.
- Extraction/URL/response checks: 7 tests, 32 assertions passed.
- Combined generation, semantic, review, login and dashboard regression: 48 tests, 747 assertions passed.
- Real Claude Sonnet 5 semantic corpus: 18/18 expected outcomes, including unsupported venue/distance/hours/ratings/popularity/route/family claims and preserved opaque-enum rejection.
- Final local-guide regression: 17 tests, 233 assertions passed; normal three-failure retry exhaustion remains enforced.
- Research, source fetching, generation planning/pilot and response regression: 105 tests, 884 assertions passed.
- Database input substitution test: 1 test, 13 assertions passed. Forged source URLs, cross-destination IDs and invented distances cannot enter the frozen manifest.
- Discovery regression including balanced local-guide selection: 62 tests, 183 assertions passed.
- Fetch compatibility regression: 23 tests, 59 assertions passed. A complete tool response with more than 30 narration blocks is accepted within the existing 2 MB byte limit and a 100-block cap. Exactly one matching fetch/result is still required, and partial, mismatched, unsafe and oversized responses still fail.
- Existing real dashboard browser checks: HTTP 200, eight current properties, viewports 320/390/768/1440, zero console errors, missing CSRF 419, unsigned/tampered links 403, unauthenticated API 401. No editorial review actions submitted.
- Shared deadline/research regression: 28 tests, 290 assertions passed.
- Exact source-fragment provider checks: 7 tests, 30 assertions passed. A real fetched dining page produced six items, all six independently approved, with server-copied exact quotations.
- Writer response/semantic-contract regression after prompt corrections: 19 tests, 127 assertions passed.
- Bounded-heading writer wire contract and local response validation: 3 tests, 21 assertions passed; V2 headings remain unrestricted and V3 citation IDs remain closed to the supplied catalogue.
- Protected ingestion/location files: all nine match their pre-task hashes. An intermediate full-row history comparison found no changes or deletions in the original 19 drafts, 439 groundings, 82 sections, 10 review events, eight remediation rows, 23 semantic candidates or 23 semantic decisions.

## Acceptance coverage

| Cases | Evidence |
| --- | --- |
| A, B, C, L, M, O, P | `LocalGuideGenerationTest`: long and factual fallback articles, current-fact revision, unchanged deduplication, preserved previous draft, unpublished review state |
| D, E, H, I, J | `LocalGuideValidationTest`, `LocalGuideSemanticProviderTest` and the real 18-case semantic corpus |
| F, K | `LocalEvidenceProviderTest`, `LocalEvidenceCatalogueTest`, source fetcher and URL-safety regressions |
| G, R, S | PostGIS catalogue radius/isolation checks, private coordinate omission, exact input projection and database substitution rejection |
| N | Three independent rejected attempts, original 900-second delay, exhausted on failure three, append-only decisions |
| Q | Server-rendered links from frozen IDs, exact semantic/body binding, signed preview tests and browser link inspection |

The real-run discovery check exposed first-search starvation: one news search could consume all ten candidates before later guide searches were considered. When local guides are enabled, selection now prioritizes fetched pages and takes search results in rounds across tool calls. The old selection remains unchanged when the flag is off. The prompt reserves guide searches separately from the existing exact dated-change window. Neither candidate ordering nor an evergreen listing establishes verified evidence or a recent change.

## Controlled local Docker run

The three forward migrations were applied explicitly with their individual `--path` arguments. The policy configuration command activated `content-generation-v3-local-guide`; Horizon workers and the scheduler were reloaded. Runtime checks confirm generation enabled with scope `full`, local guides enabled, Google Places disabled, publishing disabled and zero failed queue jobs.

Real source snapshots 18 (Monterrey) and 22 (Guadalajara) were replayed through `IngestProperty`. Both returned `unchanged`; neither generated duplicate property facts or a draft. Guadalajara's completed run 60 supplied six local attractions. After the observed source-parser fixes, one explicit operator check advanced only that successfully completed destination's next check and created run 61 through `ClaimDestinationResearchCycle`. Existing counters, attempts and finalizations were retained. Its normal Horizon verification and assessment jobs finalized successfully with 13 usable items: four restaurants, six attractions, two food items and one destination item, across three fetched source URLs. No private coordinates enter the frozen generation manifest and every distance is null.

The source property facts did not materially change, so the deliberately requested validation article uses the existing editorial regeneration path: review event 11, generation request 22, property snapshot 22, parent draft 18. This is not presented as a new first-party property-change event. Positive new/materially changed automatic triggering is covered by the isolated database integration tests; the real unchanged replay verifies live deduplication. The draft itself is generated and independently checked by real Claude through Horizon.

Commands used for the controlled run (the PHP audit helpers and JSON outputs are retained as ignored local artifacts):

```powershell
docker compose exec -T ai-content-api php storage/app/local-guide-audit/prepare-e2e.php 22
docker compose exec -T ai-content-api php storage/app/local-guide-audit/refresh-guadalajara.php
docker compose exec -T ai-content-api php storage/app/local-guide-audit/pump-e2e.php 61
docker compose exec -T ai-content-api php storage/app/local-guide-audit/status-e2e.php 22
docker compose exec -T ai-content-api php storage/app/local-guide-audit/create-e2e-draft.php 22
docker compose exec -T ai-content-api php storage/app/local-guide-audit/audit-input.php
docker compose exec -T ai-content-api php storage/app/local-guide-audit/draft-status.php
```

The bounded E2E dispatcher only claims already-due work for the named run and sends the existing jobs to Horizon. It never changes retry timestamps or failure budgets. The ordinary scheduler dispatched all three attempts of request 22. Attempt one timed out at the original 90-second transport limit. Attempt two failed the existing superlative check on a negated pricing disclaimer. Attempt three reached the independent semantic verifier, which rejected collective district wording and an inferred arrival benefit. Request 22 exhausted normally with three failures and no saved draft; all of that history remains intact.

Non-saving real-writer diagnostics then checked the exact frozen catalogue. These caught a district-wide heading, an unsupported nearby heading and a changed local dish name. The writer now uses topic-only headings in the English V3 property JSON schema, preserves unfamiliar names, keeps pricing factual, avoids inferred property benefits and limits optional planning to a neutral ordering of verified names. Other locales retain their existing heading schema. V2 output, the independent semantic prompt, model, failure budget and decision rules were not changed. No diagnostic answer is inserted into the draft tables or reused as a pre-approved production response.

The corrected non-saving diagnostic passed lexical validation and all 25 independent semantic units in 103.82 seconds. The guarded follow-up editorial request requires that success artifact to match the current writer file hash, the original request to remain exhausted and the previous property draft to match the original immutable parent context. This created review event 12 and request 23 against parent draft 18. It uses a distinct idempotency key, immediately revokes its temporary operator grant, and starts a fresh normal Horizon generation rather than persisting the diagnostic text.

### Final real result

Request **23** completed on its **first attempt**, with **zero failures**, at **2026-09-29 08:11:39 UTC**. It created **draft 20**, a 496-body-word Guadalajara property/local guide, with **29/29 semantic units passed**, `needs_review` and `not_published`. The frozen catalogue contains 13 verified local evidence items: four restaurants, six attractions, two food items and one destination item. The article includes an optional ordering of verified dining places and 16 paragraph-level links, all resolved from three fetched source URLs. Body hash: `6fe1ee348fdf61d7347fe34b07b0756dcab1e2284d45d2a70afefb21cfd88fac`.

This catalogue contains 318 descriptive evidence words and therefore uses the intermediate 320–850-word acceptance range. The real article is intentionally shorter than 700 words. The richer 600–1300 range remains available when the catalogue has at least eight items and 400 descriptive words; integration tests exercise a 700-plus-word draft. No unsupported essentials or invented distance were added to fill space.

The real browser check passed at widths **320, 390, 768 and 1440**, with **zero console errors**. It checked all 16 links against the frozen catalogue, safe new-tab attributes, 13 expandable evidence items, unpublished/review state, and historical draft **18** without newly attached local evidence. Desktop and mobile screenshots are in `verification/local-guide/browser-guide/`.

The final full-row history comparison passed: all original **19 drafts**, **439 groundings**, **82 sections**, **10 review events**, **8 remediation rows**, **23 semantic candidates** and **23 semantic decisions** are unchanged and present. New rows are append-only. Drafts 4–19 were neither regenerated in bulk nor altered. The nine protected ingestion/location files still match their pre-task hashes.

Runtime: V3 active, generation scope `full`, local guides enabled, publishing disabled, Google Places disabled, zero failed queue jobs; all five Docker services running with database and Redis healthy. This activation is in the existing local Docker installation, not a deployment to the external 9bnb.com website.

Final verification commands from the repository root:

```powershell
docker compose exec -T ai-content-api php storage/app/local-guide-audit/create-e2e-corrected-draft.php
docker compose exec -T ai-content-api php storage/app/local-guide-audit/draft-status.php 23
docker compose exec -T ai-content-api php storage/app/local-guide-audit/audit-input.php 23
node verification/tools/check-local-guide.cjs verification/local-guide/browser-access.json verification/local-guide/browser-guide 'Designer villa by Guadalajara'
docker compose exec -T ai-content-api php storage/app/local-guide-audit/history.php > verification/local-guide/history-after.jsonl
node verification/tools/compare-content-history.cjs verification/local-guide/history-before.jsonl verification/local-guide/history-after.jsonl verification/local-guide/history-comparison.json
docker compose exec -T ai-content-api php storage/app/local-guide-audit/runtime.php
docker compose ps
```

The browser tool requires Playwright available to Node and a current private access file; temporary browser/operator grants are revoked after verification. The idempotent corrected-request helper returns the existing request if repeated. Generated artifacts, source snapshots and private access links stay ignored by Git. No commit, push, bulk migration of old articles, website publication or remediation rerun was performed.
