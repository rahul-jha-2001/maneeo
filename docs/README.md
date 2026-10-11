# Project Documentation

This directory is the single canonical location for project documentation. Do not create duplicate documentation trees inside `backend/` or `unknown/`.

## Current Status

- [Project progress](PROJECT_PROGRESS.md)
- Backend foundation and Firebase remediation are implemented through backend commit `0bf8113`.
- The Firebase Auth Emulator smoke test remains pending local Firebase tooling setup.

## Product and Mobile

- [Retail inventory and billing design](2026-10-06-retail-inventory-billing-design.md)
- [Loose and packaged retail research](inventory/research/2026-10-12-loose-and-packaged-retail-research.md) — global practice, compliance cautions, multi-UOM system design, and phone-first UX evidence
- [Product entry, stock, and billing workflow](inventory/specs/2026-10-12-product-entry-stock-and-billing-workflow.md) — current cross-feature product and UX authority with diagrams and build mockups
- [Earlier product-form remediation plan](inventory/plans/2026-10-11-product-form-base-unit-and-selling-options-remediation.md) — requires revision; do not implement unchanged
- [Mobile POS checkout UX research](billing/research/2026-10-10-mobile-pos-checkout-ux-research.md) — evidence and validation criteria for the Billing checkout design
- [Billing workspace, scanning, and multiple-bill UX research](billing/research/2026-10-10-billing-workspace-scanning-and-multiple-bills-ux-research.md) — accepted evidence and validation criteria for the everyday counter workflow
- [Billing workspace, checkout, and settlement design](billing/specs/2026-10-10-billing-checkout-and-settlement-design.md) — approved design
- [Billing backend implementation specification](billing/specs/2026-10-10-billing-backend-implementation-spec.md) — database, API, transaction, concurrency, and migration contract; implemented and verified
- [Billing backend implementation plan](billing/plans/2026-10-10-billing-backend-implementation-plan.md) — agent-readable, test-first execution sequence; complete
- [Flutter billing workspace and checkout implementation specification](billing/specs/2026-10-10-flutter-billing-workspace-and-checkout-implementation-spec.md) — approved mobile architecture, state, API, UX, recovery, and verification contract; Tasks 1–9 implemented
- [Flutter billing workspace and checkout implementation plan](billing/plans/2026-10-10-flutter-billing-workspace-and-checkout-implementation-plan.md) — Tasks 1–9 complete; connected physical-device verification remains in Task 10
- [Mobile inventory and billing MVP plan](plans/2026-10-06-mobile-inventory-billing-mvp.md)
- [Long-term product roadmap](plans/2026-10-06-long-term-product-roadmap.md)
- [Connected MVP local-device plan](plans/2026-10-09-connected-mvp-local-device-plan.md) — ready for review; implementation not started
- [Mobile smoke-test record](mobile-smoke-test.md)

## Backend

- [Firebase backend foundation design](backend/specs/2026-10-07-backend-foundation-firebase-design.md) — current design
- [Firebase backend remediation plan](backend/plans/2026-10-08-firebase-backend-remediation-plan.md) — implemented
- [Original backend foundation design](backend/specs/2026-10-07-backend-foundation-design.md) — superseded
- [Original backend implementation plan](backend/plans/2026-10-07-backend-foundation-plan.md) — superseded

## Audits

- [Backend changes audit](audits/backend/2026-10-07-backend-changes-audit.md)
- [Firebase implementation review](audits/backend/2026-10-08-firebase-implementation-review.md)
