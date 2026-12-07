# Final content pipeline audit

This is the 18 September audit snapshot. The subsequent real revision, policy
activation and immutable SEO correction are recorded in
[the 20 September continuation](21-HACIENDA-EDITORIAL-REVISION.md).

## Release status

The existing Hacienda pipeline and immutable Draft 1 are preserved. The code now
addresses the SEO catalogue language defect, ingestion-key slugs, obvious FAQ
paraphrases, permanent signed previews, and long-content/mobile/print presentation.
The actual saved SEO proposal and article still require a real provider revision;
they have not been silently rewritten in SQL or in the preview.

The execution approval review currently blocks that provider submission despite the
task's regeneration instruction. It requires explicit permission to send Hacienda
listing facts, verified destination evidence and SEO metadata to the configured
Anthropic/Claude API and persist a new unpublished revision. No revision request or
provider call has been made during this audit.

## Scope and source control

This workspace has a staged initial skeleton and an otherwise untracked application.
Consequently, `git diff` alone is not a record of the implementation. The audit takes
a before-file hash manifest and classifies all staged/untracked files, including
the earlier phase manifest, rather than claiming a conventional 53-file Git diff.
Existing staging, source files and historical records are preserved. Nothing is
committed or pushed.

`verification/tools/audit-working-tree.cjs` produces a complete per-file A–H
classification, hashes, changed-since-audit flags and a redacted credential scan in
the local `verification/final-working-tree-audit.json` report. Categories are:

| Category | Retention rationale |
|---|---|
| A | Application, commands, services, integration or reusable tooling |
| B | Versioned database migration and integrity constraints |
| C | Regression tests and fixtures |
| D | Required project, operational and audit documentation |
| E | Real client preview, templates and assets |
| F | Development snapshots and temporary inspection helpers; excluded |
| G | Generated reports, screenshots, PDFs and database backups; excluded |
| H | Unexplained changes requiring resolution |

The final inventory contains 401 commit candidates. Including preserved/excluded
items from the before-audit manifest, the classification is A: 250, B: 38, C: 80,
D: 19, E: 14, F: 94, G: 20 and H: 0. The credential scan found no matches in commit
candidates. These counts cover the existing application as well as this audit;
they are not a claim that this audit changed 401 files. The earlier phase's available
manifest lists 49 entries, including its ignored environment configuration and two
one-off scripts; the reported 53-file figure is not reproducible as a Git diff in
this initially staged/untracked workspace.

## Cleanup

Seven PHP utilities were moved out of `laravel-microservice/storage/logs` to the
ignored local `verification/archive` directory:

- `ExportAiContentInventory.php`
- `hacienda-export-draft.php`
- `hacienda-lint.php`
- `hacienda-service-status.php`
- `hacienda-v7-inspect.php`
- `seo-planning-schema-audit.php`
- `staging-inventory-inspect.php`

The inventory exporter is legitimate integration code. Its maintained source now
lives in `integration/website/app/Console/Commands/ExportAiContentInventory.php`.
It bounds related location reads and reports controlled errors without raw database
exception text. It is a read-only website CLI integration, not an AI-backend route.

The one-off `hacienda-studio-check.cjs` and `write-hacienda-report.cjs` were also
archived. Reusable browser, lineage-inspection and working-tree checks now accept
arguments under `verification/tools`, without user-specific package locations or
scenario IDs in their implementation. Old PDFs, screenshots, reports, backups and
patch-review bundles remain on disk but are excluded from commit candidates.
No runtime log, evidence, database record or user's final PDF was deleted.

## Retained production changes and editorial corrections

- The previous baseline-article, exact SEO/property-context and explicit article
  intent services, migrations and regressions remain intact.
- `RequireExpiringContentPreview` requires a bounded expiry for both signed routes.
  Missing, expired, altered and permanent signatures fail closed. Draft identifiers
  are numeric route parameters.
- `RejectRepeatedFaqs` rejects exact duplicate answers and conservative lexical
  paraphrases using their cited source sets. Different answers remain valid. This
  is bounded deterministic detection, not a claim to detect every semantic synonym.
- The writer prompt requires distinct guest needs, permits omission of optional
  FAQs, avoids repetition of one historical claim and removes a prose-length target.
  The existing minimum/maximum policy, numeric grounding, exact reference checks and
  strict response shape remain enforced.
- SEO v2 catalogue entries come exclusively from the explicitly configured locale
  vocabulary. Raw source statements remain available as evidence but cannot be
  copied into metadata/headings in an unverified language. The planner still selects
  exact validated nodes; arbitrary translation or new factual claims are not enabled.
- Slugs use public city/region names, normalize supported accents, avoid duplicated
  city/region components and resolve inventory/plan collisions with bounded suffixes.
  Canonical ingestion keys, validation tags and raw opportunity IDs are excluded.
- An explicit editorial revision binds its parent unpublished draft, exact opportunity,
  property snapshot and locale. SEO and generation reuse existing claim/queue/persist
  services. One request per parent prevents duplicate commands or exhausted attempts
  from resetting retry budgets. Completed ancestors are immutable; ordinary dispatch
  does not request new revisions automatically.
- The studio displays the property/destination clearly, exposes the saved language
  and proposed slug, supports mobile download/print and wraps long content. Article
  headings have a consistent hierarchy. PDF headings stay with their paragraphs;
  long sections may span pages. No approval/edit/publish action is simulated.

The application, providers, jobs, routes, configuration defaults and migrations were
searched for the listed validation identities. Scenario identities remain only in
documentation, test/verification inputs and the existing local environment's explicit
pilot selection; production decisions use arguments and persisted model relations.

## Migration audit

The three earlier applied migration files retain their original SHA256 hashes:

| Migration | Finding |
|---|---|
| `2026_09_18_052946` | Baseline article CREATE only; meaningful evidence still required for article UPDATE. Rollback locks creates and refuses incompatible history. |
| `2026_09_18_060000` | Immutable completed SEO/property context, current-source checks, canonical manifests and live-attempt draft fencing. Forward-only to preserve provenance. |
| `2026_09_18_071000` | One explicit article intent after a completed general evaluation; exact scope and independent bounded evaluation. Forward-only audit history. |

One new migration, `2026_09_18_090000_correct_seo_editorial_provenance`, fixes the
database-owned catalogue/slug defects and the uniqueness constraint that previously
made an audited correction of a completed draft impossible. It preserves v1 policies,
original evaluations, drafts and finite budgets. New revision bindings are immutable,
unique and checked independently by PostgreSQL. It is forward-only; it does not
delete or update saved prose. The operational database was backed up before applying
it. Test schemas exercised it before the operational migration.

## Security and worker review

Private responses retain no-store/noindex/noarchive headers, no-referrer, nosniff,
HTML escaping and restrictive CSP. Preview/download routes validate exact signatures
and expiry; modifying a draft ID or query invalidates access. Sources are shown as
selected statements/domains, not raw research/provider payloads or prompts. Browser
checks inspect page source for internal token/secret fields.

Structured Anthropic handling still accepts one completed JSON answer after valid
thinking prefixes; reasoning is discarded. Tool calls, refusal, truncation, multiple
answers, unsupported shapes, duplicate keys and foreign evidence fail closed.
Transport output is bounded; controlled diagnostics never contain provider prose or
credentials. Generator workspace-header validation now matches the other adapters.

Queue ownership, one-shot execution, expiry accounting, duplicate delivery, active
policy checks, current property checks and atomic persistence remain in place.
Article CREATE/UPDATE restrictions, inventory authority, exact claim/fingerprint
deduplication and destination guide/page/FAQ behavior are regression-tested.

## Verified data lineage

| Record | Current persisted identity |
|---|---|
| Property | Hacienda; snapshot 17; original website identity `lmpbjk7nmj5utxk` |
| Bound ingestion identity | `9bnb_main_website/lmpbjk7nmj5utxk__demo_nogoogle_v7` |
| Destination | 12; El Marqués, Querétaro, Mexico |
| Research run | 23 |
| Verification | 8; completed; one verified source and one claim |
| Evidence claim | 1; baseline destination context |
| Assessment | 5; completed; `baseline_complete` |
| Finalization | 5; `succeeded_no_change`; meaningful change remains false |
| Opportunity | 2; article CREATE; low priority |
| SEO | 1; English locale; original mixed-language proposal preserved |
| Generation | Evaluation 1 / request 1; completed |
| Draft | 1; 371 words; `needs_review` / `not_published` |
| Revision | None yet; real provider execution awaiting approval |

Draft 1's body hash remains
`5dc1e37c65d9ab8970ee8b95a2b370d234e6e3694e1361c67b78130c296acb2e`.
Its eight paragraphs retain their property/evidence bindings. The single source
supports destination history, not Hacienda's age or heritage status. The duplicated
historical FAQs and Spanish meta description are explicitly identified as unresolved
in this saved historical version; the UI does not conceal them.

## Verification commands and artifacts

Run from the repository root:

```text
docker compose exec -T ai-content-api php -d memory_limit=512M vendor/bin/phpunit --log-junit storage/logs/final-audit-full-512m.xml
docker compose exec -T ai-content-api php vendor/bin/phpunit --filter 'ContentGenerationPlannedTest|SeoEditorialQualityTest|RepeatedFaqTest' --log-junit storage/logs/final-audit-final-editorial.xml
node verification/tools/audit-working-tree.cjs verification/final-audit-before.json verification/final-working-tree-audit.json
node verification/tools/check-content-studio.cjs verification/final-audit/preview-url.txt verification/final-audit
```

The complete application suite passed **689 tests / 5,537 assertions / zero failures,
errors or skipped tests**, exit code 0 (13m25.680s; peak memory 151 MB). This is the
complete Unit + Feature suite, broader than the previous 336-test benchmark; it does
not mean 353 tests were added in this audit. It includes the requested opportunity,
generation, SEO, preview, structured-message and assessment-provider regressions.

The focused final editorial run passed **16 tests / 310 assertions / zero failures**.
Syntax checks passed for all 330 application/configuration/migration/route/test PHP
files, plus the moved website integration command and reusable lineage inspector
(332 total). JavaScript syntax checks and `git diff --check` passed. Exact JUnit
counts and per-class results are saved as `verification/final-audit/test-results.json`
and `focused-suite-results.json`; per-file retention is in `file-review.md` and the
complete working-tree JSON inventory.

The initial complete run exhausted the CLI process's 128 MB limit during an existing
oversized-response fixture. The rerun raises only that test process to 512 MB; no
production worker or provider response-size limit was changed and no test was removed.

Real preview route: `/content-studio/drafts/1`. Issue a fresh expiring link with
`php artisan content:preview-draft 1`; signed links are excluded from source control.
The browser run verified HTTP 200, unsigned/altered HTTP 403, eight real paragraphs,
download, print PDF, no browser errors and no horizontal overflow at 320, 390, 768
and 1440 pixels, including a separate long-content DOM stress check. The PDF and
screenshots were captured from the saved draft before that stress check.

Local artifacts: `verification/final-audit/records.json`, `browser-results.json`,
`desktop-top.png`, `desktop.png`, `mobile.png`, `article.md`, `article.pdf` and
`preview-url.txt`. The backup is `verification/final-audit-before.dump`.

Horizon and the scheduler were restored after the migration. The service check found
both running, PostgreSQL/Redis healthy, zero failed jobs and Google Places disabled.
The original draft is still unpublished, and the editorial revision table is empty.
The final refreshed lineage export at 09:30 UTC also confirms Horizon running, zero failed
jobs, Google Places disabled, debug disabled and the unchanged unpublished draft.

## Remaining release step

Authorize and execute the real unpublished revision through `content:revise-draft 1`,
activate the configured SEO v2 policy, then inspect the new persisted SEO/article and
rerun the browser/export checks against its new draft ID. Repeat the command only
after the prior stage finishes; the command preserves backoff and terminal history.
Human publishing approval remains separate. No live website deployment or CMS
publication is part of this audit.
