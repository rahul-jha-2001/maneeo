# Flutter Device Cache and Sync: Verification Checklist

- **Date**: 2026-10-17
- **Repository**: `unknown` (Branch: `feature/device-data-sync`)
- **Specification**: `docs/sync/specs/2026-10-17-device-data-sync-design.md`
- **Backend Implementation Plan**: `docs/sync/plans/2026-10-17-backend-device-sync-implementation-plan.md`
- **Flutter Implementation Plan**: `docs/sync/plans/2026-10-17-flutter-device-cache-and-sync-implementation-plan.md`
- **Status**: Automated verification complete; physical-device verification pending

> [!IMPORTANT]
> Task 10 Steps 2, 3, and 4 require a **physical Android device** and have **not**
> been performed in the automated environment. They remain **PENDING manual
> verification** and must be completed before this feature is considered shipped.

---

## 1. Automated Results

All commands below were run from `unknown/` and passed.

| Command | Result |
|---|---|
| `../.tooling/flutter/bin/dart format --output=none --set-exit-if-changed lib test` | Exit `0` — 256 files checked, 0 changed |
| `../.tooling/flutter/bin/flutter analyze` | `No issues found!` |
| `../.tooling/flutter/bin/flutter test` | **972 passed**, All tests passed! |

The backend plan's full gate (`backend/scripts/run_tests.sh`: Alembic check, Ruff
format/check, strict Mypy, and pytest) also passed: **375 passed**, 2 documented
optional skips (real Firebase and real embedding-model tests). This confirms the
Flutter client is verified against an implemented and verified backend sync API.

---

## 2. What Is Implemented

- **Persistent Drift cache (schema v6)**: one Riverpod-owned database named
  `retail_cache`; v5→v6 file migration preserves existing bills and historical
  lines while adding sync tables, entity versions, and lookup indexes.
- **Manifest-driven coordinator**: compares local metadata to the backend
  manifest, downloads only changed datasets, applies **catalogue before stock**,
  refreshes **embeddings independently** (never blocking Billing readiness),
  **coalesces** concurrent startup/Billing-entry/resume triggers into one
  in-flight refresh, and captures the selected store/session **epoch** so stale
  completions cannot write into a newer store or session.
- **Billing local reader**: `DriftBillingCatalogReader` serves Billing scan,
  search, suggestion fetch, and line-edit product lookup from the device cache;
  Inventory and every mutation repository remain remote-first.
- **Atomic snapshot apply**: payloads are fully parsed and validated before
  opening a Drift transaction; snapshot rows and their revision commit together,
  so a failure preserves the previous complete dataset.
- **Mutation invalidation**: successful remote mutations (product, stock,
  checkout, images) mark only the affected datasets stale and schedule a
  confirmation refresh; invalidation never erases valid cached rows.

---

## 3. Physical-Device Checklist (Task 10 Step 2)

To be executed on a physical Android phone. Evidence (logs, timings, screenshots)
to be recorded inline.

- [ ] **Cold start**: fresh launch on a clean install populates the cache and
  Billing becomes locally ready only after the initial catalogue and stock
  snapshots commit.
- [ ] **Warm Billing entry**: reopening Billing after a prior sync renders the
  cached catalogue immediately, before any network refresh completes.
- [ ] **~1,000-product refresh responsiveness**: a store with roughly 1,000
  products remains responsive during a full catalogue/stock refresh.
- [ ] **App kill during each snapshot application**: killing the app mid-apply
  (catalogue, stock, and embeddings) reopens to the previous complete dataset or
  the newly committed one — never a partial or corrupt state.
- [ ] **Network loss with cache**: losing connectivity after an initial sync
  leaves cached products usable for Billing scan and search.
- [ ] **Wrong / expired auth**: an expired or wrong token surfaces the existing
  session re-bootstrap / error behavior without corrupting the cache.
- [ ] **Background / resume coalescing**: repeated app background/resume cycles
  inside the staleness interval trigger no duplicate refreshes and no stale-store
  writes.
- [ ] **Scanner responsiveness while embeddings download**: barcode scanning
  stays responsive while an embedding snapshot downloads and applies.

---

## 4. Size & Latency Measurements (Task 10 Step 3)

Record measured values on the physical device. Do not introduce binary vector
transport unless these measurements justify it.

| Metric | Value |
|---|---|
| Catalogue response bytes | _to be measured_ |
| Stock response bytes | _to be measured_ |
| Embedding response bytes | _to be measured_ |
| SQLite database file size (post-sync) | _to be measured_ |
| Manifest latency | _to be measured_ |
| Catalogue snapshot apply duration | _to be measured_ |
| Stock snapshot apply duration | _to be measured_ |
| Embedding snapshot apply duration | _to be measured_ |
| Drift transaction duration (per dataset) | _to be measured_ |
| Scan latency before cache | _to be measured_ |
| Scan latency after cache | _to be measured_ |
| Search latency before cache | _to be measured_ |
| Search latency after cache | _to be measured_ |

---

## 5. Repository-Boundary Manual Checks (Task 10 Step 4)

With the product-list endpoints deliberately made unavailable **after** an
initial sync:

- [ ] Billing scan still finds cached products.
- [ ] Billing search still finds cached products.
- [ ] Inventory shows a recoverable network failure (no silent local fallback).
- [ ] Checkout still refuses to complete without the backend.

---

## 6. Sign-Off Note

Automated formatting, analysis, and the complete Flutter test suite pass, and the
backend sync API is fully verified. However, **Task 10 Steps 2–4 must be completed
on a physical device before this feature is considered shipped.** Task 10 Steps 5
(final diff inspection) and 6 (verification commit) remain open until the
physical-device evidence above is captured.
