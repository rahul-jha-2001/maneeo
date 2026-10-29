# Project Documentation

This directory is the single canonical location for project documentation. Do not create duplicate documentation trees inside `backend/` or `app/`.

## Start Here

- [System architecture and workflows](architecture/2026-10-19-system-architecture-and-workflows.md) — visual map of the mobile app, backend, authentication, access control, products, online/offline billing, synchronization, checkout, recovery, and ER relationships.
- [Backend consolidated architecture](architecture/2026-10-19-backend-consolidated-architecture.md) — single backend map from FastAPI request entry through security, routers, domain services, transactions, and PostgreSQL.
- [Flutter consolidated architecture](architecture/2026-10-19-flutter-consolidated-architecture.md) — single mobile map covering session routing, features, controllers, repositories, Drift, scanner, and both sync engines.
- [Idempotency and retry flow](architecture/2026-10-19-idempotency-and-retry-flow.md) — diagrams for HTTP idempotency records, canonical request hashes, concurrent claims, Flutter retry keys, offline outbox operations, server receipts, and conflict handling.
- [Consolidated reference](CONSOLIDATED.md) — single oriented view of the product, architecture, data model, APIs, status, and documentation drift across the whole repo.
- [Detailed entity relationship diagrams](architecture/entity-relationship-diagram.md) — column-oriented PostgreSQL and Drift schema reference.

## Current Status

- [Project progress](PROJECT_PROGRESS.md)
- [Project TODO](TODO.md) — deferred, non-blocking work
- Backend foundation and Firebase remediation are implemented through backend commit `0bf8113`.
- The Firebase Auth Emulator smoke test remains pending local Firebase tooling setup.

## Product and Mobile

- [Retail inventory and billing design](2026-10-06-retail-inventory-billing-design.md)
- [Device data sync design](sync/specs/2026-10-17-device-data-sync-design.md) — proposed manifest plus catalogue, stock, and embedding snapshots for the selected-store device cache
  - [Backend device sync implementation plan](sync/plans/2026-10-17-backend-device-sync-implementation-plan.md) — nine small test-first tasks for revisions and snapshot APIs
  - [Flutter device cache and sync implementation plan](sync/plans/2026-10-17-flutter-device-cache-and-sync-implementation-plan.md) — ten small test-first tasks for persistent Drift, atomic snapshots, and Billing local reads
- [Offline Billing architecture](offline/specs/2026-10-18-offline-billing-architecture.md) — approved local-first draft, bounded cached authorization, device ownership, outbox, recovery, and online-checkout contract
  - [Backend draft sync contract plan](offline/plans/2026-10-18-backend-draft-sync-contract-plan.md) — five test-first tasks for shared commands, idempotent operation batches, ownership, and checkout guards
  - [Flutter offline storage foundation plan](offline/plans/2026-10-18-flutter-offline-storage-foundation-plan.md) — four test-first tasks for store-scoped Drift, device identity, outbox atomicity, and cached authorization
  - [Flutter offline draft workflow plan](offline/plans/2026-10-18-flutter-offline-draft-workflow-plan.md) — five test-first tasks for local-first Billing, synchronization, checkout gating, status UX, and read-only Inventory
  - [Offline reconciliation and hardening plan](offline/plans/2026-10-18-offline-reconciliation-hardening-plan.md) — five test-first tasks for conflict recovery, lifecycle, isolation, integration, and physical-device release evidence
- [Loose and packaged retail research](inventory/research/2026-10-12-loose-and-packaged-retail-research.md) — global practice, compliance cautions, multi-UOM system design, and phone-first UX evidence
- [Product entry, stock, and billing workflow](inventory/specs/2026-10-12-product-entry-stock-and-billing-workflow.md) — current cross-feature product and UX authority with diagrams and build mockups
- [Barcode resolution contract](inventory/specs/2026-10-12-barcode-resolution-contract.md) — proposed; store-specific assignments versus shared-catalogue suggestions, resolution order, and ingestion boundary
- [Loose and packaged selling implementation plan](inventory/plans/2026-10-12-loose-and-packaged-selling-implementation-plan.md) — 17 tasks across backend, Flutter and device verification; awaiting review, coding not authorized
  - [Phase A — backend contract](inventory/plans/2026-10-12-phase-a-backend-contract-plan.md)
  - [Phase B — Flutter domain](inventory/plans/2026-10-12-phase-b-flutter-domain-plan.md)
  - [Phases C and D — product setup and stock receipt](inventory/plans/2026-10-12-phase-c-d-product-setup-and-stock-plan.md)
  - [Phase E — billing](inventory/plans/2026-10-12-phase-e-billing-plan.md)
- [Earlier product-form remediation plan](inventory/plans/2026-10-11-product-form-base-unit-and-selling-options-remediation.md) — superseded by the implementation plan above; do not execute
- [Mobile POS checkout UX research](billing/research/2026-10-10-mobile-pos-checkout-ux-research.md) — evidence and validation criteria for the Billing checkout design
- [Billing workspace, scanning, and multiple-bill UX research](billing/research/2026-10-10-billing-workspace-scanning-and-multiple-bills-ux-research.md) — accepted evidence and validation criteria for the everyday counter workflow
- [Billing workspace, checkout, and settlement design](billing/specs/2026-10-10-billing-checkout-and-settlement-design.md) — approved design
- [Billing backend implementation specification](billing/specs/2026-10-10-billing-backend-implementation-spec.md) — database, API, transaction, concurrency, and migration contract; implemented and verified
- [Billing backend implementation plan](billing/plans/2026-10-10-billing-backend-implementation-plan.md) — agent-readable, test-first execution sequence; complete
- [Flutter billing workspace and checkout implementation specification](billing/specs/2026-10-10-flutter-billing-workspace-and-checkout-implementation-spec.md) — approved mobile architecture, state, API, UX, recovery, and verification contract; Tasks 1–9 implemented
- [Flutter billing workspace and checkout implementation plan](billing/plans/2026-10-10-flutter-billing-workspace-and-checkout-implementation-plan.md) — Tasks 1–9 complete; connected physical-device verification remains in Task 10
- [Camera-first Billing workspace design](billing/specs/2026-10-16-camera-first-billing-workspace-design.md) — approved and implemented full-screen camera workspace with two-state drawer
- [Camera-first Billing implementation plans](billing/plans/2026-10-16-camera-first-billing-implementation-plan.md) — Phase 1 (Lifecycle), Phase 2 (Surface), Phase 3 (Hardening) — completed & verified
- [Camera-first Billing device checklist](billing/verification/2026-10-16-camera-first-billing-device-checklist.md) — physical-device verification record and release configuration decisions
- [Mobile inventory and billing MVP plan](plans/2026-10-06-mobile-inventory-billing-mvp.md)
- [Long-term product roadmap](plans/2026-10-06-long-term-product-roadmap.md)
- [Connected MVP local-device plan](plans/2026-10-09-connected-mvp-local-device-plan.md) — ready for review; implementation not started
- [Mobile smoke-test record](mobile-smoke-test.md)

## Backend

- [Backend and Flutter local entity relationship diagrams](architecture/entity-relationship-diagram.md) — authoritative PostgreSQL schema and separate on-device Drift schema
- [Product, barcode, selling-option and billing boundaries](architecture/product-barcode-billing-boundaries.md) — current coupling map, responsibility tables, entity model, runtime flows and recommended decoupling direction
- [Firebase backend foundation design](backend/specs/2026-10-07-backend-foundation-firebase-design.md) — current design
- [Firebase backend remediation plan](backend/plans/2026-10-08-firebase-backend-remediation-plan.md) — implemented
- [Original backend foundation design](backend/specs/2026-10-07-backend-foundation-design.md) — superseded
- [Original backend implementation plan](backend/plans/2026-10-07-backend-foundation-plan.md) — superseded

## Compliance

- [Google Play — India release compliance](compliance/2026-10-16-google-play-india-compliance.md) — Play account/store requirements for India, DPDP Act 2023 + Rules 2025 obligations, and a codebase audit of the Flutter app against them
- [Android release signing](compliance/android-release-signing.md) — how to generate the upload keystore, wire `key.properties`, and enrol in Play App Signing
- [TODO — Google Play release compliance](compliance/TODO-COMPLIANCE.md) — the live tracker of remaining decisions, build work, Console/Firebase configuration, and Indian-law items

## Audits

- [Backend changes audit](audits/backend/2026-10-07-backend-changes-audit.md)
- [Firebase implementation review](audits/backend/2026-10-08-firebase-implementation-review.md)
