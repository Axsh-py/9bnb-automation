# Planned article generation and private content studio

The [final production audit](20-FINAL-CONTENT-AUDIT.md) records subsequent locale,
slug, editorial revision, signed-preview and cleanup corrections. The original
verification below describes the preserved first draft, not a silently edited version.

This phase connects completed destination research to a baseline article opportunity, a completed SEO plan and a property-aware generated draft. It retains the existing Laravel domain services, PostgreSQL audit guards and Horizon queues. Google Places remains disabled.

## Policy and lineage

- Trusted baseline evidence can create a low/medium priority article when inventory, subject uniqueness and exact eligible claims permit it.
- Baseline evidence still cannot update an existing article. Repeat/nonmeaningful evidence cannot authorize article creation. Research finalization remains truthful: baseline evidence does not imply meaningful change.
- Migration `2026_09_18_052946` changes only the baseline CREATE type allow-list in the opportunity guard. It uses the active schema rather than hardcoding `public`, so isolated PostgreSQL tests cannot replace an operational function. Rollback locks creates and refuses if baseline article history exists.
- Migration `2026_09_18_060000` adds immutable `content_generation_contexts`. Each opportunity request binds one completed SEO plan and an optional exact current property in the same destination. The context must exist atomically before evaluation.
- An opportunity request retains its existing identity. Property association lives in its immutable context; this deliberately does not impersonate a standalone property request. Resolve `draft.request_id → context.property_snapshot_id / context.seo_plan_id` for exact provenance.
- Database guards compare frozen property facts, opportunity claims, destination metadata, SEO response/hash and policy to canonical database projections. Draft commit requires a live owned attempt, the active immutable policy and a still-current property. Every paragraph retains persisted grounding.
- The worker executes PostgreSQL's canonical JSON representation, preventing object-key order differences from incorrectly rejecting a valid manifest.
- Expired generation leases consume the finite failure budget and enter normal backoff. They cannot retry indefinitely.
- The writer's structured schema enumerates the exact available evidence IDs and property fact paths. Domain and database checks still validate citations independently. English numeric grouping may express the same exact supplied amount (for example `5,500.00` and `5500.00`); different values, malformed grouping, missing paragraph citations and unsupported locale assumptions remain rejected. Rejection diagnostics contain only controlled rule names and structural field paths, never model prose or transport errors.

## Anthropic transport compatibility

Sonnet 5 enables adaptive thinking by default. A valid completed structured response may contain thinking prefixes before the final text block. `StructuredAnthropicMessage` selects exactly one final text answer, ignores bounded, structurally valid thinking prefixes and never persists reasoning. Truncation, refusal, tool calls, missing text, multiple text blocks and trailing blocks remain invalid. The existing JSON schemas and domain grounding validators still validate the entire final answer.

Sources: [Anthropic Sonnet 5 migration guide](https://platform.claude.com/docs/en/models/sonnet-5/migration-guide), [structured output documentation](https://platform.claude.com/docs/en/build-with-claude/structured-outputs).

## Authoritative website inventory

The website command `ai-content:export-content-inventory {city} {region} {country_code}` performs a consistent complete scan of blog posts and custom pages across all statuses/locales. It includes drafts as well as published content and does not infer language. Existing destination mappings select related articles. Global legal pages are excluded from destination surfaces. Unknown blog/page mappings, unhandled help articles and scan overflow fail closed.

The command is installed in both the connector source and the active staging source. It does not modify the website database. The operator imports its fresh UTF-8 JSON export through:

```text
php artisan content:import-website-inventory <destination> <export.json>
```

This is an operator-trusted CLI boundary, not an unauthenticated public import API. The importer verifies exact destination scope, complete/all-locale flags, counts, timestamp and source identity, then invokes `RecordAuthoritativeContentInventory`. Replays preserve the original observation and never refresh its validity. Export again before future evaluations when inventory is stale.

## Execution and review

Activate locale/feature configuration with the existing `content:configure-seo-policy` and `content:configure-generation-policy` commands. Previous policies remain immutable.

```text
php artisan content:advance-finalization <finalization> --property-snapshot=<snapshot>
```

Each invocation advances the next eligible stage using existing claim services and queues. Repeat after the current stage completes. This command respects ownership, terminal state, finite budgets and retry time; it never resets history or inserts prose/decisions manually. Dispatch failure is recorded through the corresponding domain failure service.

If a completed general evaluation selects a different surface, an operator may record one explicit article intent using `--request-article`. Migration `2026_09_18_071000` preserves the original terminal evaluation and all opportunities, and binds a separate evaluation to an immutable `content_article_editorial_requests` row. There can be only one such intent per finalization; a running/exhausted general evaluation or an existing article cannot be bypassed. Repeated commands return the same requested evaluation, including its terminal result and spent retry budget. The existing dispatcher, ownership fencing, three-failure limit, backoff, authoritative inventory, exact claims, baseline restrictions and global subject fingerprints apply to it. The frozen request restricts decisions to at most one article CREATE, while no-action remains valid. The DB independently rejects other surfaces. This is an editorial scope, not a manually supplied opportunity or a reset of the classifier's earlier result.

For a combined pilot, configure both the exact property identity and the opportunity ID. The dispatcher treats these as one planned article, waits for a completed SEO plan and does not seed an additional standalone property article.

```text
php artisan content:preview-draft <draft> --hours=24
```

The private `/content-studio/drafts/{draft}` page reads persisted draft sections, the bound SEO plan/property, destination and verified evidence. It reuses the website logo, green palette and rounded-card style. Desktop/mobile layouts, a source evidence disclosure, Markdown download and print styling support editorial review.

Signed links expire after 1–168 hours. Unsigned, altered and expired links are rejected. Draft responses disable caching/indexing, escape dynamic content and enforce a restrictive CSP. API keys, prompts and ownership tokens never enter the page.

Publishing, approval and editing are not represented as working actions: this phase produces an immutable unpublished draft for human review. No CMS publication is performed.

## Validation artifacts

The workspace `verification/` directory contains the pre-migration database backup and, after live verification, the generated article, screenshots, PDF and browser result. Detailed test reports remain in `laravel-microservice/storage/logs/hacienda-*.xml`. Final live record IDs and service state are recorded in the completion report.

The September 18 validation persisted article opportunity 2, SEO plan 1 and Claude draft 1 (371 words) for Hacienda snapshot 17 and finalization 5. All eight paragraphs have persisted grounding links. The general guide opportunity and failed attempts remain intact. Desktop/mobile, download, print and unsigned-link rejection passed; Horizon and the scheduler are running, with Google Places disabled and no failed queue jobs at final verification. The generated copy and SEO proposals still require the editorial review described in the [full verification report](../verification/hacienda-production-report.md).
