# Backend Consolidated Architecture

**Status:** Implemented-system map  
**Verified:** 2026-10-19

This diagram shows the backend as one system: how a request enters FastAPI,
how identity and store authorization are established, which domain service owns
each operation, and where transactional data is stored.

## Complete backend map

```mermaid
flowchart TB
    subgraph Clients[Clients and external identity]
        Flutter[Flutter mobile app]
        Firebase[Firebase Auth]
    end

    subgraph Entry[FastAPI entry and cross-cutting request pipeline]
        App[main.py / FastAPI application]
        Context[RequestContextMiddleware]
        Compression[GZip and CORS]
        ErrorMap[Typed exception handlers]
        Tracing[Structured logs and tracing]
        Live[health/live]
        Ready[health/ready]
    end

    subgraph Security[Identity, tenancy and authorization]
        Token[get_current_user]
        Verifier[Firebase token verifier]
        UserLookup[Backend user lookup]
        Tenant[TenantContext]
        Permission[require_permission]
        IdempotencyKey[require_idempotency_key]
        IfMatch[require_if_match]
    end

    subgraph API[Versioned API routers]
        IdentityR[Identity and bootstrap]
        StoresR[Stores, join requests and staff]
        CatalogR[Products and selling options]
        ImagesR[Product images]
        BarcodeR[Store and shared barcode resolution]
        InventoryR[Stock receipts, corrections and ledger]
        BillingR[Bills, draft sync and checkout]
        CustomersR[Customers and credit summaries]
        PaymentsR[Store UPI profile]
        SyncR[Manifest and device snapshots]
        VisualR[Image matching and embeddings]
        ImportsR[Legacy mobile import]
    end

    subgraph Domain[Domain service layer]
        IdentityS[IdentityService]
        StoreS[StoreService]
        CatalogS[CatalogService]
        ImageS[ProductImageService]
        BarcodeAssign[BarcodeAssignmentService]
        BarcodeResolve[BarcodeResolutionService]
        InventoryS[InventoryService]
        BillingS[BillingService]
        DraftCommands[DraftCommandService]
        DraftSync[DraftSyncService]
        CheckoutS[CheckoutService]
        CustomerS[CustomerService]
        PaymentS[Payment profile service]
        DeviceSync[SyncService]
        VisualS[Visual matcher]
        ImportS[ImportService]
    end

    subgraph Safety[Shared transaction and consistency infrastructure]
        Session[Async SQLAlchemy session]
        Idempotency[ScopedIdempotency]
        Hash[Canonical request hash]
        Locks[PostgreSQL advisory locks]
        Revisions[Dataset revision invalidation]
        Errors[Domain error taxonomy]
    end

    subgraph Persistence[PostgreSQL authoritative model]
        IdentityDB[(Users)]
        AccessDB[(Stores, memberships, roles and access audit)]
        CatalogDB[(Products, options, images and barcodes)]
        InventoryDB[(Inventory ledger and stock balances)]
        BillingDB[(Bills, lines, settlements and draft operations)]
        CustomerDB[(Customers and payment profiles)]
        SyncDB[(Store sync revisions)]
        RetryDB[(Idempotency records)]
    end

    subgraph Compute[Binary and machine-learning data]
        ImageBytes[Image and thumbnail bytes]
        Embeddings[Stored image embeddings]
        Embedder[ImageEmbedder]
    end

    Flutter -->|Bearer Firebase ID token| App
    Firebase --> Verifier
    App --> Context --> Compression
    Context --> Tracing
    App --> ErrorMap
    App --> Live
    Ready --> Session

    Compression --> Token
    Token --> Verifier --> UserLookup --> Tenant --> Permission
    Permission --> API
    API --> IdempotencyKey
    API --> IfMatch

    IdentityR --> IdentityS
    StoresR --> StoreS
    CatalogR --> CatalogS
    ImagesR --> ImageS
    BarcodeR --> BarcodeAssign
    BarcodeR --> BarcodeResolve
    InventoryR --> InventoryS
    BillingR --> BillingS
    BillingR --> DraftSync
    BillingR --> CheckoutS
    DraftSync --> DraftCommands
    CustomersR --> CustomerS
    PaymentsR --> PaymentS
    SyncR --> DeviceSync
    VisualR --> VisualS
    ImportsR --> ImportS

    Domain --> Session
    Domain --> Errors
    DraftSync --> Idempotency
    CheckoutS --> Idempotency
    BillingS --> Idempotency
    Idempotency --> Hash
    IdentityS --> Locks
    CustomerS --> Locks
    CatalogS --> Revisions
    InventoryS --> Revisions
    CheckoutS --> Revisions
    ImageS --> Revisions

    IdentityS --> IdentityDB
    StoreS --> AccessDB
    CatalogS --> CatalogDB
    ImageS --> CatalogDB
    BarcodeAssign --> CatalogDB
    BarcodeResolve --> CatalogDB
    InventoryS --> InventoryDB
    BillingS --> BillingDB
    DraftCommands --> BillingDB
    DraftSync --> BillingDB
    CheckoutS --> BillingDB
    CheckoutS --> InventoryDB
    CheckoutS --> CustomerDB
    CustomerS --> CustomerDB
    PaymentS --> CustomerDB
    DeviceSync --> SyncDB
    DeviceSync --> CatalogDB
    DeviceSync --> InventoryDB
    DeviceSync --> Embeddings
    Idempotency --> RetryDB

    ImageS --> ImageBytes
    ImageS --> Embedder --> Embeddings
    VisualS --> Embedder
    VisualS --> Embeddings
```

## How to read it

The backend has five consecutive boundaries:

1. **HTTP boundary** — FastAPI, request context, compression, logs, tracing, and
   sanitized errors.
2. **Security boundary** — Firebase identity becomes an internal user, then a
   store tenant and permission set.
3. **Router boundary** — validates transport schemas and HTTP preconditions.
4. **Domain boundary** — services execute business rules and transactions.
5. **Persistence boundary** — PostgreSQL enforces authoritative constraints.

Routers should not contain business decisions. Database models should not be
sent directly to clients. Services are the shared rule boundary used by both
ordinary online bill endpoints and offline draft synchronization.

## Main domain ownership

| Domain | Owns | Does not own |
|---|---|---|
| Identity | Firebase UID mapping, user profile, activation | Store permissions |
| Stores | Store creation, join codes, memberships, roles, approvals | Product data |
| Catalogue | Product lifecycle, base units, selling-option lifecycle | Stock movements |
| Barcodes | Per-store assignments and approved shared-catalogue suggestions | Product pricing |
| Inventory | Stock receipts, corrections, current balance, immutable ledger | Checkout payment |
| Billing drafts | Drafts, lines, owner device, revisions and operation replay | Completed-sale stock mutation |
| Checkout | Settlement, customer link, stock deduction, ledger and completion | Offline queuing |
| Device sync | Dataset revision manifest and read snapshots | Draft operation replay |
| Visual matching | Image processing, embeddings and similarity results | Product identity authority |

## Critical transactional paths

### Online checkout

```mermaid
flowchart LR
    Request[Checkout request] --> Claim[Claim idempotency]
    Claim --> LockBill[Lock draft bill]
    LockBill --> Validate[Validate owner, revision and payment]
    Validate --> Customer[Resolve customer if needed]
    Customer --> LockProducts[Lock products in stable order]
    LockProducts --> Stock[Validate and decrement stock]
    Stock --> Ledger[Append sale ledger]
    Ledger --> Settlement[Insert settlement]
    Settlement --> Complete[Complete bill and snapshot cost]
    Complete --> Revision[Invalidate stock revision]
    Revision --> Commit[Commit once]
```

### Offline draft batch

```mermaid
flowchart LR
    Batch[Ordered operation batch] --> Authenticate[Revalidate user and permission]
    Authenticate --> Sequence[Validate device sequence]
    Sequence --> Idempotent{Operation already processed?}
    Idempotent -->|yes| Stored[Return stored result]
    Idempotent -->|no| Revision{Base revision valid?}
    Revision -->|no| Conflict[Persist conflict result]
    Revision -->|yes| Command[Execute shared draft command]
    Command --> Result[Persist applied or rejected result]
    Result --> Response[Return per-operation acknowledgement]
```

Draft synchronization never calls checkout. That separation prevents an
offline replay from creating a payment or reducing stock.

## Authoritative storage map

```mermaid
flowchart TB
    Store[Store]
    Store --> Membership[Membership and roles]
    Store --> Product[Product]
    Product --> Option[Selling option]
    Product --> Barcode[Barcode assignment]
    Option --> Barcode
    Product --> Image[Product image and embedding]
    Product --> Ledger[Inventory ledger]
    Store --> Bill[Bill draft or completed bill]
    Bill --> Line[Bill line snapshots]
    Bill --> Settlement[Settlement]
    Bill --> DraftOp[Draft operation result]
    Settlement --> Customer[Customer when credit]
    Store --> SyncState[Dataset revisions]
```

## Source entry points

| Concern | Source |
|---|---|
| Application assembly | `store/backend/src/main.py` |
| Authentication | `store/backend/src/identity/` |
| Tenant and permission guards | `store/backend/src/stores/dependencies.py` |
| Catalogue and barcodes | `store/backend/src/catalog/`, `store/backend/src/barcodes/` |
| Inventory | `store/backend/src/inventory/` |
| Billing and checkout | `store/backend/src/billing/` |
| Dataset synchronization | `store/backend/src/sync/` |
| Database session | `store/backend/src/shared/database.py` |
| Idempotency and locks | `store/backend/src/shared/idempotency.py`, `transaction_locks.py` |
| Observability | `store/backend/src/shared/observability/` |

