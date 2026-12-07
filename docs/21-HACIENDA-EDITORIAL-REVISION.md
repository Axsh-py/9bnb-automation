# Hacienda editorial revision verification — 20 September 2026

## Current outcome

Real Anthropic Draft **3** is persisted and verified: **396 stored words / 367
paragraph words**, English, `needs_review`, `not_published`. It uses Revision **3**
(parent Draft 2), SEO evaluation/plan **6/6**, generation request/evaluation **4/4**,
property snapshot **17**, authoritative inventory **2**, and evidence claim **1**.
Manual review of the intermediate Draft 2 found a repeated historical FAQ; the
deliberate child revision removed the optional FAQ. Final acceptance is below.
Nothing has been published or deployed to the live website.

## Actual starting state and correction

At inspection, the scheduler had already resumed SEO evaluation 4 after authoritative
inventory snapshot 2 arrived. It completed at 13:27:34 UTC, before this continuation's
first database inspection. The active database policy was still `seo-planning-v1`,
although the repository configuration contained v2. Consequently, immutable Plan 4
still contained Spanish H1/meta text and two overlapping visitor questions.

Changing the configuration file alone did not activate the immutable policy. The
existing `content:configure-seo-policy` command explicitly activated policy 3,
`seo-planning-v2`. This selects reviewed vocabulary for the exact configured locale;
it does not translate or copy raw source-language statements into SEO fields.

Migration `2026_09_20_140000_preserve_legacy_seo_plan_corrections` permits one linked
replacement of a completed v1 plan within the same editorial revision, only after
v2 is active and before generation has bound a plan. Evaluation 5 supersedes 4;
evaluation/plan 4 remain completed and immutable. This correction reused Revision 2.

The database independently enforces the prior completed plan, same opportunity,
destination and revision, v1-to-v2 transition, no existing generation request, and
one successor. Existing terminal/ownership/lease triggers are unchanged. Dispatch
and claims select the latest evaluation; exhausted replacements cannot be reopened
or replaced again. Generation cannot bind an obsolete revision plan. The migration
is forward-only so historical plans and their correction relationship cannot be lost.

An AI database backup was saved before applying the migration. The staging database
was not restarted, recreated or modified. Inventory 2 was already complete and fresh.

## Persisted SEO for the final child revision

| Field | Value |
|---|---|
| Editorial revision | 3, revision number 1, parent Draft 2 |
| SEO evaluation / plan | 6 / 6; real Anthropic; completed second attempt |
| Earlier preserved evaluation / plan | 4 / 4 and its replacement 5 / 5, under Revision 2 |
| Policy | 3, `seo-planning-v2` |
| Locale | `en` |
| SEO title | El Marqués visitor information |
| H1 | El Marqués visitor information |
| Meta description | Plan a stay in El Marqués with verified destination context and information for a thoughtful visit. |
| Slug | `el-marques-queretaro` |
| FAQ question | What should visitors know about El Marqués? |
| Outline | Overview; Verified information; Frequently asked questions |
| Inventory | Snapshot 2, one matching item; complete; valid until 21 September 13:24:43 UTC |

English metadata and headings contain no Spanish source sentence. The single FAQ
question avoids the earlier pair of equivalent questions. The public slug contains
no ingestion key, validation tag or raw record ID. Evidence claim 1 remains in the
frozen input as the only destination factual source.

## Generation and preservation

Generation request/evaluation 3 is bound to Plan 5, Revision 2, opportunity 2,
destination 12 and property snapshot 17. The frozen locale is English and paragraph
body limits remain 320–1800 words. Neither the limits nor grounding checks were
relaxed. The existing prompt minimum-word-count fix remains in place.

Attempt 6 was rejected with `grounding_failed` / `unsupported_superlative` at
`sections.1.paragraphs.2`. No partial draft was saved. The provider response was not
dumped into logs. The writer prompt now explicitly names all expressions already
rejected by the validator, including their use in negated disclaimers. This is prompt
alignment; the validator itself is unchanged. Retry remains scheduled for
13:58:32 UTC under the existing 900-second policy; counters were not reset. The next
attempt completed Generation 3 and persisted Draft 2 (417 words; 399 paragraph words).

Draft 2 passed structural/grounding validation, but human-style editorial review
found that its single FAQ repeated the destination-history paragraph. It was not
silently edited or accepted as final. The article writer now gives an explicit
narrative-only brief, with no optional FAQ or repeated history/counts in the closing
section, and explicitly requires description citations for descriptive wording.
Dedicated FAQ content and its validators remain supported and unchanged.

The normal command `content:revise-draft 2 --reason=editorial_quality` intentionally
created Revision 3, revision number 1 **under Draft 2**. Draft 1 still has exactly its
original Revision 1 and Revision 2. This is a successor editorial correction, not an
accidental extra version of Draft 1 or a reset of Generation 3.

SEO evaluation 6's first attempt was rejected with `planner_invalid_response`;
no partial plan was saved. Its normal retry after 14:22:39 UTC completed Plan 6.
The provider request
schema now enumerates the exact catalogue text allowed for each field and its length
limit, plus the supplied evidence IDs. Independent PHP/PostgreSQL validation remains
strict, including paired references and duplicate topics. The first rejected raw
response was not retained, so a more specific failed field is not asserted.

Generation request/evaluation 4 uses Revision 3, Plan 6 and property snapshot 17.
Its first attempt was rejected with `thin_content`; no partial draft was persisted.
The writer now explicitly counts only paragraph text toward the unchanged 320-word
minimum, excluding title, excerpt and headings, and requests a modest 368-word
paragraph target without repetition or invented facts. Future word-count failures
log only the bounded integer count and normalized field/rule, never provider prose.
The first rejected response was not retained, so its exact word count is unknown.
The normal retry was due at 14:39:54 UTC; no counter or timestamp was edited.
`content:revise-draft 2 --reason=editorial_quality` queued the same Generation 4.
Attempt 9 completed at **14:41:52 UTC** and persisted distinct Draft 3. Generation 4
is `completed`, with two attempts and one preserved failure.

The original Draft 1 body hash remains
`5dc1e37c65d9ab8970ee8b95a2b370d234e6e3694e1361c67b78130c296acb2e`.
Full-row hashes also verify preservation of Draft 1, exhausted Generation 2 and its
three attempt records. Generation 2 remains `exhausted`, 3 attempts, 3 failures,
`thin_content`. The existing numbered-revision migration and service were not changed.

## Verification

Focused SEO/inventory/versioned-generation tests: **27 tests, 661 assertions, zero
failures**. Writer and response validation tests after prompt alignment: **28 tests,
446 assertions, zero failures**.

Final article brief/generation/FAQ regression: **36 tests, 493 assertions**.
Final SEO catalogue/provider/inventory/ownership and planned-generation regression:
**137 tests, 1,542 assertions**. Both runs completed with zero failures/errors/skips.

Paragraph-only budget and safe diagnostics regression: **37 tests, 501 assertions**,
zero failures/errors/skips. Horizon was restarted after this verified prompt change.

Earlier complete Unit + Feature suite: **693 tests, 5,683 assertions, zero failures, errors
or skipped tests**, exit code 0. Runtime 15m42.139s, peak memory 155 MB. The CLI test
process used a 512 MB limit; production worker limits were not changed. Changed
PHP files passed syntax checks; scoped Pint, JavaScript syntax and Git whitespace
checks passed. The candidate scan found no credentials or unexplained files.
**Final complete suite against the final code: 695 tests, 5,702 assertions, zero
failures, errors or skipped tests**, exit code 0. Runtime 16m01.883s, peak memory
155 MB. This includes the final provider schema, article prompt and safe diagnostics.
The final working-tree review found 18 intentional changed/new candidate files,
zero unexplained files and zero credential findings. No commit or push was made.

The original fixture clock had expired relative to PostgreSQL's real wall clock,
causing ownership checks to reject test setup. The shared test fixture now uses the
current UTC time plus lease headroom. No production clock or database guard changed.

Commands run from the repository root:

```text
docker compose exec -T ai-content-api php -d memory_limit=512M vendor/bin/phpunit --filter 'ContentGenerationPlannedTest|SeoEditorialQualityTest|SeoContentPlanningInventoryTest' --stop-on-error --stop-on-failure --log-junit storage/logs/revision-resume-focused.xml
docker compose exec -T ai-content-api php -d memory_limit=512M vendor/bin/phpunit --filter 'ContentGenerationPlannedTest|ContentGenerationResponseTest|ContentGenerationProviderTest' --stop-on-error --stop-on-failure --log-junit storage/logs/revision-resume-writer.xml
docker compose exec -T ai-content-api php -d memory_limit=512M vendor/bin/phpunit --log-junit storage/logs/revision-resume-full.xml
docker compose exec -T ai-content-api php -d memory_limit=512M vendor/bin/phpunit --filter 'ContentGeneration|RepeatedFaqTest' --stop-on-error --stop-on-failure --log-junit storage/logs/revision-resume-final-writer.xml
docker compose exec -T ai-content-api php -d memory_limit=512M vendor/bin/phpunit --filter 'SeoContentPlanning|SeoEditorialQualityTest|ContentGenerationPlannedTest' --stop-on-error --stop-on-failure --log-junit storage/logs/revision-resume-final-seo.xml
docker compose exec -T ai-content-api php -d memory_limit=512M vendor/bin/phpunit --filter 'ContentGeneration|RepeatedFaqTest' --stop-on-error --stop-on-failure --log-junit storage/logs/revision-resume-word-budget.xml
docker compose exec -T ai-content-api php -d memory_limit=512M vendor/bin/phpunit --log-junit storage/logs/revision-resume-final-full.xml
```

The writer selection runs the existing planned-generation integration and response
tests; this repository has no separate `ContentGenerationProviderTest` class.

Local, excluded verification artifacts live in `verification/revision-resume/`:
before-file hashes, safe state snapshots, immutable-history comparison, database
backup and working-tree audit. Reusable inspection/browser tools remain under
`verification/tools/`. No experimental content-generation rearm artifacts remain.

## Final acceptance

The actual saved article was read in full and replayed through the production
validator using its frozen attempt input and saved paragraph references. It passed
with 367 paragraph words inside the unchanged 320–1800 bounds. The stored 396-word
count includes section headings. Its normalized body hash matches the saved hash.

Article title: **Hacienda: A Country House Retreat in El Marqués, Querétaro**.
The five narrative headings cover the country retreat, sleeping arrangements,
practical amenities, destination history, and planning a stay. All prose and SEO
metadata are English; Spanish text is confined to the expandable original evidence.

The article states four bedrooms, five bathrooms, twelve guests and a recorded
nightly rate of 5500.00 MXN. Kitchen/refrigerator/grill wording comes from the supplied
description; the other listed amenities match snapshot 17. Descriptive paragraphs
now cite `description`. All five paragraphs have references: 31 grounding rows in
total, using property facts and claim 1. No unsupported URL, attraction, distance,
opening hour, event or invented numerical fact appears in the saved article.

There are **zero article FAQ sections**, so no repeated questions/answers. The SEO
plan retains one optional question; the writer may omit it. The specific prehispanic
Otomí-settlement detail appears in one contextual passage. The conclusion briefly
acknowledges the area's history without repeating that detail or introducing a
property heritage claim. This remains a human-review draft, not editorial approval.

The final read-only preservation audit confirms exact original full-row hashes for
Draft 1, Generation 2, and Generation 2's three attempts. SEO evaluation 4's existing
fields and Plan 4's response hash are unchanged. Draft 1 still has only Revision 1
and Revision 2. Inventory scope 1 still points to complete, fresh snapshot 2, and
Plan 6 binds that snapshot. Final opportunity/destination IDs remain 2/12.

The real signed Draft 3 preview returned HTTP 200. Desktop and mobile screenshots
were visually inspected; 320/390/768/1440-pixel browser checks found no overflow,
including long-text DOM stress. There were no browser errors. Unsigned and altered
URLs returned 403; private responses carry `noindex` and `no-store`. Downloaded
Markdown exactly matches the persisted title, excerpt and body. The generated
67,885-byte PDF is valid PDF 1.4 with two pages.

At the final draft audit: failed jobs **0**, Horizon running, scheduler/API running,
PostgreSQL and Redis healthy, Google Places **OFF**. No staging service was touched.
Nothing was published or deployed to 9bnb.com. The local client preview has no
identified demo blocker; sharing it outside this machine still requires the existing
backend to be reachable, and signed links expire.
The verified local link expires on 21 September 2026 at 14:43:05 UTC (18:43 Dubai).

Final artifacts (excluded from commits):

- `verification/revision-resume/preview/preview-url.txt`: signed Draft 3 preview.
- `verification/revision-resume/preview/article.pdf` and `article.md`: actual exports.
- `verification/revision-resume/preview/desktop-top.png`, `desktop.png`, `mobile.png`.
- `validation-replay.json`, `preservation-check.json`, `state-final.json`, and preview
  `browser-results.json` / `export-results.json`: read-only verification results.
