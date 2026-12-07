# 9BNB AI Content Automation

## Short project report · 30 September 2026

**Purpose:** Turn accepted property updates and verified destination research into useful blog drafts, SEO details and local guides. Editors review the work in Content Studio. The main 9bnb website remains a separate application.

**Verified environment:** Local Docker backend at `http://localhost:18000`. Backend automation is active; live website publishing is not implemented or enabled. Production hosting/deployment is not verified by this report.

### Technology used

| Area | Technology and purpose |
| --- | --- |
| Backend | PHP 8.4 + Laravel 13.30.1: APIs, business rules and workflows. |
| Dashboard | Laravel Blade, HTML, CSS and JavaScript: login, property list and article review. |
| Database | PostgreSQL 17.5: records and audit history; PostGIS 3.5.2: location/distance calculations. |
| Background work | Redis 8, Laravel Horizon 5.48.3 and Scheduler: queued jobs, retries and recurring checks. |
| AI | Anthropic Claude API; configured model `claude-sonnet-5`: research, evidence checks, planning and writing. |
| Integrations | Authenticated JSON/REST APIs for property snapshots, website content inventory and status. |
| Runtime | Docker Compose: API, database, Redis, Horizon and scheduler containers. |
| Development & quality | Git, Composer/npm, Laravel Boost, PHPUnit, Pint and Playwright. Vite/Tailwind are available in project build tooling; Studio uses its own CSS. |

### What is completed

- **Property intake:** Authenticated ingestion, source identity/version checks, duplicate protection and saved property snapshots. Location provenance currently comes from the authenticated 9bnb source.
- **Research and verification:** Destination discovery, source fetching, original supporting passages, independent AI checks, duplicate filtering and evidence assessment.
- **SEO and content:** Content-opportunity planning; saved titles, descriptions, headings and slugs; property-specific articles and verified local guides. Property SEO uses listing-based templates; destination SEO uses the planner.
- **Local guide coverage:** Automatic upgrades for eligible properties, shared destination research, exact source-page links and supporting passages. Unsupported distances, opening claims and dated events are restricted.
- **Content Studio:** Email/password login, property status, article/source inspection, draft history, review, approval, feedback and regeneration. The post-login dashboard 404 was fixed and real sign-in verified.
- **Reliability and security:** Database locks and job ownership prevent conflicting work. Bounded retries, immutable history, hashed passwords, CSRF, rate limits, signed preview links and restricted media hosts protect the workflow.

**Working flow:** Property API → saved snapshot → research and evidence checks → SEO/article draft → independent content check → editor review. Website publication is a future integration step.

**Coverage:** Guadalajara, Cancún, Mexico City, Tijuana, Hacienda, Dpto Mezquite and the Capilla/Tepatitlán demo have local guides. Monterrey still needs verified research.

<!-- pagebreak -->

## Current status and next plan

**Checked:** 30 September 2026, approximately 13:42 Dubai time. Counts cover the local backend.

| Item | Current result |
| --- | --- |
| Visible property entries | 8, including 1 explicitly labelled demo. |
| Saved draft versions | 26 total; all remain unpublished. |
| Verified local guides | 7 of the 8 entries. Monterrey retains its previous property-only draft. |
| Backend switches | Property ingestion, opportunity planning, SEO, generation and local-guide upgrades enabled. |
| Services | All 5 containers running; PostgreSQL/Redis healthy; failed queue jobs: 0. |
| Publishing / Google Places | Both OFF. First-party location provenance is active. |
| Photos / website inventory | No image payloads on the 8 current snapshots; 1 inventory scope is expired. |

### How automatic updates work

New or materially changed eligible properties can create an unpublished draft; unchanged facts do not cause rewrites. Previous versions remain available. Incoming properties require valid source delivery and accepted location data.

Research normally runs **3 days after success**. The **7-day setting is a conditional search lookback**, not a seven-day checking schedule. Meaningful evidence can enter planning; website articles are not automatically published or replaced.

### Remaining work, in priority order

1. **Monterrey:** Investigate five unsuccessful provider cycles; no retry is scheduled. Use audited recovery and preserve the existing draft/history.
2. **Upstream delivery:** Refresh expired inventory, verify website-side scheduling and send real photo URLs. Listing-photo previews are already supported.
3. **Publishing:** Build the approval-to-publish/update API, acknowledgements, duplicate protection and property/blog linking. Approval currently records an editorial decision only.
4. **Production:** Configure hosting, web server, HTTPS, secrets, backups, monitoring and release pipeline; test the complete integration.
5. **Later:** Broader image processing, reviewed language templates and content-performance measurement. SEO ranking/traffic results are not yet measured.

### Verification already completed

- Recorded full-suite run on 23 September: **732 tests / 6,221 assertions passed**.
- Local-guide regression on 29 September: **33 tests / 480 assertions passed**; original drafts and audit rows preserved.
- Login/client checks: **19 cases passed after correction**; real sign-in, dashboard, article view and logout verified. Mobile/source-link checks passed.

This report combines read-only runtime checks with previous test evidence; no fresh full-suite run or live deployment is claimed. Credentials are excluded.

**Reference records:** `22-BACKEND-AUTOMATION.md`, `23-CONTENT-AUTOMATION-COMPLETION.md`, `25-CONTENT-STUDIO-LOGIN.md`, `26-VERIFIED-LOCAL-GUIDES.md`, `27-LOCAL-GUIDE-ROLLOUT-AND-SOURCES.md`.
