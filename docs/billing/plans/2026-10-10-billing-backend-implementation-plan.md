# Billing Backend Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Extend the PostgreSQL/FastAPI backend with recent named draft bills and atomic Cash, UPI, and Credit settlement APIs required by the approved Billing experience.

**Architecture:** Preserve the existing `Bill` aggregate, permissions, idempotency engine, optimistic concurrency, and inventory ledger. Add focused customer and payment-profile modules, keep settlement attached to Billing, and move the checkout transaction into `CheckoutService` so `BillingService` remains responsible for draft lifecycle and lines.

**Tech Stack:** Python 3.13, FastAPI, Pydantic 2, SQLAlchemy 2 async, PostgreSQL, Alembic, Pytest/HTTPX, Ruff, strict Mypy.

**Spec:** [Billing backend implementation specification](../specs/2026-10-10-billing-backend-implementation-spec.md)

**Status:** Drafted for review; execute only after the backend specification and this plan are approved.

## Global Constraints

- Work only in `/home/rahul/some-shit/backend`; documentation updates belong in `/home/rahul/some-shit/docs`.
- Verify the backend baseline before edits; this plan observed clean commit `75aaa03` on 2026-10-10.
- Use a feature worktree at execution time via `superpowers:using-git-worktrees`; do not implement on an unrelated dirty branch.
- PostgreSQL remains authoritative; no offline mutation store or sync queue.
- Store money as nonnegative integer paise and inventory as integer base units.
- Every query for a tenant-owned entity includes `store_id`; cross-store UUIDs return 404.
- New mutations use `Idempotency-Key`, canonical request hashes, and `If-Match` where specified.
- Preserve lock order: bill, customer advisory lock, products sorted by UUID.
- No helper inside checkout commits independently; checkout has one final commit.
- Do not log raw checkout bodies, phone numbers, Firebase tokens, or UPI configuration.
- Remove `/api/v1/bills/{bill_id}/complete` when `/checkout` is introduced; do not retain a settlement-bypassing compatibility route.
- Do not implement provider-verified UPI, refunds, split payments, Credit repayment, receipts, customer-directory search, product-image delivery, or offline checkout.
- The Firebase emulator smoke test may remain opt-in/skipped; all other gates must pass.

## File Map

**Create:**

- `store/backend/src/customers/__init__.py`
- `store/backend/src/customers/models.py`
- `store/backend/src/customers/schemas.py`
- `store/backend/src/customers/service.py`
- `store/backend/src/customers/router.py`
- `store/backend/src/payments/__init__.py`
- `store/backend/src/payments/models.py`
- `store/backend/src/payments/schemas.py`
- `store/backend/src/payments/service.py`
- `store/backend/src/payments/router.py`
- `store/backend/src/billing/checkout_service.py`
- `store/backend/alembic/versions/f4c8a21d9b70_billing_workspace_and_settlement.py`
- `store/backend/tests/test_billing_workspace.py`
- `store/backend/tests/test_customers.py`
- `store/backend/tests/test_payment_profile.py`
- `store/backend/tests/test_checkout.py`
- `store/backend/tests/test_checkout_concurrency.py`

**Modify:**

- `store/backend/src/billing/models.py`
- `store/backend/src/billing/schemas.py`
- `store/backend/src/billing/service.py`
- `store/backend/src/billing/router.py`
- `store/backend/src/shared/errors.py`
- `store/backend/src/main.py`
- `store/backend/alembic/env.py`
- `store/backend/tests/conftest.py`
- `store/backend/tests/test_billing.py`
- `store/backend/tests/test_migrations.py`
- `store/backend/tests/test_store_access_and_rbac.py`
- `store/backend/README.md`
- `docs/PROJECT_PROGRESS.md`

## Review Focus

- Two draft bills with the same `updated_at` must each appear exactly once across cursor pages; Task 2 adds this test.
- Two concurrent first checkouts for the same store/phone must produce one customer without breaking either transaction; Task 7 adds this test.
- A timeout replay with the same idempotency key must return the original settlement without a second stock deduction; Task 6 adds this test.
- A failure after ledger rows are staged must roll back customer, stock, ledger, settlement, and bill status together; Task 8 adds this test.
- A user from another store must learn nothing from bill, customer, profile, or checkout UUIDs; Tasks 2, 3, 4, and 8 add route-level isolation tests.

---

### Task 1: Add the Billing Workspace and Settlement Schema

**Purpose:** Introduce the additive database structure without changing endpoint behavior.

**Prerequisites:** Clean feature worktree; PostgreSQL container available; current migrations upgraded through `d1e4c82b09a1`.

**Files:**

- Create: `src/customers/__init__.py`
- Create: `src/customers/models.py`
- Create: `src/payments/__init__.py`
- Create: `src/payments/models.py`
- Create: `alembic/versions/f4c8a21d9b70_billing_workspace_and_settlement.py`
- Modify: `src/billing/models.py`
- Modify: `alembic/env.py`
- Test: `tests/test_migrations.py`

**Interfaces:**

- Consumes: `Base`, `UUIDPrimaryKeyMixin`, `TimestampMixin`, `VersionMixin`, and existing `Bill`.
- Produces: `Customer`, `StorePaymentProfile`, `BillSettlement`, `Bill.display_name`, `Bill.settlement`.
- Preserves: Existing rows, bill numbers, statuses, lines, imports, and completed bills without settlements.

- [x] **Step 1: Write failing metadata and migration tests**

Add assertions that metadata exposes the new tables, column, uniqueness, and compound index:

```python
from src.billing.models import Bill, BillSettlement
from src.customers.models import Customer
from src.payments.models import StorePaymentProfile


def test_billing_settlement_metadata_is_registered() -> None:
    assert "display_name" in Bill.__table__.columns
    assert Customer.__tablename__ == "customers"
    assert StorePaymentProfile.__tablename__ == "store_payment_profiles"
    assert BillSettlement.__tablename__ == "bill_settlements"
    assert BillSettlement.__table__.columns["bill_id"].unique is True
    assert "ix_bills_store_status_updated_id" in {
        index.name for index in Bill.__table__.indexes
    }
```

Extend the downgrade safety test to insert one settlement, run downgrade, and assert a clear database exception rather than silent deletion.

- [x] **Step 2: Run the focused tests and confirm failure**

Run:

```bash
cd /home/rahul/some-shit/backend
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -p asyncio -p anyio tests/test_migrations.py -v
```

Expected: FAIL because the new models and migration do not exist.

- [x] **Step 3: Implement models and relationships**

Use these model shapes:

```python
class Customer(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "customers"
    __table_args__ = (
        UniqueConstraint("store_id", "phone_number", name="uq_customers_store_phone"),
    )
    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("stores.id", ondelete="CASCADE"), nullable=False
    )
    phone_number: Mapped[str] = mapped_column(String(16), nullable=False)
    display_name: Mapped[str] = mapped_column(String(120), nullable=False)
```

```python
class StorePaymentProfile(Base, TimestampMixin, VersionMixin):
    __tablename__ = "store_payment_profiles"
    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("stores.id", ondelete="CASCADE"), primary_key=True
    )
    upi_vpa: Mapped[str | None] = mapped_column(String(255), nullable=True)
    upi_payee_name: Mapped[str | None] = mapped_column(String(80), nullable=True)
```

Add `BillSettlement` fields and the method-specific PostgreSQL checks exactly as specified. Add `display_name = mapped_column(String(80), nullable=True)` and a scalar `settlement` relationship to `Bill`.

- [x] **Step 4: Generate and harden the migration**

Run:

```bash
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/alembic revision --autogenerate --rev-id f4c8a21d9b70 -m "billing workspace and settlement"
```

Edit the generated revision so upgrade is additive and downgrade begins with a PostgreSQL `DO` block that raises when any new business table contains rows. Downgrade then drops only new tables/index/column in reverse dependency order.

Import `src.customers.models` and `src.payments.models` in `alembic/env.py`.

- [x] **Step 5: Run migration and focused tests**

Run:

```bash
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/alembic upgrade head
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/alembic check
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -p asyncio -p anyio tests/test_migrations.py -v
```

Expected: upgrade succeeds, `alembic check` reports no new operations, and migration tests pass.

- [x] **Step 6: Commit**

```bash
git add src/billing/models.py src/customers src/payments/models.py src/payments/__init__.py alembic/env.py alembic/versions tests/test_migrations.py
git commit -m "feat: add billing settlement schema"
```

**Acceptance criteria:** Existing data survives upgrade; new database checks reject invalid settlement rows; populated new tables prevent downgrade; empty schema can downgrade and re-upgrade.

---

### Task 2: Implement Named Drafts and Stable Recency Pagination

**Purpose:** Give Billing Mode server-owned bill names and deterministic recent-draft ordering.

**Prerequisites:** Task 1.

**Files:**

- Create: `tests/test_billing_workspace.py`
- Modify: `src/billing/schemas.py`
- Modify: `src/billing/service.py`
- Modify: `src/billing/router.py`
- Modify: `src/shared/errors.py`

**Interfaces:**

- Consumes: `Bill.display_name`, `ScopedIdempotency`, `canonical_request_hash()`.
- Produces: `UpdateBillRequest`, `PATCH /api/v1/bills/{bill_id}`, `sort=updated_at_desc`, opaque cursor helpers.
- Preserves: Numeric `number_desc` cursor compatibility and all existing line endpoints.

- [x] **Step 1: Write failing route tests**

Cover trim, clear, version increment, `updated_at`, stale version, non-draft rejection, idempotent replay, cross-store 404, invalid cursor, and equal-timestamp keyset pagination. Representative assertions:

```python
rename = await client.patch(
    f"/api/v1/bills/{bill_id}",
    headers={**headers, "If-Match": '"1"', "Idempotency-Key": key},
    json={"display_name": "  Ramesh  "},
)
assert rename.status_code == 200
assert rename.json()["display_name"] == "Ramesh"
assert rename.json()["version"] == 2
assert rename.headers["etag"] == '"2"'
```

```python
page = await client.get(
    "/api/v1/bills?status=draft&sort=updated_at_desc&limit=2",
    headers=headers,
)
assert [item["id"] for item in page.json()["items"]] == expected_first_page
cursor = page.json()["next_cursor"]
next_page = await client.get(
    f"/api/v1/bills?status=draft&sort=updated_at_desc&limit=2&cursor={cursor}",
    headers=headers,
)
assert set(first_ids).isdisjoint(item["id"] for item in next_page.json()["items"])
```

- [x] **Step 2: Confirm focused failure**

Run the new file with the direct Pytest command from Task 1.

Expected: FAIL with missing `display_name`, unsupported sort, and 405 on bill PATCH.

- [x] **Step 3: Add schemas and cursor helpers**

Add:

```python
class UpdateBillRequest(BaseModel):
    display_name: str | None = Field(max_length=80)
```

Implement `_encode_updated_cursor(updated_at: datetime, bill_id: UUID) -> str` and `_decode_updated_cursor(cursor: str) -> tuple[datetime, UUID]` using compact JSON and URL-safe base64 without padding. Decoding any malformed or sort-incompatible token raises:

```python
ValidationException("Invalid billing cursor", code="invalid_cursor")
```

- [x] **Step 4: Implement service and route behavior**

Add `BillingService.update_draft(...)` with the same claim-lock-version-update-complete-commit sequence as line mutations. For recency sorting use:

```python
stmt = stmt.order_by(Bill.updated_at.desc(), Bill.id.desc())
if decoded_cursor:
    cursor_time, cursor_id = decoded_cursor
    stmt = stmt.where(tuple_(Bill.updated_at, Bill.id) < (cursor_time, cursor_id))
```

Expose `sort: Literal["number_desc", "updated_at_desc"] = "number_desc"` in the list route and include `display_name` in `_to_bill_response()`.

- [x] **Step 5: Run focused and billing regression tests**

```bash
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -p asyncio -p anyio tests/test_billing_workspace.py tests/test_billing.py tests/test_mutation_safety.py -v
```

Expected: all selected tests pass.

- [x] **Step 6: Commit**

```bash
git add src/billing/schemas.py src/billing/service.py src/billing/router.py src/shared/errors.py tests/test_billing_workspace.py
git commit -m "feat: add named recent draft bills"
```

**Acceptance criteria:** Draft names are versioned/idempotent/store-scoped; equal timestamps paginate without omissions or duplicates; the old list contract still works.

---

### Task 3: Add Store-Scoped Customer Lookup and Checkout Upsert

**Purpose:** Provide safe exact lookup and a reusable transaction-local customer upsert.

**Prerequisites:** Task 1.

**Files:**

- Create: `src/customers/schemas.py`
- Create: `src/customers/service.py`
- Create: `src/customers/router.py`
- Create: `tests/test_customers.py`
- Modify: `src/main.py`
- Modify: `src/shared/errors.py`

**Interfaces:**

- Consumes: `Customer`, `normalize_phone_number()`, `acquire_text_advisory_locks()`.
- Produces: `CustomerInput`, `CustomerResponse`, `CustomerService.upsert_for_checkout()`, lookup route.
- Preserves: The caller owns commit/rollback for checkout upsert.

- [x] **Step 1: Write failing lookup and unit-of-work tests**

Test normalized Indian input, explicit E.164, missing customer code, cross-store isolation, same phone across stores, name update, and absence of helper commits.

```python
lookup = await client.get(
    "/api/v1/customers/lookup?phone_number=9876543210",
    headers=headers,
)
assert lookup.status_code == 200
assert lookup.json()["phone_number"] == "+919876543210"
```

Patch `AsyncSession.commit` in the helper unit test and assert it was never awaited.

- [x] **Step 2: Confirm failure**

Run `tests/test_customers.py` with the direct PostgreSQL Pytest command.

Expected: import or 404 route failures.

- [x] **Step 3: Implement schemas, errors, and service**

Define `CustomerInput` and `CustomerResponse`. Add `CustomerNotFoundException(code="customer_not_found")` and `CustomerPhoneConflictException(code="customer_phone_conflict")`.

Implement exact lookup by normalized phone and tenant store. Implement the specified `upsert_for_checkout()` signature, advisory lock key, trimmed name update, `flush()`, and no commit.

- [x] **Step 4: Register the router and run tests**

Register `customers_router` in `src/main.py`. Run:

```bash
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -p asyncio -p anyio tests/test_customers.py tests/test_identity.py -v
```

Expected: customer and identity regressions pass.

- [x] **Step 5: Commit**

```bash
git add src/customers src/shared/errors.py src/main.py tests/test_customers.py
git commit -m "feat: add checkout customer lookup"
```

**Acceptance criteria:** Lookup never crosses stores; phone normalization is shared; checkout helper serializes same-store phone changes and never commits independently.

---

### Task 4: Implement Versioned Store UPI Profile

**Purpose:** Give checkout a store-owned, owner-managed UPI destination.

**Prerequisites:** Task 1.

**Files:**

- Create: `src/payments/schemas.py`
- Create: `src/payments/service.py`
- Create: `src/payments/router.py`
- Create: `tests/test_payment_profile.py`
- Modify: `src/main.py`
- Modify: `src/stores/dependencies.py` only if an explicit owner dependency is not already available

**Interfaces:**

- Consumes: `StorePaymentProfile`, tenant membership ownership, `ScopedIdempotency`.
- Produces: `GET/PUT /api/v1/store-payment-profile`, `PaymentProfileResponse`.
- Preserves: Profile reads for `billing.complete`; writes for active owner only.

- [x] **Step 1: Write failing API tests**

Test absent response/version 0, owner create with `If-Match: "0"`, replay, update, clear, stale version, partial configuration, invalid VPA, non-owner denial, and tenant isolation.

```python
empty = await client.get("/api/v1/store-payment-profile", headers=headers)
assert empty.json() == {
    "upi_vpa": None,
    "upi_payee_name": None,
    "version": 0,
}
```

- [x] **Step 2: Confirm failure**

Run `tests/test_payment_profile.py`.

Expected: route not found.

- [x] **Step 3: Implement validation and service**

Use one anchored full-match pattern for allowed VPA characters and an after-validator enforcing both-null or both-present. The create path locks the store row and requires expected version 0. The update path locks the profile and requires its current version. Both paths use canonical hash body plus precondition.

- [x] **Step 4: Register route and run permission regressions**

```bash
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -p asyncio -p anyio tests/test_payment_profile.py tests/test_store_access_and_rbac.py -v
```

Expected: selected tests pass and non-owner receives 403.

- [x] **Step 5: Commit**

```bash
git add src/payments src/main.py src/stores/dependencies.py tests/test_payment_profile.py
git commit -m "feat: add store UPI payment profile"
```

**Acceptance criteria:** Missing configuration is a safe 200 read; writes are versioned and idempotent; profile shape is validated; only the active owner can change it.

---

### Task 5: Add Checkout Schemas and Expanded Bill Responses

**Purpose:** Establish typed method-specific payloads before implementing financial mutation.

**Prerequisites:** Tasks 1, 3, and 4.

**Files:**

- Modify: `src/billing/schemas.py`
- Modify: `src/billing/service.py`
- Create: `tests/test_checkout.py`
- Modify: `tests/test_billing.py`

**Interfaces:**

- Consumes: `CustomerInput`, `CustomerResponse`, settlement model.
- Produces: `CheckoutRequest` discriminated union and `BillSettlementResponse`; expanded `BillResponse`.
- Preserves: Draft and legacy completed responses serialize null customer/settlement.

- [x] **Step 1: Write failing schema and serialization tests**

Assert valid Cash/UPI/Credit parsing, method-inapplicable field rejection, amount/note/reference bounds, draft nulls, and legacy-completed null settlement.

```python
request = CheckoutRequestAdapter.validate_python(
    {"method": "cash", "amount_tendered_paise": 50000, "customer": None}
)
assert request.method == "cash"
```

```python
with pytest.raises(ValidationError):
    CheckoutRequestAdapter.validate_python(
        {"method": "cash", "amount_tendered_paise": 50000, "upi_reference": "wrong"}
    )
```

- [x] **Step 2: Confirm failure**

Run `tests/test_checkout.py` and the existing billing test.

Expected: missing schema types and response fields.

- [x] **Step 3: Implement exact schemas**

Use `Annotated[CashCheckoutRequest | UpiCheckoutRequest | CreditCheckoutRequest, Field(discriminator="method")]` and a `TypeAdapter` for direct schema tests. Set every method model to `ConfigDict(extra="forbid")`.

Add response conversion that reads the scalar settlement and its optional customer without lazy-loading during serialization. Billing queries that return expanded responses must eager-load `Bill.settlement` and `BillSettlement.customer`.

- [x] **Step 4: Run focused regressions**

```bash
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -p asyncio -p anyio tests/test_checkout.py tests/test_billing.py tests/test_imports.py -v
```

Expected: all selected tests pass; snapshots remain compatible.

- [x] **Step 5: Commit**

```bash
git add src/billing/schemas.py src/billing/service.py tests/test_checkout.py tests/test_billing.py
git commit -m "feat: define typed billing checkout contracts"
```

**Acceptance criteria:** Invalid cross-method payloads fail before service execution; old bills remain readable; no response triggers async lazy-load errors.

---

### Task 6: Implement Atomic Cash Checkout

**Purpose:** Prove the transaction engine with the simplest paid method before adding branches.

**Prerequisites:** Tasks 1, 3, and 5.

**Files:**

- Create: `src/billing/checkout_service.py`
- Modify: `src/billing/router.py`
- Modify: `src/shared/errors.py`
- Modify: `tests/test_checkout.py`
- Modify: `tests/conftest.py` if cleanup requires explicit new-table order

**Interfaces:**

- Consumes: Cash request, `CustomerService.upsert_for_checkout()`, existing price/stock/ledger logic.
- Produces: `CheckoutService.checkout()`, `POST /api/v1/bills/{bill_id}/checkout` Cash behavior.
- Preserves: One transaction, one settlement, one stock deduction, same idempotent response.

- [x] **Step 1: Write failing Cash integration tests**

Cover exact tender, change, too-low tender, empty bill, optional customer, stale version, insufficient stock, cancelled/completed bill, store isolation, successful replay, and a different-key second attempt.

```python
checkout = await client.post(
    f"/api/v1/bills/{bill_id}/checkout",
    headers={**headers, "If-Match": '"2"', "Idempotency-Key": key},
    json={"method": "cash", "amount_tendered_paise": 50000, "customer": None},
)
assert checkout.status_code == 200
assert checkout.json()["settlement"]["method"] == "cash"
assert checkout.json()["settlement"]["change_due_paise"] == 5000
```

Verify product stock and sale-ledger count after replay remain unchanged from the first success.

- [x] **Step 2: Confirm failure**

Run the Cash subset:

```bash
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -p asyncio -p anyio tests/test_checkout.py -k cash -v
```

Expected: 404 for checkout route.

- [x] **Step 3: Implement shared checkout transaction and Cash branch**

Implement `CheckoutService.checkout(db, tenant, bill_id, request, expected_version, idempotency_key)`. Claim idempotency before row locks. Lock and validate bill. Aggregate quantities by product, lock products sorted by UUID, validate every balance, then mutate stock and add ledger rows. Create Cash settlement, complete bill, build response, complete idempotency, and commit once.

Do not call the existing `complete_bill()` because it commits and cannot create settlement/customer atomically.

- [x] **Step 4: Expose route and run Cash tests**

Add the checkout route with `billing.complete`, `If-Match`, and idempotency dependencies. Run Cash tests plus inventory and mutation-safety regressions.

Expected: all pass.

- [x] **Step 5: Commit**

```bash
git add src/billing/checkout_service.py src/billing/router.py src/shared/errors.py tests/test_checkout.py tests/conftest.py
git commit -m "feat: add atomic cash checkout"
```

**Acceptance criteria:** Cash checkout commits settlement, stock, ledger, bill, optional customer, and idempotency together; replay cannot duplicate any effect.

---

### Task 7: Add UPI and Credit Checkout Branches

**Purpose:** Complete all approved settlement methods without weakening the shared transaction.

**Prerequisites:** Tasks 4 and 6.

**Files:**

- Modify: `src/billing/checkout_service.py`
- Modify: `src/shared/errors.py`
- Modify: `tests/test_checkout.py`
- Create: `tests/test_checkout_concurrency.py`

**Interfaces:**

- Consumes: Payment profile, UPI request, Credit request, customer upsert.
- Produces: Paid manual-UPI and outstanding-Credit settlements.
- Preserves: Cash behavior and common transaction/lock order.

- [x] **Step 1: Write failing UPI tests**

Cover configured and unconfigured profile, manual confirmation, persisted stable reference, optional customer, invalid extra fields, replay, and cross-store profile isolation.

- [x] **Step 2: Write failing Credit tests**

Cover required customer, new and existing customer, name update, same phone in two stores, due date today/future/past, blank-note normalization, outstanding status, and zero tender/change.

- [x] **Step 3: Write failing concurrent customer test**

Use two independent sessions and simultaneous checkout requests for two bills in the same store with the same phone. Assert both requests complete according to bill state, exactly one customer exists, and each completed bill references that customer. Do not share one `AsyncSession` across concurrent tasks.

- [x] **Step 4: Confirm failures**

Run:

```bash
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -p asyncio -p anyio tests/test_checkout.py -k "upi or credit" -v
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -p asyncio -p anyio tests/test_checkout_concurrency.py -k customer -v
```

Expected: service rejects unsupported branches.

- [x] **Step 5: Implement both branches**

UPI reads the store profile before customer/product locks, requires both configured values, trims reference, and records manual confirmation. Credit validates `due_date >= datetime.now(ZoneInfo("Asia/Kolkata")).date()`, normalizes note, calls customer upsert, and creates outstanding settlement. Cash and UPI call customer upsert only when optional customer input is present.

- [x] **Step 6: Run all checkout tests**

Run both checkout test files.

Expected: all method and customer concurrency tests pass.

- [x] **Step 7: Commit**

```bash
git add src/billing/checkout_service.py src/shared/errors.py tests/test_checkout.py tests/test_checkout_concurrency.py
git commit -m "feat: add UPI and credit checkout"
```

**Acceptance criteria:** All method invariants match database checks; UPI cannot complete without configuration; Credit is always outstanding and customer-bound; concurrent same-phone creation remains unique.

---

### Task 8: Remove Legacy Completion and Prove Atomic Failure Safety

**Purpose:** Close the bypass route and verify the financial transaction under concurrency and injected failures.

**Prerequisites:** Tasks 6 and 7.

**Files:**

- Modify: `src/billing/router.py`
- Modify: `src/billing/service.py`
- Modify: `tests/test_billing.py`
- Modify: `tests/test_checkout_concurrency.py`
- Modify: `tests/test_store_access_and_rbac.py`

**Interfaces:**

- Consumes: Final checkout endpoint.
- Produces: No public settlement-bypassing completion operation.
- Preserves: Historical bill reads and draft cancellation.

- [x] **Step 1: Replace legacy lifecycle tests with checkout**

Update `tests/test_billing.py` so completion uses Cash checkout and asserts settlement. Add:

```python
legacy = await client.post(
    f"/api/v1/bills/{bill_id}/complete",
    headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
)
assert legacy.status_code == 404
```

- [x] **Step 2: Add concurrent same-bill checkout test**

Submit two independent requests with different idempotency keys and the same version. Assert exactly one 200, the other 409, one settlement row, one set of ledger rows, and one stock decrement.

- [x] **Step 3: Add injected rollback test**

Inject an exception after ledger rows and settlement are flushed but before idempotency completion. After rollback assert:

```python
assert bill.status == "draft"
assert settlement_count == 0
assert sale_ledger_count == 0
assert product.stock_base_quantity == original_stock
assert customer_count == original_customer_count
```

Retry with the same request/key in a fresh transaction and assert it succeeds once.

- [x] **Step 4: Remove the legacy route and service method**

Delete the router function and `BillingService.complete_bill()`. Remove imports and tests that directly depend on it. Do not replace it with a deprecated alias.

- [x] **Step 5: Run concurrency, RBAC, and billing tests**

```bash
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -p asyncio -p anyio tests/test_checkout_concurrency.py tests/test_billing.py tests/test_store_access_and_rbac.py tests/test_mutation_safety.py -v
```

Expected: all pass; legacy route returns 404.

- [x] **Step 6: Commit**

```bash
git add src/billing/router.py src/billing/service.py tests/test_billing.py tests/test_checkout_concurrency.py tests/test_store_access_and_rbac.py
git commit -m "refactor: require settlement-aware checkout"
```

**Acceptance criteria:** No endpoint can complete a new bill without settlement; concurrent and failed checkouts cannot partially mutate stock or financial state.

---

### Task 9: Complete Verification, API Documentation, and Handoff

**Purpose:** Produce reproducible evidence and leave the backend ready for Flutter integration.

**Prerequisites:** Tasks 1–8.

**Files:**

- Modify: `store/backend/README.md`
- Modify: `docs/PROJECT_PROGRESS.md`
- Modify: this plan only to mark completed checkboxes during execution

**Interfaces:**

- Consumes: Final backend behavior and test output.
- Produces: Verified handoff with routes, configuration, commands, commit, and known deferred work.
- Preserves: Canonical documentation remains under `/home/rahul/some-shit/docs`.

- [x] **Step 1: Update backend API documentation**

Document draft list sort/cursor, bill rename, customer lookup, profile read/update, checkout payloads, ETags, permissions, domain errors, and removal of `/complete`. Do not copy the entire design narrative into the README; link the canonical spec.

- [x] **Step 2: Run format repair once**

```bash
cd /home/rahul/some-shit/backend
.venv/bin/ruff format src tests
.venv/bin/ruff check --fix src tests
```

Expected: commands complete without unresolved lint errors.

- [x] **Step 3: Run the full verification gate**

```bash
./scripts/run_tests.sh
```

Expected:

- PostgreSQL healthy and test database available;
- Alembic upgrade succeeds;
- `alembic check` reports no generated changes;
- Ruff format/check pass;
- strict Mypy reports zero errors;
- all non-opt-in Pytest tests pass;
- Firebase emulator smoke may be skipped.

- [x] **Step 4: Inspect the final change set**

```bash
git status --short
git diff --check
git diff --stat
```

Expected: only in-scope backend files are changed, no whitespace errors, and no `.env`, credentials, caches, or generated database files are staged.

- [x] **Step 5: Update the canonical progress handoff**

Record:

- implementation commit SHA;
- migration revision;
- exact verification command and test counts;
- legacy route removal;
- routes ready for Flutter;
- Firebase emulator smoke status;
- deferred PSP verification, repayments, receipts, images, and offline sync;
- next action: create/execute the Flutter Billing implementation plan.

- [x] **Step 6: Commit documentation and final integration changes**

```bash
git add README.md
git commit -m "docs: document billing checkout API"
```

Commit canonical docs from the docs repository separately:

```bash
git -C /home/rahul/some-shit/docs add PROJECT_PROGRESS.md billing
git -C /home/rahul/some-shit/docs commit -m "docs: record billing backend implementation"
```

**Acceptance criteria:** Full gate passes; README and progress handoff agree with verified behavior; a Flutter agent can identify every required endpoint and error without chat history.

---

## Final Execution Gate

Do not begin backend coding solely because this plan exists. Confirm the spec and plan with the user, then execute with `superpowers:subagent-driven-development` or `superpowers:executing-plans` in an isolated worktree.
