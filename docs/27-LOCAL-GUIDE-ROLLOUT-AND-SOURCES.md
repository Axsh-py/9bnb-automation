# Local guide rollout and source clarity

The user requested local guides across the existing eligible properties and an audit of the article links. This authorizes a controlled upgrade of existing drafts into new unpublished versions; all previous versions and review/remediation records remain intact.

## Audit

- V3 is active globally, but activation intentionally did not regenerate existing articles. Guadalajara was the single deliberately regenerated validation property. The normal property-change scanner correctly skips unchanged facts.
- At the start, the Studio had eight eligible entries. Seven had older property-only drafts, across six destinations; two properties share El Marqués research. One entry is explicitly labelled as a demo.
- Guadalajara's 13 evidence items cite three fetched editorial pages. A direct source-page audit found the named places and supporting material on those pages. The confusing part is the presentation: venue-name link labels resemble venue homepages even when they point to a multi-venue editorial article.
- Repeated source URLs appear several times in a paragraph when several places share the same source. Existing immutable evidence already contains exact supporting excerpts and the source page title, so clearer citations do not require guessing new URLs or rewriting saved drafts.

## Implemented behavior

1. An append-only upgrade queue for existing unpublished property drafts, unique per property snapshot and policy. It reuses fresh destination catalogues, makes the existing scheduler research missing catalogues, and uses the existing regeneration, ownership, retry and semantic-verification paths. Published, unlisted, inactive, changed and already-enriched properties are excluded or superseded as appropriate.
2. Source references grouped by exact URL, with publisher, source type, saved page title and inspectable supporting passages for the paragraph's exact evidence IDs. Official venue pages and editorial articles receive different labels.
3. Studio visibility into local-guide coverage and queued upgrades. Historical versions continue to show only their own frozen evidence. Both preview layouts count local-guide sources as well as dated research sources.
4. Automatic coverage scanning when `LOCAL_GUIDE_UPGRADE_EXISTING=true`, gated by enabled local guides, the active V3 policy, enabled generation and full scope. This setting is enabled in the current local stack; the example configuration defaults to false. Newly added properties still use the existing first-draft pipeline. If that produces a property-only draft during a research outage, the coverage scanner can subsequently request a guide when verified evidence becomes available.
5. Upgrades retain the previous article while waiting for verified evidence. They do not consume generation attempts on another property-only fallback. After 45 minutes the Studio explicitly reports waiting for verified research. The persisted `fallback_after` timestamp is the deadline for that notice; the fallback is the existing article. The first-draft pipeline's independent bounded fallback is unchanged.
6. The bounded dispatch query skips waiting research and active generation, so early waiting properties cannot starve later ready properties. Shared destinations reuse their existing catalogue and research state.
7. Real semantic rejections exposed unsupported size/proximity wording and a combined museum/park heading without a park. V3 writer instructions now prohibit those inferences explicitly; its English heading choices offer separate museum, park and landmark topics. The independent semantic verifier and V1 policy were not weakened or modified.
8. A conflicting marketing listing title is not accepted as evidence of property type or proximity. The writer uses neutral property/city wording when a name such as “steps from” conflicts with explicit facts or missing distances. It does not alter the original property record.
9. Calendar-bound activities are excluded from the evergreen catalogue before category limits are applied, so dated events cannot crowd out permanent attractions. Raw research is preserved. Extraction and the independent page verifier also reject temporary events as evergreen places. This closes a discovered eligibility gap; the completed Mexico City guide had already selected permanent places and did not cite the dated events found in the raw research.
10. Supporting passages optionally include **Find this place on the source page**. This adds a text fragment only when the exact place name appears in the saved excerpt. The canonical citation remains available. Highlighting depends on browser support and the current page text; it is a navigation aid, not a claim that a publisher provides a venue-specific page. See [MDN text fragments](https://developer.mozilla.org/en-US/docs/Web/URI/Reference/Fragment/Text_fragments).

No publishing, Google Places activation, retry reset, historical data rewrite, commit or external website deployment is part of this work. The before-state database backup and full-row audit snapshots are in the ignored `verification/local-guide-rollout/` directory.

## Operations

The forward migrations `2026_09_29_110000_add_local_guide_upgrade_requests`, `2026_09_29_120000_enforce_evergreen_local_guide_catalogue`, and `2026_09_29_130000_rank_evergreen_local_evidence_before_category_limits` are applied. The ordinary minute-based generation dispatcher plans and advances eligible upgrades; the research scheduler and Horizon perform the existing verification/finalization and generation work. All existing geography, freshness, closure, source-fetch and distance guards remain in the catalogue.

```powershell
docker compose exec -T ai-content-api php artisan content:upgrade-local-guides
docker compose exec -T ai-content-api php artisan content:upgrade-local-guides --status
docker compose exec -T ai-content-api php artisan content:property-status
```

The first command previews remaining eligible properties without writing. `--apply --operator=...` explicitly queues a bounded batch when automatic coverage is disabled. Repeated runs do not create additional authorizations or reset exhausted evaluations. `--status` shows original parent, generated draft, normal retry time and failure count. An exhausted generation remains visible for operator investigation.

Seven authorizations were recorded at approximately **2026-09-29 09:05:49 UTC**, covering Monterrey, Cancún, Mexico City, Tijuana, Dpto Mezquite, Hacienda, and the explicitly labelled Capilla/Tepatitlán demo record. Guadalajara already had draft 20 and was skipped. The eight Studio entries include that one demo record; they are not eight customer-owned production listings.

## Verification

- Final regression run: **33 tests, 480 assertions**, covering queue idempotency, history, stale properties, waiting research, fair bounded dispatch, automatic coverage, exhausted retries, citation grouping and bindings, optional source locators, the signed preview, dashboard access/review behavior, evergreen event filtering before category caps, evidence verification, and the writer's separate V3/legacy contracts.
- Pint on the changed PHP files and JavaScript syntax checks passed.
- Real browser checks passed for all seven saved guides at 320, 390, 768 and 1440 pixels, including exact saved passages, safe source URLs, historical version isolation and zero console errors. Tijuana and Hacienda also passed exact DOM-to-evidence checks for nine and eight source-navigation links respectively. Missing region fields no longer appear as “null” in the heading.
- The standalone signed preview passed source-count, citation, responsive-layout and CSP checks; the final navigation check verified 14 grouped citations and 15 source locators.
- A full-row comparison preserved all original 20 drafts, 455 groundings, 91 sections, 12 review events, eight remediation records, and 25 semantic candidates/decisions with **zero changed or missing rows**. Current totals at that check were 26 drafts, 556 groundings, 142 sections, 19 review events, eight remediations and 34 semantic candidates/decisions. New rows are append-only.
- All nine protected ingestion/location files and the original `SemanticGroundingPolicy.php` match the pre-task hashes.

The repository's original `AGENTS.md` explicitly required Laravel Boost setup. Five development-only dependencies were installed with zero package updates/removals. Generated guidance was read. Boost browser logging is disabled in `config/boost.php` because its inline injection conflicts with the Studio's existing strict CSP; the CSP remains intact.

## Real execution

Current saved versions:

| Property | Request | Draft | Words | Local items | Distinct pages |
| --- | ---: | ---: | ---: | ---: | ---: |
| Guadalajara | 23 (existing) | 20 | 496 | 13 | 3 |
| Cancún | 25 | 21 | 369 | 9 | 2 |
| Capilla/Tepatitlán **demo** | 24 | 22 | 353 | 10 | 2 |
| Mexico City | 27 | 23 | 338 | 9 | 3 |
| Dpto Mezquite | 28 | 24 | 302 | 6 | 1 |
| Hacienda | 29 | 25 | 354 | 6 | 1 |
| Tijuana | 30 (operator correction) | 26 | 263 | 6 | 1 |

All these drafts have passed independent semantic verification and remain `needs_review` / `not_published`. Shared El Marqués research serves Dpto Mezquite and Hacienda without a second discovery cycle. Missing categories are omitted instead of invented.

Tijuana's original request **26** remains exhausted with all three failed attempts preserved: two semantic rejections, followed by an invalid provider response whose exact cause cannot be recovered because the invalid response was not retained. After the writer corrections, a separate non-saving real diagnostic passed all **20** semantic units. One idempotent, explicitly labelled operator correction created request **30**, which completed on its first attempt. This is not an automatic retry-budget reset; the ordinary coverage scanner never recreates an exhausted upgrade. Its status command continues to report the original request 26 audit, while the property dashboard shows the successful newer version.

Monterrey's research encountered `provider_upstream_unavailable`. After the normal retry became due, run **68** started at **10:12:59 UTC** and the provider again returned unavailable. The persisted next retry is **2026-09-29 11:14:21 UTC / 15:14:21 Dubai**, with two unsuccessful cycles. Its existing draft is retained while the authorized upgrade waits for verified evidence. No retry timestamp or failure counter was reset. A queued upgrade does not mean a new guide has already been generated. The software rollout is active; Monterrey's new guide remains dependent on a successful provider response and source verification.

Final local runtime checks: all five Compose services are up, PostgreSQL and Redis report healthy, Horizon is running, and the failed-jobs table is empty. Local guides, automatic upgrades and full-scope generation are enabled. Publishing and Google Places are disabled. The temporary observer process was stopped after the provider deferral; the ordinary scheduler remains active. The audit-only browser grant was revoked and confirmed to return HTTP 403. Existing user accounts and their access remain intact.
