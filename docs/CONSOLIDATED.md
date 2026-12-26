# Retail Inventory & Billing — Consolidated Reference

> **Generated:** 2026-10-16
> **Truth pass:** 2026-10-19 (Billing local-first/outbox, scanner reliability Task 11; device claims reclassified)
> **Scope:** Entire repository — `backend/` (FastAPI + PostgreSQL), `app/` (Flutter Android app), `docs/` (specs, plans, research, audits), Alembic migrations, and tests.
> **Method:** Consolidated from a full read of every doc, plan, architecture note, spec, migration, and source module (via `docs/` + `store/backend/src` + `app/lib`), cross-checked against the code and test suite. Citations are `path:line` where useful.
> **Companion artifacts:** `docs/README.md` (doc index), `graphify-out/GRAPH_REPORT.md` (knowledge graph), `docs/PROJECT_PROGRESS.md` (dated implementation record).

This document is the single oriented view of *what the system is, how it is built, and where it stands*. It deliberately calls out **documentation drift** and **superseded sources**, because several older docs describe states that no longer exist.

---

## 0. Executive Summary & System Map

A **retail inventory & billing system for small shops** (India-first kirana counter). One connected mobile workspace for product entry, stock management, barcode-assisted billing, and staff access — backed by an authoritative server.

| Layer | Location | Role / authority |
|---|---|---|
| Flutter Android app | `app/` | Client UI + Drift/SQLite working store. **Not** authoritative. Billing drafts are local-first with an outbox when `OFFLINE_DRAFTS_ENABLED` is on (default off); checkout, payments, stock, and auth remain online-only. |
| FastAPI backend | `store/backend/src/` | **Source of truth** for stores, users, catalog, stock, bills, settlements. Validates every sale intent. |
| PostgreSQL + SQLAlchemy (async) | `store/backend/src/shared/database.py` | Durable store; integrity encoded as DB constraints. |
| Firebase Auth | `store/backend/src/identity/` | Identity provider only; `users.firebase_uid` is the external identity. |
| Shared barcode catalogue | `store/backend/src/barcodes/catalog_models.py` | External suggestions + provenance. Never auto-creates or bills. |
| Visual matcher (DINOv2-small/ONNX) | `store/backend/src/visual/` | Image-based suggestions only. Billing never depends on it. |

**The one-line spine** (`docs/architecture/product-barcode-billing-boundaries.md:17-20`):

> A barcode **finds** something. A selling option **defines how it may be sold**. A bill line **records what was sold**. Checkout **removes the recorded base quantity from stock**.

**Non-negotiable principles across the system:**
- Money is integer **paise**; quantities are integer **base units** (`piece` / `gram` / `millilitre`). No floating point in pricing.
- One **stock pool** per product; selling options never own stock.
- Stock moves **only at checkout**, in one ACID transaction.
- Every write is **idempotent** (`Idempotency-Key`) and **optimistically versioned** (`If-Match`).
- Every store is an **isolated tenant**; the backend is the authorization authority.
- Snapshots on bill lines — later catalog edits never rewrite history.

**Repository map**

```
maneeo/
├── backend/            FastAPI service (identity, stores, catalog, barcodes, inventory, billing, customers, payments, imports, visual, shared)
│   ├── src/            application modules (router → service → SQLAlchemy models)
│   ├── alembic/versions 18 forward-only migrations (head: f2c4d6e8a0b1_add_store_type)
│   └── tests/          41 test modules (incl. concurrency + opt-in Firebase emulator smoke)
├── app/            Flutter Android app (Material 3, Riverpod, Drift cache, mobile_scanner)
│   ├── lib/core/       config, database, errors, models, network, providers, storage, theme
│   ├── lib/features/   auth, billing, inventory, home, scanner, suggestions
│   └── test/           75 test files (~657 cases)
└── docs/               canonical documentation tree (specs, plans, research, audits)
```

---

## 1. Architecture, Domain Model & Data Schema

### 1.1 System topology & ownership

Routers mounted in `store/backend/src/main.py:158-169`: `auth`, `stores`, `store_access_requests`, `catalog`, `image`, `visual`, `barcodes`, `inventory`, `billing`, `customers`, `payments`, `imports`. Health probes `/health/live` and `/health/ready` (`main.py:133-155`). Every request carries a validated `X-Request-ID` (echoed back; regex `^[A-Za-z0-9._:-]{1,128}$`, else generated) via `RequestIDMiddleware` (`main.py:33-47`).

**Authority / ownership model** (`docs/architecture/product-barcode-billing-boundaries.md:32-40`):

| Concept | Owns | Does **not** own |
|---|---|---|
| Product | Merchandise identity and one stock pool | Scan behavior, bill state, payment |
| Selling option | A permitted way to turn stock into a sale | Separate stock, product identity, barcode search |
| Barcode assignment | A store-scoped code → product (+ optional exact fixed option) | Price, quantity entry, stock deduction |
| Shared barcode catalogue | External suggestions and provenance | Store price, store stock, auto product creation |
| Sale selection | Chosen product, option and exact base quantity for this sale | Historical billing or settlement |
| Bill line | Immutable commercial and stock snapshot | Live barcode resolution |
| Checkout | Atomic validation, settlement and stock deduction | Barcode lookup or option-selection UX |

### 1.2 Core domain model & responsibility split

**Product — one stock-owning aggregate.** One merchandise identity per store; owns exactly one stock pool in the smallest base unit (`piece`, `gram`, `millilitre`). Deliberately *not* duplicated per package level: a box of 12 and a single item draw from the same `piece` stock; a 25 kg sack and loose rice draw from the same `gram` stock (`boundaries.md:44-56`; `docs/inventory/specs/2026-10-13-product-and-selling-option-lifecycle-design.md:16-27`). Base unit becomes **immutable after ledger use** (`BaseUnitLockedException`, `shared/errors.py:261-267`).

**SellingOption — a sale rule, not a sub-product:**

| Kind | Meaning | Quantity rule | Barcode |
|---|---|---|---|
| `fixed` | A whole item or package | Multiples of its contained base quantity | Optional exact-package barcode |
| `measured` | Customer chooses weight/volume | Any representable positive base quantity | No option-specific barcode |

Owns label, sale price, price basis, contained quantity, active state. **Never owns stock.** `kind` DB-constrained to `('measured','fixed')` (`catalog/models.py:142`). An active product must have ≥1 active option (`...lifecycle-design.md:80`).

**BarcodeAssignment — a locator:**

| Assignment | `product_id` | `selling_option_id` | Meaning when scanned |
|---|---|---|---|
| Generic product code | Required | `null` | Locate product; normal sale decision still applies |
| Exact package code | Required | Fixed option ID | Locate product and preselect that exact package |

Only fixed options may carry exact option barcodes. The assignment table is the sole authority; `products.barcode` is a **temporary compatibility mirror** pending removal (`boundaries.md:210,421`).

**BillLine — immutable snapshot** of product + option, base-unit quantity, unit price, price basis, line total, plus cost snapshots (`billing/models.py:88-217`).

**Sale-selection decision** after a generic active-product scan / manual selection (`...lifecycle-design.md:122-142`):

```text
0 active options      -> reject as invalid product configuration
1 active fixed option -> add one selling unit directly
1 active measured     -> open quantity entry for the amount sold
2 or more active      -> open the bottom selling-option card
```

An exact active pack barcode bypasses the card and adds one pack directly. All entry paths converge on `SaleIntent{product_id, selling_option_id, base_quantity}`.

### 1.3 Database table catalogue

Derived from models + migrations. `device_sessions` existed in the root migration but was **dropped** in `917d80b304a7` — not part of the current schema.

#### Identity, tenancy & access control

| Table | Source | Purpose | Key constraints |
|---|---|---|---|
| `users` | `identity/models.py:7-32` | Global internal user, Firebase-linked | `firebase_uid` unique; `phone_number` unique (both Text NOT NULL); no store scope |
| `stores` | `stores/models.py:26-54` | Tenant root | `join_code` unique String(6); `store_type` CHECK in 8 values |
| `roles` | `stores/models.py:63-79` | Named role | `code` unique |
| `permissions` | `stores/models.py:89-99` | Permission catalogue | `code` PK |
| `role_permissions` | `stores/models.py:108-120` | Role↔permission M:N | composite PK; FKs CASCADE |
| `store_memberships` | `stores/models.py:123-181` | User joined to a store | UNIQUE `(store_id,user_id)`; partial UNIQUE `store_id WHERE membership_type='owner'`; CHECK owner⇒active |
| `membership_roles` | `stores/models.py:202-223` | Membership↔role M:N | FKs CASCADE |
| `store_access_requests` | `stores/models.py:226-280` | Join-code approval workflow | partial UNIQUE `(store_id,user_id) WHERE status='pending'` |
| `store_access_audit_events` | `stores/models.py:283-340` | Immutable access audit | `action` CHECK 6 values; JSONB before/after |

#### Catalog, inventory & images

| Table | Source | Purpose | Key constraints |
|---|---|---|---|
| `products` | `catalog/models.py:25-108` | Merchandise identity + single stock pool | UNIQUE `(id,store_id)`; partial UNIQUE `(store_id,barcode)`; CHECKs price/stock ≥ 0, `cost_basis >0 or null` |
| `selling_options` | `catalog/models.py:127-195` | Ways to sell from the pool | UNIQUE `(id,product_id,store_id)`; CHECKs `kind IN ('measured','fixed')`, `base_units_per_input_unit>0`, `priced_base_quantity>0` |
| `product_images` | `catalog/image_models.py:24-70` | Photos + thumbnails + embedding | composite FK CASCADE; UNIQUE `(product_id,content_sha256)`; UNIQUE `(product_id,position)` DEFERRABLE; CHECK `0 ≤ position < 5`, `0 < byte_size ≤ 524288`; blobs `deferred=True` |
| `inventory_ledger_entries` | `inventory/models.py:12-103` | Append-only stock history | partial UNIQUE `(store_id,idempotency_key)`; product FK **RESTRICT**; `receipt_kind IN ('pack','custom')` |
| `customers` | `customers/models.py:10-20` | Per-store customer (credit) | UNIQUE `(store_id,phone_number)` |
| `store_payment_profiles` | `payments/models.py:10-24` | One UPI profile per store | `store_id` PK+FK; CHECK both-or-none |

#### Barcodes & shared catalogue

| Table | Source | Purpose | Key constraints |
|---|---|---|---|
| `store_barcode_assignments` | `barcodes/models.py:20-135` | Store code → product (+ fixed option) | composite FKs CASCADE; `origin IN ('manual','catalog_import')`; 3 partial UNIQUEs (active code, active generic, active option); `catalog_entry_id`→catalogue SET NULL |
| `shared_barcode_catalog_sources` | `barcodes/catalog_models.py:17-46` | Licensed source + provenance | `permitted_use IN ('pending','approved','blocked')` |
| `shared_barcode_catalog_entries` | `barcodes/catalog_models.py:49-101` | Catalogue suggestion rows | UNIQUE `(code,source_key)`; `confidence`, `status`, `net_content_unit` CHECKs |

#### Billing, settlement & idempotency

| Table | Source | Purpose | Key constraints |
|---|---|---|---|
| `bills` | `billing/models.py:22-71` | Draft/completed/cancelled header | UNIQUE `(store_id,number)`; CHECK `status IN ('draft','completed','cancelled')`; index `(store_id,status,updated_at DESC,id DESC)` |
| `bill_lines` | `billing/models.py:88-217` | Immutable sale snapshot | CHECKs on quantities/kind/base unit; cost fields **all-or-none** |
| `bill_settlements` | `billing/models.py:222-308` | At most one settlement per bill | UNIQUE `bill_id`; per-method CHECK invariants (cash/UPI/credit) |
| `idempotency_records` | `shared/idempotency_models.py:19-92` | Scoped idempotency ledger | UNIQUE `(scope_type,scope_id,http_method,route_template,idempotency_key)`; `status IN ('in_progress','completed')` |

### 1.4 Shared infrastructure

**Exact-money policy.** Single primitive `price_for_base_quantity(base_quantity, price_paise, priced_base_quantity)` using integer **half-up** rounding: `whole + (1 if remainder*2 >= priced_base_quantity else 0)` (`shared/money.py:1-21`) — matches the Flutter function of the same name.

**Error taxonomy.** Base `AppException(code, message, status_code=400, details={})` (`shared/errors.py:4-16`). Handlers emit `{"error": {"code","message","details"}}`; validation → `422 validation_error` with sanitized errors; unhandled → `500 internal_error` + `details.request_id` (`main.py:73-130`).

**Idempotency engine.** `ScopedIdempotency` (`shared/idempotency.py:34-175`):
- **Claim** = `INSERT … ON CONFLICT DO NOTHING` on the scoped unique key. Fresh insert → owner; otherwise re-read (2-attempt loop): replay returns stored `response_code`/`response_body`; `request_hash` mismatch → `409 idempotency_conflict`; non-`completed` → `503 idempotency_incomplete`.
- Scope convention: `scope_type="store_user"`, `scope_id=f"{store_id}:{user_id}"`.
- Request hash = SHA-256 of canonical JSON over path params + body + preconditions (`shared/request_hash.py:8-20`).
- `Idempotency-Key` must be a UUID (`shared/dependencies.py:13-21`).

**Optimistic concurrency.** `VersionMixin` → `version int NOT NULL default 1`. `require_if_match` parses the `If-Match` int; missing → `428 precondition_required`, non-int → `400 invalid_if_match` (`shared/dependencies.py:24-34`). Stale → `409 version_conflict` with `details.current_version`.

**Tenant scoping.** `get_current_tenant` requires `X-Store-ID` + an **active** membership; missing/malformed → `400 invalid_store_context`; no membership → `404 store_not_found` (deliberately indistinguishable to prevent store-existence probing, `stores/dependencies.py:106-108`). Owner ⇒ `ALL_PERMISSIONS`; staff ⇒ union of role permissions.

**Locking order / deadlock avoidance.**
- **Advisory xact locks**: `text_to_advisory_lock_id` = first 8 bytes of SHA-256 as signed int64; acquires a **sorted, de-duplicated** set via `pg_advisory_xact_lock` (`shared/transaction_locks.py:9-21`). Used for logical keys like `customer:{store_id}:{phone}`.
- **Row locks**: `SELECT … FOR UPDATE`. Checkout locks the **bill first**, then products **in ascending UUID order** after aggregating required quantity by product (`checkout_service.py:72-96,161-192`).

**Config / security.** Pydantic `Settings` from `.env` (`shared/config.py:8-24`): `ENVIRONMENT`, `DATABASE_URL`, `FIREBASE_PROJECT_ID`, `FIREBASE_CREDENTIALS_PATH`, `CORS_ORIGINS`, `DB_TIMEOUT_SECONDS`, embedding settings. Production validator **rejects** startup without `FIREBASE_PROJECT_ID`, with wildcard CORS, or with default dev DB credentials (`config.py:26-35`). Phone normalisation to E.164 (`shared/security.py:6-19`).

### 1.5 Schema evolution (root → head)

| # | Revision | Adds / changes |
|---|---|---|
| 1 | `6c590c559684` | Root: `idempotency_records`, `stores`, `users` (password hash), `device_sessions`, `store_memberships` (role string) |
| 2 | `6127ec529476` | `products`, `selling_options`, `inventory_ledger_entries` |
| 3 | `a8a719c4c423` | `bills`, `bill_lines` |
| 4 | `917d80b304a7` | Firebase: drops `device_sessions`, scoped idempotency keys, `users.firebase_uid`, drops `password_hash`. Requires empty DB; irreversible |
| 5 | `d1e4c82b09a1` | `store_memberships` type/status/version; `roles`, `permissions`, `role_permissions`, `membership_roles`, `store_access_requests`, `store_access_audit_events`; seeds 12 permissions + `inventory`/`cashier` |
| 6 | `f4c8a21d9b70` | `customers`, `store_payment_profiles`, `bill_settlements` (per-method CHECKs); `bills.display_name` |
| 7 | `f9b908434e1e` | `selling_options.kind` + `is_active`; `products.cost_basis_base_quantity` (backfilled) |
| 8 | `65952068ce7b` | `bill_lines.selling_option_kind` + `product_base_unit` (backfilled) |
| 9 | `73c1987d2eb0` | Ledger product FK **CASCADE → RESTRICT** |
| 10 | `0b3b78c33ecc` | `store_barcode_assignments` + partial UNIQUEs; backfills from `products.barcode` |
| 11 | `68c74bfa8f83` | `shared_barcode_catalog_{sources,entries}`; assignment `catalog_entry_id` |
| 12 | `0445a6fc9868` | Ledger `receipt_*` columns + `receipt_kind` CHECK |
| 13 | `7c1d4a9e2b10` | `products` lifecycle columns (`is_active`, `deactivated_at`, `deactivated_by_user_id`) |
| 14 | `a3f5c7d9e1b2` | `store_barcode_assignments.deactivation_reason` |
| 15 | `b91f2c6d4e70` | `bill_lines` cost snapshots (all-or-none CHECK) |
| 16 | `c7a3e5b19f42` | `product_images` |
| 17 | `e4a1c7d90b26` | `product_images.embedding` + `embedding_model` |
| 18 | `f2c4d6e8a0b1` | `stores.store_type` (backfill `general_retail`, then 8-value CHECK). **Head** |

### 1.6 Invariants that must never be broken

Quoted verbatim from `docs/architecture/product-barcode-billing-boundaries.md:395-406`:

1. A Product has one stock pool in one immutable base unit after ledger use.
2. A SellingOption never has independent stock.
3. Only fixed options may have exact option barcodes.
4. A store code has at most one current owner, including inactive owners.
5. A generic barcode never silently chooses among multiple active options.
6. An exact option code never falls back to another option.
7. Inactive products or options cannot be added to a new bill.
8. The backend — not Flutter — authoritatively validates the sale intent.
9. A BillLine stores the exact base quantity checkout will deduct.
10. Completed bill history is independent of later product, option or barcode changes.
11. Checkout never depends on barcode or shared-catalogue availability.
12. Shared catalogue data never creates or bills a store product without explicit operator confirmation.

Additionally preserved (`...lifecycle-design.md:6`): one stock pool per product, exact quantity arithmetic, bill-line snapshots, store isolation, optimistic concurrency and idempotent mutations. Lifecycle concurrency rules (`:179-187`): stale `If-Match` → `version_conflict`; uncertain retry reuses the same idempotency key; a changed payload gets a new key; concurrent claims on one barcode produce exactly one winner.

---

## 2. Billing, Checkout, Payments & Customers

**Status:** backend **implemented and verified** (not merely planned). Branch `feat/billing-checkout`, migration `f4c8a21d9b70`, **77 passed / 1 skipped** (`docs/PROJECT_PROGRESS.md:194-245`). The 2026-10-10 spec/plan headers that say "implementation is not authorized" are **pre-implementation statements, now superseded**.

### 2.1 Billing workspace concept

- **Multiple concurrent server-backed drafts** per store; all drafts live in PostgreSQL (no local-only tabs).
- `Bill.number` is a **store-scoped sequential integer** allocated as `max(number)+1` while holding a `SELECT … FOR UPDATE` on the store row (`service.py:151-172`).
- `Bill.display_name` — optional, `VARCHAR(80)`, trimmed, whitespace-only → NULL, not unique.
- **`updated_at` is the authoritative recency value**; changes on rename/line mutations only (not reads/list/checkout-sheet opening).
- **List ordering**: `sort=number_desc` (default) or `sort=updated_at_desc` keyset over `(updated_at DESC, id DESC)`; opaque base64 cursor.
- UI-side concepts (3 recent chips + `All`/`+`, hard scan-session boundary, direct add of whole products, quantity sheet for loose/fixed) are **Flutter** concerns; the backend supports them via list/rename/line endpoints.

### 2.2 Bill lifecycle & statuses

DB check: `status IN ('draft','completed','cancelled')`; `total_paise >= 0`.

| Transition | Trigger | Guards |
|---|---|---|
| → `draft` | `POST /api/v1/bills` | store lock; number = max+1; version 1 |
| `draft` → `draft` | rename / line routes | must be draft; matching `If-Match` |
| `draft` → `cancelled` | `POST /{id}/cancel` | must be draft (idempotent if already cancelled) |
| `draft` → `completed` | `POST /{id}/checkout` | must be draft, non-empty, matching version; exactly one settlement |
| `completed`/`cancelled` | — | immutable; further mutation → `409 bill_not_draft` |

`completed` means "sale + inventory movement recorded"; it does **not** imply money received — consumers read `settlement.status` (`paid` vs `outstanding`).

### 2.3 Line snapshots & pricing

`BillLine` snapshots: `product_name`, `selling_option_label`, `selling_option_kind`, `product_base_unit`, `base_units_per_input_unit`, `base_quantity`, `unit_price_paise`, `priced_base_quantity`, `line_total_paise`.

- **Pricing** uses integer paise half-up rounding via `price_for_base_quantity()`.
- **Fixed (pack) options** require whole multiples (`base_quantity % base_units_per_input_unit == 0`), else `422 invalid_fixed_quantity`.
- **Line merge** on `(product_id, selling_option_id, unit_price_paise, priced_base_quantity)`; re-optioning via PATCH merges into the semantic target line.
- `base_quantity=0` on `PATCH .../lines/{id}` deletes the line; with a `selling_option_id` → `422 invalid_bill_line_update`.
- `bill.total_paise` recomputed on every line mutation.
- **Cost fields are NOT part of `BillLineResponse`** — snapshotted at checkout, exposed only via `GET /bills/{id}/cost` (`store.manage`).

### 2.4 The atomic checkout transaction

`CheckoutService.checkout()` (`store/backend/src/billing/checkout_service.py:41-268`) — one transaction, one final commit:

1. Canonical request hash over `{path, body, preconditions:{if_match}}`.
2. **Claim scoped idempotency** (`store_user`, `POST`, route template `/api/v1/bills/{bill_id}/checkout`); replay returns stored body.
3. **Lock bill row** `FOR UPDATE`; `404` if absent, `409 bill_not_draft`, `409 version_conflict` (with `current_version`), `400 empty_bill`.
4. **UPI precondition** — profile must have `upi_vpa` + `upi_payee_name`, else `400 upi_not_configured`.
5. **Customer upsert under advisory lock** (`customer:{store_id}:{phone}`) — only when `request.customer` supplied.
6. **Method validation** (see §2.5).
7. **Lock referenced product rows in ascending UUID order** (`ORDER BY id ASC FOR UPDATE`).
8. **Validate stock for all products before any decrement**; shortfall → `409 insufficient_stock` with `{product_id, available, required}`.
9. **Snapshot product cost per line.**
10. **Deduct stock + append ledger** (`delta_base_quantity = -required`, `type="sale"`, `bill_id`).
11. **Insert exactly one `BillSettlement`** (unique `bill_id` = DB duplicate-completion guard).
12. **Mark bill completed** (+1 version, `completed_at`).
13. Wire in-memory relationships; **complete idempotency record**; **commit once**.

**Stock deduction happens at checkout only.** Draft creation and line edits never touch stock. **No settlement bypass**: legacy `POST /bills/{id}/complete` was deleted (now 404) — the only path to `completed` is `/checkout`, which always inserts a settlement. **Rollback is total** — proven by injecting a failure after settlement/ledger and asserting bill stays draft, zero settlements/ledger rows, stock unchanged (`test_checkout_concurrency.py:203-361`).

### 2.5 Settlement methods — validation & cross-field invariants

Validated in the service **and** repeated as PostgreSQL CHECK constraints (`billing/models.py:222-269`).

| Method | Status | amount_tendered | change_due | Required | Forbidden |
|---|---|---|---|---|---|
| **Cash** | `paid` | `>= amount_due` | `= tendered − due` | — | UPI/credit fields, note NULL |
| **UPI** | `paid` | `= amount_due` | `0` | `upi_confirmation='manual'`, `upi_reference NOT NULL` | credit fields, note NULL |
| **Credit** | `outstanding` | `0` | `0` | `customer_id NOT NULL` | UPI fields NULL |

- Discriminated union on `method` with `extra="forbid"` rejects method-inapplicable fields.
- Credit due date: if supplied must be `>= today` in **`Asia/Kolkata`**, else `422 invalid_credit_due_date`.
- UPI reference: client-provided, 1–100 chars, whitespace-only rejected.
- UPI does **not** claim provider verification — `upi_confirmation='manual'` is the explicit MVP compromise.

### 2.6 Error contract (billing-relevant)

Uniform envelope `{"error": {"code","message","details"}}` + `X-Request-ID`.

| HTTP | Code |
|---|---|
| 400 | `invalid_checkout`, `empty_bill`, `cash_received_too_low`, `upi_not_configured`, `idempotency_key_required`, `invalid_idempotency_key`, `invalid_if_match` |
| 403 | `permission_denied` |
| 404 | `not_found`, `customer_not_found` |
| 409 | `bill_not_draft`, `version_conflict`, `idempotency_conflict`, `insufficient_stock`, `selling_option_inactive`, `product_inactive`, `customer_phone_conflict` |
| 422 | `validation_error`, `invalid_credit_due_date`, `invalid_fixed_quantity`, `invalid_cursor`, `invalid_bill_line_update`, `invalid_selling_option` |
| 428 | `precondition_required` |
| 503 | `idempotency_incomplete` |

### 2.7 Customers & payment profile

- **Customer** (`customers/models.py`): per-store, `phone_number` normalized E.164, unique `(store_id, phone_number)`. No standalone create endpoint — creation/update is internal to checkout under an advisory lock (`upsert_for_checkout`, `customers/service.py:38-82`, never commits). Exact lookup only: `GET /api/v1/customers/lookup` → `404 customer_not_found`.
- **StorePaymentProfile** (`payments/models.py`): PK `store_id`, `upi_vpa`, `upi_payee_name`, `version`; both-or-none CHECK. Absent → `200 {null,null,version:0}`. Read = `billing.complete`; write = **owner only**, versioned + idempotent.

### 2.8 Concurrency & idempotency guarantees (with proving tests)

| Guarantee | Test |
|---|---|
| Rename replay returns same body; changed body → conflict; stale If-Match → version_conflict | `test_billing_workspace.py:17-129` |
| Checkout replay; same key + changed payload → conflict | `test_checkout.py:288-305` |
| Two concurrent checkouts of same bill → one 200, one 409; one settlement, one ledger, one stock decrement | `test_checkout_concurrency.py:120-200` |
| Two concurrent checkouts, same phone, two bills → exactly one customer | `test_checkout_concurrency.py:18-117` |
| Injected failure after settlement/ledger → full rollback | `test_checkout_concurrency.py:203-361` |
| Same key on two different bills → conflict; second stays draft | `test_idempotency_concurrency.py:195-258` |
| Two concurrent same-key line adds → execute once | `test_idempotency_concurrency.py:261-307` |
| Missing Idempotency-Key → 400; missing If-Match → 428 | `test_mutation_safety.py:20-159` |
| Equal-timestamp draft pagination yields each row once | `test_billing_workspace.py:190-236` |

### 2.9 UX research — durable conclusions that shaped the design

**Checkout** (`docs/billing/research/2026-10-10-mobile-pos-checkout-ux-research.md`): short **staged** sequence (cart → method → detail → completion), never one long modal; methods always labeled `Cash`/`UPI`/`Credit`, stable order, no preselection; cash prefilled with exact total + live change, change stays visible until dismissed; customer capture deferred for Cash/UPI but **Credit requires identity before saving**; UPI QR display performs **no mutation**; touch targets ≥48 dp; paid/outstanding never conveyed by color alone.

**Workspace** (`...billing-workspace-scanning-and-multiple-bills-ux-research.md`): known whole products add **directly**, only loose/multi-option products open a sheet; **detection ≠ confirmed add** (success only after backend confirms; the cart line is the durable confirmation); continuous scanning bounded; manual search always available; unknown barcode → recoverable sheet; multiple drafts behave like saved carts (≤3 recent chips + `All` + `+`); **hard scan-session boundary** (each scan carries immutable `(scanSessionId, billId, barcode, detectedAt)`; switching bills never retargets an in-flight scan); destructive cancel separated from payment.

---

## 3. Catalog, Barcodes, Inventory & Imports

> **Superseded in scope:** `docs/inventory/plans/2026-10-11-product-form-base-unit-and-selling-options-remediation.md` is superseded by the 2026-10-12 loose/packaged plans and the 2026-10-13 lifecycle plan. Not authoritative.

### 3.1 Product model & lifecycle

- New products are created **active**; **deactivate** sets `is_active=False` + `deactivated_at` and **preserves** stock, options and barcode assignment; **restore** returns the same `id` to active.
- Listing hides inactive by default; `?status=all|inactive` control visibility; `GET /{id}` still returns inactive with `is_active:false`.
- Every lifecycle change bumps `version` and returns `ETag`; stale `If-Match` → `409 version_conflict` with no state change; idempotent retry returns the same response; cross-store → 404.
- **Inactive-product rules:** cannot be added to a bill (`409 product_inactive`); **rejects new stock receipts** but **allows corrections**; existing draft lines still check out; option replacement on a draft line → `409 product_inactive`.
- **Base-unit lock** (`catalog/service.py:365-391`; `base_unit_locked`): blocked when a stock-ledger entry exists (`reason: stock_history`) or an open-draft `BillLine` exists (`reason: open_draft`). **Completed bills alone do not lock** the base unit.
- **Permanent delete** (`DELETE /api/v1/products/{id}`, requires `If-Match` + `Idempotency-Key`) → 204; blocked `409 product_not_deletable` with `details.reasons` ordered `["nonzero_stock","ledger_history","bill_history"]`.

### 3.2 Selling options

- `kind` derivation (`derive_option_kind`, `catalog/schemas.py:12`): with a non-`piece` base unit, the **first** option → `measured`, later → `fixed`.
- **PATCH = complete-list semantics** (`_apply_option_update`, `catalog/service.py:591-704`): missing existing option → `selling_options_incomplete`; missing `is_active` → `selling_option_state_required`; new option with `is_active:false` → `invalid_selling_option`; no remaining active option → `invalid_selling_option`.
- Options are **never hard-deleted**; turned off with `is_active=False`; **barcode ownership persists** through deactivation.

### 3.3 Barcode resolution

`BarcodeResolutionService.resolve` (`barcodes/service.py:383-491`). **Store ownership is checked before the shared catalogue.**

| `resolution` | Meaning |
|---|---|
| `store_assignment` | Active store assignment to a product or option |
| `inactive_product` | Owned by an inactive product |
| `inactive_option` | Owned by an inactive option |
| `catalog_suggestion` | No store ownership; approved shared-catalogue hit |
| `unknown` | No match (incl. missing/empty code) |

- Normalization first; **empty code → `unknown`**.
- Inactive resolutions are **terminal** — never fall back to the catalogue or another option.
- **Barcode change rules:** ordinary `PATCH` may only add the first barcode or resend the saved one (else `422 barcode_change_not_allowed`); deliberate change uses `PUT /api/v1/products/{id}/barcode`; prior assignment soft-deactivated with `deactivation_reason` = `changed`/`cleared`; a code changed away is freed for reuse.

### 3.4 Shared barcode catalogue (provenance only)

- `permitted_use ∈ {pending, approved, blocked}`; **only `approved` sources resolve**; ranked by confidence then `last_verified_at`.
- Read in a **nested savepoint** — isolated catalogue failure degrades gracefully to `unknown`.
- **Provenance, never propagation**: `StoreBarcodeAssignment.catalog_entry_id` is provenance only; on entry deletion it is set NULL while the assignment survives.
- **Validation during product creation:** matching active approved entry → `origin="catalog_import"`; mismatched/unapproved/withdrawn/missing → ignored, assignment stays `origin="manual"`. Invalid provenance never blocks product creation.
- **No writer exists in `src/`** — sources/entries are seeded/maintained out-of-band.

### 3.5 Stock, receipts & ledger

- Ledger entries are **append-only**; `delta_base_quantity` is authoritative; `receipt_input_quantity NUMERIC(18,6)`; product FK `ON DELETE RESTRICT`.
- `POST /api/v1/products/{id}/stock-adjustments`:
  - `addition` with a `receipt`: `pack` = `pack_count * base_units_per_input_unit`; `custom` = exact `Decimal` input quantity/unit (unit family must match base unit: `piece`; `gram`/`kilogram` ×1000; `millilitre`/`litre` ×1000). Non-representable → `422 invalid_stock_receipt`.
  - `correction` with `delta_base_quantity` (negative allowed) and a non-empty `reason`.
- Both shapes together → `422`. Result driving stock negative → `422`.

### 3.6 Mobile snapshot imports

`POST /api/v1/imports/mobile-snapshot` (`imports.execute`, `Idempotency-Key` required):

- **Target store must be empty**, else `409 store_not_empty`.
- Imports products, **generic** barcode assignments (`origin="catalog_import"`), selling options (kind derived when omitted), bills, bill lines, ledger entries; returns counts.
- **Atomic validation:** product `stock_base_quantity` must equal the sum of ledger deltas, else `422` and **nothing is written**; text over column limits → `422`; bill line referencing another product's option → `422 snapshot_relationship_invalid`.
- Idempotent replay with the same `import_id` returns the same result.

### 3.7 Integer money rules

All money is integer paise; quantities integer base units; rounding is half-up applied **exactly once** at the line boundary (`shared/money.py`). No floating point in price math (`test_money.py`).

---

## 4. Product Images & Barcode-less Suggestions (Visual Recognition)

Three sub-projects, each with a spec + plan:

| Sub-project | Delivers | Status |
|---|---|---|
| **A** Product images | Capture, upload, storage, delete of up to 5 photos/product; thumbnails; **no** recognition | Code + migrations + tests present (spec header stale: "Proposed") |
| **B** Embedding index | Embed barcode-less product photos; `POST /api/v1/product-matches` ranked suggestions | Code implemented (`src/visual/*`, 2 migrations) |
| **C** Suggestions in billing | On-device still capture + ML Kit crop + call B, one-tap chips behind a flag | Spec says "Implemented on branch `feature/barcodeless-suggestions-billing`; verified on one device" |

**Preserved boundary:** A "only collects, stores and serves photos"; B "only produces the suggestion list for an image" and does not touch any screen; C adds billing UI. Billing's barcode hot path is untouched; the architecture doc states "Do not create separate billing logic for scan, search and image recognition."

### 4.1 Product images — storage & pipeline

- Table `product_images` (`catalog/image_models.py`) kept separate so product reads never pull bytes; blobs (`content`, `thumbnail`, `embedding`) are `deferred=True`.
- Constants: `MAX_IMAGES_PER_PRODUCT=5`, `MAX_STORED_BYTES=524288`.
- **Processing** (`catalog/image_processing.py`): reject empty/>5 MB; accept `{JPEG, MPO, PNG}`; reject >40 MP before full decode; `exif_transpose` (orientation applied, **metadata/GPS stripped**); alpha flattened to white; full ≤1024 px re-encoded as JPEG descending quality until ≤512 KB; thumbnail ≤256 px JPEG q80; `content_type="image/jpeg"`; sha256 of re-encoded content. Runs **off the event loop** via threadpool.
- **Upload**: process → lock owned product → dedupe by `content_sha256` (returns existing, HTTP 200) → count check (**409 `image_limit_reached`**, enforced under the row lock so concurrent uploads at 4 yield exactly one 201) → insert with `position=count`.
- **Ownership/safety**: every query scoped by `store_id`; wrong store/missing → 404; inactive products refuse bytes (`404`); delete is a hard delete that **compacts positions**; deleting the primary promotes the next; deleting the product cascades.
- **Endpoints** (`catalog/image_router.py`): `POST/GET /api/v1/products/{id}/images`, `PUT .../images/order`, `GET .../images/{image_id}?size=thumb|full` (private cache, ETag, nosniff), `DELETE .../images/{image_id}`.

### 4.2 Embeddings (sub-project B)

- `MODEL_ID = "dinov2-small-onnx-v1"`, `EMBEDDING_DIM = 384` (`visual/embedder.py`); DINOv2-small via **ONNX Runtime, CPU**. Preprocess: resize shortest edge 256 bicubic, centre-crop 224, ImageNet mean/std, L2-normalised. Vectors packed little-endian float32 → **1536 bytes**.
- **When photos get embedded:** on upload of a barcode-less product (background task, only for new rows); when a product becomes barcode-less (barcode cleared). **Pre-existing photos are NOT backfilled.** Embedding failure never fails/rolls back an upload or barcode change. **Never at match time** except embedding the query image.
- `index_image` uses **two short sessions** — reads content in one, runs the model with **no DB connection held**, writes the vector in another (proven by pool `checkedout()==0` during embed). `index_product` re-embeds when `embedding_model != embedder.model_id`.
- Vectors live in `product_images.embedding` (+ `embedding_model`). No pgvector, no ANN index, no backfill job.
- Config: `EMBEDDING_MODEL_PATH` (unset → `get_embedder()` returns `None`), `MATCH_MIN_SCORE` default 0.5. Weights never committed (`models/` git-ignored); `scripts/fetch_embedding_model.py` refuses non-permissive licences.

### 4.3 `POST /api/v1/product-matches`

- Multipart `file`; requires auth + `X-Store-ID`; permission **`catalog.read`**.
- Response: `{model_id, matches:[{product_id, name, primary_image_id, score}]}`.
- **Candidates:** caller's store only AND active AND `embedding IS NOT NULL` AND matching model AND **NOT** any active barcode assignment (generic or pack). Weighted best score per product; top 5; `score >= MATCH_MIN_SCORE`.
- **Score:** cosine = dot product of L2-normalised vectors.
- **"Suggestion only; billing never depends on it."** No billing route accepts a match as a bill line; no auto-add.
- **`503 matching_unavailable`** when the model is unavailable or `match` raises; uploads/product saves/billing behave exactly as before. Callers treat 503/timeout/empty as "no suggestions."

### 4.4 On-device side (sub-project C)

Feature flag `kBarcodelessSuggestionsEnabled` (`--dart-define=SUGGESTIONS_ENABLED`, default true).

- `mlkit_box_finder.dart` — ML Kit single-object detector, returns bounding box or null (labels ignored).
- `object_cropper.dart` — bake orientation, downscale to 1280 long edge, ML Kit box padded 10% if ≥2% area else centre 60% fallback; **never throws**.
- `still_capture.dart` — back camera, high resolution, 8 s timeout, disposes unawaited.
- `product_match_repository.dart` — multipart POST, 8 s timeout.
- `suggestion_controller.dart` — pauses scanner, runs capture→crop→match wrapped in a **25 s overall timeout**, empty on any error, **resumes the scanner exactly once**.
- `suggestion_chips.dart` — up to 5 chips; tapping a chip resolves the product and routes through the **same add path as search** (no new bill-line command). A barcode scan clears chips.

### 4.5 Status & open backlog

Backend A/B/C and Flutter A/B/C are implemented with tests. **Open (improvement backlog, `plans/2026-10-15-barcodeless-suggestions-improvements.md`):** no sync point between `pauseScanner()` and camera open (possible stall); store switch during Suggest can resume a disposed notifier; crop runs on the UI isolate; captured photo file never deleted; `catalog.read` not checked before Suggest; `MATCH_MIN_SCORE` not tuned; barcode-scan speed not measured; iOS deployment target mismatch (15.0 vs ML Kit pods 15.5).

---

## 5. Identity, Stores, RBAC & Backend Foundation

### 5.1 Auth model (Firebase phone auth)

- Flutter performs Firebase phone OTP; FastAPI verifies the Firebase ID token with the Admin SDK; PostgreSQL owns all business identity/authorization. The backend never generates/stores/sends OTPs, passwords, tokens.
- `AdminSdkTokenVerifier.verify_token` (`identity/firebase.py:49-107`): invalid/expired/revoked/disabled → **401 `invalid_auth_token`**; `CertificateFetchError`/provider errors → **503 `identity_provider_unavailable`**; diagnostics never surface. Requires non-empty `uid` + `phone_number` claims.
- `FakeFirebaseTokenVerifier` installed **only** via pytest dependency override; a normally-configurable dev server rejects forged tokens.
- `get_current_user` (`identity/dependencies.py:50-86`): loads by `firebase_uid`; absent → 401; `is_active=False` → **403 `user_disabled`**; phone change → advisory lock `user:phone:<n>`; conflict → **409 `phone_number_conflict`**.
- **Bootstrap** `POST /api/v1/auth/bootstrap`: bearer + Idempotency-Key; advisory locks on UID and phone serialize concurrent bootstrap; new user requires `display_name` (**422 `display_name_required`**) and creates exactly one `User`, **no store**; returns `{user, stores, pending_access_requests, is_new_user}`. `GET /api/v1/auth/me` returns `{user, stores}`.

### 5.2 Multi-tenancy & RBAC

- `get_current_tenant` (`stores/dependencies.py:83-129`): requires `X-Store-ID`; loads **active** membership (suspended is invisible → 404); owner ⇒ `ALL_PERMISSIONS`; staff ⇒ union of role permissions.
- `require_permission(code)` → 403 `permission_denied` on miss; `require_store_owner` for owner-only routes.
- **Permission model** (seeded: 12 permissions, roles `inventory` + `cashier`):

| Permission | Owner | Inventory | Cashier |
|---|---:|---:|---:|
| `store.read` | ✔ | ✔ | ✔ |
| `store.users.manage` | ✔ | – | – |
| `catalog.read` | ✔ | ✔ | ✔ |
| `catalog.write` | ✔ | ✔ | – |
| `inventory.read` | ✔ | ✔ | ✔ |
| `inventory.adjust` | ✔ | ✔ | – |
| `billing.read` / `create` / `update` / `complete` / `cancel` | ✔ | – | ✔ |
| `imports.execute` | ✔ | – | – |

Additive only; multiple roles union; no deny rules or per-user overrides. Owner permissions are implicit (not stored as role rows).

**RBAC navigation** (`docs/mobile/specs/2026-10-13-home-and-workspace-navigation-design.md`): Billing ⇐ `billing.read`; Inventory ⇐ `inventory.read`; Staff ⇐ `store.users.manage`. UI hiding never replaces backend checks; a 403 triggers session refresh and returns the user to an allowed destination.

### 5.3 Store access flow (join code → request → decide → membership → audit)

- **Join code** (`stores/join_code.py`): alphabet excludes `0 O 1 I`, length 6, generated with `secrets.choice`; permanent, non-rotatable, stored plaintext (explicit local-MVP trade-off).
- **Store creation** `POST /api/v1/stores` (bearer + Idempotency-Key, body `{name, store_type}`): trims/validates name, generates a unique join code (`ON CONFLICT DO NOTHING` retried ≤10×), creates `Store` + one `owner` membership in one transaction.

| Step | Endpoint | Notable behavior/errors |
|---|---|---|
| Submit | `POST /store-access-requests` | invalid/absent code → 404 `invalid_join_code`; already member → 409 `already_store_member`; pending exists → 409 `access_request_pending` |
| List own | `GET /store-access-requests/mine` | all statuses, newest first |
| Owner reads code | `GET /stores/current/join-code` | `store.users.manage` |
| Owner lists requests | `GET /stores/current/access-requests?status=` | display_name + verified phone; **Firebase UID not exposed** |
| Approve | `POST /stores/current/access-requests/{id}/approve` | If-Match + Idem; body `{role_codes}`; not-pending → 409 `access_request_decided`; creates active staff membership + roles + audit |
| Reject | `.../reject` | If-Match + Idem; no membership created |
| List memberships | `GET /stores/current/memberships` | owner read-only + staff with roles/status |
| Update membership | `PATCH /stores/current/memberships/{id}` | owner target → 409 `owner_membership_immutable`; **complete role-set replacement**; `suspended` preserves roles |

- **Audit events** (`store_access_audit_events`): append-only; actions `access_requested|access_approved|access_rejected|roles_replaced|membership_suspended|membership_reactivated`; `request_id` sanitized ≤128 chars.

### 5.4 Store type

- `StoreType` Literal of exactly 8 values: `kirana_grocery, pharmacy, stationery, hardware, clothing, electronics_mobile, food_beverage, general_retail` (`stores/types.py`). Personalizes defaults **only** — must not affect permissions, units, products, billing, inventory, barcode behavior or tenant isolation.
- Persisted `stores.store_type` (`String(40) NOT NULL`, 8-value CHECK; migration backfills `general_retail`). Required on create (422 otherwise); flows through bootstrap `StoreMembershipSummary.store_type`. Flutter mirror: `store/app/lib/features/auth/domain/store_type.dart`.

### 5.5 Backend foundation

- **Modular monolith**: `main.py` builds the app, adds `RequestIDMiddleware` (+ CORS if configured), registers exception handlers, defines health routes, includes routers.
- **Config/security**: production validator rejects missing `FIREBASE_PROJECT_ID`, wildcard CORS, default dev DB creds. `shared/security.py` retains only `normalize_phone_number` (password/JWT code removed).
- **Database**: async engine (`pool_pre_ping`, connect timeout) + `async_sessionmaker`; session rolls back on exception.
- **Observability**: `X-Request-ID` middleware; validation errors sanitized (strips `input`/`ctx`/`url`); catch-all 500 returns generic `internal_error` + request id.
- **Health**: `/health/live` → `{"status":"live"}`; `/health/ready` runs `SELECT 1`.
- **Testing**: `scripts/run_tests.sh` = docker postgres → create `retail_db_test` → `alembic upgrade head` → `alembic check` → `ruff format --check` → `ruff check` → `mypy` → `pytest`. Conftest TRUNCATEs identity/store/idempotency tables, installs the fake Firebase verifier via override, and disables the real embedder.

### 5.6 What the Firebase remediation changed (baseline `fb97cb9` → `0bf8113`)

1. Real `AdminSdkTokenVerifier` by default; fake only via override; provider errors sanitized; cert fetch → 503.
2. Destructive migration replaced with a `DO $$` guard requiring an empty DB; downgrade raises.
3. Atomic claim/replay idempotency engine (`INSERT … ON CONFLICT`, waiter replay).
4. Resource-exact canonical hashing (path params + body + `If-Match`); DELETE separated from PATCH route recording.
5. Advisory locks serialize first bootstrap by UID/phone; phone-conflict → 409.
6. Self-contained runner + opt-in emulator smoke boundary.
7. Docs consolidated; old password docs marked superseded.

---

## 6. Flutter Mobile App (Architecture, Features, UX)

### 6.1 Stack & bootstrap

Dart package `maneeo`; Flutter, Material 3, Android-first (physical target: moto g31). State: `flutter_riverpod` (no codegen). Persistence: `drift` (local cache/tests only). Networking: `http`. Auth: `firebase_core` + `firebase_auth`. Scanning/camera: `mobile_scanner`, `camera`, `image_picker`, `google_mlkit_object_detection`. Payments: `qr_flutter`. `main()` initializes Firebase then `ProviderScope` (overriding `photoCaptureProvider`). `_AppRoot` switches top-level surface on `sessionControllerProvider` state.

### 6.2 Core layer (`lib/core/**`)

- **Config**: `AppConfig.fromEnvironment()` reads `--dart-define=API_BASE_URL`; release must be `https://`, debug falls back to a LAN default.
- **Feature flags**: `kBarcodelessSuggestionsEnabled` (default true).
- **Money**: integer paise (`Money.fromPaise`), formatted `en_IN` ₹.
- **Quantity**: `BaseUnit {piece, gram, millilitre}`; `formatQuantity` trims trailing decimals; `priceForBaseQuantity` half-paise upward rounding.
- **API client**: single transport owner; sets `Authorization`, `X-Store-ID`, `Idempotency-Key`, `If-Match`; on 401 force-refreshes the token and replays once, then ends the session; parses the structured error envelope into typed exceptions.
- **Errors**: sealed `AppException` hierarchy mapping backend codes (`ValidationException`, `InsufficientStockException`, `VersionConflictException`, `IdempotencyConflictException`, `DuplicateBarcodeException`, `ProductNotDeletableException`, `UpiNotConfiguredException`, …).
- **Drift schema**: `Products`, `SellingOptions`, `StockTransactions`, `Bills`, `BillLines`, `Customers`, `BillSettlements`, `StorePaymentProfiles` (local cache/tests only).
- **Providers**: one wiring graph (`apiClientProvider`, remote repositories, feature controllers); providers `watch(selectedStoreIdProvider)` and invalidate on store switch/sign-out.
- **Theming**: Material 3 `app_theme.dart` + `app_colors.dart`.

### 6.3 Feature architecture

**Auth & onboarding** — `SessionController` exposes a sealed `SessionState` (`Initializing`, `SignedOut`, `NeedsProfile`, `NeedsStoreAction`, `PendingApproval`, `NeedsStoreSelection`, `Ready`, `Error`). `FirebaseAuthGateway` wraps phone/OTP/token; `OnboardingPreferences` persists the last store; screens: welcome, phone sign-in, profile setup, store action/path, create store, join store, store selection, pending approval, users.

**Home & RBAC** — permission-aware task launcher (no dashboard figures, no bottom nav); cards open workspaces via `_openWorkspace(permission:)` + `_WorkspacePermissionGuard`; Billing opens immersive.

**Inventory** — `InventoryPage` (debounced search 300 ms, 50-item paging, pull-to-refresh, permission-gated FAB/add-stock, inactive entry, scan entry, per-row ledger/add-stock). `InventoryController` orchestrates create/update/receive/correct/deactivate/restore/permanent-delete/change-barcode with idempotency-key retention via a canonical payload signature. Two-step product form (identity → ways to sell) with dirty-guard, version-conflict card, barcode-change with retained keys, photos section. `DefaultSaleMode {item, looseQuantity, fixedPackOnly}` + `PackEntry`. Stock pages: receive (fixed-pack stepper vs custom quantity+cost), correction sheet, ledger sheet, inactive products, restore flow, barcode capture page.

**Scanner** — `ScanGate` debounce (1500 ms cool-off + debounce window; a barcode must leave frame or cool off before rescanning). `ScanIntakeCoordinator` admits one active asynchronous scan plus at most one pending distinct barcode, with busy admission before `ScanGate`. `BarcodeScannerView` wraps `mobile_scanner` (continuous feed, overlay, tap-to-focus); `SingleCameraScanner` recreates its `CameraController` after lifecycle loss. Both camera paths are lifecycle-owned through a generation-safe coordinator, and failures are typed (`permissionDenied`, `restartFailed`, `unavailable`).

**Billing workspace** — `BillingWorkspaceController` + `BillingWorkspaceState` authoritative for active draft, scan session, drawer, pause reasons, and `CameraFailure? cameraFailure`: `ScannerStatus {ready, lookingUp, adding, added, needsQuantity, notFound, rejected, switchingBill, cameraUnavailable, paused}`, `BillingDrawerState {collapsed, expanded}`, `ScannerPauseReason {billExpanded, sheetOpen, suggestionCapture, checkoutOpen, backgrounded, billSwitching, error}`, immutable `ScanSession`. `billing_page.dart` owns the external `MobileScannerController` lifecycle and builds `CameraFirstBillingWorkspace`. Presentation set includes bill drawer, cart, action bar, camera header, scan guide, recent-bill bar, all-bills sheet, suggestion chips, product search sheet, unknown-barcode sheet, draft switcher, quantity sheet.

**Checkout** — `CheckoutController` state machine over `{closed, selectingMethod, cashEditing, upiWaiting, creditEditing, submitting, paidSuccess, creditSuccess, recoverableFailure, stockShortage}`; views for payment selection, cash, UPI, UPI setup, credit, success. Completion only via `POST /api/v1/bills/{id}/checkout`.

**Suggestions** — see §4.4.

### 6.4 State-management patterns

- Riverpod 3 without generators: `Notifier`/`NotifierProvider` for mutable controllers; `Provider` for wiring; `FutureProvider(.family)` for reads.
- Immutable state + `copyWith` everywhere.
- **Intent-level controller methods, not toggles** (e.g. `beginBillReview()` / `finishBillReviewCollapse()` — idempotent atomic updates).
- Store-scoped invalidation on store switch/sign-out; `invalidateProducts()` after mutations.
- Idempotency identity: payload signatures/hashes decide reuse vs regenerate a UUID key.
- Dependency direction: screens → controllers → repository interfaces → HTTP impls → `ApiClient` → FastAPI → PostgreSQL. Widgets never build payloads or own retry identity.

### 6.5 Backend communication

Remote repositories behind domain interfaces; Drift implementations retained for tests only for domains that have not moved local-first (e.g. `DriftProductRepository.receiveStock` throws `UnsupportedError`). **Billing draft mutation is local-first** when `OFFLINE_DRAFTS_ENABLED` is on: `LocalFirstBillingRepository` applies each create/rename/add/quantity/remove/cancel to the Drift projection and an immutable outbox atomically, then schedules coalesced draft sync without waiting for the network. Checkout is online-only and its preflight drains ordered outbox batches (max 100 per batch, 50 batches) until the target bill is clear. With the flag off, Billing uses the remote adapter and writes fail visibly and stay retryable. Versioned remote mutations send `If-Match`; `version_conflict` reloads the server record. One UUID key per unchanged logical mutation, retained across uncertain retries; changed payload → new key.

### 6.6 Test coverage

Full suite on 2026-10-19: **1,281 passed / 3 skipped**; focused `test/features/scanner`, `test/features/billing`, and `test/features/offline` suites: **580 passed**. These are widget/unit results, not device evidence. Representative per-file counts (recorded earlier and possibly stale): `billing_workspace_controller_test` (37), `remote_product_repository_test` (31), `inventory_page_test` (28), `product_photos_controller_test` (24), `product_form_page_test` (23), `billing_repository_test` (21), `quantity_preview_test` (21), `product_photos_section_test` (20), `product_repository_test` (20), `scanning_workspace_test` (20), `receive_stock_page_test` (17), `checkout_controller_test` (14), `product_lifecycle_flow_test` (15), `sale_decision_test` (13), `billing_lifecycle_test` (12+), `billing_permissions_test` (11), plus core/network/theme, auth/RBAC, scanner, and suggestions suites.

### 6.7 Camera-first billing rework

Branch `feature/camera-first-billing`. Design: `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md`.

| Phase | Deliverable | Status |
|---|---|---|
| 1 — Lifecycle foundation | `BillingDrawerState`, `ScannerPauseReason.billExpanded`, idempotent `beginBillReview()/finishBillReviewCollapse()`, pinned scanner config, one persistent controller | Code complete; prior device claim reclassified (see §8) |
| 2 — Two-detent surface | `CameraFirstBillingWorkspace`, `BillingBillDrawer` (deterministic snap), header/scan-guide, integrated `BillingPage`, a11y at 360×640 @200% | Code complete; prior device claim reclassified (see §8) |
| 3 — Flow integration & hardening | Child-flow pause-reason wrapper, race construction, ordered Back, camera-render isolation, full regression, physical-device checklist | **Code complete; physical-device verification NOT RUN** |

Approved decisions: camera is the edge-to-edge background; the bill is a persistent collapsed/expanded drawer; backend/checkout contracts unchanged; physical-device verification required before "done."

### 6.8 Scanner reliability work (2026-10-19)

Plan/spec: `docs/superpowers/plans/2026-10-19-billing-scanner-reliability.md`, `docs/superpowers/specs/2026-10-19-billing-scanner-reliability-design.md`. Implemented in code:

- route snapshots restore collapsed scanning vs expanded review after child routes, including background dismissal;
- typed camera failures (`permissionDenied` → Open settings; `restartFailed`/`unavailable` → Try again) and one shared disclosure around both scanner implementations;
- external `MobileScannerController` lifecycle ownership plus single-camera recreate-on-resume;
- one active + one pending distinct barcode intake with deliberate drops, never an unbounded queue;
- post-commit local-mutation sync (draft-only) and target-aware ordered checkout drain;
- one live-region scanner announcement, 48×48 controls, and route focus restoration;
- a measured widget-level scanner-identity baseline with no speculative rebuild refactor.

Automated evidence: `flutter analyze` clean, formatting clean, full suite 1,281 passed / 3 skipped. **Physical-device scenarios (child-route return, image picker, background/resume, Settings permission change, camera contention, five rapid lifecycle cycles, portrait enforcement, predictive back, TalkBack, switch access, 200% text) are NOT RUN** — no Android device was attached. No physical-device readiness is claimed.

---

## 7. Product Strategy, Research & Project Status

### 7.1 The product

- **Purpose:** Android Flutter app for small shopkeepers; first usable release covers inventory entry and billing; establishes clean boundaries for the backend.
- **User:** the shopkeeper at a neighbourhood kirana counter, single-handed, often under queue pressure; later staff roles.
- **Positioning:** local-first MVP that earned the right to freeze server contracts; the long-term product remains server-authoritative (online checkout) while Billing drafts are local-first behind `OFFLINE_DRAFTS_ENABLED`. General offline sync beyond Billing drafts is not an early priority.
- **Proving ground:** Motorola moto g31, Android 12 / API 31.

**Product principles:** keep billing fast enough for a counter (network features must not make scanning feel slow); require shopkeeper confirmation for uncertain matches/payments/corrections; preserve an auditable ledger; treat each store as an isolated tenant from the first schema; barcode printing optional (barcode-less products stay searchable); introduce complexity only when a milestone needs it; snapshot bill lines.

### 7.2 Domain research conclusions

- **One-stock-pool model (central shift):** the shop owns *a quantity of a commodity* and chooses legitimate ways to receive and sell it. Do **not** bake `is_loose_product` into the database — a product can be both loose and packed.
- **Loose vs packed is global, not India-only** (Duka/kirana/warung/sari-sari; FAO cereals; UK loose-food guidance; GS1 variable-measure). India differs in scale/context, not inventory mathematics.
- **Canonical stock basis** immutable after first ledger entry; kg/L are display/input conversions, not separate pools.
- **Two selling-option kinds** (`measured` vs `fixed`); **pack price must not be mechanically derived** from loose price.
- **ERP precedent:** ERPNext/Odoo keep many transaction UOMs + **one Stock UOM**, separate Purchase UOM, pooled balance.
- **Pooled limitation:** a pooled balance cannot tell whether 25 kg is one sealed sack or loose stock → MVP must not promise sealed-pack availability.
- **Exact arithmetic:** never binary floating point; one documented rounding rule at the line boundary.
- **Returns** reference the original bill line and reverse the exact original quantity/snapshot, capped at amount sold.
- **Cross-dimension conversion** (kg↔L) excluded without product-specific density.
- **Compliance cautions** (a policy layer in front of sale modes): Legal Metrology Act 2009 (metric units mandatory; weighing transaction not exempt just because loose); FSSAI hygiene (Schedule 4); edible oil loose sales **disabled by default**; cigarettes — COTPA bars sales to <18 and within 100 yards of schools, state-specific loose-sale restrictions; **do not use cigarettes as onboarding copy**; a conversion (1 pack = 12 sticks) must not auto-authorize selling 1 stick. Research is not legal advice.
- **Phone-first POS UX evidence:** progressive disclosure; Android a11y ≥48×48 dp, ≥12 sp body, ≥4.5:1 contrast, test at 200% font scale; price labels carry their basis ("Selling price for 1 kg"); opening stock independent of default sale qty; stock entry asks how stock arrived; package barcode = one-step fast add; generic code opens one quantity sheet; success feedback only on confirmed server mutation; insufficient stock keeps the requested amount visible with inline correction; online-required with "Outcome unknown" handling.

### 7.3 MVP scope & delivery

**Milestone 0** exit gate: automated tests pass; real barcodes scan reliably on the physical phone; restarts preserve data and drafts; completing a bill deducts stock exactly once.

| Milestone / feature | Repo / branch | Status |
|---|---|---|
| **M0 — Mobile MVP (Flutter/Drift, local)** | `app` | **Done, device-verified** (82 tests; smoke 2026-10-07 rev `177b1c8`, 69 tests, all 10 physical scenarios pass) |
| **M1 — Backend foundation + Firebase remediation** | `backend` | **Implemented through `0bf8113`** (42 passed / 1 skipped) |
| **Backend billing workspace + checkout** | `backend` `feat/billing-checkout` | **Complete & verified** 2026-10-10 (77 passed / 1 skipped) |
| **Flutter billing workspace & checkout** | `app` | Tasks 1–9 implemented; local-first draft path behind `OFFLINE_DRAFTS_ENABLED` (default off); **physical-device verification NOT RUN** |
| **Camera-first billing Phase 1** | `app` `feature/camera-first-billing` | Code complete; prior device claim reclassified (see §8) |
| **Camera-first billing Phase 2** | `app` `feature/camera-first-billing` | Code complete; prior device claim reclassified (see §8) |
| **Scanner reliability & local-first billing (2026-10-19)** | `app` | Tasks 1–10 implemented; automated suites pass; **physical-device verification NOT RUN** |

### 7.4 Long-term roadmap

| # | Milestone | Theme / notable exit gate |
|---|---|---|
| 0 | Mobile Inventory & Billing MVP | Local catalog, loose/whole selling, drafts, one phone |
| 1 | Backend Foundation & Account Ownership | Durable source of truth; tenant boundaries; idempotency; one-time migration |
| 2 | Staff Roles & Store Operations | Permission matrix as backend capabilities; audit entries; optional PIN backed by real session |
| 3 | Product Enrichment & Visual Identification | Online barcode lookup as **editable suggestions**; embeddings + vector search with **mandatory confirmation** |
| 4 | UPI Payment Requests | Dynamic UPI URI/QR; separate requested/marked-paid/provider-verified; never claim success from a QR display alone |
| 5 | Reports & Business Controls | Summaries by product/staff/option/payment; reconcile against immutable ledgers |
| 6 | WhatsApp Customer Ordering Agent | Store-scoped catalog search; conversational cart; shop acceptance queue; stock revalidated at acceptance (carts don't reserve); prompt-injection defenses |
| 7 | Multi-Store, Reliability & Commercial Readiness | Multi-store switching; backups/restore drills; observability/rate-limit/security; compliance for launch market |

Recommended order: complete + pilot local MVP → refine selling units/product entry/drafts from observation → backend foundation + owner accounts → staff roles + auditability → Product Enrichment **or** UPI → reporting → WhatsApp → commercial hardening.

### 7.5 Project status

**DONE:** M0 local MVP; backend foundation + Firebase remediation; backend billing workspace/customer/payment-profile/atomic checkout; Flutter billing Tasks 1–9; camera-first billing Phases 1–2 code; scanner reliability Tasks 1–10 code.

**IN PROGRESS:** Physical-device verification for camera-first Phase 3 and the 2026-10-19 scanner-reliability work (**NOT RUN** in this environment; see the device checklists).

**PLANNED / awaiting review:** Flutter Firebase phone auth + bearer-token API integration + store selection (next separately planned phase); loose & packaged selling implementation plan (17 tasks, coding not authorized); barcode resolution contract (proposed).

**BLOCKED / pending external setup:** Firebase Auth Emulator smoke test (local Firebase CLI tooling; the single skipped test); no production Firebase project (no real SMS verified); cloud hosting, production HTTPS/domain, Play signing/release, CI/CD deferred.

**Deferred feature work (named):** PSP dynamic-QR verification; credit repayments/ledger; thermal-printer receipts; general offline mutation/sync outside Billing drafts (Billing draft outbox sync is implemented behind `OFFLINE_DRAFTS_ENABLED`); bill printing, daily summaries/cash reconciliation, WhatsApp receipts, cloud sync/multi-device.

### 7.6 Known gaps, risks & open questions

**Scanner/billing speed audit (2026-10-14, static — no latency benchmark run):**

| Sev | Risk |
|---|---|
| **P0** | Barcode lost under fast scanning — **addressed in code** by `ScanIntakeCoordinator` (one active + one pending distinct barcode; busy admission before `ScanGate`) with automated tests. Device behavior **NOT RUN**. |
| **P1** | Billing startup over-fetch — superseded for local-first drafts, which read Drift projections; the remote adapter and its full-bill list remain the fallback when `OFFLINE_DRAFTS_ENABLED` is off and for history. |
| **P1/P2** | Per-mutation payload growth — superseded for local-first draft edits (atomic Drift + outbox, batched sync); the remote-first fallback still uses the existing full-bill mutations. |
| **P2** | Broad Flutter rebuilds — a widget-level scanner identity baseline was recorded (`docs/billing/verification/2026-10-19-billing-scanner-performance.md`); no speculative refactor. Device frame profiling **NOT RUN**. |
| **P2/P3** | SQL round trips & camera tuning — not attempted; measurement still required. |
| Gate | Widget identity evidence exists; **device instrumentation, jank, thermal, and battery numbers are NOT RUN** — no Android device attached. |
| Boundary | Caching as a separate feature is partially superseded: Billing drafts now use a local-first Drift working store + outbox behind a flag; catalogue reads were already cached. Do not add scanner-only caches. |

**Product/model limitations:** pooled stock cannot distinguish sealed vs open; deliberate MVP exclusions (package-instance tracking, lots/expiry, serials, density conversion, scale integration, GS1 variable-measure parsing, FIFO/average-cost profit); compliance unresolved (per-state counsel required); rounding rule not yet chosen; GS1 needs a Flutter scanning-library capability audit; UX tap-count targets unproven and untested in local languages.

---

## 8. Cross-cutting: Documentation Drift, Contradictions & Superseded Sources

A consolidated reference is only trustworthy if it says which sources to ignore. Register:

| Area | Source | Status / correction |
|---|---|---|
| Backend foundation (auth) | `docs/backend/specs/2026-10-07-backend-foundation-design.md`, `.../plans/2026-10-07-backend-foundation-plan.md` | **SUPERSEDED** (phone+password, Argon2id, JWT, `device_sessions`). Use the Firebase spec + remediation plan. |
| Product-form remediation | `docs/inventory/plans/2026-10-11-product-form-base-unit-and-selling-options-remediation.md` | **SUPERSEDED**; do not execute. |
| Original design (local-only MVP) | `docs/2026-10-06-retail-inventory-billing-design.md` | Its "Explicit Exclusions"/"Future Evolution" (no backend/auth/UPI) are historical; those now exist. Its data-model principles remain valid. |
| ERD | `docs/architecture/entity-relationship-diagram.md` | **STALE**: `PRODUCTS` omits lifecycle columns; `store_barcode_assignments` omits `deactivation_reason`; `bill_lines` omits cost snapshots; entire `product_images` table absent. |
| Barcode release | `entity-relationship-diagram.md:342-344` | **INCORRECT**: says deactivating a fixed option deactivates its barcode. The lifecycle spec overrides: ownership remains resolvable when sale availability is inactive. |
| Billing design error names | `docs/billing/specs/2026-10-10-billing-checkout-and-settlement-design.md:335-349` | **SUPERSEDED** `customer_required_for_credit` → actual `invalid_checkout`; `idempotency_key_reused` → `idempotency_conflict`. |
| Billing spec/plan status | `docs/billing/specs/2026-10-10-billing-backend-implementation-spec.md`, `.../plans/...` | **STALE** "implementation not authorized"; the feature is shipped and verified. |
| UPI reference | Billing spec §5.4 | Says "generated reference"; actual contract is **client-provided** (1–100 chars). |
| Images accepted formats | `docs/inventory/specs/2026-10-14-product-images-design.md:89` | Says "JPEG and PNG"; code also accepts **MPO**. |
| Image/embedding spec status | specs A/B | **STALE** "Proposed, awaiting review" while code + migrations + tests exist. |
| Suggest button placement | `docs/inventory/plans/2026-10-15-barcodeless-suggestions-in-billing-plan.md` | Plan adds the button to `billing_action_bar.dart`; implementation places it in `billing_scanner_panel.dart`/`billing_scan_guide.dart` (plan superseded; the key is duplicated in both widget files). |
| Test-DB refusal | plan C | "Suite refuses non-test DB names" **not implemented**. |
| `store.manage` permission | `stores/dependencies.py:19-35` vs migration `d1e4c82b09a1` | In `ALL_PERMISSIONS` and gates bill cost, but **absent** from the design matrix and the seeded permissions. |
| Base-unit DB constraint | `catalog/models.py:86-89` | `products.base_unit` has **no CHECK** restricting it to the three values (enforced only on `bill_lines`/catalogue). |
| Plan vs code freshness | `docs/plans/2026-10-09-store-users-roles-access-plan.md`; `docs/mobile/plans/2026-10-14-phase-a/b/c-*.md` | Plan checkboxes unchecked / "In Progress" though the code exists — **planning docs lag the code**. |
| Camera-first spec scope | `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md` | Supersedes the split-vertical billing **layout** only; explicitly Flutter-only, changes no backend contract. |
| Scanner/billing speed audit | `docs/audits/2026-10-14-scanner-and-billing-speed-audit.md` | **PARTIALLY SUPERSEDED (2026-10-19):** its online-first draft path is superseded by local-first Billing drafts (flag-gated); P0 addressed by intake coordination. Device measurements remain NOT RUN. |
| Camera-first device checklist | `docs/billing/verification/2026-10-16-camera-first-billing-device-checklist.md` | **CORRECTED (2026-10-19):** unsupported device PASS claims removed; automated evidence labelled separately; every physical-device scenario is NOT RUN. |
| Duplication | Product/Barcode/SellingOption model | Stated in the 2026-10-06 design, the ERD, and the boundaries doc; barcode-resolution contract appears in both the dedicated spec and the lifecycle doc. |

---

## 9. Consolidated Status Board

| Capability | Backend | Flutter | Notes |
|---|---|---|---|
| Firebase phone auth + bootstrap | ✅ | ✅ | Emulator smoke test pending; no production SMS verified |
| Stores, join code, access requests, RBAC, audit | ✅ | ✅ | Plans lag code |
| Store type (8 values) | ✅ | ✅ | Personalizes defaults only |
| Catalog product lifecycle (deactivate/restore/delete) | ✅ | ✅ | Base-unit lock = stock history or open draft |
| Selling options (measured/fixed, complete-list PATCH) | ✅ | ✅ | Never hard-deleted |
| Barcode resolution (5 outcomes) | ✅ | ✅ | Store ownership before catalogue |
| Shared barcode catalogue | ✅ | n/a | No in-repo writer; provenance only |
| Stock receipts / corrections / ledger | ✅ | ✅ | Append-only, product FK RESTRICT |
| Mobile snapshot import | ✅ | n/a | Requires empty target store |
| Billing workspace + draft bills | ✅ | ✅ | Local-first Drift drafts + outbox behind `OFFLINE_DRAFTS_ENABLED` (default off); server-backed when off |
| Atomic checkout (cash/UPI/credit) | ✅ | ✅ | No settlement bypass; total rollback; checkout drains ordered outbox first and stays online-only |
| Customers + payment profile | ✅ | ✅ | Upsert inside checkout under advisory lock |
| Product images (≤5, thumbnails) | ✅ | ⚠️ | Flutter upload picker currently null; local store only |
| Embeddings + product-matches | ✅ | ✅ | Suggestion-only; 503 when unavailable |
| Barcode-less suggestions in billing | ✅ | ✅ | Feature-flagged; improvement backlog open |
| Camera-first billing workspace | n/a | 🚧 | Phases 1–2 code; Phase 3 + scanner reliability code complete; physical-device verification NOT RUN |
| Offline mutation/sync | ✅ | ✅ | Billing drafts only (create/edit/cancel/lines) via outbox; checkout and other domains remain online-only |
| UPI provider verification, refunds, reports | ✖ | ✖ | Deferred (roadmap M4/M5) |

Legend: ✅ implemented · 🚧 in progress · ⚠️ partial · ✖ not implemented/deferred

---

## Appendix A — Unified API Endpoint Index

All routes under `/api/v1`. All require `Authorization: Bearer <Firebase ID token>`; store-scoped routes also require `X-Store-ID`. Versioned mutations require `If-Match: "<int>"`; all non-GET mutations require `Idempotency-Key` (UUID) unless noted.

### Auth & identity

| Method | Path | Permission | Notes |
|---|---|---|---|
| POST | `/auth/bootstrap` | Bearer + Idem | Body `{display_name?, store_name?}` |
| GET | `/auth/me` | Bearer | `{user, stores}` |

### Stores & access

| Method | Path | Permission | Notes |
|---|---|---|---|
| POST | `/stores` | Bearer + Idem (no X-Store-ID) | Body `{name, store_type}` |
| GET | `/stores/current` | `store.read` | |
| GET | `/stores/current/join-code` | `store.users.manage` | |
| GET | `/stores/current/access-requests` | `store.users.manage` | `?status=` |
| POST | `/stores/current/access-requests/{id}/approve` | `store.users.manage` | Body `{role_codes}` |
| POST | `/stores/current/access-requests/{id}/reject` | `store.users.manage` | |
| GET | `/stores/current/memberships` | `store.users.manage` | |
| PATCH | `/stores/current/memberships/{id}` | `store.users.manage` | Body `{role_codes?, status?}` |
| POST | `/store-access-requests` | Bearer + Idem (no X-Store-ID) | Body `{join_code}` |
| GET | `/store-access-requests/mine` | Bearer | |

### Catalog & products

| Method | Path | Permission | Notes |
|---|---|---|---|
| POST | `/products` | `catalog.write` | |
| GET | `/products` | `catalog.read` | `?status=active|inactive|all` |
| GET | `/products/by-barcode/{barcode}` | `catalog.read` | |
| GET | `/products/{id}` | `catalog.read` | |
| PATCH | `/products/{id}` | `catalog.write` | complete-list selling options; base-unit rules |
| POST | `/products/{id}/deactivate` | `catalog.write` | |
| POST | `/products/{id}/restore` | `catalog.write` | |
| PUT | `/products/{id}/barcode` | `catalog.write` | deliberate barcode change |
| DELETE | `/products/{id}` | `catalog.write` | 204; `product_not_deletable` reasons |
| GET | `/barcodes/resolve` | `catalog.read` | `?code=` |

### Product images

| Method | Path | Permission | Notes |
|---|---|---|---|
| POST | `/products/{id}/images` | `catalog.write` | multipart; 201 created / 200 duplicate |
| GET | `/products/{id}/images` | `catalog.read` | metadata list |
| PUT | `/products/{id}/images/order` | `catalog.write` | `{image_ids:[...]}` |
| GET | `/products/{id}/images/{image_id}` | `catalog.read` | `?size=thumb|full` |
| DELETE | `/products/{id}/images/{image_id}` | `catalog.write` | 204; positions compacted |

### Inventory & imports

| Method | Path | Permission | Notes |
|---|---|---|---|
| POST | `/products/{id}/stock-adjustments` | `inventory.adjust` | receipt (pack/custom) or correction |
| GET | `/products/{id}/ledger` | `inventory.read` | |
| POST | `/imports/mobile-snapshot` | `imports.execute` | target store must be empty |

### Billing, checkout, customers, payments

| Method | Path | Permission | Notes |
|---|---|---|---|
| POST | `/bills` | `billing.create` | create draft |
| GET | `/bills` | `billing.read` | `?status=&sort=number_desc|updated_at_desc&limit=&cursor=` |
| GET | `/bills/{id}` | `billing.read` | |
| GET | `/bills/{id}/cost` | `store.manage` | cost snapshots |
| PATCH | `/bills/{id}` | `billing.update` | rename |
| POST | `/bills/{id}/lines` | `billing.update` | add priced line |
| PATCH | `/bills/{id}/lines/{line_id}` | `billing.update` | update qty / replace option |
| DELETE | `/bills/{id}/lines/{line_id}` | `billing.update` | |
| POST | `/bills/{id}/cancel` | `billing.cancel` | |
| POST | `/bills/{id}/checkout` | `billing.complete` | discriminated cash/UPI/credit |
| GET | `/customers/lookup` | `billing.complete` | `?phone_number=` |
| GET | `/store-payment-profile` | `billing.complete` | |
| PUT | `/store-payment-profile` | owner only | `{upi_vpa?, upi_payee_name?}` |

### Visual

| Method | Path | Permission | Notes |
|---|---|---|---|
| POST | `/product-matches` | `catalog.read` | multipart; suggestion-only; 503 `matching_unavailable` |

---

## Appendix B — Source Map (authoritative vs superseded)

**Authoritative now:**
- `docs/architecture/product-barcode-billing-boundaries.md` — domain boundaries + invariants.
- `docs/inventory/specs/2026-10-13-product-and-selling-option-lifecycle-design.md` — product/option lifecycle + barcode release.
- `docs/backend/specs/2026-10-07-backend-foundation-firebase-design.md` + `docs/backend/plans/2026-10-08-firebase-backend-remediation-plan.md` — auth.
- `docs/billing/specs/2026-10-10-billing-backend-implementation-spec.md` — billing backend contract (code is the final word).
- `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md` — current billing UI direction.
- `docs/users/specs/2026-10-09-store-users-roles-access-design.md` — RBAC.
- `docs/mobile/specs/2026-10-13-home-and-workspace-navigation-design.md` and `.../2026-10-14-ink-ledger-onboarding-and-store-type-design.md`.
- `docs/PROJECT_PROGRESS.md` — dated implementation record.
- Backend source + tests; Flutter source + tests.

**Superseded / historical (do not implement):**
- `docs/backend/specs/2026-10-07-backend-foundation-design.md`, `docs/backend/plans/2026-10-07-backend-foundation-plan.md`.
- `docs/inventory/plans/2026-10-11-product-form-base-unit-and-selling-options-remediation.md`.
- `docs/architecture/entity-relationship-diagram.md` (stale — see §8).
- The 2026-10-06 local-only design's backend exclusions.
- The 2026-10-10 checkout design's error-name table.

**Backlog / improvement:**
- `docs/inventory/plans/2026-10-15-barcodeless-suggestions-improvements.md`.
- `docs/audits/2026-10-14-scanner-and-billing-speed-audit.md` (P0–P3 risks, instrumentation gate).
- `docs/plans/2026-10-09-connected-mvp-local-device-plan.md`, `docs/plans/2026-10-06-long-term-product-roadmap.md`.

---

*End of consolidated reference.*
