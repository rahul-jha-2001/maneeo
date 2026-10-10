# Billing Backend Implementation Specification

> **Status:** Ready for review; implementation is not authorized  
> **Date:** 2026-10-10  
> **Target repository:** `/home/rahul/some-shit/backend`  
> **Observed backend baseline:** commit `75aaa03`; verify again before implementation  
> **Coding authorization:** Not granted by this document

## 1. Reading Order

An implementing agent reads these documents in order:

1. [Billing Workspace, Checkout, and Settlement Design](2026-10-10-billing-checkout-and-settlement-design.md)
2. This backend implementation specification.
3. [Billing Backend Implementation Plan](../plans/2026-10-10-billing-backend-implementation-plan.md)
4. [Project progress](../../PROJECT_PROGRESS.md)

The product design is authoritative for user-visible behavior. This document is authoritative for backend structures and interfaces. The implementation plan is authoritative for task order and verification.

## 2. Goal and Boundaries

Extend the current FastAPI/PostgreSQL billing subsystem so that the Flutter app can:

- name and retrieve multiple draft bills in stable recent-activity order;
- preserve current barcode lookup, product search, line mutation, optimistic concurrency, idempotency, and tenant isolation;
- configure a store UPI payee profile;
- look up or create store-scoped customers during checkout; and
- atomically complete a bill with exactly one Cash, manually confirmed UPI, or Credit settlement.

The PostgreSQL backend remains authoritative. No offline mutation queue, payment-provider callback, split payment, repayment collection, refund, receipt delivery, or product-image upload is introduced.

## 3. Existing Capabilities to Preserve

The current backend already provides:

- `Bill`, `BillLine`, store-scoped bill numbering, draft lifecycle, and line snapshots;
- `POST /api/v1/bills`, list/get, line add/update/delete, cancel, and legacy complete;
- `Product` and `SellingOption`, exact barcode lookup, partial-name search, and versioned product updates;
- integer-paise money and integer base-unit quantities;
- scoped idempotency with canonical request hashing;
- `If-Match` optimistic concurrency;
- PostgreSQL row locking and atomic inventory ledger mutations;
- Firebase authentication, active-store context, additive permissions, and tenant isolation; and
- Ruff, strict Mypy, Pytest, Alembic model synchronization, and PostgreSQL-backed integration tests.

Do not duplicate these mechanisms. New mutations use the same idempotency, request-hash, version, permission, and error conventions.

## 4. Module and File Design

### Existing modules changed

| File | Responsibility after this work |
|---|---|
| `src/billing/models.py` | `Bill`, `BillLine`, and one-to-one `BillSettlement` |
| `src/billing/schemas.py` | Bill, settlement, workspace, and checkout request/response contracts |
| `src/billing/service.py` | Draft creation/list/get/name, line mutations, cancellation; no checkout transaction |
| `src/billing/checkout_service.py` | Atomic Cash, UPI, and Credit checkout transaction |
| `src/billing/router.py` | Workspace and checkout routes; no settlement-bypassing route |
| `src/main.py` | Register customer and payment-profile routers |
| `alembic/env.py` | Import all new model modules for metadata discovery |

### New focused modules

| File | Responsibility |
|---|---|
| `src/customers/models.py` | Store-owned `Customer` persistence |
| `src/customers/schemas.py` | Customer input and safe response contracts |
| `src/customers/service.py` | Exact store-scoped lookup and transactional checkout upsert helper |
| `src/customers/router.py` | Exact lookup endpoint only |
| `src/payments/models.py` | Store-owned `StorePaymentProfile` persistence |
| `src/payments/schemas.py` | Safe profile read/update contracts and VPA validation |
| `src/payments/service.py` | Versioned profile read/update |
| `src/payments/router.py` | Profile GET/PUT endpoints |

Create empty `__init__.py` files in both new packages. Do not create generic repository, unit-of-work, or event-bus abstractions.

## 5. Data Design

### 5.1 Bill additions

Add to `bills`:

| Column | Type | Rules |
|---|---|---|
| `display_name` | `VARCHAR(80)` nullable | Trimmed; blank input becomes null; not unique |

Add index:

```text
ix_bills_store_status_updated_id
(store_id, status, updated_at DESC, id DESC)
```

`updated_at` changes after a successful bill rename or line mutation. Reads, client-side selection, and checkout-sheet opening do not change it.

### 5.2 Customer

Table: `customers`

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | Primary key |
| `store_id` | UUID | FK `stores.id`, `ON DELETE CASCADE`, required |
| `phone_number` | `VARCHAR(16)` | Normalized E.164, required |
| `display_name` | `VARCHAR(120)` | Trimmed nonblank, required |
| `created_at` | timestamptz | UTC, required |
| `updated_at` | timestamptz | UTC, required |

Constraints and indexes:

- unique `(store_id, phone_number)`;
- index `(store_id, phone_number)` is satisfied by the unique constraint;
- phone normalization uses the existing `src.shared.security.normalize_phone_number()`.

A customer is retail contact data, not an authenticated `User`.

### 5.3 Store payment profile

Table: `store_payment_profiles`

| Column | Type | Rules |
|---|---|---|
| `store_id` | UUID | Primary key; FK `stores.id`, `ON DELETE CASCADE` |
| `upi_vpa` | `VARCHAR(255)` nullable | Both profile fields are null or both are present |
| `upi_payee_name` | `VARCHAR(80)` nullable | Trimmed, 1–80 when configured |
| `version` | integer | Required, starts at 1, positive |
| `created_at` | timestamptz | UTC, required |
| `updated_at` | timestamptz | UTC, required |

VPA validation is intentionally conservative and local:

- trim leading/trailing whitespace;
- maximum 255 characters;
- exactly one `@`;
- nonempty handle and provider segments;
- only ASCII letters, digits, `.`, `_`, and `-` in both segments;
- no spaces.

This validates shape, not whether the VPA exists. A request with both values null clears the configuration. Supplying only one is a validation error.

### 5.4 Bill settlement

Table: `bill_settlements`

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | Primary key |
| `store_id` | UUID | FK `stores.id`, `ON DELETE RESTRICT`, required |
| `bill_id` | UUID | FK `bills.id`, `ON DELETE RESTRICT`, required and unique |
| `method` | `VARCHAR(20)` | `cash`, `upi`, or `credit` |
| `status` | `VARCHAR(20)` | `paid` or `outstanding` |
| `amount_due_paise` | integer | Nonnegative; equals bill total at checkout |
| `amount_tendered_paise` | integer | Nonnegative |
| `change_due_paise` | integer | Nonnegative |
| `customer_id` | UUID nullable | FK `customers.id`, `ON DELETE RESTRICT` |
| `upi_confirmation` | `VARCHAR(20)` nullable | Only `manual` in this milestone |
| `upi_reference` | `VARCHAR(100)` nullable | Trimmed; required for UPI |
| `credit_due_date` | date nullable | Credit only |
| `note` | `VARCHAR(500)` nullable | Trimmed; blank becomes null; Credit only |
| `recorded_by_user_id` | UUID | FK `users.id`, `ON DELETE RESTRICT` |
| `created_at` | timestamptz | UTC, required |

Constraints:

- unique `bill_id`;
- all money columns are nonnegative;
- Cash: `method='cash'`, `status='paid'`, tendered >= due, change = tendered - due, UPI fields and credit fields null;
- UPI: `method='upi'`, `status='paid'`, tendered = due, change = 0, `upi_confirmation='manual'`, reference present, credit fields null;
- Credit: `method='credit'`, `status='outstanding'`, tendered = 0, change = 0, customer present, UPI fields null;
- Cash and UPI may have an optional customer; Credit must have one.

The service validates these invariants and PostgreSQL repeats them as check constraints.

### 5.5 Bill relationships and compatibility

- `Bill.settlement` is a scalar one-to-one relationship.
- Existing completed bills may have no settlement and serialize `settlement: null`.
- New checkout-completed bills always have one settlement.
- Existing snapshot import remains compatible: `display_name` defaults null and imported historical completed bills are not assigned fabricated settlements.
- New customer, payment profile, and settlement tables do not participate in the current mobile-snapshot import.

## 6. Pagination Contract

`GET /api/v1/bills` adds:

```text
sort=number_desc | updated_at_desc
```

Default remains `number_desc` for compatibility. Billing Mode calls:

```http
GET /api/v1/bills?status=draft&sort=updated_at_desc&limit=50
```

For `updated_at_desc`, order by `(updated_at DESC, id DESC)`. Encode the next cursor as URL-safe base64 without padding over compact JSON:

```json
{"sort":"updated_at_desc","updated_at":"2026-10-10T08:30:00.000000+00:00","id":"uuid"}
```

For `number_desc`, retain the current numeric cursor response for client compatibility. A cursor incompatible with the requested sort returns `422 invalid_cursor`; never silently ignore malformed cursors. Keyset predicates are strict so a row appears once across pages.

## 7. Workspace API Contract

### 7.1 Rename draft bill

```http
PATCH /api/v1/bills/{bill_id}
Authorization: Bearer <Firebase ID token>
X-Store-ID: <store UUID>
If-Match: "<version>"
Idempotency-Key: <uuid>
Content-Type: application/json

{"display_name":"Ramesh"}
```

Request type:

```python
class UpdateBillRequest(BaseModel):
    display_name: str | None = Field(max_length=80)
```

Normalize by trimming; whitespace-only becomes null. Permission is `billing.update`. Lock the store-scoped bill, require `draft`, require matching version, set name, increment version, set `updated_at`, and return `BillResponse` with `ETag`.

Errors:

| HTTP | Code | Meaning |
|---|---|---|
| 404 | `not_found` | Bill is absent from the active store |
| 409 | `bill_not_draft` | Completed or cancelled bill cannot be renamed |
| 409 | `version_conflict` | Stale `If-Match` |
| 409 | `idempotency_conflict` | Key reused for another payload |
| 422 | `validation_error` | Name longer than 80 characters |

### 7.2 Existing catalog APIs

No new barcode endpoint is needed. Billing continues to use:

- `GET /api/v1/products/by-barcode/{barcode}`;
- `GET /api/v1/products?query=<text>`;
- `POST /api/v1/products` to create a product with a prefilled barcode; and
- `PATCH /api/v1/products/{product_id}` to assign an unknown barcode.

The app interprets `404 not_found` from the exact barcode route as the unknown-barcode recovery state. Backend permissions remain `catalog.read` and `catalog.write`.

## 8. Customer API Contract

```http
GET /api/v1/customers/lookup?phone_number=%2B919876543210
```

- Permission: `billing.complete`.
- Normalize with `normalize_phone_number()`.
- Return the customer only when `store_id` matches the active tenant.
- Return `404 customer_not_found` rather than the generic code.
- Do not add partial customer search in this milestone.

Response:

```json
{
  "id": "uuid",
  "phone_number": "+919876543210",
  "display_name": "Ramesh Kumar"
}
```

Customer creation/update is internal to checkout. There is no standalone customer mutation endpoint yet.

## 9. Payment Profile API Contract

### Read

```http
GET /api/v1/store-payment-profile
```

- Permission: `billing.complete`.
- If no row exists, return `200` with both values null and `version: 0`.
- Return `ETag: "0"` for the absent profile and the persisted version for a configured profile.
- Do not expose secrets; a VPA is merchant configuration, not a credential.

### Update

```http
PUT /api/v1/store-payment-profile
If-Match: "<version>"
Idempotency-Key: <uuid>

{
  "upi_vpa": "rahulstore@bank",
  "upi_payee_name": "Rahul General Store"
}
```

- Owner-only authorization, enforced through an explicit owner dependency rather than a role-name string comparison in the service.
- Version 0 creates the row; later versions update it.
- The service locks the store row when creating the first profile so two version-0 writes cannot create competing rows.
- Clearing sends both values null.
- The response includes an `ETag` matching the returned version.
- Canonical request hashing includes body and `If-Match`.

## 10. Checkout API Contract

```http
POST /api/v1/bills/{bill_id}/checkout
Authorization: Bearer <Firebase ID token>
X-Store-ID: <store UUID>
If-Match: "<bill version>"
Idempotency-Key: <uuid>
```

Permission: `billing.complete`.

Use a discriminated Pydantic union on `method`:

```python
class CustomerInput(BaseModel):
    phone_number: str
    display_name: str = Field(min_length=1, max_length=120)

class CashCheckoutRequest(BaseModel):
    method: Literal["cash"]
    amount_tendered_paise: int = Field(ge=0)
    customer: CustomerInput | None = None

class UpiCheckoutRequest(BaseModel):
    method: Literal["upi"]
    upi_confirmation: Literal["manual"]
    upi_reference: str = Field(min_length=1, max_length=100)
    customer: CustomerInput | None = None

class CreditCheckoutRequest(BaseModel):
    method: Literal["credit"]
    customer: CustomerInput
    credit_due_date: date | None = None
    note: str | None = Field(default=None, max_length=500)
```

Method-inapplicable fields are rejected by the discriminated union rather than ignored.

### Response additions

`BillResponse` adds:

- `display_name: str | None`;
- `customer: CustomerResponse | None`;
- `settlement: BillSettlementResponse | None`.

Drafts return null customer and settlement. Checkout returns the completed bill, attached customer where supplied, settlement, and the new `ETag`.

### Method behavior

Cash:

- amount tendered must be at least the locked bill total;
- backend computes `change_due_paise`;
- settlement is `paid`.

UPI:

- payment profile must be configured at checkout time;
- reference is trimmed and persisted unchanged after validation;
- backend records manual confirmation, amount tendered equal to bill total, and zero change;
- settlement is `paid`; this does not claim provider verification.

Credit:

- customer is required;
- settlement is `outstanding` with zero tender and change;
- due date may be today or later in `Asia/Kolkata`; a past date returns `422 invalid_credit_due_date`;
- trimmed blank note becomes null.

## 11. Atomic Checkout Transaction

The entire operation runs in one SQLAlchemy transaction in this exact lock order:

1. Claim scoped idempotency using store/user scope, method, route template, bill ID, request body, and `If-Match`.
2. Lock the store-scoped `Bill` row and select its lines.
3. Require `draft`, nonempty lines, and matching version.
4. For UPI, read the active store payment profile and require configuration.
5. If customer input exists, normalize phone, acquire sorted transactional advisory locks for `customer:{store_id}:{phone}`, then select/create/update the store customer.
6. Lock all referenced product rows in ascending UUID order.
7. Recompute required stock by product and reject shortages before any decrement.
8. Deduct product stock and append sale ledger rows.
9. Insert exactly one `BillSettlement`.
10. Mark the bill completed, set `completed_at`, increment version, and set `updated_at` once.
11. Complete the idempotency record with the serialized expanded response.
12. Commit once.

Any exception rolls back customer changes, stock, ledger entries, settlement, bill state, and idempotency completion. Do not call `commit()` inside customer helpers.

The existing product lock ordering and sale-ledger reason format are preserved. A unique `bill_id` settlement constraint provides the final duplicate-completion guard.

## 12. Customer Upsert Concurrency

`CustomerService.upsert_for_checkout()` accepts the existing transaction and does not commit:

```python
async def upsert_for_checkout(
    db: AsyncSession,
    *,
    store_id: uuid.UUID,
    phone_number: str,
    display_name: str,
) -> Customer
```

After the advisory lock:

- if absent, insert a customer;
- if present and the submitted trimmed name differs, update the name and timestamp;
- if present and unchanged, reuse it without a redundant update;
- map an unexpected unique violation to `409 customer_phone_conflict` without leaking another tenant's data.

Same phone numbers in different stores are independent.

## 13. Idempotency and Optimistic Concurrency

- Bill rename, payment-profile update, and checkout require UUID `Idempotency-Key`.
- Rename and checkout include path, body, and `If-Match` in the canonical hash.
- Profile update includes body and `If-Match`.
- The same key and unchanged request returns the stored status/body.
- Reusing a key with any changed body, path, or precondition returns `409 idempotency_conflict`.
- Network retries retain the same key.
- A stale version returns `409 version_conflict` with `details.current_version`.
- Do not retry a stale-version checkout automatically because the total may have changed.

## 14. Error Contract

New domain errors:

| HTTP | Code | Use |
|---|---|---|
| 400 | `invalid_checkout` | Cross-field method invariant not represented by schema |
| 400 | `empty_bill` | Draft contains no lines |
| 400 | `cash_received_too_low` | Tender is below locked total |
| 400 | `upi_not_configured` | Store cannot produce a valid UPI QR/settlement |
| 404 | `customer_not_found` | Exact lookup has no store customer |
| 409 | `customer_phone_conflict` | Unexpected same-store phone race |
| 409 | `bill_not_draft` | Mutation targets completed/cancelled bill |
| 409 | `version_conflict` | Stale precondition |
| 409 | `insufficient_stock` | Locked products cannot satisfy bill |
| 422 | `invalid_credit_due_date` | Due date is before the store's current date |
| 422 | `invalid_cursor` | Cursor malformed or incompatible with sort |
| 422 | `validation_error` | Field validation |

Error messages contain no customer phone number, raw request body, Firebase token, or payment data.

## 15. Legacy Completion Removal

`POST /api/v1/bills/{bill_id}/complete` must be removed in the same backend implementation that introduces checkout. It must not remain as a hidden compatibility route because it bypasses settlement creation.

Update backend tests and documentation to use `/checkout`. The coordinated Flutter implementation must migrate before the combined release is used. Historical completed rows remain readable.

## 16. Authorization and Tenant Isolation

| Operation | Permission |
|---|---|
| List/get drafts | `billing.read` |
| Rename, add/update/delete line | `billing.update` |
| Create draft | `billing.create` |
| Cancel draft | `billing.cancel` |
| Customer exact lookup | `billing.complete` |
| Read payment profile | `billing.complete` |
| Update payment profile | Active owner only |
| Checkout | `billing.complete` |

Every query includes `store_id`. A UUID belonging to another store returns `404`, not `403`, to avoid confirming its existence.

## 17. Migration Contract

Create additive Alembic revision `f4c8a21d9b70` after `d1e4c82b09a1` containing:

- nullable `bills.display_name`;
- draft-recency compound index;
- `customers` table and unique constraint;
- `store_payment_profiles` table and checks;
- `bill_settlements` table, foreign keys, uniqueness, and method checks.

Upgrade must preserve all existing data and perform no truncation. Downgrade may drop only the newly introduced tables/index/column and must fail with a clear exception if `bill_settlements` or `customers` contain data, a payment profile row exists, or any bill has a non-null `display_name`, preventing silent loss.

Alembic metadata imports include `src.customers.models` and `src.payments.models`. `alembic check` must report no pending operations after upgrade.

## 18. Observability and Privacy

- Preserve `X-Request-ID` behavior.
- Do not log raw checkout bodies or customer phone numbers.
- Settlement records retain `recorded_by_user_id`.
- Inventory ledger remains the stock audit trail and references the completed bill.
- No analytics or separate audit-event table is required for this milestone.
- API error details may include bill/product IDs and current version, but never customer phone or UPI VPA.

## 19. Verification Contract

Required automated coverage:

- migration upgrade, guarded downgrade, and model synchronization;
- bill-name normalization, clearing, length, status, tenant, version, and idempotency;
- both bill sort modes, stable equal-timestamp pagination, and invalid cursors;
- customer lookup normalization and store isolation;
- concurrent same-store customer creation and independent cross-store phones;
- payment-profile absent/read/create/update/clear, owner enforcement, versioning, and validation;
- Cash exact, change, too-low, optional customer, idempotent replay, and rollback;
- UPI configured/unconfigured, reference persistence, manual confirmation, and optional customer;
- Credit required customer, existing/new customer, due date, note normalization, and outstanding state;
- empty, cancelled, completed, stale-version, insufficient-stock, and cross-tenant checkout;
- concurrent checkout attempts causing one settlement and one stock deduction;
- forced failure after ledger creation rolling back all checkout effects;
- legacy completed bill serialization with null settlement; and
- removal of the legacy complete route.

Final command:

```bash
cd /home/rahul/some-shit/backend
./scripts/run_tests.sh
```

Expected: Alembic upgrade and check pass, Ruff format/check pass, strict Mypy passes, and all Pytest tests pass. The opt-in Firebase emulator smoke test may remain skipped because this feature does not change authentication.

## 20. Explicitly Deferred

- PSP/webhook UPI verification;
- refunds, reversals, voiding completed bills, and settlement edits;
- split or partial payments;
- Credit repayment, balance ledger, reminders, statements, and aging;
- customer directory or partial search;
- receipt generation or delivery;
- remote product-image upload/delivery;
- offline checkout or mutation synchronization;
- summary-only bill list responses;
- automatic cleanup of old drafts; and
- real-time collaborative editing.

## 21. Completion Definition

Backend implementation is complete only when:

1. every new schema and API contract above is implemented;
2. the legacy completion route can no longer bypass settlement;
3. all required transaction, concurrency, authorization, and migration tests pass;
4. `./scripts/run_tests.sh` passes from a clean upgraded test database;
5. backend API documentation reflects the new routes and errors; and
6. `docs/PROJECT_PROGRESS.md` records the verified commit and commands.
