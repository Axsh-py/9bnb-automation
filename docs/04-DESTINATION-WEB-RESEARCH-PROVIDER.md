# Destination web-research provider and candidate-source handoff

## 1. Executive Summary

This phase implements Anthropic source discovery through Laravel HTTP, a typed
candidate-source contract, and a durable handoff awaiting evidence verification.
Candidate discovery NEVER returns verified DestinationResearchResult success.
AUTO PUBLISH remains OFF. ADMIN APPROVAL remains REQUIRED.

## 2. Existing Execution Foundation Preserved

Claims, tokens, 900-second leases, execution-start protection, stale-worker fencing,
bounded retries, Mexico eligibility, immutable run history, three-day cadence and
conditional seven-day fallback remain owned by the existing execution layer. Its
request/result contracts, lifecycle actions and final queue-job behavior are unchanged.
Scheduler and Horizon deployment configuration are unchanged.

## 3. Provider Architecture

```text
DestinationResearchRequest
  -> ExecuteDestinationResearch binding
  -> DiscoverDestinationSourcesAwaitingVerification
       -> pending handoff exists? defer without another paid call
       -> SearchDestinationWebSources interface
            -> AnthropicDestinationResearchProvider
            -> fixed HTTPS Messages API, bounded web_search + web_fetch tools
            -> ParseAnthropicSourceCandidates
            -> DestinationResearchCandidateSet
       -> RecordDestinationResearchDiscovery (checks active run ownership)
       -> existing deferred transition: verification_pending
```

The adapter uses documented `POST https://api.anthropic.com/v1/messages`, API version
2023-06-01, supported x-api-key authentication and optional workspace header. Basic
`web_search_20250305` and `web_fetch_20250910` avoid adding code execution or client tools.
The model is configurable; the example/default is claude-sonnet-5, listed in the
official model reference inspected during implementation. No SDK/package was added.

Official references inspected:

- [Messages API and authentication](https://platform.claude.com/docs/en/api/overview)
- [Web search tools and response blocks](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)
- [Web fetch tools and response blocks](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-fetch-tool)
- [Model identifiers](https://platform.claude.com/docs/en/models/overview)

## 4. Baseline Research Behavior

The deterministic builder transmits baseline scope, null window start, the requested
as-of anchor, and current/evergreen discovery objectives. Categories include official
tourism/government information, attractions, areas, hospitality, activities, access,
services and practical local guides. No fabricated recency interval is introduced.

## 5. Recent-Change Research Behavior

Recent requests carry the exact supplied start/end and primary/fallback phase. Research
instructions seek local developments within those boundaries and prohibit expansion.
The adapter never recalculates the three/seven-day policy. The API tools have no date
filter parameter used here; boundaries are research instructions, not a verified
freshness guarantee. Unknown dates remain unknown. Later verification must establish
actual publication/event dates and relevance before evidence can count as usable.

Because raw empty discovery is not verified zero evidence, it does not initiate the
existing fallback transition. The adapter supports an explicit fallback request when
the lifecycle supplies one after the future verification boundary exists.

## 6. Mexico-Wide / Destination-Agnostic Verification

Research context comes from persisted name, city, region, country, country_code,
location_type and available coordinate pairs. Missing optional fields remain absent
or null. Only active MX destinations are accepted. Arbitrary destination metadata,
internal run tokens and secrets are not sent in the research prompt. Geography JSON
and web content are explicitly treated as data rather than instructions.

Production code contains no fixture-city names, business allowlists or hardcoded
coordinates. Tests use multiple Mexico destinations and verify distinct context.

## 7. Candidate Source Contract

Each immutable DTO contains a validated source URL, site hostname, provider identifier,
provider-tool source reference, web_search/web_fetch source type, optional title and
publisher, optional publication/update times, raw bounded date hint, discovery/fetch
times, optional short summary and its origin, and requested geography context.
Serialization explicitly marks every candidate `unverified`.

Titles are capped at 500 characters; publisher/site names at 255; date hints at 100;
summaries at 1,000 (this adapter emits at most 500); geography context at 1,000; URLs
at 2,048 bytes. Candidate sets cap at 20, with a configurable default of 10. Provider
metadata is an explicit allowlist: schema version, response identifier, model, partial
flag, discarded count and token counts. There is no arbitrary metadata bag.

## 8. Source Provenance

Candidates originate only from validated server-tool results correlated with real
tool-use IDs in the response. Uncited prose and model-generated JSON URLs cannot create
sources. A model summary can attach only through a citation matching an existing tool
source URL. Fetch extracts remain short; raw webpage/PDF bodies, encrypted content and
thinking blocks are not retained. Exact duplicate URLs can be coalesced; this is not
semantic evidence deduplication.

The API's page_age is retained as an update hint, never relabeled as publication time.
Publisher is null when the tool does not supply it; the site hostname and title are
retained. Fetch retrieval time does not establish freshness, and provider fetches can
be cached. Requested geography context is not a verified geography assertion.

## 9. URL / Network Safety

Source URLs permit only HTTP/HTTPS and corresponding standard ports. Validation rejects
userinfo, control characters/encoded controls, backslashes, malformed hosts, localhost
and local/reserved suffixes, all IP literals including alternative IPv4/IPv6 encodings,
single-label hosts, trailing-dot hosts, and credential-bearing query parameters.

These are provenance references, not fetch authorizations. The application NEVER
connects to returned source URLs or resolves their DNS; its only provider destination
is a fixed HTTPS API endpoint, with TLS verification enabled and redirects disabled.
Search/fetch run inside Anthropic's tools; Anthropic documents private-address and
prior-context URL restrictions. A future local fetcher MUST resolve and pin public
addresses, revalidate DNS and redirects per hop, and enforce its own network policy.
This implementation does not claim that syntactically valid hostnames have verified
public DNS or that an accepted candidate URL is safe for arbitrary later fetching.

Defaults: 5-second connect timeout, 90-second whole-request timeout, 3 searches,
2 fetches, 4,000 fetched-content tokens, 4,096 output tokens. Hard ceilings: 10-second
connect timeout, 90-second request timeout, 5 searches, 3 fetches, 20 candidates,
100 top-level content blocks, 200 source results, and 2 MiB response bytes. A bounded
stream stops oversized writes; Content-Length and post-response guards also apply.
There are no SDK/client retries or automatic pause_turn continuation calls.

## 10. Provider Error and Rate-Limit Mapping

| Condition | Existing lifecycle outcome |
| --- | --- |
| Missing key / disabled provider | deferred: provider_unavailable |
| Invalid model/workspace/header configuration | deferred: provider_configuration |
| Maintenance | deferred: provider_maintenance |
| HTTP 429 / tool too_many_requests | deferred: provider_rate_limited |
| HTTP 401/403 | deferred: provider_authentication, 24-hour delay |
| HTTP 5xx / tool unavailable | deferred: provider_upstream_unavailable |
| HTTP 408 | deferred: provider_timeout |
| Connection failure/timeout | deferred: provider_connection_unavailable |
| No completed discovery tool | deferred: provider_discovery_incomplete |
| Candidate handoff already pending | deferred: verification_pending, 24-hour delay |
| Lost ownership after provider returns | rejected handoff; stale transition remains fenced |
| Malformed/unsafe payload, redirect, other rejected HTTP request, oversized response | failed: existing executor_error |

Numeric Retry-After is clamped to 60–86,400 seconds; absent/unrecognized values use
3,600 seconds. All retry scheduling and the five-unsuccessful-cycle stop remain in
the existing lifecycle. Failure messages are generic, with no raw provider exception
or previous-exception chain. Raw error bodies and headers are never stored or logged.

Tool limits/individual inaccessible sources can yield a partial candidate set when
other discovery succeeds. pause_turn/max_tokens responses with actual sources remain
explicitly partial; no additional API request is made. All-invalid source sets fail
instead of being relabeled as successful empty discovery.

## 11. Candidate-to-Evidence Boundary

Raw sources have NOT passed source verification, authority/confidence assessment,
geography relevance, freshness checks, semantic deduplication, cross-source confirmation,
claim extraction or meaningful-change evaluation. Their count is never copied into
usableEvidenceCount. Even successful zero-result discovery is not verified no-change.

The handoff persists before deferral under the existing ownership locks, linked to
run/destination/provider/phase/discovery time. Parent run history supplies immutable
scope/mode/windows. Pending output survives a crash before deferral and suppresses
repeat paid discovery on retry/recovery. Candidate provenance is immutable; only the
verification_pending acknowledgement flag may later change. No acknowledgement or
verification consumer is implemented in this phase.

Successful-research, meaningful-change and cadence timestamps remain untouched.
Existing bounded retries eventually park a still-pending lifecycle; pending source
output remains available. The future verification layer must consume the original
request context, respect current ownership and terminal audit immutability, and define
the verified completion handoff. It must not reopen an immutable deferred run.

## 12. Files Created

Paths relative to repository root:

```text
docs/04-DESTINATION-WEB-RESEARCH-PROVIDER.md
laravel-microservice/config/destination_research.php
laravel-microservice/app/Domain/LocalContentResearch/SearchDestinationWebSources.php
laravel-microservice/app/Domain/LocalContentResearch/BuildDestinationSourceResearchPrompt.php
laravel-microservice/app/Domain/LocalContentResearch/DestinationResearchCandidate.php
laravel-microservice/app/Domain/LocalContentResearch/DestinationResearchCandidateSet.php
laravel-microservice/app/Domain/LocalContentResearch/PublicWebSourceUrl.php
laravel-microservice/app/Domain/LocalContentResearch/DestinationSourceDiscoveryFailed.php
laravel-microservice/app/Domain/LocalContentResearch/RecordDestinationResearchDiscovery.php
laravel-microservice/app/Domain/LocalContentResearch/DiscoverDestinationSourcesAwaitingVerification.php
laravel-microservice/app/Infrastructure/Anthropic/AnthropicDestinationResearchProvider.php
laravel-microservice/app/Infrastructure/Anthropic/ParseAnthropicSourceCandidates.php
laravel-microservice/app/Infrastructure/Anthropic/BoundedAnthropicResponseStream.php
laravel-microservice/app/Models/DestinationResearchDiscovery.php
laravel-microservice/database/migrations/2026_09_06_000005_create_destination_research_discoveries_table.php
laravel-microservice/tests/Feature/AnthropicDestinationResearchProviderTest.php
laravel-microservice/tests/Feature/DestinationSourceDiscoveryIntegrationTest.php
laravel-microservice/tests/Support/AnthropicResearchFixtures.php
laravel-microservice/tests/Support/verify_destination_provider.php
```

## 13. Files Modified

```text
laravel-microservice/.env.example
laravel-microservice/app/Providers/AppServiceProvider.php
laravel-microservice/phpunit.xml
laravel-microservice/tests/TestCase.php
```

The queue job was inspected/formatted and its final behavior retained unchanged.
No dependency manifests, real .env values, Compose files or earlier migrations changed.

## 14. Database Changes

Forward migration 000005 adds only destination_research_discoveries. Batches are bounded
JSON candidate output, not Evidence Packs. Foreign keys and an insert guard enforce
run/destination links; indexes permit one pending handoff per destination and one
output per run/phase. JSON shape/count/byte checks and an immutable-provenance trigger
protect stored output. Migration lock timeout is five seconds; destructive rollback
is refused. No history or development data is rewritten.

Migration 000005 was previewed, inspected, and applied successfully as **batch 6** in
872.32 ms. All ten migrations show Ran; none are pending. PostgreSQL inspection found
all twelve constraints across discoveries/runs validated, all three discovery indexes,
and both provenance/audit triggers enabled. Development destination, snapshot, state,
run and discovery counts remained zero. Migrations 000001–000004 were not edited.

## 15. Configuration / Environment Changes

The new destination_research config and .env.example declare provider selection,
maintenance, candidate limit, Anthropic key/workspace/model, connect/request timeout,
and search/fetch use limits. Unknown/disabled provider selection safely uses the
existing unavailable executor. Default Anthropic selection with missing credentials
defers inside the job; scheduler/Horizon startup does not require a key.

Automated test configuration disables production provider selection and clears the
Anthropic key. TestCase prevents stray HTTP; provider tests explicitly supply fake
credentials and HTTP responses. No real secret value was written or exposed.

Follow-up on 2026-09-07: at the user's request, the actual ignored `.env` received the
research configuration block with an empty ANTHROPIC_API_KEY placeholder. Existing
environment contents were preserved. The user then pasted their own key. Configuration
was cleared and Horizon/scheduler restarted; the manual check confirmed key presence
without printing its value. No application code or dependencies changed in this follow-up.

## 16. Tests Added

Deterministic tests cover dynamic baseline/recent/fallback construction, missing
optional geography, source parsing and citation correlation, dates, URL schemes and
SSRF encodings, credential rejection, bounded fields/counts/transfers, HTTP/tool errors,
timeouts, partial responses, immutable discovery provenance, database linkage,
candidate-to-evidence separation, retries without repeated paid calls, and stale/crash
recovery. Integration tests use isolated PostgreSQL schemas.

## 17. Commands Actually Run

Commands below ran from the repository root. Syntax/formatting and the new-test filter
were rerun after the initial fixes; migrate --pretend was rerun after the insert guard.

```powershell
docker compose exec -T ai-content-api php artisan tinker --execute="dump(['anthropic_key_present' => filled(env('ANTHROPIC_API_KEY')), 'claude_key_present' => filled(env('CLAUDE_API_KEY'))]);"
docker compose exec -T ai-content-api vendor/bin/pint app/Domain/LocalContentResearch app/Infrastructure/Anthropic app/Models/DestinationResearchDiscovery.php app/Jobs/ExecuteClaimedDestinationResearch.php app/Providers/AppServiceProvider.php config/destination_research.php database/migrations/2026_09_06_000005_create_destination_research_discoveries_table.php tests/Feature/AnthropicDestinationResearchProviderTest.php tests/Feature/DestinationSourceDiscoveryIntegrationTest.php tests/Support/AnthropicResearchFixtures.php tests/Support/verify_destination_provider.php tests/TestCase.php
docker compose exec -T ai-content-api php tests/Support/verify_destination_provider.php
docker compose exec -T ai-content-api php artisan test --filter='AnthropicDestinationResearchProviderTest|DestinationSourceDiscoveryIntegrationTest'
docker compose exec -T ai-content-api php artisan test --filter='DestinationResearchExecutionTest|DestinationResearchCorrectionTest|PropertyNormalizationTest|DestinationResearchWindowTest|PropertySnapshotPersistenceTest|ExampleTest'
docker compose exec -T ai-content-api php artisan test
docker compose exec -T ai-content-api php artisan migrate --pretend
docker compose exec -T ai-content-api php artisan migrate --force
docker compose exec -T ai-content-api php artisan migrate:status
docker compose exec -T ai-content-horizon php artisan horizon:terminate
docker compose exec -T ai-content-api php artisan horizon:status
docker compose exec -T ai-content-api php artisan horizon:supervisors
docker compose exec -T ai-content-scheduler php artisan schedule:list
docker compose config --services
docker compose ps
docker compose top ai-content-api
docker compose top ai-content-scheduler
docker compose logs --tail 15 ai-content-scheduler
docker compose exec -T ai-content-api php artisan tinker --execute="dump(['provider' => config('destination_research.provider'), 'key_present' => filled(config('destination_research.anthropic.api_key')), 'executor' => get_class(app(App\Domain\LocalContentResearch\ExecuteDestinationResearch::class)), 'sources' => get_class(app(App\Domain\LocalContentResearch\SearchDestinationWebSources::class))]);"
Get-FileHash laravel-microservice/database/migrations/2026_09_06_00000[1234]* -Algorithm SHA256 | Format-List Path,Hash
git status --short
git diff --check
```

PostgreSQL checks actually run:

```powershell
docker compose exec -T ai-content-database psql -U 9bnb_ai_content -d 9bnb_ai_content -c "SELECT state, wait_event_type, wait_event, left(query, 120) AS query FROM pg_stat_activity WHERE datname = current_database() AND state <> 'idle';"
docker compose exec -T ai-content-database psql -U 9bnb_ai_content -d 9bnb_ai_content -c "SELECT conname, convalidated FROM pg_constraint WHERE conrelid IN ('public.destination_research_discoveries'::regclass, 'public.destination_research_runs'::regclass) ORDER BY conname; SELECT indexname, indexdef FROM pg_indexes WHERE schemaname = 'public' AND tablename = 'destination_research_discoveries'; SELECT tgname, tgenabled FROM pg_trigger WHERE tgrelid IN ('public.destination_research_discoveries'::regclass, 'public.destination_research_runs'::regclass) AND NOT tgisinternal; SELECT (SELECT count(*) FROM destinations) AS destinations, (SELECT count(*) FROM property_snapshots) AS snapshots, (SELECT count(*) FROM destination_research_states) AS states, (SELECT count(*) FROM destination_research_runs) AS runs, (SELECT count(*) FROM destination_research_discoveries) AS discoveries;"
```

Runtime checks confirmed all five existing Compose services present and running,
database/Redis healthy, and scheduler PID 95866 executing `php artisan schedule:work`.
`schedule:list` retained `*/5 * * * * php artisan destinations:dispatch-research`.
Scheduler logs showed an automatic dispatch at **2026-09-06 19:55:16**, `20s DONE`.
Live bindings resolved the candidate-discovery executor and Anthropic source provider
with key_present=false. Horizon was gracefully reloaded from its dedicated container.
Final Horizon status was **running**, with all five supervisors running: research,
intelligence, generation, enrichment and publishing. The research supervisor retained
`local-content-research` and `research-evidence` queues. The supervisor named publishing
does not enable automatic publishing; AUTO PUBLISH remains OFF and ADMIN APPROVAL
remains REQUIRED.

After the full suite, this final read-only cleanup check also ran:

```powershell
docker compose exec -T ai-content-database psql -U 9bnb_ai_content -d 9bnb_ai_content -c "SELECT (SELECT count(*) FROM public.destinations) AS destinations, (SELECT count(*) FROM public.property_snapshots) AS snapshots, (SELECT count(*) FROM public.destination_research_states) AS states, (SELECT count(*) FROM public.destination_research_runs) AS runs, (SELECT count(*) FROM public.destination_research_discoveries) AS discoveries; SELECT nspname FROM pg_namespace WHERE nspname LIKE 'test_%' ORDER BY nspname;"
```

All five public table counts were zero, and no `test_%` schemas remained.
`git diff --check` exited 0 with no output; because application files are already
untracked, that command does not validate their contents. PHP syntax, Pint and the
test suites supplied the implementation checks. No files were staged or committed.
The staged scaffold and untracked application state predate this phase.

Final `git status --short`:

```text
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
```

## 18. Exact Test Results

Pre-task verified baseline: 63 tests / 318 assertions. The final new-provider suite
passed **73 tests / 269 assertions / 0 failures / 0 skips**, in 88.15 seconds.
All original regression tests passed unchanged: **63 tests / 318 assertions / 0 failures /
0 skips**, in 127.75 seconds. The combined full suite passed **136 tests / 587 assertions /
0 failures / 0 skips**, in **165.92 seconds**. Syntax passed for 26 files; formatting
passed for 26 files. All automated HTTP calls were mocked; no paid provider calls ran.

The first new-test run had 63 passed / 3 failed / 250 assertions. The failures exposed
an unsupported lifecycle failure-code mapping and two test-fixture issues (reusing
Laravel fake callbacks and a non-string PSR response header). The final implementation
retains executor_error for permanent failures; fixtures were corrected before rerun.

User-requested rerun on **2026-09-07**, after key setup: `docker compose exec -T
ai-content-api php artisan test` passed **136 tests / 587 assertions / 0 failures /
0 skips**, in **181.21 seconds**. The real key remained excluded from the automated
suite by PHPUnit environment overrides and HTTP fakes. Horizon reported running;
the scheduler process remained `php artisan schedule:work`. Post-suite inspection
again found all five public domain table counts zero and no `test_%` schemas.
`git check-ignore laravel-microservice/.env` confirmed the secret-bearing file is
ignored; `git diff --check` exited 0. The separate manual request is recorded below.

## 19. Real Provider Smoke Test

Initial implementation: SKIPPED because neither ANTHROPIC_API_KEY nor CLAUDE_API_KEY
was configured. Host/process checks also found no Anthropic key. Only presence
booleans were displayed; no live call ran during that initial verification.

User-authorized follow-up on **2026-09-07 at 06:12:33 UTC**: one real API request
actually ran after the user supplied the key. It used an in-memory Merida, Yucatan,
Mexico destination with baseline scope and no recency cutoff. No destination or
research result was inserted into the database.

The smoke invocation bootstrapped Laravel through PHP stdin in the existing API
container and called the production SearchDestinationWebSources binding directly.
It capped this process at one API request, one search, one fetch, three candidates
and a 90-second request timeout. An HTTP event observer retained only status and an
allowlisted error classification, never headers, raw bodies or provider error text.

Observed result:

```json
{
  "api_key_present": true,
  "api_requests_sent": 1,
  "configured_model": "claude-sonnet-5",
  "http_status": 400,
  "provider_error_type": "invalid_request_error",
  "provider_error_category": "billing_or_credits_required",
  "status": "failed",
  "reason": "provider_request_rejected",
  "candidate_count": 0,
  "provider_elapsed_seconds": 2.36,
  "elapsed_seconds": 11.83
}
```

There are no example source domains/titles because the request was rejected before
discovery. No retry or second live request ran. Successful model/tool access and live
candidate normalization remain unverified until the account billing/credits issue
is resolved. Anthropic documents credit management under Console Settings > Billing
in its [API billing help](https://support.claude.com/en/articles/8977456-how-do-i-pay-for-my-claude-api-usage).

## 20. Security Review

No local source fetching, dynamic API endpoint, redirects, raw-response persistence,
thinking persistence or provider retry loop exists. Credentials are excluded from
prompt context and errors; unexpected credential echoes are rejected before candidate
normalization/persistence. Tests enforce both application fencing and database
provenance integrity. URL validation is explicitly not future-fetch authorization.

Known limits: live discovery remains unverified after the single billing-rejected
request; model/tool access is organization-dependent; returned sources and model summaries remain unverified;
server-side fetch caching can return older content; private-DNS checking belongs to
any future local fetcher's connection policy; a remote call already underway cannot
be canceled by database fencing. A crash before output persistence may require bounded
rediscovery, while persisted pending output prevents repeat paid calls.

## 21. Current End-to-End Capability

With valid configured credentials and an enrolled due active Mexico destination, the
existing scheduler/queue can invoke bounded Anthropic web discovery, normalize source
candidates, save a fenced handoff and defer for verification. The current environment
loads the user-supplied key, but the single live request was rejected for account
billing/credits. No production destinations are enrolled. Real discovery or evidence
success is not claimed.

## 22. Deferred Work

Evidence verification/persistence, semantic deduplication, freshness/geography/authority
assessment, cross-source confirmation, meaningful-change evaluation, opportunity
ranking, Google Places, property fan-out, article/FAQ/SEO generation, images/maps,
links, Admin UI, publishing and analytics remain unimplemented in this phase.

## 23. Next Recommended SINGLE Step

Research Evidence Verification & Persistence layer. That phase has not started.
