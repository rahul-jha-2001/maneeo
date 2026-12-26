# Flutter Consolidated Architecture

**Status:** Implemented-system map  
**Verified:** 2026-10-19

This diagram shows the complete mobile architecture: session-driven routing,
feature pages, Riverpod controllers, repositories, Drift persistence, scanner
integration, Firebase identity, online APIs, and both synchronization engines.

## Complete Flutter map

```mermaid
flowchart TB
    subgraph Platform[Device and platform services]
        Camera[Camera]
        MLKit[ML Kit barcode recognition]
        Haptics[Haptic and audio feedback]
        FirebaseSDK[Firebase Auth SDK]
        Lifecycle[App lifecycle and connectivity hints]
        Files[Photo picker and local files]
    end

    subgraph Root[Application root and session routing]
        Main[main.dart]
        App[ManeeoApp / app.dart]
        Session[SessionController]
        Router{Session state router}
        Theme[Ink Ledger theme]
    end

    subgraph SessionScreens[Authentication and setup states]
        Phone[Phone sign-in]
        OTP[Six-digit OTP]
        Profile[Profile setup]
        StoreAction[Create or join store]
        Pending[Pending approval]
        StoreSelect[Store selection]
    end

    subgraph Workspace[Ready-session workspace]
        Home[Home page]
        InventoryPage[Inventory]
        BillingPage[Camera-first Billing]
        BillsPage[Bill history]
        CustomersPage[Customers and credit]
        UsersPage[Users and permissions]
        StorePage[Store settings]
    end

    subgraph Controllers[Riverpod application controllers]
        InventoryController[InventoryController]
        ProductPhotos[ProductPhotosController]
        BillingWorkspace[BillingWorkspaceController]
        CheckoutController[CheckoutController]
        BillHistory[BillHistoryController]
        Customers[CustomerDirectoryController]
        DatasetSync[SyncController]
        DraftSync[DraftSyncController]
        Suggestions[SuggestionController]
    end

    subgraph Domain[Domain and UI-independent rules]
        Product[Product, SellingOption and Quantity]
        Barcode[BarcodeResolution]
        Bill[Bill and BillLine]
        Checkout[CheckoutRequest and Settlement]
        Auth[User, StoreMembership and Permission]
        Offline[OfflineAuthorization, DraftOperation and SyncState]
    end

    subgraph Providers[Repository and service providers]
        RepoProviders[repository_providers.dart]
        ProductRepo[ProductRepository]
        BillingRepo[BillingRepository]
        LocalFirst[LocalFirstBillingRepository]
        CustomerRepo[CustomerRepository]
        PaymentRepo[PaymentProfileRepository]
        DatasetRepo[SyncRepository]
        DraftRepo[DraftSyncRepository]
        MatchRepo[ProductMatchRepository]
        Api[ApiClient]
    end

    subgraph Local[Local persistence and fast read path]
        Drift[(AppDatabase / Drift)]
        CatalogReader[DriftBillingCatalogReader]
        SyncCache[SyncCache]
        Outbox[DraftOutboxStore]
        DeviceIdentity[DeviceIdentityStore]
        OfflineSession[OfflineSessionStore]
        Tables[Products, options, stock, drafts, lines, customers, settlements, metadata, embeddings and outbox]
    end

    subgraph Remote[Remote systems]
        Backend[FastAPI backend]
        Firebase[Firebase Auth]
    end

    Main --> App
    App --> Session --> Router
    App --> Theme
    Router -->|signed out| Phone --> OTP
    Router -->|needs profile| Profile
    Router -->|needs store| StoreAction
    Router -->|pending| Pending
    Router -->|several stores| StoreSelect
    Router -->|ready| Workspace

    FirebaseSDK <--> Firebase
    Phone --> FirebaseSDK
    OTP --> FirebaseSDK
    FirebaseSDK -->|ID token| Api
    Session --> Api

    Home --> BillingPage
    Home --> InventoryPage
    Home --> BillsPage
    Home --> CustomersPage
    Home --> UsersPage
    Home --> StorePage

    InventoryPage --> InventoryController
    InventoryPage --> ProductPhotos
    BillingPage --> BillingWorkspace
    BillingPage --> CheckoutController
    BillsPage --> BillHistory
    CustomersPage --> Customers
    BillingPage --> Suggestions

    InventoryController --> Product
    BillingWorkspace --> Product
    BillingWorkspace --> Barcode
    BillingWorkspace --> Bill
    CheckoutController --> Checkout
    Session --> Auth
    DraftSync --> Offline
    DatasetSync --> Offline

    RepoProviders --> ProductRepo
    RepoProviders --> BillingRepo
    RepoProviders --> CustomerRepo
    RepoProviders --> PaymentRepo
    RepoProviders --> DatasetRepo
    RepoProviders --> DraftRepo
    RepoProviders --> MatchRepo

    InventoryController --> ProductRepo
    ProductPhotos --> ProductRepo
    BillingWorkspace --> BillingRepo
    CheckoutController --> BillingRepo
    BillHistory --> BillingRepo
    Customers --> CustomerRepo
    DatasetSync --> DatasetRepo
    DraftSync --> DraftRepo
    Suggestions --> MatchRepo

    BillingRepo -->|offline drafts enabled| LocalFirst
    LocalFirst --> Outbox
    LocalFirst --> Drift
    LocalFirst -->|checkout and history| Api
    ProductRepo --> Api
    CustomerRepo --> Api
    PaymentRepo --> Api
    DatasetRepo --> Api
    DraftRepo --> Api
    Api <--> Backend

    DatasetSync --> SyncCache --> Drift
    DraftSync --> Outbox --> Drift
    DeviceIdentity --> Drift
    OfflineSession --> Drift
    CatalogReader --> Drift
    BillingWorkspace --> CatalogReader
    MatchRepo --> Drift
    Drift --> Tables

    Camera --> MLKit --> BillingPage
    Camera --> Suggestions
    BillingWorkspace --> Haptics
    Files --> ProductPhotos
    Lifecycle --> BillingPage
    Lifecycle --> DatasetSync
    Lifecycle --> DraftSync
```

## How to read it

The app has six boundaries:

1. **Root/session boundary** — `SessionController` decides which screen tree is
   legal for the current user.
2. **Presentation boundary** — pages and sheets render state and collect input.
3. **Application boundary** — Riverpod controllers coordinate use cases,
   lifecycle, scanner state, and navigation effects.
4. **Domain boundary** — immutable models and rules describe quantities,
   products, bills, checkout, permissions, and synchronization.
5. **Repository boundary** — interfaces hide whether data is remote, cached, or
   local-first.
6. **Persistence boundary** — Drift stores the one selected store's read model,
   offline authorization, draft projections, and immutable outbox.

## Session routing

```mermaid
flowchart LR
    Firebase[Firebase user] --> Bootstrap[Backend bootstrap]
    Bootstrap --> Session{Session state}
    Session -->|no name| Profile[Profile setup]
    Session -->|no store| StoreAction[Create or join]
    Session -->|join waiting| Pending[Pending approval]
    Session -->|many stores| Select[Select store]
    Session -->|ready| Home[Home workspace]
    Home -->|permission-filtered| Features[Inventory, Billing, Bills, Customers and Users]
```

The backend permission set drives navigation visibility, but backend endpoint
guards remain authoritative.

## Local-first billing path

```mermaid
flowchart LR
    Scan[Camera scan or search] --> Reader[Local catalogue reader]
    Reader --> Decision{Direct add or quantity choice}
    Decision --> Command[BillingWorkspaceController command]
    Command --> LocalRepo[LocalFirstBillingRepository]
    LocalRepo --> Transaction[One Drift transaction]
    Transaction --> Projection[Update bill projection]
    Transaction --> Operation[Append outbox operation]
    Projection --> Watch[Live watchDrafts stream]
    Watch --> UI[Billing workspace updates]
    Operation --> Sync[DraftSyncController]
    Sync --> API[Backend draft batch]
    API --> Ack[Acknowledge, reject, or conflict]
    Ack --> Projection
```

The live Drift stream and command return can arrive in either order. Workspace
state merges bills by ID so the same draft cannot appear twice.

## Dataset cache path

```mermaid
flowchart LR
    Trigger[Launch, resume, billing entry, mutation or retry]
    Trigger --> Manifest[Fetch revision manifest]
    Manifest --> Compare{Compare with SyncMetadata}
    Compare -->|catalogue changed| Catalogue[Download products and options]
    Compare -->|stock changed| Stock[Download balances]
    Compare -->|embeddings changed| Embeddings[Download model and vectors]
    Catalogue --> Atomic[Atomic Drift snapshot]
    Stock --> Atomic
    Embeddings --> Atomic
    Atomic --> Readers[Local readers]
    Readers --> Billing[Fast billing search and scan]
```

Catalogue and stock must be locally ready before first-run Billing opens.
Embeddings may fail without blocking Billing.

## Checkout path

```mermaid
flowchart LR
    Review[Review active draft] --> Gate{Online, authorized and synchronized?}
    Gate -->|no| Wait[Show offline or retry state]
    Gate -->|yes| Sheet[Checkout sheet]
    Sheet --> Method{Cash, UPI, or credit}
    Method --> Controller[CheckoutController]
    Controller --> LocalRepo[LocalFirstBillingRepository]
    LocalRepo --> Preflight[Push remaining operations]
    Preflight --> API[Remote checkout]
    API --> Merge[Merge completed bill into Drift]
    Merge --> Refresh[Invalidate stock sync]
    Refresh --> Next[Create or select next draft]
```

Checkout is deliberately not offline. Drift may hold a completed response for
UI continuity, but PostgreSQL is the financial authority.

## Drift ownership

| Local table group | Writer | Main readers |
|---|---|---|
| Products and selling options | `SyncCache` snapshot transaction | Inventory and billing catalogue reader |
| Stock transactions/balances | `SyncCache` | Billing and inventory display |
| Bills and bill lines | `DraftOutboxStore`, server merge | Billing workspace |
| Customers, settlements, payment profiles | Remote merge/cache | Checkout and history |
| Sync metadata and embeddings | `SyncCache` | Sync controller and product matcher |
| Device identity | `DeviceIdentityStore` | Outbox and draft ownership |
| Offline session | `OfflineSessionStore` | Local mutation and checkout gates |
| Draft outbox | `DraftOutboxStore` | Draft sync controller |

## Feature ownership

| Feature | Presentation | Controller | Repository/data |
|---|---|---|---|
| Authentication | `features/auth/presentation/` | `SessionController` | Auth API and Firebase SDK |
| Inventory | `features/inventory/presentation/` | `InventoryController` | `ProductRepository` plus sync cache |
| Billing workspace | `features/billing/presentation/` | `BillingWorkspaceController` | Local-first billing and catalogue reader |
| Checkout | Checkout sheets | `CheckoutController` | Billing, customer and payment repositories |
| Bill history | History pages | `BillHistoryController` | Remote bill history repository |
| Customers | Customer pages | `CustomerDirectoryController` | Customer repository |
| Device datasets | Sync indicators | `SyncController` | Sync repository and Drift cache |
| Offline drafts | Draft status UI | `DraftSyncController` | Draft sync repository and outbox |

## Source entry points

| Concern | Source |
|---|---|
| Root navigation | `store/app/lib/app.dart` |
| Providers and implementation selection | `store/app/lib/core/providers/repository_providers.dart` |
| Drift schema | `store/app/lib/core/database/app_database.dart` |
| Session state machine | `store/app/lib/features/auth/application/session_controller.dart` |
| Billing workspace | `store/app/lib/features/billing/application/billing_workspace_controller.dart` |
| Local-first billing | `store/app/lib/features/billing/data/local_first_billing_repository.dart` |
| Offline outbox | `store/app/lib/features/offline/data/draft_outbox_store.dart` |
| Draft reconciliation | `store/app/lib/features/offline/application/draft_sync_controller.dart` |
| Dataset synchronization | `store/app/lib/features/sync/application/sync_controller.dart` |
| API transport | `store/app/lib/core/network/api_client.dart` |

