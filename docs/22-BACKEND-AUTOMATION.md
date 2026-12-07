# Backend draft automation — 22 September 2026

## Scope

The user authorized backend automation for new/changed properties and destination
research while leaving website publishing/update out of scope. All generated work
remains `needs_review / not_published`. No CMS write endpoint or publish action is
introduced. The existing 3-day research cadence and conditional 7-day lookback are
unchanged.

## Property lifecycle

Authenticated property ingestion preserves exact source IDs, source-version ordering,
location verification and immutable snapshots. The existing five-minute research
dispatcher and minute-by-minute downstream dispatchers remain the durable workers.
Full generation scope now scans bounded batches of current, listed properties from
the configured first-party source after a research finalization exists.

Historical `__demo` property identities and `mx/demo/` destination copies are excluded
from automatic property seeding. Existing Hacienda drafts/revisions and historical
evaluations are preserved. They are not cloned as additional production properties.

Each eligible snapshot gets an immutable automatic context with its research
finalization, property-facts fingerprint, saved SEO metadata, and previous draft ID
when applicable. SQL guards verify the exact source, current listed snapshot, active
destination, latest parent and changed facts. Unchanged text facts do not generate
another article merely because photos or source timestamps changed. Repeated polls
cannot reopen an exhausted request or reset its retry counters.

The comparison uses the latest saved draft for the source property. A change from
three bedrooms to four and then back to three creates another revision request
linked to the four-bedroom draft. Matching an older historical draft cannot hide
that later change. The regression test reproduces the original skipped revision
and verifies the corrected parent and facts fingerprint.

Changed facts create a **new full unpublished draft** linked to the prior draft.
This is not a CMS update and does not overwrite the previous draft. A verified
property revision may overlap its own prior wording; cross-property similarity
checks and globally unique exact body hashes remain enforced. Stale snapshots and
inactive destinations are rejected before provider work and again at persistence.

Property SEO uses deterministic English title/meta/H1/slug templates derived from
the exact listing (`property-facts-v1`); there is no extra provider request or invented
SEO claim. A stable source hash suffix prevents collisions between similarly named
properties. These fields are immutable and included in the generation input and
preview. Additional property SEO locales require reviewed templates; the current
configured generation locale is English. Destination opportunities still use the
existing real Anthropic SEO planner. Full dispatch does not silently consume legacy
v1 plans or editorial revision plans as new general opportunities.

## Inventory and photos

`POST /api/v1/destinations/{destination}/content-inventory` accepts the existing
`9bnb-content-inventory-v1` export through the same authenticated first-party
connector middleware. The destination path parameter is the public UUID returned
by property ingestion, not an internal database ID. It enforces bounded payloads, rate limiting, complete scans,
all locales, exact destination scope, freshness and source-version replay checks.
The endpoint never claims an old export is fresh. Existing waiters resume through
their normal scheduler when a fresh authoritative snapshot arrives.

The website sender must provide a fresh complete export before the current one
expires; adding an intake endpoint does not install a website-side schedule. The
existing CLI import remains available. No website-side deployment was performed.

Preview photos use actual snapshot `images` URLs only. HTTPS, exact configured media
hosts, a bounded list and restrictive CSP prevent arbitrary image origins. Failed
images hide their figure. No placeholder property photograph or generated image is
substituted. The existing website connector currently sends `images: null`; it must
send real image URLs for photos to appear. Hacienda's frozen snapshot remains intact.

## Operations and dependencies

Run `php artisan content:automation-status` for safe readiness/state counts. It reports
generation scope, stage switches, inventory expiry, excluded historical copies,
verified location-cache availability and failed jobs without credentials.

New location verification currently uses Google Places. The preceding user instruction
kept it OFF; the activation question is tracked separately from generation scope.
With Google OFF, only an existing verified location-cache entry can be reused.
Unknown locations remain blocked; neither source geography nor provider verification
is fabricated. Website event delivery and inventory delivery remain upstream inputs.

## Activation and verification

The new forward migration `2026_09_21_060000_add_automatic_property_draft_contexts`
was applied successfully after focused regression checks and a 669,768-byte backup
of the operational database's public schema/data. `CONTENT_GENERATION_SCOPE=full`
is now active; the existing generation policy remains enabled with locale `en`.
Configuration cache was cleared and Horizon/scheduler restarted. No other environment
setting was changed and no existing policy/history record was rewritten.

The operational dispatcher returned zero new attempts: all seven currently stored
property identities are historical demo copies, and the only unrequested general
SEO plan is legacy v1. This is a deliberate exclusion, not a successful new provider
generation. Newly accepted canonical source properties will enter the full flow.
The selected Hacienda draft remains available with its original lineage.

Verification:

- Initial focused tests: 8 tests, 103 assertions.
- Generation/property/inventory regression: 45 tests, 645 assertions.
- Final automatic-property, image and inventory tests: 11 tests, 137 assertions.
- Existing real signed Draft 3 preview: desktop/mobile/download/PDF and private
  access checks passed with no browser errors or overflow.
- API/Horizon/scheduler running, PostgreSQL/Redis healthy, failed jobs 0.
- Resume checks: 31 property automation and source-fetcher tests, 182 assertions.
- Changed PHP files pass Pint; the pre-existing user edit in
  `PropertyIngestionApiTest.php` was preserved.
- Final complete Unit + Feature suite: **708 tests, 5,862 assertions, 0 failures,
  0 errors, 0 skipped**, completed in 15m39s. JUnit evidence:
  `laravel-microservice/storage/logs/backend-automation-verified-full.xml`.

The resume audit replaced fixed September evidence dates in rolling-window test
fixtures with dates derived from each test's research window. Fixed-clock unit
fixtures remain fixed. Production timing, evidence validation, lease checks and
database triggers were not weakened. The helper also supports source-fetch tests
that use a frozen clock without a database research schema.

On 22 September, a fresh complete inventory was exported from the existing staging
source database with the source application mounted read-only. The scan covered
3 blog posts, 7 custom pages and 0 help articles, with 1 destination match. Official
CLI import created inventory snapshot **3**, observed at **07:37:49 UTC**. This is
a real refresh of the available staging data, not a claim of a live website scan
or an installed recurring inventory sender. Neither staging service configuration
nor website content was changed.

Replaying that same export through the authenticated inventory API returned HTTP
200 and snapshot **3**, with no duplicate record. The current El Marqués research
state remains `succeeded_no_change`: last completion **20 September 14:53:22 UTC**,
next check **23 September 14:53:22 UTC** (**18:53:22 Dubai**), research failures **0**.

The original draft and exhausted generation evaluation/attempts retain their
baseline hashes. All previously saved draft and generation rows also match the
baseline. The refreshed signed Draft 3 preview passed at 320, 390, 768 and 1440 px,
including download/PDF, unsigned/altered-link rejection and no browser errors.

Activation is verified in the running local Docker backend. It does not establish
that a separate production host or website scheduler has deployed this code.

The existing website connector is present in the inspected local source tree and
its source-sync switch is enabled, but no website-side process or deployment was
changed. Google Places remains OFF pending the explicit activation answer requested
because of the prior user prohibition. The verified location cache is currently
empty, so automatic first-time property ingestion is blocked at location verification
until that dependency is resolved. An installed/scheduled website inventory sender
and actual photo URLs are also still required upstream; the backend cannot truthfully
substitute a fabricated fresh inventory or property image.

The backup, baseline file hashes, state snapshots, browser exports and readiness
JSON are retained under the ignored directory `verification/backend-automation/`.
