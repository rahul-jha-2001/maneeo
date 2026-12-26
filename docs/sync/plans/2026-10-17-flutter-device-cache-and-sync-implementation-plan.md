# Flutter Device Cache and Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Persist the selected store's catalogue, stock, and embeddings on-device and make Billing read products locally while all writes remain online and backend-authoritative.

**Architecture:** One Riverpod-owned Drift database persists complete server snapshots and sync metadata. A sync coordinator checks the backend manifest, downloads only changed datasets, validates them outside transactions, and atomically replaces each dataset. Billing receives a narrow local catalogue reader; Inventory and every mutation repository remain remote-first.

**Tech Stack:** Flutter, Dart 3.13, Riverpod 3, Drift 2.35, drift_flutter 0.3, SQLite, `http`, Flutter test.

**Spec:** `docs/sync/specs/2026-10-17-device-data-sync-design.md`

**Backend prerequisite:** `docs/sync/plans/2026-10-17-backend-device-sync-implementation-plan.md` Tasks 6–8 must be implemented before remote integration tests in Tasks 3–6; Tasks 1–2 below can proceed independently.

## Global Constraints

- The app remains online-required; no offline mutation queue is added.
- Only Billing's product reads become cache-first. Inventory/product management continue using `RemoteProductRepository`.
- Bill mutations, checkout, stock adjustment, and product mutations continue using existing remote APIs.
- Use one persistent database named `retail_cache`; in-memory databases are test-only.
- Snapshot payloads are fully parsed and validated before opening a Drift transaction.
- Snapshot rows and their revision commit atomically; failure preserves the previous complete dataset.
- Catalogue applies before stock; embeddings never block Billing readiness.
- The cache stores one selected store. Store mismatch triggers one-transaction clearing of every store-owned local table.
- Product and selling-option backend versions must survive persistence; never default downloaded versions back to `1`.
- Embedding vectors remain little-endian Float32 BLOBs; never decode them into a JSON list for storage.
- A model ID or dimension mismatch replaces the full embedding table.
- Backend checkout remains the final authority for stock, versions, permissions, and completion.

## Review Focus

- Killing/restarting the app after a committed sync must reopen the same data; Task 1 owns the persistent-reopen test.
- Migration from schema v5 must preserve existing bills and historical lines while adding sync tables; Task 2 owns the file migration test.
- A malformed or wrong-store snapshot must not change rows or revision metadata; Tasks 4–6 own atomic rejection tests.
- Billing must use local scan/search/get-by-ID without accidentally moving Inventory writes to Drift; Task 7 owns provider-boundary tests.
- Concurrent startup, resume, and Billing-entry refresh triggers must coalesce and stale completions must not overwrite a newer store/session; Task 8 owns lifecycle tests.

---

## File Structure

| File | Responsibility |
|---|---|
| `store/app/lib/core/database/database_provider.dart` | Persistent Drift construction and Riverpod ownership |
| `store/app/lib/core/database/app_database.dart` | Schema v6 tables, indexes, and migration |
| `store/app/lib/features/sync/domain/sync_models.dart` | Manifest and snapshot value objects plus validation |
| `store/app/lib/features/sync/data/sync_repository.dart` | Sync API abstraction and remote JSON mapping |
| `store/app/lib/features/sync/data/sync_cache.dart` | Atomic Drift snapshot application and metadata reads |
| `store/app/lib/features/sync/application/sync_controller.dart` | Manifest comparison, ordering, coalescing, lifecycle state |
| `store/app/lib/features/billing/data/billing_catalog_reader.dart` | Billing-only local product lookup/search/barcode resolution |
| `store/app/lib/features/sync/application/sync_providers.dart` | Riverpod wiring for repository/cache/controller |

## Task 1: Open One Persistent Production Drift Database

**Files:**
- Create: `store/app/lib/core/database/database_provider.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Test: `store/app/test/core/database/database_provider_test.dart`

**Interfaces:**
- Produces: `AppDatabase openProductionDatabase()` using `driftDatabase(name: 'retail_cache')`.
- Produces: `Provider<AppDatabase> appDatabaseProvider` that closes the database through `ref.onDispose`.
- Constraint: no production provider may use `NativeDatabase.memory()`.

- [x] **Step 1: Write failing provider and reopen tests**

Add tests that override the opener with a temporary file and assert:

```dart
test('reopening the same file preserves committed rows', () async { ... });
test('provider returns one database instance and closes it on disposal', () async { ... });
```

- [x] **Step 2: Run the focused test and confirm failure**

```bash
cd app
../.tooling/flutter/bin/flutter test test/core/database/database_provider_test.dart
```

Expected: FAIL because no production database provider exists.

- [x] **Step 3: Implement the production opener and provider**

Use `drift_flutter`'s `driftDatabase(name: 'retail_cache')`, which opens the native database asynchronously/off the UI isolate. Keep the opener injectable for file-backed tests. Register exactly one lazy provider instance and close it on disposal.

- [x] **Step 4: Run focused tests and analyze touched files**

Expected: PASS; `flutter analyze` reports no issues.

- [x] **Step 5: Commit**

```bash
git add store/app/lib/core/database/database_provider.dart store/app/lib/core/providers/repository_providers.dart store/app/test/core/database/database_provider_test.dart
git commit -m "feat(sync): open persistent device database"
```

## Task 2: Add Sync Schema, Versions, Vectors, and Indexes

**Files:**
- Modify: `store/app/lib/core/database/app_database.dart`
- Regenerate: `store/app/lib/core/database/app_database.g.dart`
- Create: `store/app/test/core/database/sync_schema_migration_test.dart`
- Modify: `store/app/test/core/database/billing_schema_migration_test.dart`

**Interfaces:**
- Produces: schema version `6`.
- Produces: `Products.version`.
- Produces: `SellingOptions.version`, `createdAt`, and `updatedAt`.
- Produces: `SyncMetadata` singleton table and `ProductEmbeddings` table.
- Produces: barcode, active-name, option-product, and embedding lookup indexes.

- [x] **Step 1: Write a failing v5-to-v6 file migration test**

Create a real schema-v5 database containing a product, options, bill, historical bill line, customer, and settlement. Open it through the new `AppDatabase`; assert every old row survives and new columns/tables exist with safe migration defaults.

- [x] **Step 2: Write failing index and constraint tests**

Assert singleton sync metadata, unique `imageId`, vector BLOB round-trip, persisted non-default product/option versions, and query plans/index metadata for barcode and product ID hot paths.

- [x] **Step 3: Run migration tests and confirm failure**

Expected: FAIL because schema version is still 5.

- [x] **Step 4: Implement schema v6 and migration**

Add tables/columns with migration-safe defaults, then regenerate Drift code:

```bash
cd app
../.tooling/flutter/bin/dart run build_runner build --delete-conflicting-outputs
```

Do not delete or recreate existing tables. Define indexes in the Drift schema so fresh installs and upgrades match.

- [x] **Step 5: Run all database migration tests**

Expected: PASS, including historical bill preservation.

- [x] **Step 6: Commit**

```bash
git add store/app/lib/core/database store/app/test/core/database
git commit -m "feat(sync): persist catalogue revisions and embeddings"
```

## Task 3: Model and Fetch Sync Snapshots

**Files:**
- Create: `store/app/lib/features/sync/domain/sync_models.dart`
- Create: `store/app/lib/features/sync/data/sync_repository.dart`
- Create: `store/app/test/features/sync/data/remote_sync_repository_test.dart`
- Create: `store/app/test/features/sync/domain/sync_models_test.dart`

**Interfaces:**
- Produces: `SyncManifest`, `CatalogSnapshot`, `StockSnapshot`, `EmbeddingSnapshot` and item types.
- Produces: `abstract interface class SyncRepository` with `getManifest()`, `getCatalog()`, `getStock()`, and `getEmbeddings()`.
- Produces: `RemoteSyncRepository(ApiClient)` mapped to `/api/v1/sync/*`.

- [x] **Step 1: Write failing JSON mapping tests**

Cover exact backend fields, UTC timestamps, inactive products/options, product and option versions, nullable barcodes, stock product versions, empty snapshots, and Base64 vector decoding.

- [x] **Step 2: Write malformed payload tests**

Assert parsing rejects wrong store IDs at application time, unknown embedding encoding, dimension other than advertised, decoded vector length not equal to `dimension * 4`, missing IDs, and invalid revisions.

- [x] **Step 3: Run tests and confirm missing types**

Expected: FAIL at compile time.

- [x] **Step 4: Implement immutable models and remote repository**

Keep raw vector bytes as `Uint8List`. Reuse the existing product domain mapping rules rather than creating a second interpretation of base units, option kinds, or lifecycle state. Do not add ETag handling to `ApiClient`.

- [x] **Step 5: Run model/repository tests**

Expected: PASS.

- [x] **Step 6: Commit**

```bash
git add store/app/lib/features/sync store/app/test/features/sync
git commit -m "feat(sync): add device sync API contracts"
```

## Task 4: Apply Catalogue Snapshots Atomically

**Files:**
- Create: `store/app/lib/features/sync/data/sync_cache.dart`
- Test: `store/app/test/features/sync/data/sync_cache_catalog_test.dart`

**Interfaces:**
- Produces: `SyncCache(AppDatabase database)`.
- Produces: `Future<SyncMetadataRow?> metadata()`.
- Produces: `Future<void> applyCatalog(CatalogSnapshot snapshot, String selectedStoreId)`.
- Produces: `Future<void> clearForStoreChange(String newStoreId)`.

- [x] **Step 1: Write failing complete-snapshot tests**

Assert `applyCatalog` stores all products/options/barcodes/versions, separates active/inactive options correctly when read, removes obsolete unreferenced cache rows, and writes `catalogRevision` last in the same transaction. It preserves existing cached stock for retained products; a newly introduced product receives temporary stock `0` and is not exposed as sync-ready until the required stock snapshot succeeds.

- [x] **Step 2: Write atomic rejection and history tests**

Assert wrong-store and malformed snapshots change nothing. Inject a failure after row writes and assert old rows/revision survive. Assert historical bill lines remain unchanged and a referenced absent product is retained as a non-sellable shell if required by SQLite foreign keys.

- [x] **Step 3: Run focused tests and confirm failure**

Expected: FAIL because `SyncCache` is absent.

- [x] **Step 4: Implement catalogue application and store reset**

Validate before `database.transaction`. Inside it, upsert parents before options, reconcile authoritative IDs, and update metadata last. `clearForStoreChange` clears every table named in spec section 11.2 plus metadata in one transaction.

- [x] **Step 5: Run cache and existing repository tests**

Expected: PASS; existing historical billing tests remain green.

- [x] **Step 6: Commit**

```bash
git add store/app/lib/features/sync/data/sync_cache.dart store/app/test/features/sync/data/sync_cache_catalog_test.dart
git commit -m "feat(sync): apply catalogue snapshots atomically"
```

## Task 5: Apply Stock Snapshots Without Losing Entity Versions

**Files:**
- Modify: `store/app/lib/features/sync/data/sync_cache.dart`
- Create: `store/app/test/features/sync/data/sync_cache_stock_test.dart`

**Interfaces:**
- Produces: `Future<void> applyStock(StockSnapshot snapshot, String selectedStoreId)`.
- Consumes: persisted products and metadata from Tasks 2 and 4.

- [x] **Step 1: Write failing stock application tests**

Assert every product's stock and product version update together, `stockRevision` commits last, missing product IDs reject the complete snapshot, wrong-store rejects, and injected failure rolls back quantities, versions, and revision.

- [x] **Step 2: Add ordering/staleness tests**

Assert stock cannot apply before the corresponding catalogue contains all product IDs. Assert applying a stock response with a lower product version cannot reduce the locally stored entity version.

- [x] **Step 3: Implement minimal stock application**

Validate all IDs first; transactionally update stock and `version = max(local, response.productVersion)`, then update metadata.

- [x] **Step 4: Run catalogue and stock cache tests**

Expected: PASS.

- [x] **Step 5: Commit**

```bash
git add store/app/lib/features/sync/data/sync_cache.dart store/app/test/features/sync/data/sync_cache_stock_test.dart
git commit -m "feat(sync): apply stock snapshots atomically"
```

## Task 6: Apply and Replace Embedding Snapshots

**Files:**
- Modify: `store/app/lib/features/sync/data/sync_cache.dart`
- Create: `store/app/test/features/sync/data/sync_cache_embeddings_test.dart`

**Interfaces:**
- Produces: `Future<void> applyEmbeddings(EmbeddingSnapshot snapshot, String selectedStoreId)`.
- Contract: a model/dimension change replaces all vectors; a same-model changed revision also applies the complete authoritative snapshot.

- [x] **Step 1: Write failing vector persistence tests**

Assert byte-for-byte BLOB persistence, several vectors per product, absent vectors removed on complete replacement, metadata saved last, and vectors are queryable by product/model.

- [x] **Step 2: Write model and rollback tests**

Assert new model ID replaces old vectors, mixed models never coexist, invalid length rejects before the transaction, wrong store rejects, and injected failure preserves the previous complete index and metadata.

- [x] **Step 3: Implement embedding application**

Delete-and-insert the small authoritative vector set inside one transaction, then update embedding revision/model/dimension. Do not decode Float32 values during storage.

- [x] **Step 4: Run embedding cache tests**

Expected: PASS.

- [x] **Step 5: Commit**

```bash
git add store/app/lib/features/sync/data/sync_cache.dart store/app/test/features/sync/data/sync_cache_embeddings_test.dart
git commit -m "feat(sync): cache product embeddings on device"
```

## Task 7: Give Billing a Local-Only Catalogue Reader

**Files:**
- Create: `store/app/lib/features/billing/data/billing_catalog_reader.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Modify: `store/app/lib/features/billing/application/billing_controller.dart`
- Modify: `store/app/lib/features/billing/application/billing_workspace_controller.dart`
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart`
- Modify: `store/app/lib/features/billing/presentation/workspace/product_search_sheet.dart`
- Create: `store/app/test/features/billing/data/billing_catalog_reader_test.dart`
- Modify: `store/app/test/features/billing/presentation/billing_page_test.dart`

**Interfaces:**
- Produces: `abstract interface class BillingCatalogReader` with `search(String query)`, `getById(String id)`, and `resolveBarcode(String code)`.
- Produces: `DriftBillingCatalogReader(AppDatabase)`.
- Produces: `billingCatalogReaderProvider` and `billingProductSearchProvider(query)`.
- Inventory continues consuming `productRepositoryProvider -> RemoteProductRepository`.

- [x] **Step 1: Write failing local lookup tests**

Assert normalized product barcode resolves the product, fixed-option barcode resolves the exact option, measured/no-barcode products are searchable by name, inactive product/option results preserve lifecycle information, and lookup performs no HTTP request.

- [x] **Step 2: Write provider-boundary tests**

Assert Billing controller/workspace/search/suggestion/edit-line product retrieval uses `billingCatalogReaderProvider`, while Inventory providers and `InventoryController` still receive `RemoteProductRepository`.

- [x] **Step 3: Run focused Billing tests and confirm failure**

Expected: Billing still reads `productRepositoryProvider`.

- [x] **Step 4: Implement reader and rewire Billing call sites**

Move only Billing scan, search, suggestion product fetch, and line-edit product fetch to the reader. Do not make `DriftProductRepository` the global `ProductRepository`; its local write methods are not an offline authority.

- [x] **Step 5: Run Billing and Inventory presentation/application suites**

Expected: PASS; tests prove Billing works with the remote product repository made to throw, while Inventory still calls it.

- [x] **Step 6: Commit**

```bash
git add store/app/lib/features/billing store/app/lib/core/providers/repository_providers.dart store/app/test/features/billing
git commit -m "feat(sync): read billing catalogue from device cache"
```

## Task 8: Coordinate Manifest-Driven Refresh and App Lifecycle

**Files:**
- Create: `store/app/lib/features/sync/application/sync_controller.dart`
- Create: `store/app/lib/features/sync/application/sync_providers.dart`
- Modify: `store/app/lib/app.dart`
- Modify: `store/app/lib/features/auth/application/session_controller.dart`
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart`
- Create: `store/app/test/features/sync/application/sync_controller_test.dart`
- Modify: `store/app/test/features/auth/application/session_controller_test.dart`
- Modify: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`

**Interfaces:**
- Produces: `SyncController.checkAndRefresh({required SyncReason reason})`.
- Produces: `SyncReason = startup | billingEntry | appResume | mutation`.
- Produces: observable state containing per-dataset activity/error plus last successful timestamps; embeddings do not participate in Billing readiness.

- [x] **Step 1: Write failing ordering and no-change tests**

Assert one manifest request, no snapshot request for matching revisions, catalogue before stock when both differ, independent embedding refresh, snapshot-returned revisions committed instead of manifest values, and cached Billing availability while refresh runs. On first installation, Billing becomes locally ready only after both the initial catalogue and stock snapshots commit.

- [x] **Step 2: Write concurrency and stale-session tests**

Assert simultaneous startup/Billing-entry calls share one in-flight refresh, repeated resume inside the stale interval does nothing, a selected-store change clears cache before download, and a completion from an old store/session cannot write into the new cache.

Also assert sign-out clears every store-owned cache table and sync metadata before the signed-out UI is exposed.

- [x] **Step 3: Write failure-policy tests**

Assert manifest failure with cache retains usable Billing state and a quiet stale indicator, first-run failure exposes retry instead of empty inventory, catalogue failure prevents dependent stock application, embedding failure does not block Billing, and permission denial follows existing session re-bootstrap behaviour.

- [x] **Step 4: Implement the coordinator and providers**

Compare local metadata to the manifest; run catalogue then stock, with embeddings independently. Coalesce with one stored in-flight future and capture selected store/epoch before every request and application. Schedule checks on authenticated app readiness, Billing entry, and stale app resume; do not poll continuously.

- [x] **Step 5: Run sync, lifecycle, and Billing suites**

Expected: PASS with no duplicate HTTP calls or stale-store writes.

- [x] **Step 6: Commit**

```bash
git add store/app/lib/features/sync store/app/lib/app.dart store/app/lib/features/auth/application/session_controller.dart store/app/lib/features/billing store/app/test/features/sync store/app/test/features/auth/application/session_controller_test.dart store/app/test/features/billing
git commit -m "feat(sync): coordinate manifest-driven device refresh"
```

## Task 9: Invalidate Cache After Successful Remote Mutations

**Files:**
- Modify: `store/app/lib/features/inventory/application/inventory_controller.dart`
- Modify: `store/app/lib/features/inventory/application/product_photos_controller.dart`
- Modify: `store/app/lib/features/billing/application/checkout_controller.dart`
- Modify: `store/app/lib/features/sync/application/sync_controller.dart`
- Create: `store/app/test/features/sync/application/sync_invalidation_test.dart`

**Interfaces:**
- Produces: `SyncController.invalidate(Set<SyncDataset> datasets)` and scheduled `SyncReason.mutation` check.
- Contract: invalidation never erases valid cached rows; it marks metadata stale and schedules confirmation.

- [x] **Step 1: Write failing mutation-invalidation tests**

Cover product create/edit/lifecycle/barcode/options, stock receipt/correction, successful checkout, and image upload/reorder/delete. Assert failed and uncertain mutations do not fabricate local success; successful mutations invalidate only the datasets named in the spec matrix.

- [x] **Step 2: Implement callbacks at application-controller boundaries**

Inject dataset invalidation callbacks rather than importing global providers into domain/data classes. Preserve current idempotency-key retention and uncertain-network behaviour.

- [x] **Step 3: Run controller and sync tests**

Expected: PASS; existing inventory and checkout controller tests remain unchanged except explicit callback assertions.

- [x] **Step 4: Commit**

```bash
git add store/app/lib/features/inventory/application store/app/lib/features/billing/application store/app/lib/features/sync store/app/test/features/sync
git commit -m "feat(sync): refresh cache after remote mutations"
```

## Task 10: Full Flutter and Device Verification

**Files:**
- Create: `docs/sync/verification/2026-10-17-device-sync-checklist.md`
- Modify: `docs/PROJECT_PROGRESS.md`
- Modify: `docs/sync/plans/2026-10-17-flutter-device-cache-and-sync-implementation-plan.md`

**Interfaces:**
- Consumes: Tasks 1–9 and the implemented backend sync API.
- Produces: verified persistent cache and recorded physical-device evidence.

- [x] **Step 1: Run formatting, analysis, and the complete Flutter suite**

```bash
cd app
../.tooling/flutter/bin/dart format --output=none --set-exit-if-changed lib test
../.tooling/flutter/bin/flutter analyze
../.tooling/flutter/bin/flutter test
```

Expected: all commands exit `0` with no analyzer issues or test failures.

- [ ] **Step 2: Run persistence and failure checks on a physical phone** (requires a physical device)

Record evidence for cold start, warm Billing entry, 1,000-product refresh responsiveness, app kill during each snapshot application, network loss with cache, wrong/expired auth, background/resume coalescing, and scanner responsiveness while embeddings download.

- [ ] **Step 3: Measure size and latency** (requires a physical device)

Record catalogue/stock/embedding response bytes, SQLite file size, manifest latency, each snapshot duration, Drift transaction duration, and scan/search latency before/after cache. Do not introduce binary vector transport unless measurements justify it.

- [ ] **Step 4: Verify repository boundaries manually** (requires a physical device)

With product-list endpoints deliberately unavailable after initial sync, confirm Billing scan/search still find cached products, Inventory shows a recoverable network failure, and checkout still refuses to complete without the backend.

- [ ] **Step 5: Inspect final diff and mark the plan complete**

Run `git diff --check` and confirm no database files, vectors, model weights, credentials, build artifacts, or unrelated files are staged.

- [x] **Step 6: Commit verification documentation**

```bash
git add docs/sync/verification docs/PROJECT_PROGRESS.md docs/sync/plans/2026-10-17-flutter-device-cache-and-sync-implementation-plan.md
git commit -m "docs(sync): record device cache verification"
```

