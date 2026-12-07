# Research Evidence Verification & Persistence

## 1. Executive Summary

Persisted discoveries now enter an independent asynchronous verification workflow on
the existing research-evidence queue. Source-supported atomic claims and auditable
rejections are checkpointed by candidate, then finalized with the discovery
acknowledgment and destination awaiting_assessment transition in one transaction.

Verification does not assess meaningful change, complete research cadence, choose a
fallback, generate content, or publish. AUTO PUBLISH is OFF; ADMIN APPROVAL is REQUIRED.

## 2. Existing Verified Foundation Preserved

The 173-test / 983-assertion baseline is retained without editing its tests, source
discovery adapters, lifecycle actions, dependencies, environment, Compose services,
Horizon configuration, or applied migrations 000006/000007. Their SHA-256 values:

~~~text
000006 4C862FFA4A481C389061D0D65D4AB2D354FBEB5AB653A99CBEEC33159A710E09
000007 C68BA59DB9119B389578073D117329FEB99189D120A331C0F928FC41612B08F4
~~~

## 3. Verification State Machine

~~~mermaid
stateDiagram-v2
    [*] --> pending: exact pending discovery
    pending --> running: independent UUID claim
    running --> pending: candidate checkpoint committed
    running --> retry_wait: temporary failure or expired lease
    retry_wait --> running: due after bounded backoff
    running --> exhausted: third verification failure
    running --> completed: all candidates resolved atomically
    completed --> [*]: discovery acknowledged / destination awaiting_assessment
~~~

Running means verification ownership; it does not reactivate the source research run.
An exhausted batch remains pending verification at destination/discovery level and
retains its audit/checkpoints. It cannot silently reopen or trigger source research.

## 4. Verification Ownership / Lease Design

Each discovery has exactly one verification row. Claiming takes its discovery row
with FOR UPDATE SKIP LOCKED, then locks its verification row. Each claim receives a
new UUID, claimed timestamp, five-minute expiry and immutable numbered attempt.
PostgreSQL permits only one running attempt per verification.

Execution begins once per token. Each job handles one candidate, has tries=1 and a
120-second worker timeout. A provider request has a five-second connection timeout
and 60-second overall timeout. There are no inline HTTP retries.

Expiry is sealed as an expired attempt, increments only verification.failure_count,
and schedules backoff. Three failures exhaust the batch. Failure delays are bounded
between 300 seconds (increasing minimum per failure) and 86400 seconds; normal
transient/crash backoff defaults to 900 seconds. Lease loss fences persistence even
if the remote request returns afterward.

## 5. Source Verification Contract

FetchResearchSource accepts an already structurally validated public URL and returns
a bounded ResearchSourceContent or an allowlisted EvidenceVerificationUnavailable
reason. ResolveResearchSourceContent first checks whether an immutable candidate has
a usable server-tool fetch extract; otherwise it invokes the fetch contract.

Results include canonical URL/hash, site, optional title/publisher, supported date
labels, fetch/verification timestamps, geography status/support, exact-window status,
content fingerprint, verifier version, verified/rejected status and rejection code.
Publisher remains null when it cannot be independently established from supported
metadata; the URL host supplies site_name.

## 6. Source Fetch / Provenance Behavior

The existing Anthropic parser's web_fetch candidate may supply its <=500-character
extract only when provider, tool type/reference, extracted_text origin and valid
fetch/discovery timing agree. Cited summaries, geography prompts, page_age, search
ranking, and candidate date hints do not supply verified facts.

Additional retrieval uses Anthropic's existing basic server-side web_fetch tool,
one use and 4000 content tokens, restricted to the candidate host. Call input, paired
result ID, result URL, text-document shape and retrieval timestamp are validated.
Assistant prose and citations cannot substitute for the tool document.

The Laravel application connects only to the fixed HTTPS Anthropic API endpoint.
It never connects to candidate hosts, follows local redirects, or uses URL validation
as permission for local fetching. API redirects are disabled, TLS verification is
enabled, the response stream is capped at 2 MiB, and accepted source text at 64 KiB.
The existing PublicWebSourceUrl protections remain unchanged.

The contract was checked against Anthropic's
[web fetch documentation](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-fetch-tool).
Server tool caches can return older content; fetched_at is an observation timestamp,
never a publication date or guarantee of present-day truth.

## 7. Evidence Persistence Schema

| Table/view | Purpose |
| --- | --- |
| destination_evidence_verifications | Exact discovery ownership, context snapshot, budgets and batch outcome |
| destination_evidence_verification_attempts | Immutable token/lease/execution/terminal attempt audit |
| destination_source_evidence | Immutable verified or rejected candidate checkpoints and bounded source audit |
| destination_evidence_claims | Bounded atomic source-supported assertions |
| evidence_provider_cooldowns | Shared Anthropic pause after rate/configuration/account failures |
| finalized_destination_source_evidence | Sources from successfully completed batches only |
| finalized_destination_evidence_claims | Claims from successfully completed batches only |

Checkpoints remain available for operational recovery but are not finalized evidence.
Downstream consumers use the finalized views or finalized()/usable() model scopes.
No complete source article, model response or provider headers are persisted.

## 8. Atomic Claim Model

extractive_v1 is a conservative English/Spanish deterministic sentence extractor.
It recognizes bounded opening, event, operating-change, access and announcement
patterns; it requires source-established destination context and a locality reference
in each assertion. Instructions, predictions, opinions, selected compound assertions
and unfinished sentences are excluded.

Each source yields at most three claims. Each claim is <=240 characters and <=40
words; its statement equals its short support extract. It includes a descriptive
category, deterministic SHA-256, sentence support reference, optional explicit event
date and verified timestamp. No paraphrase, article prose or hidden reasoning is
generated. This verifies support by a source, not independent cross-source truth.

## 9. Geography Verification

The verification row snapshots persisted destination name, city, region, country and
country code. Source location labels must match locality/region/country; conflicting
labels produce mismatch and incomplete labels ambiguous. A short natural sentence
can confirm the same context when it explicitly states location and contains the
required geographic names. The supporting excerpt is retained, bounded to 240
characters. A name mention alone is probable; no recognizable context is unknown.
Only confirmed context yields usable claims. No city-specific production rules,
distances, property fan-out, maps or PostGIS proximity were introduced.

## 10. Date / Window Verification

Publication and update dates require explicit supported labels with valid ISO
calendar dates. Other formats remain unknown in this version. Date-only values
represent calendar days; their normalized storage does not assert an observed
publication hour. Retrieval timestamps never fill publication/update dates.

Baseline accepts sufficiently supported current/evergreen assertions without an
invented cutoff. recent_changes requires an explicit date in the assertion itself.
A publication date alone cannot establish when that asserted event/change occurred.
The whole supported UTC day must fit the exact run window. Disjoint days are outside;
days overlapping a window boundary remain insufficiently timed. Multiple/missing/
invalid dates cannot establish a recent change.

Fallback reads the originating run's persisted fallback start/end, without calculating
another seven-day policy. Source windows and terminal history are never rewritten.

## 11. Deterministic Deduplication

Canonical URLs retain semantic path/query distinctions and remove fragments. SHA-256
covers the normalized URL, normalized source text and whitespace-normalized literal
claim statement. Candidate position is unique per verification; claim hash is unique
per source. Repeated canonical URLs skip another fetch, and matching content hashes
retain an auditable duplicate_content rejection without another claim set.

These are exact deterministic protections within a batch. They do not detect semantic
duplicates, perform vector matching or resolve broad content cannibalization.

## 12. Verified / Rejected / Temporary Failure Semantics

Verified means a fetched representation supports usable atomic claims with established
geography and applicable timing. Rejected candidates remain immutable audit rows
with an allowlisted reason, such as geography mismatch, unsupported source type,
empty content, insufficient timing, outside window or no supported atomic claim.

HTTP 429, timeout, upstream failures, generic tool HTTP fetch failures and malformed/
unproven provider responses remain temporary verification failures. They never become
rejections to finish the batch. Billing/auth/configuration failures additionally
pause provider work; rate limits respect bounded Retry-After and a shared database
cooldown, including workers already queued when another request triggers the pause.

## 13. Zero-Evidence Behavior

An empty discovery or a completely rejected candidate batch completes with truthful
zero verified-source/claim counts. The destination awaits assessment. Neither
succeeded_no_change nor meaningful_change_detected=false is invented. The later
assessment phase retains responsibility for fallback and cycle completion.

## 14. Evidence-Ready Handoff

On the last candidate, the transaction persists source/claims, closes the attempt,
finalizes counts, clears verification ownership, conditionally acknowledges exactly
one pending discovery, and sets the destination to awaiting_assessment.

Destination source-run tokens/leases/retry_at remain released. All four cadence
timestamps, failure/unsuccessful counters, failure audit and fallback state remain
unchanged. PostgreSQL prevents another source run or an assessment-wait bypass.

## 15. Exact Origin / Legacy Compatibility

Discovery.research_run_id remains authoritative. Composite foreign keys trace
destination -> discovery -> exact originating run -> candidate index -> source -> claim.
Provider/phase/discovery timestamp are retrieved from immutable discovery provenance;
scope and original primary/fallback windows come from its immutable source run.

Tests build real historical schemas, then apply 000006, 000007 and 000008 for running
source, deferred source, obsolete retry and obsolete recovery shapes. Verification
preserves source-run history and superseded later-run history byte-for-byte at the
model field level. No provenance relinking or terminal research rewrite occurs.

## 16. Database Constraints / Triggers

Composite origin/claim foreign keys, active-attempt uniqueness, token uniqueness,
bounded metadata, hash checks, immutable sources/claims/terminal attempts, exact
candidate matching, live ownership fences and recent-window claim checks apply.
Deferred guards require verification/attempt ownership, verified source/claims, and
completed batch/acknowledgment/assessment state to commit consistently.

An enrolled verification prevents premature discovery acknowledgment. The existing
legacy acknowledgment contract for discoveries without a verification row remains
compatible with the closed baseline; the production verifier always enrolls first.

000008 also expands the state guard for awaiting_assessment while preserving the
000006/000007 source ownership, exact-origin, stale-worker and history protections.
It uses transactional DDL with a five-second lock timeout.

## 17. Security Review

No new local URL fetcher or dynamic API endpoint exists. Candidate URL protections
reject unsafe schemes, literals/local hostnames, credential query keys, userinfo and
nonstandard ports. Additional source retrieval stays on the provider's servers.

API key echoes and suspicious authorization/thinking text are rejected. Raw provider
IDs, error bodies, headers, article bodies and hidden reasoning are not copied into
new evidence tables. Error codes are allowlisted; exceptions are not chained into
persisted audit. A database outage during job failure reporting leaves its bounded
lease recoverable without recording raw exception payloads.

## 18. Files Created

Paths below are relative to laravel-microservice unless prefixed with docs/.

~~~text
app/Domain/ResearchEvidence/ClaimEvidenceVerification.php
app/Domain/ResearchEvidence/DispatchEvidenceVerification.php
app/Domain/ResearchEvidence/EvidenceText.php
app/Domain/ResearchEvidence/EvidenceVerificationUnavailable.php
app/Domain/ResearchEvidence/ExtractSourceSupportedClaims.php
app/Domain/ResearchEvidence/FetchResearchSource.php
app/Domain/ResearchEvidence/FinishEvidenceVerificationAttempt.php
app/Domain/ResearchEvidence/ResearchSourceContent.php
app/Domain/ResearchEvidence/ResolveResearchSourceContent.php
app/Domain/ResearchEvidence/VerifyOwnedResearchEvidence.php
app/Infrastructure/Anthropic/AnthropicResearchSourceFetcher.php
app/Jobs/VerifyClaimedResearchEvidence.php
app/Models/DestinationEvidenceClaim.php
app/Models/DestinationEvidenceVerification.php
app/Models/DestinationEvidenceVerificationAttempt.php
app/Models/DestinationSourceEvidence.php
database/migrations/2026_09_07_000008_create_research_evidence_verification.php
tests/Feature/AnthropicResearchSourceFetcherTest.php
tests/Feature/ResearchEvidenceDatabaseTest.php
tests/Feature/ResearchEvidenceLegacyTest.php
tests/Feature/ResearchEvidenceVerificationTest.php
tests/Support/EvidenceVerificationFixtures.php
tests/Support/claim_evidence_worker.php
tests/Unit/SourceSupportedEvidenceTest.php
docs/07-RESEARCH-EVIDENCE-VERIFICATION.md (repository root)
~~~

## 19. Files Modified

~~~text
laravel-microservice/app/Models/DestinationResearchDiscovery.php
laravel-microservice/app/Providers/AppServiceProvider.php
laravel-microservice/routes/console.php
~~~

## 20. Migrations

000008 applied successfully as batch 9 in 142.74 ms. All 13 migrations are Ran; none
are pending. The original source-run history function MD5 is unchanged before/after:
b7f9d40a186395be91fb48766529db38.

All 63 constraints on the four new verification/evidence audit tables are validated,
and all eight custom triggers on those tables are enabled. Post-migration integrity
queries found zero mismatched source origins. The public destination/run/discovery
tables and new verification/source/claim tables contain zero rows. No isolated test
schemas remain; historical/data behavior was verified in fixtures.

## 21. Tests Added

Five suites cover extraction/geography/date semantics, mocked provider contracts,
concurrent claims and concurrent queue starts, expiry/recovery/fencing, retries and
cooldown, candidate checkpoints, crash rollback, deterministic duplicates, zero
results, exact origin, immutable audit, DB negative writes and historical upgrades.
The original 173 tests are unchanged. All automated HTTP is mocked and the existing
global stray-request guard remains enabled.

## 22. Commands Actually Run

The existing Docker PHP/Composer executables were verified. Focused Pint and test
commands ran during implementation; intermediate test setup/import/mock issues and a
deferred trigger field-reference defect were corrected before final verification.

~~~powershell
docker compose exec -T ai-content-api php -v
docker compose exec -T ai-content-api composer -V
docker compose exec -T ai-content-api php artisan test --filter=ResearchEvidenceVerificationTest
docker compose exec -T ai-content-api php artisan test --filter='ResearchEvidenceVerificationTest|SourceSupportedEvidenceTest|AnthropicResearchSourceFetcherTest'
docker compose exec -T ai-content-api php artisan test --filter='ResearchEvidenceDatabaseTest|ResearchEvidenceLegacyTest|tool_http_fetch_error'
docker compose exec -T ai-content-api php artisan test --filter='ResearchEvidence|SourceSupportedEvidenceTest' --log-junit=storage/logs/evidence-verification-targeted-20260907.xml
docker compose exec -T ai-content-api php artisan test --log-junit=storage/logs/evidence-verification-full-20260907.xml
docker compose exec -T ai-content-api php artisan migrate:status
~~~

Pint checked all 27 affected PHP files successfully. The final command was:

~~~powershell
docker compose exec -T ai-content-api vendor/bin/pint --test app/Domain/ResearchEvidence app/Infrastructure/Anthropic/AnthropicResearchSourceFetcher.php app/Jobs/VerifyClaimedResearchEvidence.php app/Models/DestinationEvidenceVerification.php app/Models/DestinationEvidenceVerificationAttempt.php app/Models/DestinationSourceEvidence.php app/Models/DestinationEvidenceClaim.php app/Models/DestinationResearchDiscovery.php app/Providers/AppServiceProvider.php routes/console.php database/migrations/2026_09_07_000008_create_research_evidence_verification.php tests/Feature/ResearchEvidenceVerificationTest.php tests/Feature/ResearchEvidenceDatabaseTest.php tests/Feature/ResearchEvidenceLegacyTest.php tests/Feature/AnthropicResearchSourceFetcherTest.php tests/Unit/SourceSupportedEvidenceTest.php tests/Support/EvidenceVerificationFixtures.php tests/Support/claim_evidence_worker.php
docker compose exec -T ai-content-api php artisan migrate --pretend
docker compose exec -T ai-content-api php artisan migrate --force
docker compose exec -T ai-content-horizon php artisan horizon:terminate
docker compose exec -T ai-content-api php artisan destinations:dispatch-evidence
docker compose exec -T ai-content-api php artisan schedule:list
docker compose top ai-content-scheduler
docker compose exec -T ai-content-api php artisan horizon:status
docker compose exec -T ai-content-api php artisan horizon:supervisors
docker compose logs --tail 16 ai-content-scheduler
git status --short
git diff --check
~~~

JUnit files are ignored storage/logs artifacts, not staged changes. The live smoke
was executed once through PHP stdin in the API container with a RequestSending guard
rejecting any second request and a ResponseReceived observer retaining only HTTP
status and an allowlisted billing classification.

## 23. Exact Test Results

**265 passed / 1381 assertions / 0 failures / 0 errors / 0 skips.**
Artisan reported 280.43 seconds; JUnit reports 265.337576 seconds for test execution.
The complete suite passed on its first full-suite run after focused corrections.

| Group | Tests | Assertions |
| --- | ---: | ---: |
| Original closed baseline, unchanged | 173 | 983 |
| SourceSupportedEvidenceTest | 23 | 82 |
| AnthropicResearchSourceFetcherTest | 21 | 56 |
| ResearchEvidenceDatabaseTest | 29 | 77 |
| ResearchEvidenceLegacyTest | 4 | 40 |
| ResearchEvidenceVerificationTest | 15 | 143 |
| Total | 265 | 1381 |

The new layer adds 92 tests / 398 assertions. The complete suite verifies all final
code changes, including the corrected checkpoint-view test import and bounded
geography support/date-boundary handling. No live request ran in the test suite.

## 24. Real Provider Smoke Test

One bounded attempt uses the production FetchResearchSource binding and
[INAH's Monte Alban source](https://inah.gob.mx/zonas/94-zona-arqueologica-de-monte-alban),
with Oaxaca context, one tool use, no retries and no public research/evidence writes.
Only status, safe classification and counts are printed; credentials, raw response
and source bodies are excluded. Observed result:

~~~json
{
  "api_key_present": true,
  "api_requests_sent": 1,
  "http_status": 400,
  "source_domain": "inah.gob.mx",
  "destination": "Oaxaca de Juarez, Oaxaca, MX",
  "status": "unavailable",
  "reason": "provider_request_unavailable",
  "provider_error_category": "billing_or_credits_required",
  "elapsed_seconds": 2.25
}
~~~

No second attempt ran. Account billing/credits prevent successful live verification;
actual live model/tool access and usable-source extraction are not claimed.

## 25. Horizon Status

Horizon was gracefully reloaded and reports running. All five supervisors are
running under master a2afa419a84c-ShyA: research (PID 10), generation (11),
enrichment (12), publishing (13), intelligence (9). The research supervisor reports
one local-content-research worker and one research-evidence worker.

## 26. Scheduler Status

The existing schedule registers destinations:dispatch-evidence every minute with
withoutOverlapping(5) and onOneServer. Dispatch is capped at 25 discoveries per
invocation; no due work returns zero. A migration-presence guard makes rollout safe
before 000008 is applied. No service/container or supervisor was added.

The scheduler process is running (schedule:work, PID 10524). schedule:list shows
source research every five minutes and evidence verification every minute. The
evidence command completed with "Dispatched 0 evidence verification attempts."
The latest observed automatic evidence invocation at 2026-09-07 09:12:13 completed
with 16s DONE. Source research also completed in the observed logs.

## 27. git status --short

The pre-existing staged scaffold and broadly untracked application remain; this task
did not stage or commit changes. git diff --check passed. PHP formatting was checked
explicitly because untracked application files are not covered by git diff.

~~~text
A  .gitignore
A  control-console/.gitkeep
A  deployment/.gitkeep
A  docs/.gitkeep
A  integration/.gitkeep
AD laravel-microservice/.gitkeep
A  verification/.gitkeep
?? README.md
?? compose.override.yaml
?? compose.yaml
?? compose.yaml.before-horizon
?? deployment/local-development/
?? docs/00-PROJECT-BLUEPRINT.md
?? docs/01-FOUNDATION-AUDIT.md
?? docs/02-DESTINATION-RESEARCH-EXECUTION.md
?? docs/03-DESTINATION-RESEARCH-CORRECTIONS.md
?? docs/04-DESTINATION-WEB-RESEARCH-PROVIDER.md
?? docs/05-DESTINATION-VERIFICATION-HANDOFF.md
?? docs/06-EXACT-DISCOVERY-ORIGIN.md
?? docs/07-RESEARCH-EVIDENCE-VERIFICATION.md
?? laravel-microservice/.editorconfig
?? laravel-microservice/.env.example
?? laravel-microservice/.gitattributes
?? laravel-microservice/.gitignore
?? laravel-microservice/.npmrc
?? laravel-microservice/AGENTS.md
?? laravel-microservice/CLAUDE.md
?? laravel-microservice/README.md
?? laravel-microservice/app/
?? laravel-microservice/artisan
?? laravel-microservice/bootstrap/
?? laravel-microservice/composer.json
?? laravel-microservice/composer.lock
?? laravel-microservice/config/
?? laravel-microservice/database/
?? laravel-microservice/package.json
?? laravel-microservice/phpunit.xml
?? laravel-microservice/public/
?? laravel-microservice/resources/
?? laravel-microservice/routes/
?? laravel-microservice/storage/
?? laravel-microservice/tests/
?? laravel-microservice/vite.config.js
~~~

## 28. Known Limitations

The extractor intentionally rejects ambiguous/unsupported material. It covers a
bounded English/Spanish sentence grammar and explicit ISO date labels, not arbitrary
natural-language interpretation, PDF extraction, JavaScript rendering or independent
cross-source corroboration. Legitimate sources may therefore produce zero usable
claims. Candidate fetch extracts may be truncated; unfinished sentences are ignored.

Server fetch caching can return older source content. A remote call already underway
cannot be canceled by a database fence. A crash after a paid response but before its
candidate checkpoint commits may require a bounded repeat request. Committed
checkpoints and committed batches are not fetched again.

Exhausted verification retains pending input and its audit for explicit operational
investigation; no automatic terminal reopening or repair UI is included. Existing
unowned legacy acknowledgments remain unchanged. The assessment-wait guard requires
a deliberate future extension before assessment can complete the research lifecycle.

## 29. Current End-to-End Capability

With available provider access and enrolled destinations, the existing scheduler and
Horizon can discover sources, persist the exact-run candidate handoff, independently
verify bounded source claims, persist auditable outcomes and wait for assessment.
The complete mocked workflow is verified. Live source verification remains blocked
by the observed account billing/credits rejection, and the public development
research tables contain no enrolled destinations. No meaningful-change, opportunity,
article/SEO/media/map/Admin/publishing/analytics phase was implemented.

## 30. Next Recommended SINGLE Step

**Verified Evidence Assessment / Meaningful-Change & Fallback Decision.**
That phase has not started.
