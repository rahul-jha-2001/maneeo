# Backend Foundation Design

> [!WARNING]
> **SUPERSEDED SPECIFICATION**
> This design document has been superseded by [Firebase Backend Foundation Design](2026-10-07-backend-foundation-firebase-design.md).
> All authentication and session flows use Firebase Phone Auth ID tokens, and idempotency is enforced with atomic claim-and-wait locking. Do not implement the custom phone/password or JWT refresh mechanics described in this document.

## Purpose

Introduce a Python backend that becomes the authoritative source of truth for store data while preserving the behavior already proven by the Flutter MVP. The first backend release supports an owner using multiple authenticated phones for one store, with a schema that can later support multiple stores, staff roles, payments, reporting, AI product matching, and WhatsApp ordering.

This design covers the backend foundation, catalog, inventory, billing, and the first mobile integration boundary. It deliberately avoids a general-purpose offline synchronization engine.

## Current Mobile Baseline

The Flutter application currently persists data through Drift/SQLite and exposes repository contracts for products and billing. Existing records use UUID strings. The current invariants are:

- money is stored as integer paise;
- stock is stored as integer base units: piece, gram, or millilitre;
- every stock mutation has a corresponding inventory transaction;
- a product has one or more selling options with exact integer conversion and pricing factors;
- bill lines snapshot product and selling-option information;
- draft bills do not reserve inventory;
- completing a bill validates and deducts stock atomically; and
- multiple draft bills remain independent.

The backend must preserve these behaviors rather than introducing a competing domain model.

## Goals

The first backend release must:

- authenticate an owner and maintain revocable sessions per device;
- isolate every business record by store;
- allow the same owner to use multiple phones against one store;
- persist products, selling options, stock movements, drafts, and completed bills;
- prevent negative stock during concurrent checkout;
- make every retried mutation safe through idempotency keys;
- retain immutable historical bill snapshots;
- provide an explicit one-time import path for existing Drift data;
- expose stable versioned JSON APIs for Flutter repositories; and
- provide auditable, migration-controlled PostgreSQL storage.

## Non-Goals

The first backend release does not include:

- offline mutation queues or automatic conflict merging;
- staff invitation, granular roles, or delivery-user workflows;
- UPI payment collection or payment-status confirmation;
- WhatsApp ordering or messaging;
- AI image embeddings or visual product recognition;
- tax-compliant invoices, receipt printing, or fiscal integrations;
- advanced analytics, forecasting, or accounting exports;
- barcode catalog lookup from third-party providers; or
- automatic deployment to a production cloud provider.

These exclusions keep the first server focused on correctness and mobile integration.

## Selected Approach

### Server architecture

Use a modular FastAPI application backed by PostgreSQL. SQLAlchemy 2 provides explicit persistence and transaction boundaries; Alembic owns forward-only schema migrations. Pydantic request and response models form the API contract. The application is a modular monolith so inventory and billing can share one ACID transaction without distributed-system failure modes.

The initial modules are:

- `identity`: users, passwords, access tokens, refresh-token sessions, and device revocation;
- `stores`: stores, owner memberships, and tenant authorization;
- `catalog`: products, barcodes, selling options, and product metadata;
- `inventory`: stock balances, immutable ledger entries, and manual adjustments;
- `billing`: drafts, bill-line snapshots, totals, cancellation, and completion;
- `imports`: one-time ingestion of existing Drift records; and
- `shared`: configuration, database sessions, IDs, timestamps, errors, and idempotency.

Modules may call public service interfaces inside the same process. HTTP route handlers must not contain business transactions.

### Source of truth and mobile behavior

After a store is connected, PostgreSQL is authoritative. Flutter continues to use Drift as a local cache and UI persistence layer, but server-backed repository implementations perform mutations through the API and update the cache from confirmed server responses.

The first release is online-first:

- reads may use cached Drift data and then refresh from the server;
- server mutations require connectivity;
- a network failure leaves the local mutation visibly unconfirmed and retryable;
- the client reuses the same idempotency key when retrying; and
- no background queue silently submits old mutations.

This design avoids ambiguous merges while still allowing the app to display previously fetched data during temporary network loss.

### Alternatives rejected

1. **General bidirectional synchronization in the first release.** Rejected because conflict resolution for catalog edits, draft changes, and stock mutations would dominate the MVP and is not currently required.
2. **NoSQL as the authoritative store.** Rejected because tenant-scoped relationships, constraints, ledger queries, reporting, and atomic checkout fit PostgreSQL directly.
3. **Separate inventory and billing services.** Rejected because checkout must atomically create sale ledger entries, deduct stock, and complete the bill.

## Technology Baseline

- Python 3.13
- FastAPI
- Pydantic 2
- SQLAlchemy 2 async APIs
- Alembic
- PostgreSQL 17
- `psycopg` 3 async driver
- Argon2id password hashing through `pwdlib`
- signed short-lived JWT access tokens
- opaque, hashed refresh tokens stored in PostgreSQL
- `pytest`, `pytest-asyncio`, and HTTPX for tests
- Ruff for linting and formatting
- mypy for static type checking
- Docker Compose for the development PostgreSQL service

Application dependencies must be pinned through `uv.lock`. Production secrets must come from environment variables and must never be committed.

## Identity, Stores, and Authorization

### Initial account flow

The first release uses a normalized phone number and password. SMS OTP is deferred because it adds an external provider and operational failure mode. Registration creates one user, one store, and one owner membership in a single transaction.

Phone numbers are stored in E.164 form. Passwords require at least 10 characters and are stored only as Argon2id hashes. Login returns:

- a 15-minute JWT access token containing the user ID and session ID; and
- a single-use opaque refresh token valid for 30 days.

Refreshing rotates the refresh token. Reuse of an already-rotated token revokes that device session. Logout revokes the current session; the owner can revoke all other sessions.

### Tenant isolation

Every tenant-owned table contains a non-null `store_id`. The store ID is taken from the authenticated route context, never trusted from a request body. Repository queries and mutations require `store_id` as an argument and filter by it.

Tenant routes require an `X-Store-ID` UUID header. Authentication middleware loads the referenced membership and constructs the store context. The first client has only one membership and sends the store ID returned during registration; this explicit header prevents a later multi-store client from depending on an implicit "current store" stored in a token or session.

The schema includes store memberships from the start, but only the `owner` role is created or accepted in the first release. Staff creation and granular permission enforcement are deferred without requiring a later ownership migration.

Cross-store identifiers must behave as not found. APIs must not reveal whether another store owns a supplied product, bill, or ledger-entry ID.

## Data Model

All primary keys are UUID values generated by the client or server. Server timestamps use timezone-aware UTC `timestamptz`. Mutable rows include an integer `version` starting at 1 and an `updated_at` timestamp.

### Identity and tenancy

- `users`: `id`, normalized unique `phone_number`, `password_hash`, `is_active`, timestamps.
- `stores`: `id`, `name`, `currency_code` fixed to `INR` initially, timestamps.
- `store_memberships`: `store_id`, `user_id`, role, timestamps; unique per store and user.
- `device_sessions`: `id`, `user_id`, refresh-token hash, expiry, revocation, rotation lineage, timestamps.

### Catalog

- `products`: `id`, `store_id`, optional normalized barcode, name, optional image object key, optional category, cost and default selling prices in paise, base unit, cached stock balance, optional low-stock threshold, version, timestamps.
- `selling_options`: `id`, `store_id`, `product_id`, label, base units per input unit, price in paise, priced base quantity, sort order, version, timestamps.

Barcode uniqueness is scoped to a store through a partial unique index on `(store_id, barcode)` where barcode is not null. Product name is required. Prices and stock thresholds cannot be negative. Conversion factors and priced quantities must be positive. Each active product must have at least one selling option; the service enforces this within product transactions.

Changing a product base unit after any ledger entry exists is rejected. This prevents historical quantities from changing meaning.

### Inventory

- `inventory_ledger_entries`: `id`, `store_id`, `product_id`, signed `delta_base_quantity`, type, optional reason, optional `bill_id`, `actor_user_id`, idempotency key, timestamp.

Allowed initial ledger types are `opening`, `addition`, `correction`, `sale`, and `import`. Manual negative corrections require a non-empty reason. Sale entries require a completed bill reference. A unique `(store_id, idempotency_key)` constraint prevents duplicate mutations.

`products.stock_base_quantity` is the transactionally maintained current balance for efficient reads. It is not independently editable. Every balance update and its ledger entry occur in the same PostgreSQL transaction. A reconciliation query must be able to compare the cached balance with the sum of the ledger.

### Billing

- `bills`: `id`, `store_id`, store-scoped number, status, version, creator, timestamps, optional completion time, and total paise.
- `bill_lines`: `id`, `store_id`, `bill_id`, `product_id`, product-name snapshot, selling-option ID and label snapshots, base-units-per-input-unit snapshot, base quantity, unit-price paise, priced-base-quantity snapshot, line-total paise, timestamp.

Bill statuses are `draft`, `completed`, and `cancelled`. Only drafts are mutable. Drafts do not reserve stock. Bill numbers are allocated by the server and unique within a store. Completing or cancelling a bill is irreversible in the first release.

Line totals use integer half-up rounding identical to the Flutter `priceForBaseQuantity` behavior. The server recomputes totals and never trusts client totals.

## Transaction and Concurrency Rules

### Manual stock adjustment

In one database transaction, the service:

1. validates store ownership and input;
2. locks the product row with `SELECT ... FOR UPDATE`;
3. computes and validates the new balance;
4. appends the ledger entry; and
5. updates the cached product balance and version.

The idempotency record and response are committed in the same transaction. Repeating the same key with the same request returns the original response. Reusing the key with a different request returns `409 idempotency_conflict`.

### Bill completion

In one database transaction, the service:

1. locks the bill and confirms it is a non-empty draft;
2. loads bill lines and aggregates required quantity by product;
3. locks product rows in ascending UUID order to avoid deadlocks;
4. validates every product belongs to the store and has sufficient stock;
5. appends one sale ledger entry per product;
6. deducts cached stock balances;
7. records the authoritative bill total and completion timestamp;
8. marks the bill completed; and
9. stores the idempotent response.

Any failure rolls back every operation. Two concurrent completions competing for the same remaining stock cannot both succeed. A second completion of the same bill returns the original completed representation when it uses the original idempotency key; otherwise it returns `409 bill_not_draft`.

## HTTP API Contract

All endpoints are under `/api/v1`. Successful responses and errors use JSON. Errors use this stable envelope:

```json
{
  "error": {
    "code": "insufficient_stock",
    "message": "Insufficient stock for Rice",
    "details": {"product_id": "uuid", "available": 1000, "required": 1500}
  }
}
```

Initial operations are:

- `POST /auth/register`
- `POST /auth/login`
- `POST /auth/refresh`
- `POST /auth/logout`
- `GET /sessions` and `DELETE /sessions/{session_id}`
- `GET /stores/current`
- `GET /products`, `POST /products`, `GET /products/{id}`, `PATCH /products/{id}`
- `GET /products/by-barcode/{barcode}`
- `GET /products/{id}/ledger`
- `POST /products/{id}/stock-adjustments`
- `GET /bills`, `POST /bills`, `GET /bills/{id}`
- `POST /bills/{id}/lines`, `PATCH /bills/{id}/lines/{line_id}`, `DELETE /bills/{id}/lines/{line_id}`
- `POST /bills/{id}/complete` and `POST /bills/{id}/cancel`
- `POST /imports/mobile-snapshot`

List endpoints use cursor pagination with a maximum page size of 100. Mutable-resource responses return an `ETag` derived from the integer version. Product edits and draft-bill mutations require `If-Match`; stale versions return `409 version_conflict` with the latest server representation.

Every mutation except login, refresh, and logout requires an `Idempotency-Key` UUID header. Authenticated idempotency is scoped to store, user, HTTP method, and route template. Registration idempotency is instead scoped to normalized phone number, method, and route because no store exists yet. Stored request hashes detect key reuse with different input.

## Existing Mobile Data Import

The connected app performs a deliberate one-time import, not an automatic merge:

1. The owner registers or logs in and selects an empty store.
2. Flutter exports products, selling options, ledger entries, drafts, and completed bills from Drift using their existing UUIDs.
3. The server validates the entire snapshot, recomputes balances and bill totals, and reports all errors without writing partial data.
4. On valid input, the server inserts the snapshot in one transaction and records the import ID.
5. Flutter records the store ID and completed import ID locally, then begins using remote repositories.

Import is rejected when the store already contains catalog, inventory, or billing data. Repeating the same import ID returns the original result. A different import against a populated store returns `409 store_not_empty`.

Local image paths cannot be imported as server references. Product records retain no image until a later image-upload milestone; the local file may continue to display on the originating phone.

## Error Handling

The API defines stable codes for validation failures, invalid credentials, expired tokens, forbidden membership, not found, version conflicts, idempotency conflicts, duplicate barcode, insufficient stock, immutable resource state, non-empty import targets, and service unavailability.

Validation failures return `422`; unauthenticated requests return `401`; forbidden store actions return `403`; missing or cross-store resources return `404`; state and concurrency conflicts return `409`. Unexpected errors return a generic `500` response with a request ID and no stack trace or secret data.

Database serialization or deadlock failures are retried by the service at most twice when the operation has an idempotency key. Exhausted retries return `503 retryable_transaction`.

## Security and Auditability

- All production traffic requires TLS at the deployment boundary.
- Passwords, refresh tokens, signing keys, and database credentials never appear in logs.
- Refresh tokens are stored only as keyed hashes.
- Authentication endpoints have configurable rate limits.
- Every mutation records actor user, store, request ID, and timestamp in structured logs.
- Inventory ledger entries provide the durable stock audit trail.
- Completed bill snapshots are immutable.
- Database roles used by the application cannot create schemas or alter migrations.
- CORS is disabled unless an explicit trusted web origin is configured later.

## Observability

Each response includes `X-Request-ID`. Structured logs contain request ID, route, status, duration, user ID when authenticated, and store ID when resolved. Health endpoints distinguish process liveness from database readiness:

- `GET /health/live`
- `GET /health/ready`

The first release records counters and latency histograms through an internal metrics interface; exporting them to a hosted monitoring provider is deferred.

## Verification Strategy

Automated tests must cover:

- registration atomicity and phone normalization;
- password verification, refresh rotation, replay revocation, and device logout;
- tenant isolation for every repository and representative HTTP routes;
- product and selling-option validation and store-scoped barcode uniqueness;
- inventory ledger and cached-balance consistency;
- idempotent stock adjustment with same-key replay and conflicting-key reuse;
- integer pricing parity with Flutter, including half-up rounding;
- immutable bill-line snapshots after product edits;
- draft isolation and optimistic-version conflicts;
- concurrent checkouts competing for the same stock;
- rollback when any billed product lacks stock;
- repeated checkout requests without duplicate deductions;
- import validation, all-or-nothing insertion, and replay;
- forward and backward migration testing for every unreleased migration; and
- health, error-envelope, request-ID, and secret-redaction behavior.

Integration tests run against PostgreSQL rather than SQLite because locking, constraints, and concurrency semantics are part of the product contract.

## Delivery Decomposition

This design is intentionally implemented through separate plans so each milestone produces testable software:

1. **Backend foundation and identity:** project scaffolding, configuration, PostgreSQL, migrations, health endpoints, registration, login, sessions, stores, memberships, and tenant context.
2. **Catalog and inventory:** products, selling options, ledger, stock adjustments, idempotency, pagination, and optimistic concurrency.
3. **Billing and atomic checkout:** server drafts, bill-line snapshots, exact totals, cancellation, row locking, ledger deductions, and concurrent-checkout tests.
4. **Mobile integration and import:** versioned API client contracts, one-time Drift import, remote Flutter repositories, cache refresh, and visible retry behavior.

Image upload, production deployment, staff roles, reporting, payments, AI, and WhatsApp each require later designs and plans.

## Acceptance Criteria

The backend foundation is successful when:

- an owner can register a store, log in on two phones, and revoke either device session;
- data created for one store cannot be read or mutated through another store context;
- the server preserves the mobile app's money, quantity, selling-option, and snapshot semantics;
- a stock adjustment produces exactly one ledger entry and one matching balance change despite retries;
- two concurrent bills cannot oversell the same stock;
- a retried bill completion never duplicates ledger entries or deductions;
- existing valid Drift data can be imported exactly once into an empty store;
- mobile mutations receive authoritative server representations suitable for caching; and
- the full automated suite passes against PostgreSQL with linting, formatting, typing, and migration checks clean.
