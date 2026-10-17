# Device Data Sync Design

**Status:** Proposed — awaiting approval  
**Date:** 2026-10-17  
**Scope:** Online-required MVP; one selected store cached on one device  
**Authority:** This document defines the server-to-device cache contract for billing data and product-image embeddings. Existing domain APIs remain authoritative for device-to-server writes.

## 1. Intent

Billing must feel immediate even when the network takes a moment. The Flutter app should therefore open from a local copy of the selected store's billing data, check whether that copy is stale, and refresh only the datasets that changed.

The first stores are expected to contain no more than roughly 1,000 products. Reliability and understandable failure behaviour matter more than minimizing every downloaded byte. Catalogue and stock synchronization therefore use complete snapshots, not a row-by-row change feed. Image embeddings use a separate snapshot because they are larger, model-dependent, and change for different reasons.

The app remains online-required. Cached data accelerates lookup, scanning, option selection, and future visual recognition; it does not authorize checkout or create an offline write queue.

## 2. Decisions

1. All synchronization reads live under `/api/v1/sync`.
2. `/sync/manifest` cheaply reports the current revision of each dataset.
3. Catalogue, stock, and embeddings have independent revisions and snapshot endpoints.
4. A snapshot contains the complete current dataset for the authenticated store.
5. Flutter applies each snapshot atomically in one Drift transaction.
6. Existing product, inventory, billing, checkout, and payment APIs remain the only write APIs.
7. Existing entity versions continue to provide optimistic concurrency; sync revisions only indicate that a dataset changed.
8. Only the currently selected store is cached. A stored `store_id` is a safety marker, not a multi-store caching system.
9. The backend remains authoritative for stock, permissions, bill versions, and checkout.
10. Current server-generated image embeddings are synchronized now so a later feature can add on-device matching without changing the server data contract.
11. Only Billing's product reads become cache-first in this feature. Inventory and product-management reads remain remote-first until separately migrated.
12. Flutter opens one persistent Drift/SQLite database for the application and provides that single instance through Riverpod. In-memory databases remain test-only.

## 3. Goals

- Open Billing immediately from the last valid local snapshot.
- Resolve known product and selling-option barcodes locally.
- Search products and render selling options without a network round trip.
- Keep cached prices, lifecycle state, and stock reasonably fresh.
- Download embeddings independently from ordinary catalogue data.
- Avoid complete downloads when no relevant dataset changed.
- Preserve the existing ACID, idempotency, permission, and `If-Match` guarantees.
- Make interrupted refreshes harmless: the device keeps either the old complete snapshot or the new complete snapshot.

## 4. Non-goals

- Offline checkout or offline product/inventory mutations.
- A generic bidirectional replication protocol.
- Simultaneously caching several stores.
- Row-level incremental catalogue synchronization.
- Conflict resolution between offline edits.
- On-device DINOv2 inference or local similarity search in this phase.
- Synchronizing complete product images or thumbnails inside the sync payload.
- Replacing the existing `/api/v1/product-matches` backend recognition flow.

## 5. Existing Versioning Versus Sync Revisions

The two concepts solve different problems.

| Mechanism | Scope | Purpose | Example |
|---|---|---|---|
| Entity `version` | One product, option, bill, membership, or payment profile | Reject stale writes and identify the newer representation of that entity | Product `version = 8` |
| Dataset revision | One store dataset | Determine whether a device snapshot must be refreshed | Store catalogue `revision = 42` |

Entity versions cannot serve as a store sync cursor because every row has its own independent sequence. They remain in snapshot payloads so Flutter can issue correct `If-Match` mutations and avoid replacing a newer cached object with an older response.

## 6. System Context

```mermaid
flowchart LR
    UI[Billing UI] --> CACHE[(Drift cache)]
    UI --> WRITE[Existing domain APIs]
    CACHE --> UI

    SYNC[Flutter Sync Coordinator] --> MANIFEST[GET /sync/manifest]
    SYNC --> CATALOG[GET /sync/catalog]
    SYNC --> STOCK[GET /sync/stock]
    SYNC --> EMBED[GET /sync/embeddings]
    CATALOG --> CACHE
    STOCK --> CACHE
    EMBED --> CACHE

    WRITE --> API[FastAPI services]
    MANIFEST --> API
    CATALOG --> API
    STOCK --> API
    EMBED --> API
    API --> PG[(PostgreSQL)]

    WRITE -. successful mutation invalidates relevant local revision .-> SYNC
```

## 7. Dataset Boundaries

### 7.1 Catalogue

Catalogue answers: **what can this store identify and sell, and how?**

It contains:

- Products, including active and inactive products.
- Product entity version and timestamps.
- Product metadata required by Billing and Inventory.
- All active and inactive selling options.
- Selling-option versions.
- Current product-level and fixed-option barcode assignments.
- Primary image ID and image count, but not image bytes.

It does not own stock quantities or embeddings.

### 7.2 Stock

Stock answers: **how much is currently available?**

It contains:

- Product ID.
- Current stock in base units.
- Current product entity version.
- Product `updated_at`.

The product version is required because inventory adjustments and checkout already increment the product version. Applying a stock snapshot must update both cached stock and cached product version.

### 7.3 Embeddings

Embeddings answer: **which server-generated visual vectors are eligible for product matching?**

It contains only embeddings that match the existing backend matcher rules:

- The product belongs to the authenticated store.
- The product is active.
- The product has no active product or pack barcode assignment.
- The image has an embedding.
- The embedding was produced by the advertised model.

Each item maps an image to a product. Multiple image vectors may belong to one product. The future on-device matcher will use the best image score per product, matching current backend behaviour.

### 7.4 Data intentionally outside snapshots

| Data | Reason |
|---|---|
| Draft and historical bills | Existing bill APIs and local bill tables already own their lifecycle; drafts are mutable transactional state, not catalogue reference data. |
| Customers and credit history | Existing customer/bill read APIs own them; they are not required for scan-to-cart. A later customer snapshot can be added without changing this design. |
| Store payment profile | Small, versioned, and required only during UPI checkout/setup; retain its existing API and cache. |
| Roles and permissions | Bootstrap/session remains the authority and must be refreshed on permission denial. |
| Full images and thumbnails | Existing image endpoints and normal HTTP/image caching remain responsible. |
| Inventory ledger | Audit/history data is not required for scan-to-cart and can be paged from its existing endpoint. |

## 8. Backend Data Model

### 8.1 New `store_sync_states` table

One row exists per store.

| Column | Type | Rules |
|---|---|---|
| `store_id` | UUID | Primary key; FK to `stores.id` with cascade delete |
| `catalog_revision` | BIGINT | Not null; starts at `1`; strictly increases |
| `stock_revision` | BIGINT | Not null; starts at `1`; strictly increases |
| `embedding_revision` | BIGINT | Not null; starts at `1`; strictly increases |
| `updated_at` | timestamptz | Not null; server generated |

Revisions are opaque counters. Clients may compare them for equality but must not derive business meaning from their numeric difference.

### 8.2 Existing embedding storage remains unchanged

`product_images.embedding` remains the canonical vector storage:

| Existing column | Meaning |
|---|---|
| `product_images.id` | Stable image identifier |
| `product_images.product_id` | Product represented by the image |
| `product_images.embedding` | Little-endian Float32 vector bytes |
| `product_images.embedding_model` | Model that produced the vector |

The initial contract advertises:

- Model ID: `dinov2-small-onnx-v1`
- Dimension: `384`
- Encoding: `float32_le_base64`
- Decoded bytes per vector: `1,536`
- Similarity: dot product of L2-normalized vectors, equivalent to cosine similarity

### 8.3 Relationship diagram

```mermaid
erDiagram
    STORES ||--|| STORE_SYNC_STATES : tracks
    STORES ||--o{ PRODUCTS : owns
    PRODUCTS ||--o{ SELLING_OPTIONS : offers
    PRODUCTS ||--o{ PRODUCT_IMAGES : photographed_by
    PRODUCTS ||--o{ STORE_BARCODE_ASSIGNMENTS : identified_by
    SELLING_OPTIONS o|--o{ STORE_BARCODE_ASSIGNMENTS : optionally_identified_by

    STORE_SYNC_STATES {
        uuid store_id PK_FK
        bigint catalog_revision
        bigint stock_revision
        bigint embedding_revision
        timestamptz updated_at
    }

    PRODUCTS {
        uuid id PK
        uuid store_id FK
        int version
        boolean is_active
        int stock_base_quantity
        timestamptz updated_at
    }

    SELLING_OPTIONS {
        uuid id PK
        uuid product_id FK
        int version
        boolean is_active
    }

    PRODUCT_IMAGES {
        uuid id PK
        uuid product_id FK
        bytes embedding
        string embedding_model
    }

    STORE_BARCODE_ASSIGNMENTS {
        uuid id PK
        uuid product_id FK
        uuid selling_option_id FK
        string code
        boolean is_active
    }
```

## 9. Revision Mutation Rules

Revision increments must occur in the same PostgreSQL transaction as the change they describe. A transaction that changes many rows increments each affected dataset once.

The backend must provide one transaction-aware `mark_sync_changed(session, store_id, dataset)` mechanism. It records affected `(store_id, dataset)` pairs in the SQLAlchemy session and flushes one atomic `revision = revision + 1` update for each distinct pair before the owning transaction commits. Domain services must not increment revision columns directly. This prevents checkout or nested services from incrementing the same dataset several times in one transaction while remaining safe under concurrent transactions.

| Mutation | Catalogue | Stock | Embeddings |
|---|:---:|:---:|:---:|
| Create product | Increment | Increment | No, unless an eligible embedding is successfully written |
| Edit name/category/cost/price/base unit/threshold | Increment | Only if stock changes | No |
| Activate/deactivate product | Increment | No | Increment because eligibility changes |
| Permanently delete eligible product | Increment | Increment | Increment |
| Add/edit/activate/deactivate selling option | Increment | No | Increment only if barcode eligibility changes |
| Assign/change/clear product barcode | Increment | No | Increment because recognition eligibility changes |
| Assign/change/clear pack barcode | Increment | No | Increment because current matching excludes products with any active barcode |
| Stock receipt/correction | No | Increment | No |
| Checkout affecting one or many products | No | Increment once | No |
| Upload first or additional product image | Increment for image metadata | No | Increment only after embedding write succeeds |
| Reorder images | Increment for primary-image metadata | No | No |
| Delete image | Increment | No | Increment if the deleted image had an eligible embedding |
| Successful embedding generation/re-generation | No | No | Increment in the embedding write transaction |
| Embedding generation failure | No | No | No |
| Change active embedding model | No | No | Increment and advertise the new model ID |

When clearing a barcode, two embedding revisions may legitimately occur: one when the product becomes eligible but has no vector yet, and another when the background embedding job commits the new vectors. A device syncing between those commits temporarily receives no candidates and converges on its next check.

## 10. API Contract

All endpoints:

- Require Firebase authentication.
- Resolve the store through the existing tenant/store context.
- Require at least the read permission currently used for billing/catalogue access.
- Never accept a caller-provided store ID as authority.
- Return only the authenticated store's data.

### 10.1 `GET /api/v1/sync/manifest`

Response:

```json
{
  "store_id": "e40e5a49-ec45-4ba4-aa4c-98c59af7801a",
  "catalog_revision": 42,
  "stock_revision": 193,
  "embedding_revision": 7,
  "embedding_model": {
    "id": "dinov2-small-onnx-v1",
    "dimension": 384,
    "encoding": "float32_le_base64"
  },
  "generated_at": "2026-10-17T10:30:00Z"
}
```

The manifest is never cached as proof that data is fresh beyond the current request. Flutter stores the individual revisions only after successfully committing their corresponding snapshots.

### 10.2 `GET /api/v1/sync/catalog`

The endpoint is requested only after the manifest reports a different local revision. It returns:

```json
{
  "store_id": "e40e5a49-ec45-4ba4-aa4c-98c59af7801a",
  "revision": 43,
  "products": [
    {
      "id": "...",
      "name": "Rice",
      "barcode": "890...",
      "category": "Staples",
      "cost_price_paise": 120000,
      "cost_basis_base_quantity": 25000,
      "default_selling_price_paise": 140000,
      "base_unit": "gram",
      "low_stock_threshold": 5000,
      "version": 8,
      "is_active": true,
      "deactivated_at": null,
      "primary_image_id": "...",
      "image_count": 2,
      "created_at": "...",
      "updated_at": "...",
      "selling_options": [
        {
          "id": "...",
          "label": "Loose per kg",
          "kind": "measured",
          "base_units_per_input_unit": 1000,
          "price_paise": 6000,
          "priced_base_quantity": 1000,
          "sort_order": 0,
          "version": 3,
          "is_active": true,
          "barcode": null
        }
      ]
    }
  ]
}
```

Product-level barcode and option-level barcode values are derived from the active store barcode assignments, matching the existing product API contract.

### 10.3 `GET /api/v1/sync/stock`

The endpoint is requested only after the manifest reports a different local revision.

```json
{
  "store_id": "...",
  "revision": 194,
  "items": [
    {
      "product_id": "...",
      "stock_base_quantity": 17500,
      "product_version": 9,
      "updated_at": "..."
    }
  ]
}
```

The response includes every current product, including inactive products, so the snapshot is authoritative and does not require tombstones.

### 10.4 `GET /api/v1/sync/embeddings`

The endpoint is requested when either the manifest revision or model ID differs from local metadata.

```json
{
  "store_id": "...",
  "revision": 8,
  "model_id": "dinov2-small-onnx-v1",
  "dimension": 384,
  "encoding": "float32_le_base64",
  "items": [
    {
      "image_id": "...",
      "product_id": "...",
      "vector": "AAECAwQ..."
    }
  ]
}
```

Requirements:

- `vector`, once Base64-decoded, must be exactly `dimension × 4` bytes.
- HTTP compression should be enabled.
- Flutter rejects the entire snapshot if any vector has the wrong length, encoding, or model metadata.
- A model-ID change causes complete replacement, never merging vectors from different models.

JSON/Base64 is accepted for the first implementation. A later binary transport may optimize transfer without changing dataset semantics.

The MVP deliberately does not use conditional GET/ETag handling. `/sync/manifest` already prevents unnecessary snapshot requests, while the current Flutter `ApiClient` neither exposes response headers nor treats `304` as success. Conditional HTTP support may be added later without changing snapshot contents.

## 11. Flutter Data Model

### 11.0 Production database foundation

The repository already contains a Drift schema and local repository implementations, but the production provider graph currently selects remote repositories directly and does not open a persistent `AppDatabase`. The sync feature must first make the local database a real application service.

The production arrangement is:

```text
Private application storage
        |
        v
retail_cache.sqlite
        |
        v
One AppDatabase instance
        |
        v
Riverpod appDatabaseProvider
        +-----------------------+
        |                       |
        v                       v
Sync coordinator       Billing catalogue reader
```

Requirements:

1. Create one SQLite file in platform-private application storage using the supported Drift Flutter database opener.
2. Open database work away from the UI isolate where supported by the selected Drift executor.
3. Construct exactly one production `AppDatabase` instance for the provider container. Repositories must not open independent database files or connections.
4. Expose it through a Riverpod provider whose disposal closes the database connection.
5. Keep `NativeDatabase.memory()` and other in-memory executors limited to tests.
6. Run Drift schema migrations before any sync coordinator or local Billing reader is allowed to query the database.
7. Treat migration failure as a visible initialization failure; do not silently delete the user's database as automatic recovery.
8. Use a stable database filename. A deployment must not accidentally create a new empty cache merely because code was reorganized.
9. Add indexes for the local hot paths:
   - normalized product barcode;
   - selling-option barcode;
   - active product name/search fields;
   - selling options by `product_id`, active state, and sort order;
   - embeddings by `product_id` and model ID.
10. The database file stores structured cache records and vector BLOBs. Full product images remain in the filesystem or normal image cache, and authentication tokens remain owned by Firebase/platform-secure storage.

The application may render the authenticated shell while the database opens, but Billing cannot claim cached readiness until the database migration and initial local query have completed.

### 11.1 Changes to existing Drift tables

`Products` gains:

| Column | Type | Purpose |
|---|---|---|
| `version` | integer, not null | Preserve backend product version for `If-Match` and response ordering |

`SellingOptions` gains:

| Column | Type | Purpose |
|---|---|---|
| `version` | integer, not null | Preserve backend option version |
| `createdAt` | datetime, nullable during migration only | Preserve server metadata if exposed consistently |
| `updatedAt` | datetime, nullable during migration only | Diagnose/cache newer representations |

The sync implementation must not silently default downloaded versions to `1` after persistence.

### 11.2 New `SyncMetadata` table

Only one selected store is retained.

| Column | Type | Meaning |
|---|---|---|
| `id` | integer PK | Constant singleton value `1` |
| `storeId` | text | Safety marker for the currently cached store |
| `catalogRevision` | integer nullable | Last atomically committed catalogue revision |
| `stockRevision` | integer nullable | Last atomically committed stock revision |
| `embeddingRevision` | integer nullable | Last atomically committed embedding revision |
| `embeddingModelId` | text nullable | Model of the committed vector set |
| `embeddingDimension` | integer nullable | Expected vector dimension |
| `catalogSyncedAt` | datetime nullable | Diagnostic/UI timestamp |
| `stockSyncedAt` | datetime nullable | Diagnostic/UI timestamp |
| `embeddingsSyncedAt` | datetime nullable | Diagnostic/UI timestamp |

If bootstrap ever selects a different `storeId`, Flutter clears all store-owned cached tables and resets the singleton before downloading the new store. No multi-store cache is required.

The safety reset is one Drift transaction and clears `Products`, `SellingOptions`, `StockTransactions`, `Bills`, `BillLines`, `Customers`, `BillSettlements`, `StorePaymentProfiles`, `ProductEmbeddings`, and `SyncMetadata`. This is defensive behaviour, not a commitment to multi-store caching.

### 11.3 New `ProductEmbeddings` table

| Column | Type | Rules |
|---|---|---|
| `imageId` | text | Primary key |
| `productId` | text | Indexed; references cached product logically |
| `modelId` | text | Not null |
| `dimension` | integer | Must equal decoded byte length divided by four |
| `vector` | blob | Little-endian Float32 bytes |

The table stores vectors only. It does not duplicate image bytes or thumbnails.

### 11.4 Local relationship diagram

```mermaid
erDiagram
    SYNC_METADATA {
        int id PK
        text store_id
        int catalog_revision
        int stock_revision
        int embedding_revision
        text embedding_model_id
        int embedding_dimension
    }

    PRODUCTS ||--o{ SELLING_OPTIONS : caches
    PRODUCTS ||--o{ PRODUCT_EMBEDDINGS : represented_by

    PRODUCTS {
        text id PK
        int version
        int stock_base_quantity
        boolean is_active
        datetime updated_at
    }

    SELLING_OPTIONS {
        text id PK
        text product_id FK
        int version
        boolean is_active
        text barcode
    }

    PRODUCT_EMBEDDINGS {
        text image_id PK
        text product_id
        text model_id
        int dimension
        blob vector
    }
```

## 12. Sync Coordinator Behaviour

### 12.1 Startup and Billing entry

```mermaid
sequenceDiagram
    participant UI as Billing UI
    participant DB as Drift
    participant Sync as Sync Coordinator
    participant API as Backend

    UI->>DB: Read cached catalogue immediately
    DB-->>UI: Render available products
    UI->>Sync: Request freshness check
    Sync->>API: GET /sync/manifest
    API-->>Sync: Current revisions/model

    alt Catalogue revision differs or missing
        Sync->>API: GET /sync/catalog
        API-->>Sync: Complete catalogue snapshot
        Sync->>DB: Atomic catalogue apply
    end

    alt Stock revision differs or missing
        Sync->>API: GET /sync/stock
        API-->>Sync: Complete stock snapshot
        Sync->>DB: Atomic stock apply
    end

    alt Embedding revision/model differs or missing
        Sync->>API: GET /sync/embeddings
        API-->>Sync: Complete embedding snapshot
        Sync->>DB: Atomic embedding apply
    end

    DB-->>UI: Reactive queries render refreshed state
```

Catalogue is applied before stock. This ensures newly created products exist before their stock rows are updated. Embeddings are independent and may finish later without blocking Billing.

### 12.2 Repository integration boundary

The current application provides `RemoteProductRepository` to Billing. Merely adding Drift tables and a coordinator would therefore leave scan and search on the network path. This feature introduces a billing-specific local read boundary:

```text
Billing scan/search/option lookup -> Drift billing catalogue reader
Inventory and product management  -> existing RemoteProductRepository
Product/inventory mutations        -> existing remote domain APIs
Bill mutations and checkout        -> existing remote billing APIs
```

The local reader implements only the queries Billing needs. It must not become a second write authority and must not silently replace the remote repository application-wide.

### 12.3 Snapshot application

For each dataset Flutter must:

1. Download and fully validate the response outside the Drift transaction.
2. Confirm `store_id` matches the selected store.
3. Begin one Drift transaction.
4. Upsert every received row.
5. Remove local rows absent from the complete authoritative snapshot, subject to local historical-bill integrity described below.
6. Update the dataset revision and sync timestamp last.
7. Commit.

If parsing, validation, persistence, or commit fails, the previous revision and previous snapshot remain active.

Historical bill lines already contain product and option snapshots. Sync must not rewrite those snapshots. If local foreign-key structure prevents removal of an absent catalogue product referenced by historical data, retain a non-sellable shell or adjust that local relationship during implementation; never delete historical bill information.

### 12.4 After device-to-server mutations

Writes continue through existing APIs.

| Successful action | Immediate local action | Dataset marked stale |
|---|---|---|
| Create/edit/activate/deactivate product | Upsert returned product when available | Catalogue; stock if created |
| Change selling options or barcode | Upsert returned product | Catalogue; embeddings when eligibility may change |
| Stock receipt/correction | Apply returned stock/version when available | Stock |
| Add/edit bill line | Update local bill | None; catalogue remains reference data |
| Complete checkout | Update completed bill | Stock |
| Upload/delete/reorder image | Update image metadata when available | Catalogue; embeddings when relevant |

“Marked stale” means the local revision is invalidated or a manifest check is scheduled. It does not mean the valid cached rows are immediately erased.

No mutation is considered successful merely because it was written locally.

## 13. Refresh Policy

For the MVP:

- Render cached data immediately on Billing entry.
- Check the manifest in the background on app startup and Billing entry.
- Coalesce concurrent refresh requests so only one refresh per dataset runs.
- After a successful billing mutation, refresh the affected dataset promptly.
- When the app returns from background after a reasonable stale interval, check the manifest again.
- Do not poll continuously while Billing is active.
- Do not block barcode scanning while embeddings refresh.
- A missing first catalogue blocks local billing lookup and shows an explicit loading/retry state.

The precise stale interval is an implementation tuning value, not part of the server contract.

## 14. Consistency and Race Handling

1. Each snapshot endpoint uses one short, read-only PostgreSQL `REPEATABLE READ` transaction and reads both its revision and rows inside that transaction.
2. The response's revision—not the earlier manifest revision—is what Flutter commits.
3. If the server changes after a snapshot is produced, the next manifest check detects it.
4. Flutter never combines embedding models.
5. Catalogue then stock ordering prevents stock rows for unknown products.
6. Backend checkout re-locks products and validates stock, bill version, selling options, and permissions. Cached success indications never bypass checkout validation.
7. The manifest is an optimization hint; the revision returned with the successfully committed snapshot becomes local authority.
8. A model-ID mismatch forces complete embedding replacement regardless of whether the numeric embedding revisions happen to match. Deploying a different model does not require incrementing every store row merely to signal incompatibility.

## 15. Error and User Experience Rules

| Situation | Behaviour |
|---|---|
| Manifest request fails but cache exists | Continue with cached lookup; retain a quiet stale indicator; writes still use backend |
| Manifest request fails and no catalogue exists | Show retry state; do not imply the store is empty |
| Catalogue refresh fails | Keep the previous complete catalogue |
| Stock refresh fails | Keep cached stock but do not present it as freshly verified |
| Embedding refresh fails | Barcode/search billing continues; backend visual matching remains available |
| Malformed snapshot | Reject the whole dataset; log safely; retain old revision/data |
| Store ID mismatch | Reject response and re-bootstrap session; never write it locally |
| Permission denied | Trigger existing session re-bootstrap and stop the refresh |
| Model changes | Replace the complete local embedding table after successful validation |

## 16. Security and Privacy

- Every snapshot is store-scoped by authenticated backend context.
- Embeddings are derived product-image data and must receive the same tenant isolation as the source images.
- Logs must not print vectors, image bytes, auth tokens, or entire snapshot bodies.
- Sync endpoints are read-only and do not weaken existing write permissions.
- Local data uses the application's existing platform storage protections. Encryption-at-rest changes are outside this phase.
- Clearing authentication clears the selected store's cache and sync metadata.

## 17. Performance Expectations

- A 1,000-product catalogue is intentionally treated as small enough for a complete compressed JSON snapshot.
- Each 384-dimensional embedding is 1,536 decoded bytes.
- At five embedded images for every one of 1,000 products, raw vectors are approximately 7.7 MB; the current barcode-less-only rule should make the actual index smaller.
- Embedding synchronization must not delay initial Billing interaction.
- Database replacement uses batched statements inside one transaction.
- Response compression is required for catalogue and Base64 embedding JSON.
- Measurements on the physical target phone decide whether a later binary vector transport is warranted.

## 18. Observability

Record structured, non-sensitive events for:

- Manifest duration and result.
- Snapshot dataset, revision, item count, byte count, and duration.
- Manifest checks that avoided each snapshot download.
- Parse/validation/application failure category.
- Time between download completion and Drift commit.
- Embedding model mismatch and complete replacement.

The Flutter debug screen or logs should expose current local revisions and last successful sync timestamps to make device testing diagnosable.

## 19. Acceptance Criteria

### Backend

- Revisions increment exactly once per affected dataset per committed transaction.
- Rolled-back mutations do not increment revisions.
- Snapshot and revision are mutually consistent.
- Tenant isolation tests prove one store cannot read another store's data or embeddings.
- Checkout affecting several products increments stock revision once.
- Successful embedding writes increment embedding revision; failures do not.
- Barcode/lifecycle changes update embedding eligibility and revision correctly.

### Flutter

- Production startup opens one persistent SQLite file and reuses one `AppDatabase` instance across the provider graph.
- Restarting the application preserves the committed catalogue, stock, embeddings, and sync metadata.
- Database initialization and migrations do not run on an ephemeral in-memory executor outside tests.
- Provider disposal closes the database cleanly.
- Migration failure is reported without silently deleting or recreating the cache.
- Local barcode, product-search, option, and embedding lookup indexes are present and exercised by tests.
- Existing cache renders before a delayed manifest request completes.
- A matching manifest performs no snapshot downloads.
- A changed catalogue replaces products/options/barcodes atomically.
- A changed stock snapshot updates quantities and product versions atomically.
- A changed embedding snapshot replaces vectors atomically.
- Interrupted or malformed downloads preserve the previous complete dataset and revision.
- Model mismatch never merges incompatible vectors.
- Store mismatch never enters Drift.
- Concurrent refresh triggers coalesce.
- Billing and barcode search remain usable while embeddings synchronize.
- Checkout still uses the backend and handles stock/version conflicts.

### Physical device

- Warm Billing entry displays cached products immediately.
- Refreshing approximately 1,000 products does not freeze scanner preview or drawer interaction.
- Backgrounding during download and returning does not leave a partial cache.
- Killing the app during snapshot application leaves the previous or new complete snapshot, never a partially applied one.
- Network loss with an existing cache leaves search/scanning responsive but does not pretend checkout can complete offline.

## 20. Future-Compatible Extensions

The following can be added later without replacing this design:

- A customer/credit snapshot with its own revision.
- Row-level delta endpoints if full snapshots become measurably expensive.
- A multi-store cache keyed by store ID.
- Binary embedding transport.
- On-device DINOv2 inference and cosine ranking over `ProductEmbeddings`.
- An offline mutation outbox with domain-specific conflict handling.

None should be implemented before measurements or product requirements justify it.

## 21. Implementation Boundary

This specification authorizes no code by itself. After approval, implementation should be split into small independently verifiable plans:

1. Flutter persistent Drift foundation, schema migration, indexes, and provider ownership.
2. Backend sync state, revision rules, manifest, and tests.
3. Backend catalogue and stock snapshots with tests.
4. Flutter catalogue/stock schema and atomic sync coordinator.
5. Backend embedding snapshot and revision hooks.
6. Flutter embedding storage and synchronization.
7. Billing local-read integration plus lifecycle, failure, performance, and physical-device verification.

