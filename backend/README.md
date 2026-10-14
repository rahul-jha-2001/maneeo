# Retail Inventory & Billing Backend

FastAPI & PostgreSQL backend service for retail store inventory management, billing workspace, customer lookup, and settlement checkout.

Canonical specification: [docs/billing/specs/2026-10-10-billing-backend-implementation-spec.md](../../docs/billing/specs/2026-10-10-billing-backend-implementation-spec.md)  
Implementation plan: [docs/billing/plans/2026-10-10-billing-backend-implementation-plan.md](../../docs/billing/plans/2026-10-10-billing-backend-implementation-plan.md)

---

## Architecture & Financial Invariants

- **Exact Integer Math**: All monetary amounts are integer **paise** (`1 INR = 100 paise`), eliminating floating-point rounding errors.
- **Stock Deductions & Ledgers**: Stock deductions occur strictly at checkout in ascending product UUID order to eliminate deadlocks.
- **Single ACID Checkout**: Bill locking, customer upsert under advisory locks, product locking, stock deduction, sale ledger creation, bill settlement creation, bill completion, and idempotency completion execute in one database transaction.
- **No Settlement Bypass**: Legacy `POST /api/v1/bills/{bill_id}/complete` has been removed. All bill completions require `POST /api/v1/bills/{bill_id}/checkout`.

---

## API Routes & Endpoints

### 1. Billing Workspace & Drafts

- `POST /api/v1/bills`
  - **Permission**: `billing.create`
  - Creates a new draft bill.
  - Requires `Idempotency-Key` header.
- `GET /api/v1/bills`
  - **Permission**: `billing.view`
  - Query parameters:
    - `status`: Filter by status (`draft`, `completed`, `cancelled`).
    - `sort`: `updated_at_desc` (stable recency ordering) or default ascending id.
    - `cursor`: Base64 opaque cursor token for keyset pagination.
    - `limit`: Page limit (default 50, max 100).
- `GET /api/v1/bills/{bill_id}`
  - **Permission**: `billing.view`
  - Fetches bill with line snapshots, settlement, and customer.
- `PATCH /api/v1/bills/{bill_id}`
  - **Permission**: `billing.update`
  - Renames draft (`display_name: str | None`).
  - Requires `If-Match` version and `Idempotency-Key` headers.
- `POST /api/v1/bills/{bill_id}/lines`
  - **Permission**: `billing.update`
  - Adds a priced line snapshot. Requires `If-Match` and `Idempotency-Key`.
- `PATCH /api/v1/bills/{bill_id}/lines/{line_id}`
  - **Permission**: `billing.update`
  - Updates line quantity. Requires `If-Match` and `Idempotency-Key`.
  - Optional `selling_option_id` atomically replaces the line's selling option with another
    active option of the same product (one transaction, one version bump). If the bill already
    has a line for the target option, the quantity is merged into it and the source line removed.
    The body's `base_quantity` is the target-option quantity and must respect fixed-pack
    multiples. Errors: `422 invalid_bill_line_update` (`base_quantity` 0 with an option),
    `422 invalid_selling_option` (option belongs to another product),
    `422 invalid_fixed_quantity`, `409 selling_option_inactive`, `404` (unknown option),
    `409 version_conflict`, `409 idempotency_conflict` (key reused with a different body).
- `DELETE /api/v1/bills/{bill_id}/lines/{line_id}`
  - **Permission**: `billing.update`
  - Deletes line from draft. Requires `If-Match` and `Idempotency-Key`.
- `POST /api/v1/bills/{bill_id}/cancel`
  - **Permission**: `billing.cancel`
  - Cancels an uncompleted draft bill. Requires `If-Match` and `Idempotency-Key`.

### 2. Atomic Checkout

- `POST /api/v1/bills/{bill_id}/checkout`
  - **Permission**: `billing.complete`
  - Requires `If-Match: "<version>"` and `Idempotency-Key: <uuid>`.
  - Discriminated union request body on `method`:
    - **Cash**:
      ```json
      {
        "method": "cash",
        "amount_tendered_paise": 25000,
        "customer": {"phone_number": "+919876543210", "display_name": "Anita"} // optional
      }
      ```
    - **UPI**:
      ```json
      {
        "method": "upi",
        "upi_confirmation": "manual",
        "upi_reference": "UPI-REF-12345",
        "customer": null // optional
      }
      ```
    - **Credit**:
      ```json
      {
        "method": "credit",
        "customer": {"phone_number": "+919876543210", "display_name": "Rohan"}, // required
        "credit_due_date": "2026-10-31", // optional (must be >= today in Asia/Kolkata)
        "note": "Payment promised on payday" // optional
      }
      ```
  - **Response**: Completed `BillResponse` with scalar `settlement` and `customer` objects and updated `ETag`.

### 3. Customers

- `GET /api/v1/customers/lookup?phone_number={e164_or_standard_phone}`
  - **Permission**: `billing.view`
  - Returns `CustomerResponse` if found, or 404 `customer_not_found`.
  - Customer upsert occurs automatically inside the checkout transaction.

### 4. Store Payment Profile

- `GET /api/v1/store-payment-profile`
  - **Permission**: `billing.complete`
  - Returns current store UPI configuration (`upi_vpa`, `upi_payee_name`).
- `PUT /api/v1/store-payment-profile`
  - **Permission**: Store owner only.
  - Requires `If-Match` and `Idempotency-Key`.
  - Updates UPI VPA and payee name.

### 5. Catalog & Products

- `GET /api/v1/products?status=active|inactive|all`
  - Defaults to `active`. Inactive products are returned only when asked for.
- There is no physical delete. Stopping a product is `POST /api/v1/products/{id}/deactivate`;
  `DELETE /api/v1/products/{id}` is not a route (405).
- `POST /api/v1/products/{id}/deactivate` and `POST /api/v1/products/{id}/restore`
  - **Permission**: `catalog.write`
  - Reversible lifecycle. Stock, ledger, bill history, selling options and barcode ownership are kept.
  - Requires `If-Match` and `Idempotency-Key`. Each real change increments `version`; repeating the
    request for the state the product is already in changes nothing.
- `PATCH /api/v1/products/{id}` selling options are an explicit, complete list:
  - Every existing option must be sent, each with `is_active`. A missing option is
    `422 selling_options_incomplete`; a missing `is_active` is `422 selling_option_state_required`.
  - Options are never removed by omission. Turn one off with `is_active: false`; it stays in
    `selling_options` (the single list of all options) with the same id and barcode ownership, and
    can be edited while inactive or turned back on with `is_active: true`.
  - A new option (no id) is always active; `is_active: false` on it is `422`.
  - The product must keep at least one active option (`422 invalid_selling_option`). The whole list
    is applied in one transaction and bumps the product version once.
  - Turning an option off never releases its barcode: another product claiming the code gets
    `409 duplicate_barcode`.
- An inactive product (`is_active: false`, `deactivated_at` set) cannot be added to a bill or
    used as a line-option replacement target, and cannot receive stock: `409 product_inactive`.
    Stock corrections and lines already on a draft bill are unaffected.
- `DELETE /api/v1/products/{id}`
  - **Permission**: `catalog.manage`
  - Deletes an unused product and deactivates any active barcode assignments.
  - Requires `If-Match: "<version>"` and `Idempotency-Key: <uuid>` headers.
  - Returns 409 `product_in_use` if the product has historical inventory ledger entries (`reason: "ledger_history"`) or is referenced in bill lines (`reason: "bill_lines"`).

### 6. Barcode Resolution

- `GET /api/v1/barcodes/resolve?code={code}`
  - **Permission**: `catalog.read`
  - Deterministically resolves a scanned barcode into a discriminated union (`resolution`):
    - **Store Assignment**:
      ```json
      {
        "resolution": "store_assignment",
        "product": { ... },
        "selling_option_id": "<uuid-or-null>"
      }
      ```
    - **Inactive Product** (the store owns the code but the product is not currently active; the
      client must not sell it, and Inventory may offer to restore it):
      ```json
      { "resolution": "inactive_product", "product": { "is_active": false, ... } }
      ```
    - **Inactive Option** (the store owns this exact pack code but that selling option is not
      currently sold; never falls back to another option or the generic code):
      ```json
      { "resolution": "inactive_option", "product": { ... }, "selling_option_id": "<uuid>" }
      ```
      Store ownership is checked before the shared catalogue, whatever its availability.
    - **Catalog Suggestion**:
      ```json
      {
        "resolution": "catalog_suggestion",
        "suggestion": {
          "catalog_entry_id": "<uuid>",
          "code": "8901030923456",
          "suggested_name": "Dove Cream Beauty Bathing Bar",
          "brand": "Dove",
          "suggested_category": "Personal Care",
          "net_content_value": 100,
          "net_content_unit": "gram",
          "source": "Open Food Facts",
          "confidence": "high",
          "last_verified_at": "2026-10-12T00:00:00Z"
        }
      }
      ```
    - **Unknown**:
      ```json
      {
        "resolution": "unknown"
      }
      ```

### 7. Inventory & Stock Receipts

- `POST /api/v1/products/{id}/stock-adjustments`
  - **Permission**: `inventory.adjust`
  - Requires `Idempotency-Key: <uuid>`.
  - Supports two mutually-exclusive payload shapes:
    - **Receipt addition** (stock purchase/delivery, computes positive delta base quantity automatically):
      - *Pack receipt*:
        ```json
        {
          "receipt": {
            "kind": "pack",
            "selling_option_id": "<uuid>",
            "pack_count": 2,
            "total_cost_paise": 50000
          }
        }
        ```
      - *Custom receipt*:
        ```json
        {
          "receipt": {
            "kind": "custom",
            "input_quantity": "7.5",
            "input_unit": "kilogram",
            "total_cost_paise": 45000
          }
        }
        ```
    - **Manual adjustment/correction**:
      ```json
      {
        "delta_base_quantity": -50,
        "reason": "Damaged goods"
      }
      ```

---

## Domain Error Codes

All errors return `{"error": {"code": "...", "message": "...", "details": {...}}}`.

| HTTP Status | Error Code | Description |
|---|---|---|
| 400 | `empty_bill` | Attempted checkout on a draft with no lines |
| 400 | `cash_received_too_low` | Amount tendered is less than locked bill total |
| 400 | `upi_not_configured` | Store has not configured UPI payment profile |
| 400 | `invalid_checkout` | Cross-field invariant validation failure |
| 404 | `customer_not_found` | Customer does not exist for this store |
| 404 | `not_found` | Bill or product not found in current store tenant |
| 409 | `bill_not_draft` | Attempted mutation or checkout on completed/cancelled bill |
| 409 | `version_conflict` | Precondition `If-Match` failed (stale version) |
| 409 | `idempotency_conflict` | Reused `Idempotency-Key` with different payload or headers |
| 409 | `customer_phone_conflict` | Concurrency race on same-store customer phone |
| 409 | `insufficient_stock` | One or more items do not have enough stock to fulfill bill |
| 409 | `duplicate_barcode` | Barcode is already assigned to a product or fixed option in this store |
| 422 | `invalid_credit_due_date` | Credit due date is earlier than today in `Asia/Kolkata` |
| 422 | `invalid_cursor` | Keyset pagination cursor is malformed or invalid |
| 422 | `invalid_selling_option` | Selling option violates kind, unit-family, or barcode invariants |
| 422 | `invalid_fixed_quantity` | Fixed option base quantity is invalid |
| 422 | `selling_option_inactive` | Attempted operation on an inactive/retired selling option |
| 422 | `invalid_stock_receipt` | Stock receipt input is unrepresentable, violates unit family, or references invalid option |
| 428 | `precondition_required` | Required `If-Match` header is missing |

---

## Development & Test Execution

Run the full verification gate (migrations, formatting, linting, type checks, and unit/concurrency tests):

```bash
./scripts/run_tests.sh
```

## Product suggestions for items without a barcode

An optional fallback for billing: when a scan finds no barcode, the app can send a
photo to `POST /api/v1/product-matches` and get the store's most likely
**barcode-less** products back (top 5, with a cosine score). It only suggests; the
cashier chooses, and no billing route accepts a match as a bill line.

**Billing never depends on it.** With no model configured the route returns
`503 matching_unavailable`; uploads, product saves and billing behave exactly as before.

- **Model:** DINOv2-small through ONNX Runtime on CPU (Apache-2.0). Fetch it once:

  ```bash
  python scripts/fetch_embedding_model.py          # writes models/dinov2-small.onnx
  export EMBEDDING_MODEL_PATH=$PWD/models/dinov2-small.onnx
  ```

  Weights are never committed (`models/` is git-ignored).
- **Settings:** `EMBEDDING_MODEL_PATH`, `MATCH_MIN_SCORE` (default `0.5`; a starting
  value, tune it with your own items).
- **When photos are embedded:** when a photo of a product with no active barcode is
  uploaded, and when a product's barcode is cleared. Photos uploaded before this
  feature are not backfilled. Matching itself never embeds stored photos.
- **Candidates:** active products in the caller's store with no active barcode
  assignment (generic or pack level). Vectors live in `product_images.embedding`.
- **Try the model on your own photos:**
  `python scripts/check_matches.py <folder>` where the folder is
  `<item>/<photo>.jpg` (2+ photos per item; the first is the reference).

### Running the tests

Never run `pytest` against the development database: the fixtures TRUNCATE users,
stores and memberships. Use a dedicated database, migrated to head, for example:

```bash
createdb -h localhost -p 5434 -U postgres retail_db_test_mine
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test_mine \
  .venv/bin/alembic upgrade head
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test_mine \
  .venv/bin/pytest -q
```

Tests never load the real model (a suite-wide fixture disables it); the one
real-model test runs only when `EMBEDDING_MODEL_PATH` is set.
