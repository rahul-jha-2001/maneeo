# Backend Foundation Implementation Plan

> [!WARNING]
> **SUPERSEDED IMPLEMENTATION PLAN**
> This implementation plan has been superseded by [Firebase Backend Remediation Plan](2026-10-08-firebase-backend-remediation-plan.md).
> Custom phone/password authentication and legacy idempotency mechanisms have been replaced with Firebase Phone Auth and atomic claim-and-wait idempotency.

> **Design Specification:** `docs/backend/specs/2026-10-07-backend-foundation-design.md`  
> **Status:** Superseded  
> **Target Subsystem:** Authoritative Python / FastAPI / PostgreSQL Backend  
> **Execution Location:** `/home/rahul/some-shit/backend`

---

## 1. Plan Overview

This plan defines the step-by-step implementation for the Backend Foundation. It establishes a modular FastAPI application backed by PostgreSQL 17 with strict tenant isolation, identity and revocable device sessions, catalog, stock ledger with optimistic locking, atomic billing checkout with row locking, and one-time mobile snapshot ingestion.

The implementation is structured into 4 sequential milestones:
- **Milestone 1:** Backend Foundation, Database, & Identity (Tasks 1–6)
- **Milestone 2:** Catalog & Inventory Ledger (Tasks 7–10)
- **Milestone 3:** Billing & Atomic Checkout (Tasks 11–13)
- **Milestone 4:** One-Time Import & End-to-End System Verification (Tasks 14–15)

---

## 2. Directory & Component Layout

```text
backend/
├── docker-compose.yml              # PostgreSQL 17 service (port 5434:5432)
├── pyproject.toml                  # Python 3.13 dependencies & tools config
├── uv.lock                         # Pinned dependency lockfile
├── .env.example                    # Sample environment variables
├── alembic.ini                     # Alembic migration configuration
├── alembic/
│   ├── env.py                      # Async migration runner
│   └── versions/                   # Migration scripts
├── src/
│   ├── main.py                     # FastAPI application factory
│   ├── shared/                     # Shared kernel
│   │   ├── config.py               # Pydantic Settings
│   │   ├── database.py             # Async SQLAlchemy engine & session factory
│   │   ├── models.py               # Base, TimestampMixin, VersionMixin
│   │   ├── errors.py               # AppException classes & standard error envelope
│   │   ├── idempotency.py          # Idempotency middleware & persistence
│   │   ├── money.py                # Exact paise pricing parity with mobile
│   │   └── security.py             # Argon2id password hashing & JWT token handling
│   ├── identity/                   # Users, sessions, and auth
│   │   ├── models.py               # User, DeviceSession
│   │   ├── schemas.py              # Register, Login, Token, Session schemas
│   │   ├── service.py              # Auth & session lifecycle service
│   │   └── router.py               # /api/v1/auth & /api/v1/sessions
│   ├── stores/                     # Store tenancy and memberships
│   │   ├── models.py               # Store, StoreMembership
│   │   ├── schemas.py              # Store schemas
│   │   ├── dependencies.py         # Tenant context extraction (X-Store-ID)
│   │   ├── service.py              # Store query & membership validation
│   │   └── router.py               # /api/v1/stores
│   ├── catalog/                    # Products & selling options
│   │   ├── models.py               # Product, SellingOption
│   │   ├── schemas.py              # Product & SellingOption schemas
│   │   ├── service.py              # Product validation & catalog queries
│   │   └── router.py               # /api/v1/products
│   ├── inventory/                  # Stock ledger & manual adjustments
│   │   ├── models.py               # InventoryLedgerEntry
│   │   ├── schemas.py              # StockAdjustment schemas
│   │   ├── service.py              # Locked balance mutation & ledger service
│   │   └── router.py               # /api/v1/products/{id}/stock-adjustments
│   ├── billing/                    # Drafts, line snapshots, and checkout
│   │   ├── models.py               # Bill, BillLine
│   │   ├── schemas.py              # Bill & BillLine schemas
│   │   ├── service.py              # Bill lines & atomic checkout service
│   │   └── router.py               # /api/v1/bills
│   └── imports/                    # One-time mobile snapshot import
│       ├── schemas.py              # MobileSnapshot schema
│       ├── service.py              # Validating all-or-nothing import service
│       └── router.py               # /api/v1/imports/mobile-snapshot
└── tests/
    ├── conftest.py                 # Test database fixtures, client, helpers
    ├── test_health.py
    ├── test_identity.py
    ├── test_stores.py
    ├── test_catalog.py
    ├── test_inventory.py
    ├── test_billing.py
    ├── test_concurrency.py
    └── test_imports.py
```

---

## 3. Milestones and Detailed Tasks

### Milestone 1: Backend Foundation, Database, & Identity

#### Task 1: Project Scaffolding, Environment, and Tooling Baseline

**Purpose:** Initialize the Python 3.13 project in `backend/` with pinned dependencies, Docker Compose PostgreSQL 17 on port 5434, environment configuration, Ruff linter/formatter, and Mypy static typing.

**Prerequisites:**
- `uv` installed at `/home/rahul/.local/bin/uv`
- Python 3.13 installed at `/usr/local/bin/python3.13`
- Docker running

**Files:**
- Create: `store/backend/pyproject.toml`
- Create: `backend/docker-compose.yml`
- Create: `store/backend/.env.example`
- Create: `store/backend/.env`
- Create: `store/backend/src/__init__.py`

**Interfaces and invariants:**
- Dependencies: `fastapi`, `uvicorn[standard]`, `pydantic-settings`, `sqlalchemy[asyncio]>=2.0`, `psycopg[binary]>=3.1`, `alembic`, `pwdlib[argon2]`, `pyjwt[crypto]`, `pytest`, `pytest-asyncio`, `httpx`, `ruff`, `mypy`.
- Host PostgreSQL port is mapped to `5434:5432` to avoid collision with existing services on 5432/5433.

- [ ] Step 1: Create `store/backend/pyproject.toml` configuring Python >=3.13, dependencies, ruff, and mypy settings.
- [ ] Step 2: Create `backend/docker-compose.yml` defining the `postgres` service with PostgreSQL 17 image and volume.
- [ ] Step 3: Create `store/backend/.env.example` and copy to `store/backend/.env` with `DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db`.
- [ ] Step 4: Run `uv lock` and `uv sync` to generate `uv.lock` and virtual environment.
- [ ] Step 5: Start the PostgreSQL container with `docker compose up -d`.

**Acceptance criteria:**
- `uv sync` completes cleanly with 0 dependency conflicts.
- PostgreSQL 17 container is healthy and responding on port 5434.
- `ruff check .` and `mypy` run without configuration errors.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run ruff check .`
Expected: `All checks passed!`

---

#### Task 2: Shared Kernel, Configuration, Database Engine, and Errors

**Purpose:** Provide database session management, Pydantic settings, model base classes, and the standard error envelope.

**Prerequisites:** Task 1

**Files:**
- Create: `store/backend/src/shared/config.py`
- Create: `store/backend/src/shared/database.py`
- Create: `store/backend/src/shared/models.py`
- Create: `store/backend/src/shared/errors.py`
- Create: `store/backend/src/shared/money.py`
- Test: `store/backend/tests/test_money.py`

**Interfaces and invariants:**
- Standard error envelope matches spec: `{"error": {"code": "...", "message": "...", "details": {...}}}`.
- `Money` / `price_for_base_quantity` maintains exact half-up paise arithmetic parity with the Flutter MVP.

- [ ] Step 1: Implement `Settings` in `src/shared/config.py` with database URL, JWT secret key, algorithm, token expiry settings, and CORS origins.
- [ ] Step 2: Implement `get_db_session` dependency and async engine in `src/shared/database.py`.
- [ ] Step 3: Implement `Base`, `TimestampMixin`, `VersionMixin` in `src/shared/models.py`.
- [ ] Step 4: Implement `AppException` hierarchy (`NotFoundException`, `ConflictException`, `ValidationException`, `InsufficientStockException`, `UnauthorizedException`, `ForbiddenException`) in `src/shared/errors.py`.
- [ ] Step 5: Implement `price_for_base_quantity` in `src/shared/money.py` with test suite verifying Flutter exact parity.
- [ ] Step 6: Run `uv run pytest tests/test_money.py`.

**Acceptance criteria:**
- Integer paise arithmetic rounds half paise upward exactly like Flutter `priceForBaseQuantity`.
- Negative prices or quantities raise `ValidationException`.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run pytest tests/test_money.py`
Expected: `PASSED`

---

#### Task 3: Alembic Migrations Setup & Initial Foundation Schema

**Purpose:** Establish forward-only Alembic database migrations and create tables for users, stores, memberships, device sessions, and idempotency keys.

**Prerequisites:** Task 2

**Files:**
- Create: `store/backend/alembic.ini`
- Create: `store/backend/alembic/env.py`
- Create: `store/backend/alembic/script.py.mako`
- Create: `store/backend/src/identity/models.py`
- Create: `store/backend/src/stores/models.py`
- Create: `store/backend/src/shared/idempotency_models.py`
- Create: `store/backend/alembic/versions/0001_initial_identity_and_stores.py`

**Interfaces and invariants:**
- UUID primary keys for all entities.
- Non-null `store_id` on all store-scoped tables.
- E.164 unique phone numbers on `users`.
- Opaque hashed refresh tokens on `device_sessions`.

- [ ] Step 1: Initialize Alembic with async template.
- [ ] Step 2: Define SQLAlchemy models: `User`, `DeviceSession` in `src/identity/models.py`; `Store`, `StoreMembership` in `src/stores/models.py`; `IdempotencyRecord` in `src/shared/idempotency_models.py`.
- [ ] Step 3: Configure `alembic/env.py` to import `Base.metadata` and use async database connection.
- [ ] Step 4: Generate migration `0001_initial_identity_and_stores.py`.
- [ ] Step 5: Run `uv run alembic upgrade head` against PostgreSQL container.

**Acceptance criteria:**
- Migration applies cleanly to PostgreSQL with zero warnings.
- Tables `users`, `stores`, `store_memberships`, `device_sessions`, `idempotency_records` exist with appropriate indices.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run alembic upgrade head`
Expected: `Running upgrade  -> 0001_initial_identity_and_stores`

---

#### Task 4: Application Factory, Observability, Health Checks, and Error Middleware

**Purpose:** Wire the FastAPI application with request ID tracking, structured logging, health check probes (`/health/live`, `/health/ready`), and global error handling adhering to the spec envelope.

**Prerequisites:** Task 3

**Files:**
- Create: `store/backend/src/main.py`
- Test: `store/backend/tests/test_health.py`
- Create: `store/backend/tests/conftest.py`

**Interfaces and invariants:**
- `GET /health/live` returns HTTP 200 with `{"status": "live"}`.
- `GET /health/ready` validates database connectivity and returns HTTP 200 `{"status": "ready"}` or 503 if database down.
- All responses include `X-Request-ID` header.
- Uncaught exceptions return standard JSON error envelope with unique request ID.

- [ ] Step 1: Write tests in `tests/test_health.py` for `/health/live` and `/health/ready`.
- [ ] Step 2: Implement FastAPI app in `src/main.py` with custom exception handlers for `AppException` and generic exceptions.
- [ ] Step 3: Implement request ID middleware.
- [ ] Step 4: Implement health router.
- [ ] Step 5: Run tests.

**Acceptance criteria:**
- `/health/live` returns 200.
- `/health/ready` returns 200 when database connected.
- `X-Request-ID` header present on all responses.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run pytest tests/test_health.py`
Expected: `PASSED`

---

#### Task 5: Identity, Authentication, and Revocable Device Sessions

**Purpose:** Implement phone/password authentication, Argon2id hashing, JWT access tokens, rotating opaque refresh tokens, and device session revocation.

**Prerequisites:** Task 4

**Files:**
- Create: `store/backend/src/shared/security.py`
- Create: `store/backend/src/identity/schemas.py`
- Create: `store/backend/src/identity/service.py`
- Create: `store/backend/src/identity/router.py`
- Test: `store/backend/tests/test_identity.py`

**Interfaces and invariants:**
- Phone numbers normalized to E.164. Passwords must be >= 10 characters.
- Registration creates user, store, and owner membership in a single ACID transaction.
- Login issues:
  - 15-minute JWT access token (`sub=user_id`, `sid=session_id`)
  - 30-day opaque refresh token stored as SHA-256 hash.
- Refreshing rotates the token; reusing an old token revokes the entire session lineage.
- Logout revokes the specific device session.
- Owner can list and revoke other device sessions.

- [ ] Step 1: Write unit and integration tests in `tests/test_identity.py` covering registration, login, token refresh, reuse replay protection, logout, and session listing/revocation.
- [ ] Step 2: Implement Argon2id password hashing and JWT encoding/decoding in `src/shared/security.py`.
- [ ] Step 3: Implement schemas in `src/identity/schemas.py`.
- [ ] Step 4: Implement `IdentityService` with atomic registration and session rotation in `src/identity/service.py`.
- [ ] Step 5: Implement `/api/v1/auth` and `/api/v1/sessions` router.
- [ ] Step 6: Run tests and verify all pass.

**Acceptance criteria:**
- Registering with same phone returns 409 conflict.
- Reusing a previously rotated refresh token revokes that device session immediately.
- Revoked session cannot refresh or access authenticated endpoints.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run pytest tests/test_identity.py`
Expected: `PASSED`

---

#### Task 6: Tenant Isolation & Store Context Dependency

**Purpose:** Enforce tenant isolation via the `X-Store-ID` header and store membership validation.

**Prerequisites:** Task 5

**Files:**
- Create: `store/backend/src/stores/dependencies.py`
- Create: `store/backend/src/stores/schemas.py`
- Create: `store/backend/src/stores/router.py`
- Test: `store/backend/tests/test_stores.py`

**Interfaces and invariants:**
- Store-scoped endpoints require `X-Store-ID: <UUID>` header.
- Middleware / dependency loads membership, verifies user is active owner, and supplies `TenantContext` containing `store_id` and `user_id`.
- Requesting a store ID the user does not belong to returns HTTP 403 or 404 (never leaking existence).
- `GET /api/v1/stores/current` returns current store details.

- [ ] Step 1: Write tests in `tests/test_stores.py` verifying header requirement, membership verification, and cross-store isolation.
- [ ] Step 2: Implement `get_current_tenant` dependency in `src/stores/dependencies.py`.
- [ ] Step 3: Implement `GET /api/v1/stores/current` in `src/stores/router.py`.
- [ ] Step 4: Run tests.

**Acceptance criteria:**
- Missing `X-Store-ID` returns 400 or 422.
- Unauthorized store access is rejected.
- Valid store owner successfully retrieves current store representation.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run pytest tests/test_stores.py`
Expected: `PASSED`

---

### Milestone 2: Catalog & Inventory Ledger

#### Task 7: Catalog & Inventory Database Models & Migration

**Purpose:** Create database schema and Alembic migration for products, selling options, and immutable inventory ledger entries.

**Prerequisites:** Task 6

**Files:**
- Create: `store/backend/src/catalog/models.py`
- Create: `store/backend/src/inventory/models.py`
- Create: `store/backend/alembic/versions/0002_catalog_and_inventory.py`

**Interfaces and invariants:**
- `products`: `store_id`, `barcode`, `name`, `category`, `cost_price_paise`, `default_selling_price_paise`, `base_unit`, `stock_base_quantity`, `version`.
- Partial unique index on `(store_id, barcode)` where `barcode IS NOT NULL`.
- `selling_options`: `store_id`, `product_id`, `label`, `base_units_per_input_unit`, `price_paise`, `priced_base_quantity`, `sort_order`, `version`.
- `inventory_ledger_entries`: `store_id`, `product_id`, `delta_base_quantity`, `type` (`opening`, `addition`, `correction`, `sale`, `import`), `reason`, `bill_id`, `actor_user_id`, `idempotency_key`.
- Unique constraint on `(store_id, idempotency_key)`.

- [ ] Step 1: Define models in `src/catalog/models.py` and `src/inventory/models.py`.
- [ ] Step 2: Generate and review migration `0002_catalog_and_inventory.py`.
- [ ] Step 3: Run `uv run alembic upgrade head`.

**Acceptance criteria:**
- Tables and constraints created successfully on PostgreSQL.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run alembic upgrade head`
Expected: `Running upgrade 0001 -> 0002_catalog_and_inventory`

---

#### Task 8: Catalog Service, Idempotent Creation, and Optimistic Concurrency

**Purpose:** Implement product creation, cursor pagination, barcode lookup, and optimistic concurrency on edits with `If-Match`.

**Prerequisites:** Task 7

**Files:**
- Create: `store/backend/src/catalog/schemas.py`
- Create: `store/backend/src/catalog/service.py`
- Create: `store/backend/src/catalog/router.py`
- Test: `store/backend/tests/test_catalog.py`

**Interfaces and invariants:**
- `POST /api/v1/products`: Creates product + selling options atomically. Requires `Idempotency-Key`.
- `GET /api/v1/products`: Cursor-paginated listing with optional search.
- `GET /api/v1/products/{id}`: Returns product with selling options and ETag header derived from version.
- `PATCH /api/v1/products/{id}`: Requires `If-Match: "{version}"`. Rejects base unit changes if ledger entries exist. Returns 409 version conflict if version mismatch.
- `GET /api/v1/products/by-barcode/{barcode}`: Scoped barcode lookup.

- [ ] Step 1: Write tests in `tests/test_catalog.py` covering product creation, selling options, barcode uniqueness per store, ETag / If-Match version conflict, and base unit immutable check.
- [ ] Step 2: Implement schemas in `src/catalog/schemas.py`.
- [ ] Step 3: Implement `CatalogService` in `src/catalog/service.py`.
- [ ] Step 4: Implement `/api/v1/products` router.
- [ ] Step 5: Run tests.

**Acceptance criteria:**
- Duplicate barcode within same store returns 409 conflict.
- Duplicate barcode in different store succeeds (proper tenant isolation).
- Updating with stale version returns 409 `version_conflict`.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run pytest tests/test_catalog.py`
Expected: `PASSED`

---

#### Task 9: Inventory Ledger & Idempotent Stock Adjustments

**Purpose:** Implement atomic stock adjustments using `SELECT ... FOR UPDATE`, appending immutable ledger entries, and updating cached product balances.

**Prerequisites:** Task 8

**Files:**
- Create: `store/backend/src/inventory/schemas.py`
- Create: `store/backend/src/inventory/service.py`
- Create: `store/backend/src/inventory/router.py`
- Test: `store/backend/tests/test_inventory.py`

**Interfaces and invariants:**
- In one transaction:
  1. Validates store ownership.
  2. Locks product row with `SELECT ... FOR UPDATE`.
  3. Computes new balance. Rejects if balance < 0.
  4. Appends ledger entry.
  5. Updates cached `stock_base_quantity` and increments version.
- Replaying with same `Idempotency-Key` and same payload returns original result without second mutation. Reusing key with different payload returns 409 `idempotency_conflict`.

- [ ] Step 1: Write tests in `tests/test_inventory.py` for additions, positive/negative corrections, stock below zero rejection, ledger audit listing, and idempotency replay/conflict.
- [ ] Step 2: Implement schemas and `InventoryService` in `src/inventory/service.py`.
- [ ] Step 3: Implement `POST /api/v1/products/{id}/stock-adjustments` and `GET /api/v1/products/{id}/ledger`.
- [ ] Step 4: Run tests.

**Acceptance criteria:**
- Stock balance matches sum of ledger entries.
- Adjustments resulting in negative stock fail atomically without creating ledger entry.
- Retrying with same idempotency key returns original response safely.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run pytest tests/test_inventory.py`
Expected: `PASSED`

---

### Milestone 3: Billing & Atomic Checkout

#### Task 10: Billing Schema & Migration

**Purpose:** Create database tables and migration for bills and bill-line historical snapshots.

**Prerequisites:** Task 9

**Files:**
- Create: `store/backend/src/billing/models.py`
- Create: `store/backend/alembic/versions/0003_billing.py`

**Interfaces and invariants:**
- `bills`: `id`, `store_id`, `number`, `status` (`draft`, `completed`, `cancelled`), `total_paise`, `version`, `creator_user_id`, `completed_at`.
- `bill_lines`: `id`, `store_id`, `bill_id`, `product_id`, `product_name`, `selling_option_id`, `selling_option_label`, `base_units_per_input_unit`, `base_quantity`, `unit_price_paise`, `priced_base_quantity`, `line_total_paise`.

- [x] Step 1: Define models in `src/billing/models.py`.
- [x] Step 2: Generate migration `0003_billing.py`.
- [x] Step 3: Run `uv run alembic upgrade head`.

**Acceptance criteria:**
- Tables `bills` and `bill_lines` created with correct indices.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run alembic upgrade head`
Expected: `Running upgrade 0002 -> 0003_billing`

---

#### Task 11: Bill Drafts, Line Snapshots, and Cancellation

**Purpose:** Implement draft creation, line additions with historical snapshots, quantity edits, and draft cancellation.

**Prerequisites:** Task 10

**Files:**
- Create: `store/backend/src/billing/schemas.py`
- Create: `store/backend/src/billing/service.py`
- Create: `store/backend/src/billing/router.py`
- Test: `store/backend/tests/test_billing.py`

**Interfaces and invariants:**
- `POST /api/v1/bills`: Creates draft with auto-incremented store-scoped bill number.
- `POST /api/v1/bills/{id}/lines`: Adds line, snapshots product name and selling option details, recomputes line total and bill total.
- `PATCH /api/v1/bills/{id}/lines/{line_id}`: Modifies quantity; recomputes totals. Setting quantity to 0 removes line.
- `DELETE /api/v1/bills/{id}/lines/{line_id}`: Removes line.
- `POST /api/v1/bills/{id}/cancel`: Marks draft cancelled.
- Editing a product in the catalog after adding to a bill does NOT alter the historical snapshot on the bill line.

- [x] Step 1: Write tests in `tests/test_billing.py` for draft lifecycle, line snapshot immutability after catalog edits, cancellation, and exact half-up pricing parity.
- [x] Step 2: Implement schemas and `BillingService` draft methods.
- [x] Step 3: Implement draft endpoints in `src/billing/router.py`.
- [x] Step 4: Run tests.

**Acceptance criteria:**
- Editing product price or name does not alter existing draft bill lines.
- Cancelled bills reject further modifications.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run pytest tests/test_billing.py`
Expected: `PASSED`

---

#### Task 12: Atomic Checkout Service & Concurrency Row Locking

**Purpose:** Implement atomic bill completion with row locking in ascending UUID order, verifying sufficient stock, creating sale ledger entries, and preventing concurrent overselling.

**Prerequisites:** Task 11

**Files:**
- Modify: `store/backend/src/billing/service.py`
- Modify: `store/backend/src/billing/router.py`
- Test: `store/backend/tests/test_concurrency.py`

**Interfaces and invariants:**
- `POST /api/v1/bills/{id}/complete`:
  1. Locks bill row (`SELECT ... FOR UPDATE`). Confirms bill is non-empty draft.
  2. Aggregates required quantity by product ID.
  3. Locks product rows in ascending UUID order to avoid deadlocks (`SELECT ... FOR UPDATE`).
  4. Validates every product has `stock_base_quantity >= required_quantity`.
  5. Inserts sale ledger entries (`type='sale'`, `bill_id=bill.id`).
  6. Deducts `stock_base_quantity`.
  7. Sets `status='completed'`, `completed_at=now()`, and stores idempotent response.
- Any failure rolls back every operation.
- Replaying completion with same idempotency key returns completed bill without double deduction.
- Two concurrent checkouts competing for the same stock cannot both succeed.

- [x] Step 1: Write concurrency tests in `tests/test_concurrency.py` using `asyncio.gather` for competing checkouts and deadlock prevention.
- [x] Step 2: Implement `complete_bill` in `BillingService` following the exact row-locking sequence.
- [x] Step 3: Implement endpoint `POST /api/v1/bills/{id}/complete`.
- [x] Step 4: Run tests and verify concurrent checkout safety.

**Acceptance criteria:**
- When stock is 1 and two concurrent bills attempt to buy 1, exactly one succeeds and the other receives 409/422 `insufficient_stock`.
- The product stock balance ends at 0, with exactly one sale ledger entry created.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run pytest tests/test_concurrency.py`
Expected: `PASSED`

---

### Milestone 4: One-Time Import & End-to-End System Verification

#### Task 13: One-Time Mobile Snapshot Import

**Purpose:** Implement all-or-nothing one-time ingestion of existing Drift records into a new, empty store.

**Prerequisites:** Task 12

**Files:**
- Create: `store/backend/src/imports/schemas.py`
- Create: `store/backend/src/imports/service.py`
- Create: `store/backend/src/imports/router.py`
- Test: `store/backend/tests/test_imports.py`

**Interfaces and invariants:**
- `POST /api/v1/imports/mobile-snapshot`:
  - Validates target store contains zero catalog, inventory, or billing records. If not empty, returns 409 `store_not_empty`.
  - Validates entire payload: products, selling options, ledger entries, bills, bill lines.
  - Recomputes and validates stock balances and bill totals.
  - Inserts all entities with their existing client UUIDs in a single ACID transaction.
  - Replaying with the same import ID returns the original response.

- [x] Step 1: Write tests in `tests/test_imports.py` for valid snapshot import, non-empty store rejection, invalid payload rollback, and replay idempotency.
- [x] Step 2: Implement schemas and `ImportService` in `src/imports/service.py`.
- [x] Step 3: Implement router in `src/imports/router.py`.
- [x] Step 4: Run tests.

**Acceptance criteria:**
- Valid Drift snapshot imports cleanly into empty store.
- Products, options, ledger, and bills are fully queryable after import.
- Replaying the same import ID is idempotent.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run pytest tests/test_imports.py`
Expected: `PASSED`

---

#### Task 14: Full Suite Linting, Formatting, Typing, and Acceptance Verification

**Purpose:** Execute the complete end-to-end verification suite ensuring Ruff, Mypy, and Pytest pass cleanly with 100% adherence to acceptance criteria.

**Prerequisites:** Tasks 1–13

**Files:**
- Test: Full test suite in `store/backend/tests/`

- [x] Step 1: Run `uv run ruff format --check .` and `uv run ruff check .`.
- [x] Step 2: Run `uv run mypy src`.
- [x] Step 3: Run `uv run pytest -v`.
- [x] Step 4: Record results in progress record.

**Acceptance criteria:**
- 0 lint or formatting errors.
- 0 type errors.
- All tests pass against PostgreSQL 17.

**Verification:**
Run: `cd /home/rahul/some-shit/backend && /home/rahul/.local/bin/uv run pytest -v`
Expected: `All tests passed`
