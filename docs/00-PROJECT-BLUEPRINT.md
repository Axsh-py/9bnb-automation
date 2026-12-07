# 9BNB AI Automation Platform
## Phase 0 - Production Blueprint

### 1. Goal

Build a production-grade AI automation platform for 9BNB.

The AI system must remain independent from the main 9BNB website and communicate with it only through secure APIs and signed integrations.

---

## 2. Core Applications

### A. 9BNB Main Website

Existing customer-facing Laravel application.

Responsibilities:
- Property inventory
- Property pages
- Existing Blog
- Users and business data
- Public website rendering
- Final approved content publishing

The AI microservice must NEVER directly access the production website database.

### B. AI Automation Microservice

Independent Laravel application.

Responsibilities:
- Property/location intelligence
- AI orchestration
- Web research
- SEO generation
- Blog generation
- Image processing
- Automation workflows
- Evidence verification
- Human approval workflow
- Integration events
- Audit logs

### C. Control Console

Separate React/Vite application.

Responsibilities:
- Review AI work
- Research evidence
- Approve/reject content
- Automation status
- Failed jobs
- Integration health
- Operational monitoring

---

## 3. Integration Rule

Main Website <-> Secure API/HMAC <-> AI Microservice

Rules:

- No shared production database
- No direct DB queries across applications
- Authenticated APIs only
- HMAC signed server-to-server requests
- Timestamp validation
- Replay protection
- Idempotency
- Request validation
- Audit logging
- Safe retry handling

---

## 4. Human Approval

AI generated content must NOT automatically publish.

Flow:

AI generates
-> evidence validation
-> draft
-> human review
-> approve/reject
-> signed publishing request
-> main website publishes

AUTO_PUBLISH = false

---

## 5. Content Automation

Property Inventory
-> Location Normalization
-> Location Cluster
-> Research
-> Evidence Verification
-> Candidate Deduplication
-> Topic Ranking
-> SEO Content Generation
-> Image Pipeline
-> Human Review
-> Publish
-> Property <-> Blog Linking

---

## 6. Research Layer A - Recent Local Activity

Primary window:
Last 3 days

Fallback:
Last 7 days

Lifecycle qualification: recurring research is destination-centric, due approximately
three days after a successful cycle. A seven-day fallback is eligible only after a
successful primary search returns zero usable NEW verified evidence and the initial
successful destination intelligence is at least seven days old. Failures and rate
limits use operational retries, never successful "no change" outcomes. Both windows
must deduplicate previously processed evidence. No meaningful change means preserve
content and schedule the next normal cycle. Every proposed change requires admin
approval before publication. See `01-FOUNDATION-AUDIT.md` for implemented scope.

Research categories:

- Restaurants
- Cafes
- Bars
- New venues
- Events
- Music
- Culture
- Festivals
- Sports
- Community activities
- Attractions
- Tourism updates
- Municipality updates
- Infrastructure
- Local lifestyle news

Source priority:

1. Government / municipality
2. Official tourism sources
3. Official venue/business sources
4. Reputable local media
5. Publicly accessible social sources

No reliable source = no factual claim.

---

## 7. Research Layer B - Nearby Local Guide

Not restricted to the 3-7 day news window.

Categories:

- Restaurants
- Cafes
- Bars
- Bakeries
- Hospitals
- Clinics
- Pharmacies
- Supermarkets
- Groceries
- Shopping
- Markets
- Attractions
- Things to do
- Transport

Distance can only be calculated when reliable coordinates exist.

Never invent:
- walking time
- driving time
- distance
- proximity

---

## 8. Topic Ranking

Each verified candidate receives:

Freshness: 20
Source credibility: 20
Location relevance: 20
Visitor value: 15
SEO value: 15
Uniqueness: 10

Total: 100

Only verified or human-approved evidence can be selected.

---

## 9. SEO Output

Every selected article should support:

- SEO title
- Meta description: 150-160 characters
- SEO friendly slug
- H1
- H2/H3 structure
- Unique article
- Keywords
- FAQs
- Schema.org structured data
- Internal links
- Relevant properties
- Source references
- Image ALT
- Image filename
- Image caption
- Optimized images

Local SEO summary:
350-450 characters
Target approximately 400 characters.

Full article length should depend on evidence quality.

---

## 10. Content Deduplication

One property does NOT equal one blog.

Same event/topic/location should reuse the canonical article.

One article may be associated with multiple relevant properties.

New properties in an existing location should inherit relevant existing content when appropriate.

---

## 11. Image Pipeline

Images must be:

- Relevant to the actual article topic
- Optimized
- Safe
- Properly attributed/licensed where required
- Stored through controlled storage pipeline
- Never chosen only because they belong to the associated property

Generic property images must not be used as article hero images when unrelated to the article topic.

---

## 12. Reliability

Production workflows must support:

- Queues
- Retry policy
- Idempotency
- Transaction boundaries
- Transactional outbox where required
- Dead/failed jobs
- Timeouts
- Rate limiting
- Circuit breakers where appropriate
- Observability
- Structured logs
- Safe recovery

---

## 13. Security Baseline

Required:

- Authentication
- Authorization
- RBAC
- HMAC verification
- Replay protection
- SSRF protection
- XSS protection
- CSRF protection where applicable
- Input validation
- Output sanitization
- Secret management
- Rate limiting
- Secure uploads
- Tenant/data isolation where applicable
- Audit trails
- No secrets committed to source control

---

## 14. Build Phases

### Phase 0
Requirements and architecture

### Phase 1
Production foundation

### Phase 2
AI and SEO engine

### Phase 3
Image pipeline

### Phase 4
Property/location research and blog automation

### Phase 5+
Remaining automation modules

### Final Integration
Connect automation to final 9BNB website/blog UI.

---

## 15. Development Rule

Every phase must include:

- Requirements
- Implementation
- Unit tests
- Integration tests
- Negative/security tests
- Verification report
- Acceptance gate

A phase does not become approved merely because the code runs.

PASS requires evidence.

---

## 16. Production Principle

Build clean modules.

Do not mix:

- demo fixtures
- production integrations
- verification files
- generated reports
- temporary scripts
- backups

inside application source code.

Production code, tests, documentation, deployment configuration, and generated artifacts must remain clearly separated.
