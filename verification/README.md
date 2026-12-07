# Verification

Reusable checks live in `tools/`. Reports, database backups, signed links, screenshots,
downloaded articles and PDFs are local artifacts excluded from source control. Preserve
them for review; signed links and database exports must not be committed.

The final release audit and source-file classification are documented in
`docs/20-FINAL-CONTENT-AUDIT.md`. Local generated files contain the exact run results.

Browser verification uses Playwright supplied by the operator's environment. Pass a
file containing a newly issued preview URL and an output directory; no signed URL or
machine-specific package path belongs in the script.

`tools/check-local-guide.cjs` checks an actual enriched property draft, its frozen
source links, evidence inspector, unpublished state, history and responsive layout.
`tools/compare-content-history.cjs` compares full-row snapshots while allowing new
append-only rows. The V3 feature, activation and real-property results are documented
in `docs/26-VERIFIED-LOCAL-GUIDES.md`.
