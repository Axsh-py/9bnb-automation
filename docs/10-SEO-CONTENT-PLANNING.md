# SEO Content Planning

Implemented in the existing Laravel/PostgreSQL/PostGIS/Redis/Horizon application on 2026-09-09. This phase converts one exact immutable content opportunity into at most one canonical immutable SEO structure plan. All required targeted and regression runs passed, followed by the complete Laravel suite: **575 tests, 4,613 assertions, zero failures/errors/skips**. The implementation is ready for independent code review; operational rollout remains deferred.

The operational database already has migrations 000001–000018 applied. Their files are immutable. New forward migrations 000019–000021 are exercised only in isolated schemas and must remain pending operationally. No live Anthropic call, operational policy activation, CMS write, article generation or publishing is part of this implementation.

## 1. Result and grounding design

A plan records fixed action/type/locale/target identity, semantic topics, SEO title/meta/H1, bounded H2/H3 structure, optional FAQ questions, schema intent, update scope, deterministic CREATE slug and exact evidence bindings. Completed plans and their children are immutable audit records. Future generation must reference their IDs.

V1 uses a deliberately conservative **text catalogue**. Factual text must be a complete safe statement from a claim already bound to the source opportunity. Neutral topic/structure/question templates come from an explicit operator-reviewed locale pack. The model selects and arranges exact catalogue nodes, including their evidence IDs; it cannot paraphrase, splice words, truncate a negation, translate, invent entity names or turn a citation into permission for an unrelated assertion. Exact catalogue membership is enforced independently in PHP and PostgreSQL.

This bounds what the planner can express. Long facts may fit headings but not title limits; neutral destination metadata remains available. Metadata may be shorter than the advisory snippet target. The implementation does not claim free-form semantic entailment verification, measured keyword research, translation, ranking gains or traffic forecasts. Additional locale packs require explicit operator review; evidence wording remains verbatim and automatic translation is outside this phase.

## 2. Files created

The change contains 44 repository files: 41 created and 3 modified, including 42 affected PHP files. Paths below are relative to `laravel-microservice/`, except this report. Ignored verification logs are excluded.

```text
app/Domain/SeoContentPlanning/BuildSeoPlanningInput.php
app/Domain/SeoContentPlanning/ClaimSeoContentPlan.php
app/Domain/SeoContentPlanning/DeterministicSeoStructure.php
app/Domain/SeoContentPlanning/DispatchSeoContentPlans.php
app/Domain/SeoContentPlanning/EvaluateSeoContentPlan.php
app/Domain/SeoContentPlanning/FinishSeoPlanningAttempt.php
app/Domain/SeoContentPlanning/OwnedSeoPlanning.php
app/Domain/SeoContentPlanning/PersistSeoContentPlan.php
app/Domain/SeoContentPlanning/PlanningInput.php
app/Domain/SeoContentPlanning/PlanningUnavailable.php
app/Domain/SeoContentPlanning/PlanSeoContent.php
app/Domain/SeoContentPlanning/RecordSeoPlanningPolicy.php
app/Domain/SeoContentPlanning/SeoPlanningOwnership.php
app/Domain/SeoContentPlanning/ValidateSeoPlanResponse.php
app/Infrastructure/Anthropic/AnthropicSeoContentPlanner.php
app/Jobs/EvaluateClaimedSeoContentPlan.php
app/Models/SeoContentPlanningPolicy.php
app/Models/SeoContentPlanEvaluation.php
app/Models/SeoContentPlanAttempt.php
app/Models/SeoContentPlanInput.php
app/Models/SeoContentPlan.php
app/Models/SeoContentPlanTopic.php
app/Models/SeoContentPlanSection.php
app/Models/SeoContentPlanFaqQuestion.php
app/Models/SeoContentPlanEvidence.php
config/seo_content_planning.php
database/migrations/2026_09_09_000019_create_seo_content_planning.php
database/migrations/2026_09_09_000020_bind_seo_planning_inputs.php
database/migrations/2026_09_09_000021_fence_atomic_seo_content_plans.php
tests/Feature/SeoContentPlanningDatabaseTest.php
tests/Feature/SeoContentPlanningDurabilityTest.php
tests/Feature/SeoContentPlanningEngineTest.php
tests/Feature/SeoContentPlanningInventoryTest.php
tests/Feature/SeoContentPlanningOwnershipTest.php
tests/Feature/SeoContentPlanningPolicyTest.php
tests/Feature/SeoContentPlanningProviderTest.php
tests/Feature/SeoContentPlanningSecurityTest.php
tests/Unit/SeoContentPlanningResponseTest.php
tests/Support/SeoPlanningFixtures.php
tests/Support/seo_planning_worker.php
../docs/10-SEO-CONTENT-PLANNING.md
```

## 3. Files modified

```text
app/Providers/AppServiceProvider.php
routes/console.php
.env.example
```

The provider binding, explicit policy command, bounded dispatch command and schedule are the integration changes. Horizon's existing `content-planning` queue/supervisor is reused. Existing Content Opportunity/research implementation, migrations and regression tests are not rewritten.

## 4. Forward migrations and tables

`2026_09_09_000019_create_seo_content_planning` creates the tables, keys, audit immutability and basic shape constraints. `000020_bind_seo_planning_inputs` adds bounded policy validation, stable target resolution, internal slug construction, the canonical input builder and strict structured-response validation. `000021_fence_atomic_seo_content_plans` adds independent ownership, wait/retry eligibility, live-input guards, exact child binding and deferred atomic completion.

| Table | Purpose |
|---|---|
| `seo_content_planning_policies` | Immutable versioned policy payload and SHA-256 fingerprint |
| `seo_content_planning_policy_state` | Single explicit active-policy pointer |
| `seo_content_plan_evaluations` | Canonical opportunity lifecycle and independent failure budget |
| `seo_content_plan_attempts` | Independent UUID ownership, frozen policy and lease audit |
| `seo_content_plan_inputs` | One immutable canonical input per executed attempt |
| `seo_content_plans` | One validated immutable plan per opportunity/evaluation |
| `seo_content_plan_topics` | Primary topic at position 0, optional supporting topics |
| `seo_content_plan_sections` | Ordered H2/H3 hierarchy and exact evidence IDs |
| `seo_content_plan_faq_questions` | Ordered questions only |
| `seo_content_plan_evidence` | Exact source and per-field evidence/assessment bindings |

## 5. Indexes and foreign keys

Explicit indexes are `seo_plan_dispatch_idx(status,retry_at,destination_id,opportunity_id)`, partial unique `seo_plan_one_running_attempt(evaluation_id) WHERE status='running'`, and `seo_plan_destination_order(destination_id,opportunity_id)`.

Primary/unique indexes additionally protect policy fingerprints and the single active pointer; canonical evaluation/opportunity identity; ownership/input UUIDs; attempt numbers; one plan per evaluation/opportunity/attempt; composite plan/opportunity identity; topic/section/question positions; normalized topic/question text; and field/claim binding identity.

All foreign keys use `ON DELETE RESTRICT`. Evaluations reference their source opportunity and destination. Attempts reference evaluation and policy. Inputs bind the composite attempt/evaluation pair, exact input UUID, policy and inventory snapshot. Plans bind the composite evaluation/opportunity/destination identity, input attempt, policy, inventory snapshot and composite target-item/snapshot identity. Children reference their plan; H3 parent identity is a composite same-plan reference. Evidence references the exact composite plan/opportunity, source opportunity/claim pair and assessment decision.

## 6. Constraints and triggers

Basic checks constrain states, action/type/locale, attempt/lease times, independent failure bounds, enum/reason semantics, terminal timestamps, JSON sizes and SHA-256 integrity. CREATE requires no target, a safe deterministic slug and `preserve_existing_slug=false`. UPDATE requires the exact current target, a NULL slug candidate and `preserve_existing_slug=true`.

`seo_policy_guard`, `seo_evaluation_guard`, `seo_attempt_guard`, `seo_input_guard` and `seo_plan_guard` enforce bounded policy, exact upstream identity, independent ownership, canonical input and current-context plan creation. Each normalized child table has an insert guard matching its exact field/position to the validated response. Immutable tables reject UPDATE/DELETE; evaluation/attempt/policy-state audit cannot be deleted.

Deferred `<table>_atomic` constraint triggers cover evaluations, attempts, inputs, plans and all four child tables. They derive attempt/failure counts from actual attempts, require the exact successful attempt, compare child/evidence counts against the validated response, and reject incomplete or fabricated completion at COMMIT. Provider failures cannot be relabeled as operational deferrals to evade the budget. Successful plan children must be inserted in the plan's exact transaction, checked with `txid_current()` and live ownership.

## 7. State machine and canonical identity

```mermaid
stateDiagram-v2
    [*] --> pending
    pending --> running
    running --> completed
    running --> retry_wait
    running --> inventory_wait
    running --> policy_wait
    running --> reconciliation_required
    running --> exhausted
    retry_wait --> running
    inventory_wait --> running: newer inventory or policy
    policy_wait --> running: changed active policy
    reconciliation_required --> running: changed inventory or policy
```

`UNIQUE(opportunity_id)` on both evaluation and plan is the canonical boundary. Execution accepts only exact opportunity/evaluation IDs and the independent owner token. Destination, finalization, upstream evaluation, evidence, action, type and target identity are derived from persisted records. Completed/exhausted evaluations are terminal; no automatic exhaustion reset or operator override endpoint is introduced.

## 8. Historical durability and order

Planning requires the exact upstream opportunity's completed evaluation; it has no latest-research/latest-opportunity predicate. Older work remains processable after new research, new opportunities and newer SEO plans. Different article subjects retain separate canonical plans and evidence. Dispatch ordering is destination, upstream creation time, then opportunity ID. Priority is frozen for audit/model context but does not displace chronological order. Queue order does not create a hard destination-wide FIFO dependency: each opportunity has its own planning identity and can complete independently.

## 9. CREATE, UPDATE and reconciliation

CREATE preserves the immutable upstream action. All current inventory is required for singleton conflicts and slug collision checks. A current guide/page/FAQ in any locale produces `reconciliation_required / singleton_conflict`; the planner cannot change CREATE to UPDATE. Article opportunities remain independent.

UPDATE resolves the current item through source system + external content ID + destination + exact content type + exact original target locale. Title similarity is never used. Published, draft and scheduled items are eligible; missing, archived, deleted, type-changed or locale-changed targets produce observable `target_unavailable`. No replacement target or CREATE fallback is invented. The original opportunity is never mutated/deleted.

Reconciliation is re-evaluated only after the current inventory or active policy changes and the bounded retry time is reached. If the exact upstream action remains incompatible, the evaluation remains observable without a false successful plan. An actual replacement opportunity/reconciliation authoring workflow is deferred.

## 10. Locale policy

UPDATE inherits the exact current authoritative target's locale, which must still match the upstream identity. CREATE uses only `policy.create_locale`. An absent CREATE locale, missing exact locale pack, or NULL target locale causes a controlled wait with zero AI calls. Mexico, country and geography never choose language.

The shipped policy has an English neutral vocabulary under the explicit `en` key; it does **not** choose `en` for CREATE. Blank `SEO_CONTENT_PLANNING_CREATE_LOCALE` is normalized to NULL. Other locale keys require explicit operator-reviewed packs; no automatic language fallback or translation is performed.

## 11. Current inventory and policy revalidation

Inputs bind the exact current inventory snapshot ID/fingerprint, which references immutable source/version/freshness records internally. Internal canonical URLs remain in inventory. They are not in the AI manifest. Input creation and final completion compare the same DB-generated payload.

An inventory change during AI discards the complete response, records `inventory_changed`, spends no failure, and retries with a new manifest. Expiry, changed destination metadata and other canonical-context differences also prevent persistence. UPDATE stable identity is resolved again; CREATE conflict/collision rules are rechecked.

Policy records are immutable JSONB with deterministic SHA-256 fingerprints. Explicit `content:configure-seo-policy` validates the configured policy, reuses an identical record, and switches the active pointer transactionally. Queue jobs never publish their cached configuration. Workers read the active pointer at claim/begin/completion; changing policy during AI discards output as `policy_changed`. Policy-pointer shared locks allow independent destinations while preventing a policy switch during a short commit transaction.

## 12. Policy defaults and safe zero-AI paths

`SEO_CONTENT_PLANNING_ENABLED=false` is the local kill switch and default policy state. Policy mode defaults to `anthropic`; explicit `deterministic` mode produces a bounded catalogue-based structure without a paid call. No operational policy is created/activated automatically by this implementation.

No AI call occurs for disabled configuration, invalid identity, missing locale policy/pack, unavailable or stale inventory, unavailable UPDATE target, singleton reconciliation, completed/exhausted work, healthy running work or a stale pre-request context. A deterministic feasibility check also defers an impossible bounded catalogue before input execution/provider spending.

## 13. Provider contract and request schema

The adapter uses the existing fixed Anthropic Messages endpoint and existing configured API key/workspace. The immutable policy chooses provider/model; model syntax is restricted to the existing Claude convention. TLS verification is enabled, redirects disabled, connect timeout capped at 10 seconds, request timeout at 90 seconds, input at 256 KiB, response at 64 KiB and generation at 8192 tokens. There is one request with no inline retry loop. No tools/tool choice/browser/search/CMS capabilities are sent.

The HTTP request has exactly `model`, `max_tokens`, `system`, `messages` and `output_config`. There is one user message containing canonical JSON and `output_config.format.type=json_schema`. The exact schema is `ValidateSeoPlanResponse::schema()`; hard length/count bounds are enforced locally and by DB, without unsupported wire-schema limit keywords.

Canonical input top-level fields:

```text
evaluation_id
opportunity: id, evaluation_id, finalization_id, action, content_type, priority, subject_fingerprint
destination: id, name
locale
inventory: snapshot_id, fingerprint
target: null OR {id, content_type, title, locale, publication_status, metadata_fingerprint}
claims[]: evidence_claim_id, assessment_decision_id, classification, category, statement, event_date, claim_hash
policy_id, policy_fingerprint, policy
allowed_search_intents[], allowed_schema_intents[], allowed_update_scopes[]
catalogue: phrases[], headings[], questions[]
```

Each catalogue node is exactly `{text, evidence_claim_ids[]}`. The claims set is restricted to the opportunity's normalized evidence bindings, even when the same finalization contains other verified claims. No source URL, target external routing ID, canonical/preview URL, credentials or raw web page is supplied.

## 14. Exact response schema

```json
{
  "search_intent": "informational",
  "primary_topic": {"text": "Puebla visitor information", "evidence_claim_ids": [10]},
  "supporting_topics": [],
  "seo_title": {"text": "Puebla visitor information", "evidence_claim_ids": [10]},
  "meta_description": {"text": "Puebla visitor information", "evidence_claim_ids": [10]},
  "h1": {"text": "Puebla visitor information", "evidence_claim_ids": [10]},
  "update_scope": "initial_structure",
  "outline": [
    {"h2": {"text": "Overview", "evidence_claim_ids": []}, "h3": []}
  ],
  "faq_questions": [],
  "schema_intents": ["WebPage"]
}
```

This is an illustrative fixture, not production content. H3 entries and FAQ questions have the same exact `{text,evidence_claim_ids}` node shape. All top-level and nested keys are required as declared; additional keys are forbidden. Action/type/locale/target/slug are never model-selected fields.

Validation rejects malformed JSON, duplicate/escaped-equivalent keys, prose outside JSON, object/array confusion, wrong scalar types, extra/missing fields, unsupported enums, foreign/duplicate evidence, oversized lists/text, normalized duplicate topics/questions, URLs, code fences, body/answer fields, schema properties and keyword metrics. Nothing is partially accepted.

## 15. Intent, topic, metadata and outline semantics

Allowed intents are explicitly policy-bounded `informational` and, for destination guide/page only, `navigational`. Commercial/transactional sales intent is not enabled for verified informational destination research. Topic phrases express semantic coverage, not measured keyword demand. No metrics tables/fields/connectors exist.

| Field | Default hard maximum |
|---|---:|
| SEO title | 65 characters |
| Meta description | 160 characters; 150 is an advisory target minimum |
| H1 | 120 characters |
| Primary/supporting topic text | 120 characters |
| Supporting topics | 8, plus exactly one primary |
| H2 sections | 12 |
| H3 children per H2 | 4 |
| H2/H3 text | 160 characters |
| FAQ questions | 8 |
| Question text | 160 characters |
| Slug candidate | 100 characters |

Limits are frozen in policy and may be lowered within bounded ranges. Counts are ceilings, not quotas. Unsupported years, numeric claims, superlatives, places and marketing phrases cannot match the trusted catalogue. Full verified factual statements retain exact claim attribution; generic headings have no hidden model-created factual wording. No section paragraphs, FAQ answers, introduction or conclusion copy are accepted.

FAQ plans require at least one question. Other types may omit FAQs. Schema intents are selected from a type-compatible allow-list: guide/page → WebPage; article → Article/BlogPosting; FAQ → FAQPage; BreadcrumbList may be declared as an intent. At most three distinct intents are allowed. No JSON-LD, ratings, prices, coordinates or schema properties are generated.

## 16. Slug and evidence bindings

CREATE slug candidates are constructed inside the database from trusted destination canonical identity, content type and opportunity ID. The bounded lowercase ASCII segment contains only alphanumeric components separated by hyphens; no protocol/domain/path/query/fragment/traversal can be supplied. A stable opportunity suffix prevents cross-opportunity identity collision. Current published/draft/scheduled inventory URL path segments are inspected internally for obvious collisions; bounded numeric suffixes resolve up to 16 candidates, then execution requires reconciliation. No URL is fetched.

UPDATE always preserves the existing slug/URL: the plan stores `preserve_existing_slug=true` and `slug_candidate=NULL`. There is no redirect/URL-migration policy in v1.

Every plan has `source` bindings for the complete exact upstream evidence set plus bindings for each cited metadata/topic/heading/question field path. Each binding carries the exact upstream assessment decision. SQL guards and composite FKs reject cross-opportunity evidence even if it belongs to the same destination/finalization. Evidence may be organized but never broadened.

## 17. Classification-aware scope

CREATE uses `initial_structure`; baseline information is not called a meaningful change. UPDATE supports `metadata_refresh`, `faq_refresh` and `section_refresh` for baseline/nonmeaningful-only evidence. Bound `new_meaningful` evidence additionally permits `structural_refresh` and `full_rewrite` as planning scopes. The model cannot promote classifications or change upstream authorization. A full-rewrite plan is still only structure, never body content.

## 18. Prompt injection, URL and secret minimization

The system prompt treats names, titles, evidence and catalogue strings as untrusted quoted data. `seo_public_text` excludes unsafe URLs, obvious credential/instruction strings, code/markup and SEO-metric wording from catalogue text; unsafe target titles are omitted and unsafe destination names defer execution. Exact evidence IDs/hashes remain bound even when display text is omitted. A fabricated `OwnedSeoPlanning` DTO cannot substitute input: the engine compares the exact immutable manifest, token and hash before any provider call.

The adapter rejects unexpected projection keys, canonical/preview URL material and configured-key echoes before sending. It rejects credential echoes in responses, tool blocks, multiple content blocks, refusals, truncation and oversized responses. Errors retain only controlled reason/delay codes, never raw provider bodies, transport exceptions, secrets or chained exceptions. No hidden reasoning is requested or stored.

## 19. Ownership, transactions, retry and isolation

Lock order is shared active-policy pointer → destination → inventory scope → planning evaluation. Claims use PostgreSQL `FOR UPDATE SKIP LOCKED`; different destinations can proceed independently. Every attempt has a fresh UUID distinct from upstream research/verification/assessment/fallback/opportunity ownership, one-shot begin, immutable input UUID/hash and a bounded 120–300 second lease (default 300). Duplicate queue deliveries cannot begin twice. An expired owner cannot complete/fail its replacement.

Phase A is a short claim/begin transaction that freezes exact opportunity, evidence, current inventory, locale and policy. Phase B performs deterministic planning or one bounded AI call with transaction level zero. Phase C re-locks and revalidates all frozen identities/current state and inserts the plan, topics, H2/H3, questions and evidence atomically with exact attempt completion. A middle-child failure rolls everything back while retaining the immutable attempt input; a fresh retry starts cleanly.

Default failure budget is three, fixed per evaluation from its initial policy and bounded to 1–5. Worker/provider failures and lease expiry consume only this budget. Operational inventory/policy/reconciliation waits and changed-input discards do not. Backoff is at least the attempt policy's configured 300–86400 seconds (default 900), at least 300 seconds times the failure count, with bounded provider Retry-After. Exhaustion stays observable and cannot masquerade as completion.

No SEO transition writes upstream research state, cadence, verification/assessment/fallback budgets, research finalization, Content Opportunity evaluations/attempts/decisions/evidence or destination schedule.

## 20. Queue integration and deployment status

`EvaluateClaimedSeoContentPlan` uses existing Redis `content-planning`, one queue try and a 120-second job timeout. `content:dispatch-seo-plans` runs every minute with overlap protection and one-server scheduling; it checks migration availability first. Dispatch is capped at 25 and excludes completed/exhausted/running work, early retries and unrecovered waits. Dispatch failure is recorded in the planning attempt only.

`content:configure-seo-policy` is an explicit operator command, not a scheduled side effect. It is documented for later reviewed rollout and has **not** been run operationally. Feature activation and operational migrations are deferred. No worker restart or publishing action was performed.

## 21. Verification results

All database tests use isolated schemas, including real PostgreSQL guards and separate-process races. HTTP is faked and stray requests are prevented. Upstream fixtures execute real research/discovery/verification/assessment/finalization/opportunity transitions without disabling provenance guards.

| Required run | Tests | Assertions | Failures/errors |
|---|---:|---:|---|
| SEO Content Planning | 119 | 1,081 | 0 / 0 |
| Content Opportunity regression | 118 | 1,350 | 0 / 0 |
| Assessment/fallback regression | 68 | 773 | 0 / 0 |
| Evidence Verification regression | 177 | 787 | 0 / 0 |
| Complete Laravel suite | 575 | 4,613 | 0 / 0 |

All five runs reported zero skipped tests. The full run completed in 793.96 seconds. Counts above are taken from each completed run's JUnit result, not inferred from earlier phases.

Final Pint `--test`: **PASS, all 42 affected PHP files**. SHA-256 comparison against the pre-implementation snapshot confirmed **all 23 pre-existing migration files unchanged**, including production history 000001–000018. Final read-only `migrate:status` confirmed those migrations remain applied and **000019, 000020 and 000021 remain Pending** operationally. No new operational migration, policy activation or worker restart was performed.

Commands run from the repository root (JUnit artifacts are under the ignored Laravel `storage/logs` directory):

```powershell
docker compose exec -T ai-content-api php artisan test --filter=SeoContentPlanning --log-junit storage/logs/seo-planning-targeted.xml --compact
docker compose exec -T ai-content-api php artisan test --filter=ContentOpportunity --log-junit storage/logs/seo-planning-content-opportunity.xml --compact
docker compose exec -T ai-content-api php artisan test --filter='ResearchEvidenceAssessment|EvidenceAssessmentResponseTest' --log-junit storage/logs/seo-planning-assessment.xml --compact
docker compose exec -T ai-content-api php artisan test --filter='ResearchEvidence(Verification|Database|Legacy)Test|AnthropicResearchSourceFetcherTest|DestinationResearch(Correction|Execution|OriginReconciliation)Test|AnthropicDestinationResearchProviderTest' --log-junit storage/logs/seo-planning-evidence.xml --compact
docker compose exec -T ai-content-api php artisan test --log-junit storage/logs/seo-planning-full-suite.xml --compact
$seoPintPaths = Get-Content -LiteralPath 'laravel-microservice/storage/logs/seo-planning-php-files.json' -Raw -Encoding UTF8 | ConvertFrom-Json
docker compose exec -T ai-content-api vendor/bin/pint --test @seoPintPaths
docker compose exec -T ai-content-api php artisan migrate:status
```

The exact schema-object inventory from isolated PostgreSQL introspection appears in section 23.

## 22. Deferred next phases

Article/guide/page body generation, FAQ answers, schema JSON-LD, images/prompts/ALT/captions/maps, internal/external link resolution, CMS synchronization/writes, publishing/scheduling, admin approval workflows, Search Console/Keyword Planner/Ahrefs/Semrush integrations and analytics/rank tracking remain outside this implementation. AUTO-PUBLISH is off and later admin approval remains mandatory. Stop here for independent review; operational 000019–000021 rollout is not authorized by this implementation task.

## 23. Exact PostgreSQL schema inventory

An isolated-schema introspection verified **10 tables, 28 indexes, 23 foreign keys, 45 CHECK constraints, 10 primary keys, 15 unique constraints and 8 deferred trigger constraints** (101 pg_constraint records total), plus **27 application triggers**. Internal FK triggers are not counted as application triggers. NOT NULL attributes supplement these constraints.

### Indexes

```sql
CREATE UNIQUE INDEX seo_content_plan_attempts_evaluation_id_attempt_number_key ON seo_content_plan_attempts USING btree (evaluation_id, attempt_number);
CREATE UNIQUE INDEX seo_content_plan_attempts_id_evaluation_id_key ON seo_content_plan_attempts USING btree (id, evaluation_id);
CREATE UNIQUE INDEX seo_content_plan_attempts_input_token_key ON seo_content_plan_attempts USING btree (input_token);
CREATE UNIQUE INDEX seo_content_plan_attempts_ownership_token_key ON seo_content_plan_attempts USING btree (ownership_token);
CREATE UNIQUE INDEX seo_content_plan_attempts_pkey ON seo_content_plan_attempts USING btree (id);
CREATE UNIQUE INDEX seo_plan_one_running_attempt ON seo_content_plan_attempts USING btree (evaluation_id) WHERE ((status)::text = 'running'::text);
CREATE UNIQUE INDEX seo_content_plan_evaluations_id_opportunity_id_destination__key ON seo_content_plan_evaluations USING btree (id, opportunity_id, destination_id);
CREATE UNIQUE INDEX seo_content_plan_evaluations_opportunity_id_key ON seo_content_plan_evaluations USING btree (opportunity_id);
CREATE UNIQUE INDEX seo_content_plan_evaluations_ownership_token_key ON seo_content_plan_evaluations USING btree (ownership_token);
CREATE UNIQUE INDEX seo_content_plan_evaluations_pkey ON seo_content_plan_evaluations USING btree (id);
CREATE INDEX seo_plan_dispatch_idx ON seo_content_plan_evaluations USING btree (status, retry_at, destination_id, opportunity_id);
CREATE UNIQUE INDEX seo_content_plan_evidence_pkey ON seo_content_plan_evidence USING btree (plan_id, field_path, evidence_claim_id);
CREATE UNIQUE INDEX seo_content_plan_faq_questions_pkey ON seo_content_plan_faq_questions USING btree (plan_id, "position");
CREATE UNIQUE INDEX seo_content_plan_faq_questions_plan_id_normalized_text_key ON seo_content_plan_faq_questions USING btree (plan_id, normalized_text);
CREATE UNIQUE INDEX seo_content_plan_inputs_input_token_key ON seo_content_plan_inputs USING btree (input_token);
CREATE UNIQUE INDEX seo_content_plan_inputs_pkey ON seo_content_plan_inputs USING btree (attempt_id);
CREATE UNIQUE INDEX seo_content_plan_sections_pkey ON seo_content_plan_sections USING btree (plan_id, "position");
CREATE UNIQUE INDEX seo_content_plan_topics_pkey ON seo_content_plan_topics USING btree (plan_id, "position");
CREATE UNIQUE INDEX seo_content_plan_topics_plan_id_normalized_text_key ON seo_content_plan_topics USING btree (plan_id, normalized_text);
CREATE UNIQUE INDEX seo_content_planning_policies_fingerprint_key ON seo_content_planning_policies USING btree (fingerprint);
CREATE UNIQUE INDEX seo_content_planning_policies_pkey ON seo_content_planning_policies USING btree (id);
CREATE UNIQUE INDEX seo_content_planning_policy_state_pkey ON seo_content_planning_policy_state USING btree (id);
CREATE UNIQUE INDEX seo_content_plans_attempt_id_key ON seo_content_plans USING btree (attempt_id);
CREATE UNIQUE INDEX seo_content_plans_evaluation_id_key ON seo_content_plans USING btree (evaluation_id);
CREATE UNIQUE INDEX seo_content_plans_id_opportunity_id_key ON seo_content_plans USING btree (id, opportunity_id);
CREATE UNIQUE INDEX seo_content_plans_opportunity_id_key ON seo_content_plans USING btree (opportunity_id);
CREATE UNIQUE INDEX seo_content_plans_pkey ON seo_content_plans USING btree (id);
CREATE INDEX seo_plan_destination_order ON seo_content_plans USING btree (destination_id, opportunity_id);
```

### Foreign keys and CHECK constraints

```sql
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_attempt_reason_semantics CHECK (((((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying])::text[])) AND (reason_code IS NULL)) OR (((status)::text = 'expired'::text) AND ((reason_code)::text = 'lease_expired'::text)) OR (((status)::text = 'failed'::text) AND ((reason_code)::text = ANY ((ARRAY['worker_failed'::character varying, 'dispatch_failed'::character varying, 'planner_unavailable'::character varying, 'planner_configuration'::character varying, 'planner_rate_limited'::character varying, 'planner_timeout'::character varying, 'planner_invalid_response'::character varying, 'planner_upstream_unavailable'::character varying, 'planner_response_too_large'::character varying])::text[]))) OR (((status)::text = 'deferred'::text) AND ((reason_code)::text = ANY ((ARRAY['feature_disabled'::character varying, 'policy_unavailable'::character varying, 'locale_policy_unavailable'::character varying, 'target_locale_unavailable'::character varying, 'content_type_disabled'::character varying, 'inventory_unavailable'::character varying, 'inventory_changed'::character varying, 'policy_changed'::character varying, 'destination_unavailable'::character varying, 'target_unavailable'::character varying, 'target_identity_changed'::character varying, 'singleton_conflict'::character varying, 'slug_collision'::character varying, 'unsafe_source_data'::character varying])::text[]))) OR (((status)::text = 'discarded'::text) AND ((reason_code)::text = ANY ((ARRAY['feature_disabled'::character varying, 'inventory_changed'::character varying, 'policy_changed'::character varying])::text[])))));
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_content_plan_attempts_attempt_number_check CHECK ((attempt_number > 0));
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_content_plan_attempts_check CHECK (((lease_expires_at > claimed_at) AND (lease_expires_at <= (claimed_at + '00:05:00'::interval))));
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_content_plan_attempts_check1 CHECK ((((status)::text = 'running'::text) = (completed_at IS NULL)));
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_content_plan_attempts_check2 CHECK ((((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying])::text[])) = (reason_code IS NULL)));
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_content_plan_attempts_check3 CHECK (((executing_at IS NULL) = (input_token IS NULL)));
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_content_plan_attempts_check4 CHECK (((executing_at IS NULL) OR ((executing_at >= claimed_at) AND (executing_at < lease_expires_at))));
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_content_plan_attempts_check5 CHECK (((completed_at IS NULL) OR (completed_at >= COALESCE(executing_at, claimed_at))));
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_content_plan_attempts_evaluation_id_fkey FOREIGN KEY (evaluation_id) REFERENCES seo_content_plan_evaluations(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_content_plan_attempts_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES seo_content_planning_policies(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_attempts ADD CONSTRAINT seo_content_plan_attempts_status_check CHECK (((status)::text = ANY ((ARRAY['running'::character varying, 'completed'::character varying, 'failed'::character varying, 'expired'::character varying, 'deferred'::character varying, 'discarded'::character varying])::text[])));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_attempt_count_check CHECK ((attempt_count >= 0));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_check CHECK ((((max_failures >= 1) AND (max_failures <= 5)) AND (failure_count <= max_failures)));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_check1 CHECK (((((status)::text = 'running'::text) AND (ownership_token IS NOT NULL) AND (claimed_at IS NOT NULL) AND (lease_expires_at IS NOT NULL) AND (lease_expires_at > claimed_at)) OR (((status)::text <> 'running'::text) AND (ownership_token IS NULL) AND (claimed_at IS NULL) AND (lease_expires_at IS NULL) AND (executing_at IS NULL))));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_check2 CHECK ((((status)::text = ANY ((ARRAY['retry_wait'::character varying, 'inventory_wait'::character varying, 'policy_wait'::character varying, 'reconciliation_required'::character varying])::text[])) = (retry_at IS NOT NULL)));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_check3 CHECK ((((status)::text = ANY ((ARRAY['completed'::character varying, 'exhausted'::character varying])::text[])) = (completed_at IS NOT NULL)));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_check4 CHECK ((((status)::text = 'exhausted'::text) = (failure_count = max_failures)));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_check5 CHECK ((((status)::text = 'completed'::text) = (NOT ((reason_code)::text IS DISTINCT FROM 'plan_created'::text))));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_check6 CHECK (((executing_at IS NULL) OR ((executing_at >= claimed_at) AND (executing_at < lease_expires_at))));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_destination_id_fkey FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_failure_count_check CHECK ((failure_count >= 0));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_opportunity_id_fkey FOREIGN KEY (opportunity_id) REFERENCES content_opportunities(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_reason_code_check CHECK (((reason_code)::text = ANY ((ARRAY['plan_created'::character varying, 'feature_disabled'::character varying, 'policy_unavailable'::character varying, 'locale_policy_unavailable'::character varying, 'target_locale_unavailable'::character varying, 'content_type_disabled'::character varying, 'inventory_unavailable'::character varying, 'inventory_changed'::character varying, 'policy_changed'::character varying, 'destination_unavailable'::character varying, 'target_unavailable'::character varying, 'target_identity_changed'::character varying, 'singleton_conflict'::character varying, 'slug_collision'::character varying, 'unsafe_source_data'::character varying, 'lease_expired'::character varying, 'worker_failed'::character varying, 'dispatch_failed'::character varying, 'planner_unavailable'::character varying, 'planner_configuration'::character varying, 'planner_rate_limited'::character varying, 'planner_timeout'::character varying, 'planner_invalid_response'::character varying, 'planner_upstream_unavailable'::character varying, 'planner_response_too_large'::character varying])::text[])));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying, 'retry_wait'::character varying, 'inventory_wait'::character varying, 'policy_wait'::character varying, 'reconciliation_required'::character varying, 'completed'::character varying, 'exhausted'::character varying])::text[])));
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_waiting_policy_id_fkey FOREIGN KEY (waiting_policy_id) REFERENCES seo_content_planning_policies(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_evaluations ADD CONSTRAINT seo_content_plan_evaluations_waiting_snapshot_id_fkey FOREIGN KEY (waiting_snapshot_id) REFERENCES content_inventory_snapshots(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_evidence ADD CONSTRAINT seo_content_plan_evidence_assessment_decision_id_fkey FOREIGN KEY (assessment_decision_id) REFERENCES destination_evidence_assessment_claims(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_evidence ADD CONSTRAINT seo_content_plan_evidence_opportunity_id_evidence_claim_id_fkey FOREIGN KEY (opportunity_id, evidence_claim_id) REFERENCES content_opportunity_evidence(opportunity_id, evidence_claim_id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_evidence ADD CONSTRAINT seo_content_plan_evidence_plan_id_opportunity_id_fkey FOREIGN KEY (plan_id, opportunity_id) REFERENCES seo_content_plans(id, opportunity_id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_faq_questions ADD CONSTRAINT seo_content_plan_faq_questions_evidence_claim_ids_check CHECK ((jsonb_typeof(evidence_claim_ids) = 'array'::text));
ALTER TABLE seo_content_plan_faq_questions ADD CONSTRAINT seo_content_plan_faq_questions_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES seo_content_plans(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_faq_questions ADD CONSTRAINT seo_content_plan_faq_questions_position_check CHECK ((("position" >= 0) AND ("position" <= 7)));
ALTER TABLE seo_content_plan_faq_questions ADD CONSTRAINT seo_content_plan_faq_questions_text_check CHECK ((length((text)::text) > 0));
ALTER TABLE seo_content_plan_inputs ADD CONSTRAINT seo_content_plan_inputs_attempt_id_evaluation_id_fkey FOREIGN KEY (attempt_id, evaluation_id) REFERENCES seo_content_plan_attempts(id, evaluation_id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_inputs ADD CONSTRAINT seo_content_plan_inputs_check CHECK (((input_hash)::text = encode(sha256(convert_to((payload)::text, 'UTF8'::name)), 'hex'::text)));
ALTER TABLE seo_content_plan_inputs ADD CONSTRAINT seo_content_plan_inputs_input_token_fkey FOREIGN KEY (input_token) REFERENCES seo_content_plan_attempts(input_token) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_inputs ADD CONSTRAINT seo_content_plan_inputs_inventory_snapshot_id_fkey FOREIGN KEY (inventory_snapshot_id) REFERENCES content_inventory_snapshots(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_inputs ADD CONSTRAINT seo_content_plan_inputs_payload_check CHECK (((jsonb_typeof(payload) = 'object'::text) AND (octet_length((payload)::text) <= 262144)));
ALTER TABLE seo_content_plan_inputs ADD CONSTRAINT seo_content_plan_inputs_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES seo_content_planning_policies(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_sections ADD CONSTRAINT seo_content_plan_sections_check CHECK ((((level = 2) AND (parent_position IS NULL)) OR ((level = 3) AND (parent_position IS NOT NULL) AND (parent_position < "position"))));
ALTER TABLE seo_content_plan_sections ADD CONSTRAINT seo_content_plan_sections_evidence_claim_ids_check CHECK ((jsonb_typeof(evidence_claim_ids) = 'array'::text));
ALTER TABLE seo_content_plan_sections ADD CONSTRAINT seo_content_plan_sections_level_check CHECK ((level = ANY (ARRAY[2, 3])));
ALTER TABLE seo_content_plan_sections ADD CONSTRAINT seo_content_plan_sections_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES seo_content_plans(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_sections ADD CONSTRAINT seo_content_plan_sections_plan_id_parent_position_fkey FOREIGN KEY (plan_id, parent_position) REFERENCES seo_content_plan_sections(plan_id, "position") ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_sections ADD CONSTRAINT seo_content_plan_sections_position_check CHECK ((("position" >= 0) AND ("position" <= 59)));
ALTER TABLE seo_content_plan_sections ADD CONSTRAINT seo_content_plan_sections_text_check CHECK ((length((text)::text) > 0));
ALTER TABLE seo_content_plan_topics ADD CONSTRAINT seo_content_plan_topics_evidence_claim_ids_check CHECK ((jsonb_typeof(evidence_claim_ids) = 'array'::text));
ALTER TABLE seo_content_plan_topics ADD CONSTRAINT seo_content_plan_topics_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES seo_content_plans(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plan_topics ADD CONSTRAINT seo_content_plan_topics_position_check CHECK ((("position" >= 0) AND ("position" <= 8)));
ALTER TABLE seo_content_plan_topics ADD CONSTRAINT seo_content_plan_topics_text_check CHECK ((length((text)::text) > 0));
ALTER TABLE seo_content_planning_policies ADD CONSTRAINT seo_content_planning_policies_check CHECK (((fingerprint)::text = encode(sha256(convert_to((payload)::text, 'UTF8'::name)), 'hex'::text)));
ALTER TABLE seo_content_planning_policies ADD CONSTRAINT seo_content_planning_policies_payload_check CHECK (((jsonb_typeof(payload) = 'object'::text) AND (octet_length((payload)::text) <= 32768)));
ALTER TABLE seo_content_planning_policy_state ADD CONSTRAINT seo_content_planning_policy_state_id_check CHECK (id);
ALTER TABLE seo_content_planning_policy_state ADD CONSTRAINT seo_content_planning_policy_state_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES seo_content_planning_policies(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_action_check CHECK (((action)::text = ANY ((ARRAY['create'::character varying, 'update'::character varying])::text[])));
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES seo_content_plan_inputs(attempt_id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_check CHECK (((response_hash)::text = encode(sha256(convert_to((response)::text, 'UTF8'::name)), 'hex'::text)));
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_check1 CHECK (((((action)::text = 'update'::text) AND (target_content_id IS NOT NULL) AND preserve_existing_slug AND (slug_candidate IS NULL)) OR (((action)::text = 'create'::text) AND (target_content_id IS NULL) AND (NOT preserve_existing_slug) AND (slug_candidate IS NOT NULL))));
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_check2 CHECK (((((provider)::text = 'deterministic'::text) AND (model_name IS NULL)) OR (((provider)::text = 'anthropic'::text) AND (model_name IS NOT NULL) AND ((model_name)::text ~ '^claude-[a-zA-Z0-9_.-]{1,80}$'::text))));
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_content_type_check CHECK (((content_type)::text = ANY ((ARRAY['destination_guide'::character varying, 'destination_page'::character varying, 'article'::character varying, 'faq'::character varying])::text[])));
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_evaluation_id_opportunity_id_destination_fkey FOREIGN KEY (evaluation_id, opportunity_id, destination_id) REFERENCES seo_content_plan_evaluations(id, opportunity_id, destination_id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_inventory_snapshot_id_fkey FOREIGN KEY (inventory_snapshot_id) REFERENCES content_inventory_snapshots(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_locale_check CHECK (((locale)::text ~ '^[a-zA-Z]{2,8}(-[a-zA-Z0-9]{1,8})*$'::text));
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES seo_content_planning_policies(id) ON DELETE RESTRICT;
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_provider_check CHECK (((provider)::text = ANY ((ARRAY['anthropic'::character varying, 'deterministic'::character varying])::text[])));
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_response_check CHECK (((jsonb_typeof(response) = 'object'::text) AND (octet_length((response)::text) <= 65536)));
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_slug_candidate_check CHECK (((slug_candidate)::text ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text));
ALTER TABLE seo_content_plans ADD CONSTRAINT seo_content_plans_target_content_id_inventory_snapshot_id_fkey FOREIGN KEY (target_content_id, inventory_snapshot_id) REFERENCES content_inventory_items(id, snapshot_id) ON DELETE RESTRICT;
```

### Triggers

```sql
CREATE TRIGGER seo_attempt_guard BEFORE INSERT OR UPDATE ON seo_content_plan_attempts FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_attempt();
CREATE CONSTRAINT TRIGGER seo_content_plan_attempts_atomic AFTER INSERT OR UPDATE ON seo_content_plan_attempts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_seo_plan();
CREATE TRIGGER seo_content_plan_attempts_no_delete BEFORE DELETE ON seo_content_plan_attempts FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE CONSTRAINT TRIGGER seo_content_plan_evaluations_atomic AFTER INSERT OR UPDATE ON seo_content_plan_evaluations DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_seo_plan();
CREATE TRIGGER seo_content_plan_evaluations_no_delete BEFORE DELETE ON seo_content_plan_evaluations FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER seo_evaluation_guard BEFORE INSERT OR UPDATE ON seo_content_plan_evaluations FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_evaluation();
CREATE CONSTRAINT TRIGGER seo_content_plan_evidence_atomic AFTER INSERT ON seo_content_plan_evidence DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_seo_plan();
CREATE TRIGGER seo_content_plan_evidence_immutable BEFORE DELETE OR UPDATE ON seo_content_plan_evidence FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER seo_content_plan_evidence_insert BEFORE INSERT ON seo_content_plan_evidence FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_child();
CREATE CONSTRAINT TRIGGER seo_content_plan_faq_questions_atomic AFTER INSERT ON seo_content_plan_faq_questions DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_seo_plan();
CREATE TRIGGER seo_content_plan_faq_questions_immutable BEFORE DELETE OR UPDATE ON seo_content_plan_faq_questions FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER seo_content_plan_faq_questions_insert BEFORE INSERT ON seo_content_plan_faq_questions FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_child();
CREATE CONSTRAINT TRIGGER seo_content_plan_inputs_atomic AFTER INSERT ON seo_content_plan_inputs DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_seo_plan();
CREATE TRIGGER seo_content_plan_inputs_immutable BEFORE DELETE OR UPDATE ON seo_content_plan_inputs FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER seo_input_guard BEFORE INSERT ON seo_content_plan_inputs FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_input();
CREATE CONSTRAINT TRIGGER seo_content_plan_sections_atomic AFTER INSERT ON seo_content_plan_sections DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_seo_plan();
CREATE TRIGGER seo_content_plan_sections_immutable BEFORE DELETE OR UPDATE ON seo_content_plan_sections FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER seo_content_plan_sections_insert BEFORE INSERT ON seo_content_plan_sections FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_child();
CREATE CONSTRAINT TRIGGER seo_content_plan_topics_atomic AFTER INSERT ON seo_content_plan_topics DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_seo_plan();
CREATE TRIGGER seo_content_plan_topics_immutable BEFORE DELETE OR UPDATE ON seo_content_plan_topics FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER seo_content_plan_topics_insert BEFORE INSERT ON seo_content_plan_topics FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_child();
CREATE TRIGGER seo_content_planning_policies_immutable BEFORE DELETE OR UPDATE ON seo_content_planning_policies FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER seo_policy_guard BEFORE INSERT ON seo_content_planning_policies FOR EACH ROW EXECUTE FUNCTION guard_seo_planning_policy();
CREATE TRIGGER seo_content_planning_policy_state_no_delete BEFORE DELETE ON seo_content_planning_policy_state FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE CONSTRAINT TRIGGER seo_content_plans_atomic AFTER INSERT ON seo_content_plans DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_atomic_seo_plan();
CREATE TRIGGER seo_content_plans_immutable BEFORE DELETE OR UPDATE ON seo_content_plans FOR EACH ROW EXECUTE FUNCTION content_audit_immutable();
CREATE TRIGGER seo_plan_guard BEFORE INSERT ON seo_content_plans FOR EACH ROW EXECUTE FUNCTION guard_seo_plan_row();
```
