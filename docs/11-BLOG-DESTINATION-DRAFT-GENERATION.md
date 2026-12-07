# 11 — Blog & Destination Draft Generation Engine

## Status

Implemented in source as a **draft-only, disabled-by-default** production phase. Migrations `000022–000024` are intentionally **not applied** by this package.

This phase does not publish to the 9BNB website. `AUTO-PUBLISH` remains OFF and generated content is persisted as `needs_review / not_published`.

## What this phase adds

### Property articles

Every current property snapshot can seed one dedicated property article generation request when no completed property draft exists for the stable source identity. The request freezes:

- exact property snapshot
- stable source system/property ID
- destination
- explicit configured locale
- generation policy

The model receives a bounded whitelist of property facts. Raw payloads, listing URLs, CMS URLs and secrets are not sent to the model.

If the property snapshot changes while the model is running, the output is discarded as stale. A later current snapshot can seed a new request.

### Destination / opportunity drafts

Existing immutable `content_opportunities` can seed generation requests for:

- `destination_guide`
- `destination_page`
- `article`
- `faq`

CREATE/UPDATE, destination, type and target identity are copied from the exact opportunity and cannot be rewritten by the generator.

The generator can use only evidence already bound to that opportunity. UPDATE work is generated as `update_patch`; it does not pretend that the current CMS article body is available.

### Evidence-grounded writing

The Anthropic writer is a bounded provider behind `GenerateContentDraft`.

Every generated paragraph must bind at least one of:

- exact verified `evidence_claim_id`
- whitelisted `property_fact_path`

Unknown claims/facts are rejected. Generated paragraphs are rejected when they contain:

- URLs / markdown links / HTML
- credential-like output
- unsupported numeric specificity
- unsupported superlatives such as `best`, `cheapest`, `#1`, `most popular`, `guaranteed`, `perfect`

The prompt explicitly forbids inventing restaurants, attractions, distances, hours, prices, events, rankings, popularity, safety facts or seasonal information.

Property coordinates do **not** authorize “nearby” claims by themselves.

### Duplicate / thin-content protection

The validator enforces configurable word/section/paragraph limits.

Before persistence, the rendered draft is checked against recent drafts from the same destination using normalized 5-word-shingle Jaccard similarity. The default rejection threshold is `0.82`.

Exact normalized body hashes are unique at database level.

### Internal-link intents

No model-generated URLs are accepted. Link targets are selected deterministically after generation.

Property drafts receive:

- exact origin-property link intent
- up to 4 related current properties, preferring the same property type
- relevant already-published destination content from the authoritative inventory

Destination/opportunity drafts receive:

- current properties from the same destination
- relevant already-published destination content

These are **link intents**, not rendered CMS links. URL resolution/rendering remains a later enrichment/publishing phase.

### Ownership / durability

Generation has a separate lifecycle from research, evidence assessment, content opportunities and SEO planning:

`request -> evaluation -> attempt -> immutable input -> provider call -> validated draft`

Important properties:

- AI call occurs outside a DB transaction.
- own UUID ownership token and finite lease
- one running generation per destination
- expired-attempt recovery
- stale-worker fencing
- bounded failures/retry wait
- immutable input manifest
- source/policy revalidation before and after provider execution
- atomic draft + sections + provenance + link-intent persistence
- terminal audit records protected by PostgreSQL triggers

## SEO independence

SEO migrations `000019–000021` were intentionally left untouched and are **not required** by this draft engine.

The draft engine uses migrations `000022–000024` and can be reviewed/deployed independently. A later forward migration may bind an approved SEO plan to a content-generation request after the SEO phase is independently accepted.

## Operator activation

Defaults:

```env
CONTENT_GENERATION_ENABLED=false
CONTENT_GENERATION_CREATE_LOCALE=
CONTENT_GENERATION_PROVIDER=anthropic
CONTENT_GENERATION_MODEL=claude-sonnet-5
```

A locale must be explicitly configured. Geography never implies language.

After migrations are independently reviewed/applied, activate the immutable policy explicitly:

```bash
php artisan content:configure-generation-policy
```

Dispatch command:

```bash
php artisan content:dispatch-generation
```

Scheduler registers the dispatcher every minute, while actual work remains gated by the feature switch and active policy.

## Requirement 13–19 coverage after this phase

| Requirement | This phase |
|---|---|
| 13 Property blog | Core draft generation implemented |
| 14 Destination content | Grounded draft engine implemented for evidence-backed opportunities; broader category research still needs expansion |
| 15 Property links | Deterministic persisted link intents implemented; rendered CMS links remain later |
| 16 Publishing | Not implemented intentionally; admin-controlled publishing remains later |
| 17 Daily content | New property/opportunity dispatcher implemented; full daily editorial eligibility engine remains later |
| 18 Unique/useful/SEO | Grounding, thin-content, exact/near-duplicate protections implemented; SEO plan integration remains later |
| 19 Semantic internal linking | Destination/property/content link intents implemented; full semantic graph/relevance/anchor/rendering remains later |

## New migrations

- `2026_09_09_000022_create_content_draft_generation.php`
- `2026_09_09_000023_bind_content_draft_provenance.php`
- `2026_09_09_000024_fence_atomic_content_drafts.php`

Existing migrations `000001–000021` are not modified.

## Verification in this package

The package includes `tests/Unit/ContentGenerationResponseTest.php` for strict response/grounding behavior.

In the assistant sandbox, PHP syntax checks passed for all added/modified PHP files and a pure-validator smoke test verified:

- a grounded property draft is accepted
- an invented numeric distance is rejected with `grounding_failed`

Full Laravel/PostgreSQL tests could not be run in the assistant sandbox because Composer, Docker, PostgreSQL client and mbstring are unavailable there. Run the real project verification before applying migrations:

```bash
php artisan test --filter=ContentGeneration
php artisan test --filter=ContentOpportunity
php artisan test --filter=SeoContentPlanning
php artisan test
./vendor/bin/pint --test app/Domain/ContentGeneration app/Infrastructure/Anthropic app/Jobs app/Models routes/console.php config/content_generation.php database/migrations/2026_09_09_000022_create_content_draft_generation.php database/migrations/2026_09_09_000023_bind_content_draft_provenance.php database/migrations/2026_09_09_000024_fence_atomic_content_drafts.php
```

Do not apply `000022–000024` until those tests and a PostgreSQL migration review pass in the real Docker environment.
