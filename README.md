# 9BNB AI Content Intelligence Platform — Blog & Destination Automation

Clean production rebuild.

Latest developer verification: [5 December 2026 report](docs/31-DEVELOPER-VERIFICATION-REPORT-2026-12-05.md) · [download PDF](docs/reports/9bnb-developer-verification-2026-12-05.pdf). Local MySQL migration is complete; provider access and the remaining production acceptance items are listed separately.

Current implementation and verification scope: [foundation audit](docs/01-FOUNDATION-AUDIT.md).

Current execution layer: [destination research-cycle contract](docs/02-DESTINATION-RESEARCH-EXECUTION.md).

Current backend automation and activation status: [automatic property drafts and refreshes](docs/22-BACKEND-AUTOMATION.md).

AUTO PUBLISH = OFF. ADMIN APPROVAL = REQUIRED, including future content refreshes.

## Architecture

- Main 9BNB website remains a separate application.
- AI automation runs as an independent Laravel microservice.
- Communication happens through authenticated APIs and signed HMAC integrations.
- No direct production database access from the AI microservice.
- Human approval is required before AI-generated content is published.
- Control Console provides monitoring and operational controls.
- Development proceeds phase-by-phase with production verification gates.

## Planned Build Order

1. Phase 0 - Requirements and architecture freeze
2. Phase 1 - Production foundation
3. Phase 2 - AI and SEO engine
4. Phase 3 - Image pipeline
5. Phase 4 - Property, location research and blog automation
6. Website integration
7. Control Console
8. Security, reliability and end-to-end verification
9. Production deployment

- [Blog & Destination Draft Generation](docs/11-BLOG-DESTINATION-DRAFT-GENERATION.md)

## MySQL deployment

The backend uses MySQL 8.0 with a complete native application schema. PostgreSQL migrations are retained as an archive; an existing PostgreSQL database must use the verified export/import process, not an empty install. See [production deployment, migration and rollback instructions](deployment/production/RUNBOOK.md).

For a new local installation, copy the root `.env.example` to `.env` and set separate random app/admin/migration/backup passwords. Copy the Laravel environment template separately; its DB_PASSWORD must match MYSQL_APP_PASSWORD. Then build the local images, start MySQL and Redis, run `docker compose run --rm ai-content-migrator`, and start the API, Horizon and scheduler. Never run this empty-database migration over an existing imported target. The UI is at http://localhost:18000. Keep the original PostgreSQL volume for rollback; it is available through the explicit `postgres-rollback` profile.

The migration does not alter the 3-day research cadence or 7-day fallback search window, and does not enable website publishing.
