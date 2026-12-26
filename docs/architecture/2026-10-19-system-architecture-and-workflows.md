# System Architecture and Workflows

**Status:** Map of the implemented system  
**Verified:** 2026-10-19

This is the reader's map for the Flutter app, FastAPI backend, PostgreSQL,
Firebase phone authentication, device cache, offline billing drafts, inventory,
checkout, customers, and store access. PostgreSQL remains the business
authority. Drift is a device read model and offline draft workspace, not an
independent financial authority.

## 1. Whole system

```mermaid
flowchart LR
    User[Shopkeeper or worker]
    subgraph Phone[Flutter app]
        UI[Pages and sheets]
        Controllers[Riverpod controllers]
        Repositories[Repository boundary]
        Scanner[Camera and ML Kit]
        Drift[(Drift SQLite)]
        DatasetSync[Dataset sync]
        DraftSync[Draft sync]
        FirebaseSDK[Firebase SDK]
    end
    subgraph Services[Online services]
        Firebase[Firebase phone identity]
        API[FastAPI]
        PostgreSQL[(PostgreSQL)]
        ImageStore[Product images]
        Embedder[Embedding service]
    end

    User --> UI --> Controllers --> Repositories
    Scanner --> Controllers
    Repositories <--> Drift
    DatasetSync <--> Repositories
    DraftSync <--> Repositories
    FirebaseSDK <--> Firebase
    FirebaseSDK -->|ID token| API
    Repositories -->|authenticated API| API
    API <--> PostgreSQL
    API <--> ImageStore
    API <--> Embedder
```

| Concern | Authority | Device role |
|---|---|---|
| Identity | Firebase token plus backend user | Obtain and refresh the token |
| Membership and permissions | PostgreSQL | Cache last validation for at most 24 hours |
| Products, options, barcodes | PostgreSQL | Cache the selected store snapshot |
| Stock | PostgreSQL ledger and balance | Cache current balances for billing |
| Draft editing | Drift first, reconciled to PostgreSQL | Materialize drafts and append operations |
| Completed sale and payment | PostgreSQL checkout transaction | Checkout only when online and synchronized |
| Human bill number | PostgreSQL | Use a local ordinal until server acknowledgement |
| Image embeddings | Backend dataset | Cache vectors for later on-device matching |

## 2. Flutter layers

```mermaid
flowchart TB
    subgraph Presentation
        AuthUI[Authentication and setup]
        HomeUI[Home]
        InventoryUI[Inventory and product setup]
        BillingUI[Camera-first billing]
        HistoryUI[Bills and customers]
        UsersUI[Store users]
    end
    subgraph Application
        Session[SessionController]
        Inventory[InventoryController]
        Workspace[BillingWorkspaceController]
        Checkout[CheckoutController]
        Sync[SyncController]
        OfflineSync[DraftSyncController]
    end
    subgraph Domain
        Product[Product and SellingOption]
        Bill[Bill, BillLine and CheckoutRequest]
        Access[User, Membership and Permission]
        SyncState[Sync and offline state]
    end
    subgraph Data
        Remote[Remote repositories and ApiClient]
        LocalFirst[LocalFirstBillingRepository]
        Outbox[DraftOutboxStore]
        Cache[SyncCache and catalogue reader]
        DB[(AppDatabase)]
    end

    Presentation --> Application --> Domain
    Application --> Remote
    Workspace --> LocalFirst
    Checkout --> LocalFirst
    OfflineSync --> LocalFirst
    LocalFirst --> Outbox --> DB
    LocalFirst --> Remote
    Sync --> Cache --> DB
    Sync --> Remote
```

The UI does not own financial state. Controllers coordinate state and routes;
repositories choose local or remote persistence; domain models carry business
values.

## 3. Backend layers

```mermaid
flowchart TB
    Request[HTTP request]
    Middleware[Request ID, logs, tracing, CORS and gzip]
    Auth[Firebase verification]
    Tenant[Store tenant and permission guard]
    Routers[Identity, stores, catalogue, barcode, inventory, billing, customers and sync routers]
    Services[Domain services]
    Safety[Idempotency, If-Match, advisory locks and typed errors]
    DB[(PostgreSQL)]

    Request --> Middleware --> Auth --> Tenant --> Routers --> Services
    Services --> Safety
    Services --> DB
```

Key invariants:

- Store operations are tenant-scoped and permission-checked.
- Retriable mutations use stable idempotency keys.
- Versioned edits use `If-Match` or an explicit base revision.
- Bill lines snapshot product, option, price, quantity basis, and cost basis.
- Checkout, settlement, stock deduction, and ledger creation share one database transaction.
- Draft sync may edit drafts but cannot settle a sale or deduct stock.

## 4. Authentication and onboarding

```mermaid
stateDiagram-v2
    [*] --> SignedOut
    SignedOut --> OTPRequested: enter phone number
    OTPRequested --> Bootstrapping: Firebase verifies OTP
    OTPRequested --> SignedOut: verification fails
    Bootstrapping --> NeedsProfile: display name missing
    Bootstrapping --> NeedsStoreAction: no store membership
    Bootstrapping --> PendingApproval: join request pending
    Bootstrapping --> NeedsStoreSelection: several active memberships
    Bootstrapping --> Ready: one active membership
    NeedsProfile --> NeedsStoreAction: save display name
    NeedsStoreAction --> Ready: create store as owner
    NeedsStoreAction --> PendingApproval: submit join code
    PendingApproval --> Ready: owner approves
    PendingApproval --> NeedsStoreAction: request rejected
    NeedsStoreSelection --> Ready: select store
    Ready --> SignedOut: sign out
```

```mermaid
sequenceDiagram
    actor User
    participant App as Flutter
    participant FB as Firebase
    participant API as FastAPI
    participant DB as PostgreSQL
    User->>App: Enter phone and OTP
    App->>FB: Verify phone
    FB-->>App: ID token
    App->>API: POST auth/bootstrap
    API->>FB: Verify token
    API->>DB: Find/create user and load memberships
    DB-->>API: User, stores and permissions
    API-->>App: Bootstrap and offline validity window
    App->>App: Enter the appropriate session state
```

Firebase proves identity. The backend owns activation, profile, membership,
roles, permissions, and the mapping from Firebase UID to internal user.

## 5. Store access and RBAC

```mermaid
flowchart LR
    Owner[Store owner] -->|shares| Code[Six-character join code]
    Code --> Worker[Worker]
    Worker -->|submits| Request[Access request]
    Owner -->|approves or rejects| Request
    Request -->|approved| Membership[Store membership]
    Owner -->|assigns| Roles[One or more roles]
    Membership --> Roles --> Permissions[Additive permissions]
    Permissions -->|require_permission| Endpoint[Protected API]
```

Flutter hides unavailable actions for usability. FastAPI performs the real
authorization check.

## 6. Product, selling options, barcodes, and stock

```mermaid
flowchart TD
    Product[Create or restore product]
    Base[Choose stock base unit]
    Regular[Define regular selling option]
    More{Other ways to sell?}
    Fixed[Add fixed pack]
    Measured[Add loose measured option]
    Barcode{Pack has its own barcode?}
    Assign[Assign barcode to the option]
    Active[Choose active options]
    Receive[Receive or correct stock]
    Ledger[Append inventory ledger entry]

    Product --> Base --> Regular --> More
    More -->|fixed pack| Fixed --> Barcode
    Barcode -->|yes| Assign --> Active
    Barcode -->|no| Active
    More -->|loose amount| Measured --> Active
    More -->|no| Active
    Active --> Receive --> Ledger
```

| Example | Base unit | Selling option | Stock consumed |
|---|---|---|---|
| Rice sack | gram | 1 kg loose, measured | entered kilograms converted to grams |
| Rice sack | gram | 25 kg sack, fixed | 25,000 g |
| Cigarette pack | piece | Single cigarette, fixed | 1 piece |
| Cigarette pack | piece | Pack of 12, fixed | 12 pieces |
| Oil container | millilitre | 1 litre loose, measured | entered litres converted to ml |

A pack or loose quantity is a selling option, not a duplicate sub-product. All
stock is normalized into one product base unit.

### Barcode resolution

```mermaid
flowchart TD
    Scan[Scan code] --> Local{Local store assignment?}
    Local -->|product code| Active{Product active?}
    Local -->|pack code| OptionActive{Product and option active?}
    Active -->|no| Reject[Explain how to restore]
    OptionActive -->|no| Reject
    Active -->|yes| Choice{Active selling choices}
    OptionActive -->|yes| Direct[Add one fixed pack]
    Choice -->|one fixed| Direct
    Choice -->|multiple or measured| Sheet[Open option or quantity sheet]
    Local -->|no, online| Server[Backend resolver]
    Server --> Shared{Approved shared catalogue match?}
    Shared -->|yes| Suggest[Offer product suggestion]
    Shared -->|no| Unknown[Unknown barcode flow]
    Local -->|no, offline| Unknown
```

## 7. Daily billing workflow

```mermaid
flowchart TD
    Open[Open Billing] --> Ready{Catalogue and stock cached?}
    Ready -->|no| Refresh[Refresh required datasets]
    Ready -->|yes| Draft[Create or select draft]
    Refresh --> Draft
    Draft --> Scan[Scan or search]
    Scan --> Resolve[Resolve product and option]
    Resolve --> Quantity{Quantity decision?}
    Quantity -->|yes| Sheet[Choose option or amount]
    Quantity -->|no| Add[Add line locally]
    Sheet --> Add
    Add --> Outbox[Append outbox operation]
    Outbox --> Review[Review or switch bills]
    Review --> Scan
    Review --> Synced{Active draft synchronized and online?}
    Synced -->|no| Review
    Synced -->|yes| Checkout[Cash, UPI, or credit checkout]
    Checkout --> Complete[Server completes sale atomically]
    Complete --> Next[Create or select next draft]
```

Multiple bills remain independent drafts. Switching bills changes the active
projection without discarding the others.

## 8. Offline draft write and replay

```mermaid
sequenceDiagram
    actor Cashier
    participant UI as Billing UI
    participant Repo as LocalFirst repository
    participant Store as DraftOutboxStore
    participant Drift as Drift transaction
    participant Sync as DraftSyncController
    participant API as Draft sync API
    participant PG as PostgreSQL

    Cashier->>UI: Add or change a draft line
    UI->>Repo: Draft command
    Repo->>Store: Apply command
    Store->>Drift: Append immutable operation
    Store->>Drift: Update materialized draft
    Note over Store,Drift: One atomic local transaction
    Drift-->>UI: Live draft stream updates
    alt online
        Sync->>API: Push ordered operations with stable IDs
        API->>PG: Validate permission, owner, sequence and revision
        PG-->>API: applied, duplicate, rejected, or conflict
        API-->>Sync: Per-operation result
        Sync->>Drift: Acknowledge and merge server revision
    else offline
        Note over Sync: Keep operations pending and draft editable
    end
```

```mermaid
flowchart LR
    Validate[1 Validate session] --> Push[2 Push draft operations]
    Push --> Resolve[3 Resolve acknowledgements or conflicts]
    Resolve --> Pull[4 Pull catalogue, stock, embeddings and server drafts]
    Pull --> Materialize[5 Update Drift projections]
```

Offline operations are `create`, `rename`, `add_line`, `change_quantity`,
`remove_line`, and `cancel`. Checkout, settlement, customer creation, product
editing, stock receipt, and stock correction remain online-only.

## 9. Catalogue and stock synchronization

```mermaid
sequenceDiagram
    participant App as SyncController
    participant API as Sync API
    participant PG as PostgreSQL
    participant Drift as Drift
    App->>API: GET sync manifest
    API->>PG: Read dataset revisions
    PG-->>API: Catalogue, stock and embedding revisions
    API-->>App: Manifest
    alt catalogue changed
        App->>API: GET catalogue snapshot
        API-->>App: Products and selling options
        App->>Drift: Replace catalogue atomically
    end
    alt stock changed
        App->>API: GET stock snapshot
        API-->>App: Stock balances
        App->>Drift: Update stock projection
    end
    alt embeddings changed
        App->>API: GET embedding snapshot
        API-->>App: Model descriptor and vectors
        App->>Drift: Replace compatible embeddings
    end
```

The manifest prevents downloading unchanged datasets. Catalogue and stock are
required for Billing readiness; embeddings are optional. An invalidation that
arrives during a refresh schedules one follow-up refresh.

## 10. Online checkout transaction

```mermaid
sequenceDiagram
    actor Cashier
    participant App as Flutter
    participant API as CheckoutService
    participant PG as PostgreSQL transaction
    Cashier->>App: Confirm payment
    App->>App: Ensure draft is synchronized
    App->>API: POST checkout with idempotency key
    API->>PG: Claim idempotency record
    API->>PG: Lock and validate draft
    API->>PG: Resolve customer if required
    API->>PG: Lock products in stable order
    API->>PG: Verify stock and options
    API->>PG: Insert settlement
    API->>PG: Deduct stock and append ledger entries
    API->>PG: Snapshot costs and complete bill
    API->>PG: Complete idempotency record and commit
    PG-->>API: Completed authoritative bill
    API-->>App: Bill and settlement
    App->>App: Refresh stock and open next draft
```

Any failure rolls back the transaction and preserves the draft. Completed sales
are never queued offline.

## 11. Backend domain ER

```mermaid
erDiagram
    USERS ||--o{ STORE_MEMBERSHIPS : joins
    STORES ||--o{ STORE_MEMBERSHIPS : has
    STORE_MEMBERSHIPS ||--o{ MEMBERSHIP_ROLES : receives
    ROLES ||--o{ MEMBERSHIP_ROLES : assigned
    ROLES ||--o{ ROLE_PERMISSIONS : grants
    PERMISSIONS ||--o{ ROLE_PERMISSIONS : includes
    USERS ||--o{ STORE_ACCESS_REQUESTS : submits
    STORES ||--o{ STORE_ACCESS_REQUESTS : receives

    STORES ||--o{ PRODUCTS : owns
    PRODUCTS ||--o{ SELLING_OPTIONS : offers
    PRODUCTS ||--o{ PRODUCT_IMAGES : depicts
    STORES ||--o{ STORE_BARCODE_ASSIGNMENTS : scopes
    PRODUCTS ||--o{ STORE_BARCODE_ASSIGNMENTS : identifies
    SELLING_OPTIONS o|--o{ STORE_BARCODE_ASSIGNMENTS : identifies_pack
    SHARED_BARCODE_CATALOG_SOURCES ||--o{ SHARED_BARCODE_CATALOG_ENTRIES : provides
    SHARED_BARCODE_CATALOG_ENTRIES o|--o{ STORE_BARCODE_ASSIGNMENTS : provenance

    STORES ||--o{ INVENTORY_LEDGER_ENTRIES : records
    PRODUCTS ||--o{ INVENTORY_LEDGER_ENTRIES : changes
    BILLS o|--o{ INVENTORY_LEDGER_ENTRIES : causes
    STORES ||--o{ BILLS : issues
    USERS ||--o{ BILLS : creates
    BILLS ||--o{ BILL_LINES : contains
    PRODUCTS ||--o{ BILL_LINES : snapshots
    SELLING_OPTIONS ||--o{ BILL_LINES : snapshots
    BILLS ||--o| BILL_SETTLEMENTS : settles
    CUSTOMERS o|--o{ BILL_SETTLEMENTS : owes
    STORES ||--o{ CUSTOMERS : serves
    STORES ||--o| STORE_PAYMENT_PROFILES : configures

    STORES ||--o| STORE_SYNC_STATES : revisions
    STORES ||--o{ BILL_DRAFT_OPERATIONS : receives
    BILLS ||--o{ BILL_DRAFT_OPERATIONS : reconstructed_by
    STORES o|--o{ IDEMPOTENCY_RECORDS : scopes
    USERS o|--o{ IDEMPOTENCY_RECORDS : scopes

    PRODUCTS {
        uuid id PK
        uuid store_id FK
        text name
        text base_unit
        int stock_base_quantity
        int version
        boolean is_active
    }
    SELLING_OPTIONS {
        uuid id PK
        uuid product_id FK
        text kind
        int base_units_per_input_unit
        int price_paise
        int priced_base_quantity
        boolean is_active
        int version
    }
    BILLS {
        uuid id PK
        uuid store_id FK
        int number
        text status
        int version
        uuid owner_device_id
        bigint last_device_sequence
    }
    BILL_LINES {
        uuid id PK
        uuid bill_id FK
        uuid product_id FK
        uuid selling_option_id FK
        int base_quantity
        int line_total_paise
        int line_cost_total_paise
    }
    BILL_DRAFT_OPERATIONS {
        uuid operation_id PK
        uuid store_id FK
        uuid bill_id
        uuid device_id
        bigint device_sequence
        text operation_type
        text status
    }
```

The detailed column-oriented schema is in
[Entity Relationship Diagrams](entity-relationship-diagram.md).

## 12. Device Drift ER

```mermaid
erDiagram
    PRODUCTS ||--o{ SELLING_OPTIONS : offers
    PRODUCTS ||--o{ STOCK_TRANSACTIONS : caches
    PRODUCTS ||--o{ BILL_LINES : references
    BILLS ||--o{ BILL_LINES : materializes
    BILLS ||--o| BILL_SETTLEMENTS : caches
    CUSTOMERS o|--o{ BILL_SETTLEMENTS : references
    BILLS ||--o{ DRAFT_OUTBOX_OPERATIONS : pending_work
    DEVICE_IDENTITIES ||--o{ DRAFT_OUTBOX_OPERATIONS : sequences

    PRODUCTS {
        text id PK
        text barcode UK
        text name
        text base_unit
        int stock_base_quantity
        int version
        boolean is_active
    }
    SELLING_OPTIONS {
        text id PK
        text product_id FK
        text kind
        text barcode
        int base_units_per_input_unit
        int price_paise
        boolean is_active
        int version
    }
    BILLS {
        text id PK
        text store_id
        int number
        int local_ordinal
        text status
        int server_version
        int projected_server_version
        text owner_device_id
        int last_device_sequence
        text sync_state
    }
    BILL_LINES {
        text id PK
        text store_id
        text bill_id FK
        text product_id FK
        text selling_option_id
        int base_quantity
        int line_total_paise
    }
    DRAFT_OUTBOX_OPERATIONS {
        text operation_id PK
        text store_id
        text bill_id
        text device_id
        int device_sequence
        text operation_type
        int base_version
        text retry_state
        text payload_json
    }
    DEVICE_IDENTITIES {
        int id PK
        text device_id
        int next_sequence
    }
    OFFLINE_SESSIONS {
        int id PK
        text firebase_uid
        text user_id
        text store_id
        text permission_codes_json
        datetime offline_valid_until
    }
    SYNC_METADATA {
        int id PK
        text store_id
        int catalog_revision
        int stock_revision
        int embedding_revision
        text embedding_model_id
    }
    PRODUCT_EMBEDDINGS {
        text image_id PK
        text product_id
        text model_id
        int dimension
        blob vector
    }
```

Some edges are logical rather than SQLite foreign keys. Outbox authorization is
evaluated against the singleton offline session. Embeddings deliberately have
no product foreign key so they can survive partial catalogue replacement.

## 13. Failure and recovery

| Failure | Response |
|---|---|
| Network disappears during draft editing | Local transaction succeeds and outbox operation remains pending |
| Server applied an operation but response was lost | Retry reuses the operation ID; backend returns the stored result |
| Draft revision conflict | Replay stops for that draft and local work is preserved as a recovered bill |
| Permission expires or is revoked | Push and checkout stop; cache becomes read-only after the validity window |
| Product or option became inactive | New sale use is rejected; historical bill snapshots stay readable |
| Stock changed while offline | Checkout performs authoritative validation and keeps the draft on shortage |
| App process dies | Drift retains drafts, outbox, device sequence, and cache metadata |
| Sign-out | Store drafts, outbox, authorization, and cache are cleared; device identity remains |
| Required snapshot partly fails | Last good revision is preserved and the UI remains stale/retryable |

## 14. Source map

| Area | Main implementation |
|---|---|
| API assembly | `store/backend/src/main.py` |
| Identity | `store/backend/src/identity/`, `store/app/lib/features/auth/` |
| Access control | `store/backend/src/stores/` |
| Catalogue and options | `store/backend/src/catalog/`, `store/app/lib/features/inventory/` |
| Barcode resolution | `store/backend/src/barcodes/`, `store/app/lib/features/billing/data/billing_catalog_reader.dart` |
| Inventory ledger | `store/backend/src/inventory/` |
| Billing and checkout | `store/backend/src/billing/`, `store/app/lib/features/billing/` |
| Dataset sync | `store/backend/src/sync/`, `store/app/lib/features/sync/` |
| Offline drafts | `store/backend/src/billing/draft_sync_*`, `store/app/lib/features/offline/` |
| Drift schema | `store/app/lib/core/database/app_database.dart` |

## 15. Mental model

1. Firebase proves **who the person is**.
2. PostgreSQL decides **which store they belong to and what they may do**.
3. Sync copies the selected store's products, stock, and embeddings to Drift.
4. Billing reads locally and records draft changes locally first.
5. The outbox safely replays draft operations to the backend.
6. Checkout waits for synchronization, then commits payment, stock, ledger,
   and bill completion atomically in PostgreSQL.
7. Historical line snapshots remain stable when products change later.
