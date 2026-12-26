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
  - **Permission**: `billing.read`
  - Lists store bills newest-first (`number_desc` keyset). Query parameters:
    - `status`: Filter by status (`draft`, `completed`, `cancelled`).
    - `sort`: `number_desc` (default) or `updated_at_desc` (stable recency ordering).
    - `cursor`: Opaque keyset cursor returned by the previous page.
    - `limit`: Page limit (default 50, max 100).
    - `customer_id`: UUID of one store customer; returns only bills settled against that customer.
    - `method`: `cash`, `upi`, or `credit`.
    - `settlement_status`: `paid` or `outstanding`.
    - `q`: exact bill number, customer name (case-insensitive), or customer phone digits.
    - `date_from` / `date_to`: inclusive `Asia/Kolkata` calendar dates (`YYYY-MM-DD`).
  - Filters compose. Store scope is always applied before any optional filter, so a
    cross-store `customer_id` simply returns no bills.
    - `date_from > date_to` returns `422 validation_error` with `details.date_from` and
      `details.date_to`. Unknown `method`/`settlement_status` values return `422 validation_error`.
  - Example — paid UPI bills for one customer in a date window:
    ```bash
    curl -s "http://localhost:8000/api/v1/bills?method=upi&settlement_status=paid&\
    customer_id=6f2a...&date_from=2026-05-01&date_to=2026-05-31" \
      -H "Authorization: Bearer <token>" -H "X-Store-ID: <store-uuid>"
    ```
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
  - **Synchronization guard** (offline clients): send `X-Device-ID: <installation-uuid>`
    and `X-Draft-Sequence: <latest local sequence for this draft>`. The checks run after
    locking the bill and before any customer, stock, ledger, settlement, or bill mutation:
    - A device that does not own the draft, or a sequence that differs from
      `bills.last_device_sequence`, returns `409 draft_not_synchronized`.
    - Both headers may be absent only for an untouched legacy draft (`owner_device_id`
      and `last_device_sequence` are null). Every rejection leaves stock, ledger,
      settlement, and the bill unchanged.

### 3. Customers

- `GET /api/v1/customers`
  - **Permission**: `billing.read`
  - Searchable, filterable, sortable customer directory (credit summary first).
  - Query parameters:
    | Parameter | Values | Default |
    | --- | --- | --- |
    | `q` | customer-name text or phone digits | omitted |
    | `credit_state` | `all`, `has_credit`, `overdue` | `all` |
    | `sort` | `outstanding_desc`, `recent_purchase_desc`, `created_at_desc`, `name_asc` | `outstanding_desc` |
    | `limit` | 1–100 (clamped) | 50 |
    | `cursor` | opaque cursor returned by the API | omitted |
  - Each item returns customer identity plus `outstanding_credit_paise`,
    `outstanding_bill_count`, `overdue_credit_paise`, `overdue_bill_count`, and
    `last_purchase_at` (may be `null`).
  - Credit totals count only `credit` settlements whose status is `outstanding`. An entry is
    overdue only when its non-null `credit_due_date` is earlier than the current date in
    `Asia/Kolkata`; a null due date is outstanding but never overdue.
  - Every query is store-scoped. User search text is escaped before `ILIKE`, so `%` and `_`
    are matched literally, never as SQL wildcards.
  - Example — overdue customers, highest credit first:
    ```bash
    curl -s "http://localhost:8000/api/v1/customers?credit_state=overdue&sort=outstanding_desc" \
      -H "Authorization: Bearer <token>" -H "X-Store-ID: <store-uuid>"
    ```
- `GET /api/v1/customers/{customer_id}`
  - **Permission**: `billing.read`
  - Returns the same customer summary for one customer. A cross-store or missing id returns
    the same `404 customer_not_found`, so tenant existence cannot be inferred.
- `GET /api/v1/customers/lookup?phone_number={e164_or_standard_phone}`
  - **Permission**: `billing.complete`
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

### 8. Device Sync (Read-Only)

All sync reads live under `/api/v1/sync` and require Firebase auth plus the
`catalog.read` permission. The store is resolved from the authenticated tenant
context (`X-Store-ID`); a caller-provided store id is never accepted.

- `GET /api/v1/sync/manifest`
  - **Permission**: `catalog.read`
  - Cheap per-dataset revision comparison. Returns `store_id`, `catalog_revision`,
    `stock_revision`, `embedding_revision`, an `embedding_model` descriptor
    (`id` `dinov2-small-onnx-v1`, `dimension` 384, `encoding` `float32_le_base64`),
    and `generated_at`.
- `GET /api/v1/sync/catalog`
  - **Permission**: `catalog.read`
  - Complete catalogue snapshot (`store_id`, `revision`, `products`). Includes active
    and inactive products with all selling options, assignment-derived product and pack
    barcodes, an image summary (`primary_image_id`, `image_count`), and per-entity
    versions. Excludes stock and any image or vector bytes.
- `GET /api/v1/sync/stock`
  - **Permission**: `catalog.read`
  - Complete stock snapshot (`store_id`, `revision`, `items`) with every product's
    `stock_base_quantity`, `product_version`, and `updated_at`.
- `GET /api/v1/sync/embeddings`
  - **Permission**: `catalog.read`
  - Complete embedding snapshot (`store_id`, `revision`, `model_id`, `dimension`,
    `encoding`, `items`). Only active, barcode-less products with a current-model
    vector are included. `vector` is the stored bytes re-encoded as Base64 of
    little-endian Float32 (`1536` bytes per vector).
  - Example — manifest first, then one snapshot:
    ```bash
    curl -s "http://localhost:8000/api/v1/sync/manifest" \
      -H "Authorization: Bearer <token>" -H "X-Store-ID: <store-uuid>"
    curl -s "http://localhost:8000/api/v1/sync/catalog" \
      -H "Authorization: Bearer <token>" -H "X-Store-ID: <store-uuid>"
    ```

**Manifest-first usage.** Call `/manifest` and compare each dataset's revision (and the
embedding model id) against local metadata; request `/catalog`, `/stock`, or
`/embeddings` only when it differs. Snapshots are complete, not deltas: commit the
`revision` returned by the snapshot, not the earlier manifest value.

**Revisions & consistency.** Revisions are opaque, monotonically increasing positive
`BIGINT` counters per `(store, dataset)`, starting at `1`; one committed transaction
advances each affected dataset at most once. Entity `version` fields are separate and
still drive `If-Match`. Each snapshot is read in one short PostgreSQL `REPEATABLE READ`
transaction so its revision and rows describe the same database state.

**Writes** (product, inventory, billing, checkout, payment) stay on the existing domain
APIs; the sync endpoints are read-only. Large JSON responses are gzip-compressed
(`GZipMiddleware`, `minimum_size=1024`).

### 9. Offline Draft Synchronization

Local-first clients capture draft edits while offline and replay them as ordered,
idempotent operations. These endpoints mutate **drafts only**: they never settle a
bill, never change stock, and never create a settlement. Checkout remains the only
path that completes a bill.

**Ownership & versioning.** A device owns a draft. `Bill.version` stays the single
server revision; every applied operation increments it exactly once. Each bill
records `owner_device_id` and `last_device_sequence` (the latest accepted sequence
from the owning device).

- `POST /api/v1/bills/draft-sync`
  - **Permission**: `billing.update`
  - Requires `X-Device-ID`; the header must match every operation's `device_id`.
  - Body: `{"operations": [...]}` with 1–100 operations whose `device_sequence`
    values are strictly increasing.
  - Operation types: `create`, `rename`, `add_line`, `change_quantity`,
    `remove_line`, `cancel`. Mutating operations carry an exact `base_version`;
    `create` starts a new bill at version `1`.
  - Response:
    ```json
    {
      "server_time": "2026-10-18T08:00:00Z",
      "results": [
        {
          "operation_id": "0f8e...",
          "status": "applied",
          "bill_id": "4ca1...",
          "server_version": 3,
          "bill": {"id": "4ca1...", "number": 104, "version": 3},
          "error": null
        }
      ]
    }
    ```
  - Per-operation result statuses:
    | Status | Meaning | Client action |
    |---|---|---|
    | `applied` | Command committed now | Acknowledge and apply the returned bill |
    | `duplicate` | Identical operation already committed | Treat exactly like `applied` using the stored version/bill |
    | `rejected` | Invalid business input or permission | Stop this draft; show an actionable error |
    | `conflict` | Base version or device ownership differs | Preserve the local projection and run recovery |
  - Envelope violations return `422 validation_error` with codes `mixed_device_ids`,
    `device_id_mismatch`, or `non_increasing_device_sequence`.
  - Per-operation error codes surfaced in `error.code`: `operation_id_reused`
    (same operation id, different content), `device_sequence_reused` (spent
    `(device_id, device_sequence)`), `permission_denied`, `version_conflict`,
    `draft_owned_by_another_device`, and `draft_sync_blocked` for later operations
    on a draft that already failed earlier in the batch. Unrelated drafts in the
    same batch keep applying.
  - Example:
    ```bash
    curl -s -X POST "http://localhost:8000/api/v1/bills/draft-sync" \
      -H "Authorization: Bearer <token>" -H "X-Store-ID: <store-uuid>" \
      -H "X-Device-ID: <installation-uuid>" \
      -d '{"operations":[{"type":"create","operation_id":"<uuid>","bill_id":"<uuid>",
           "device_id":"<installation-uuid>","device_sequence":1,
           "occurred_at":"2026-10-18T07:59:30Z","payload":{"display_name":"Offline order"}}]}'
    ```
- `PUT /api/v1/bills/{bill_id}/owner-device`
  - **Permission**: `billing.update`
  - Reassigns an existing **draft** to another installation.
  - Requires `If-Match: "<version>"` and `Idempotency-Key: <uuid>`.
  - Body: `{"device_id": "<installation-uuid>"}`.
  - Increments `version`, resets the new owner's `last_device_sequence` to `null`
    (a clean sequence), and returns the full `BillResponse` with a fresh `ETag`.
  - Refuses completed/cancelled bills with `409 bill_not_draft`.

**Rollout order.** Deploy the additive schema and these endpoints first; existing
billing routes keep working and share the same draft command rules. Updated clients
then send `X-Device-ID` on `POST /api/v1/bills` and the existing draft mutations. A
null-owned legacy draft is claimed by the first successful device-aware mutation; a
draft owned by another device returns `409 draft_owned_by_another_device`.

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
| 409 | `draft_not_synchronized` | Checkout without the owning device or the exact local draft sequence |
| 409 | `draft_owned_by_another_device` | Draft mutation attempted by a device that does not own it |
| 409 | `customer_phone_conflict` | Concurrency race on same-store customer phone |
| 409 | `insufficient_stock` | One or more items do not have enough stock to fulfill bill |
| 409 | `duplicate_barcode` | Barcode is already assigned to a product or fixed option in this store |
| 422 | `invalid_credit_due_date` | Credit due date is earlier than today in `Asia/Kolkata` |
| 422 | `invalid_cursor` | Keyset pagination cursor is malformed or invalid |
| 422 | `invalid_selling_option` | Selling option violates kind, unit-family, or barcode invariants |
| 422 | `invalid_fixed_quantity` | Fixed option base quantity is invalid |
| 422 | `selling_option_inactive` | Attempted operation on an inactive/retired selling option |
| 422 | `invalid_stock_receipt` | Stock receipt input is unrepresentable, violates unit family, or references invalid option |
| 422 | `mixed_device_ids` | Draft-sync operations do not share one `device_id` |
| 422 | `device_id_mismatch` | `X-Device-ID` differs from the batch's operation `device_id` |
| 422 | `non_increasing_device_sequence` | Batch `device_sequence` values are not strictly increasing |
| 428 | `precondition_required` | Required `If-Match` header is missing |

---

## Development & Test Execution

Run the full verification gate (migrations, formatting, linting, type checks, and unit/concurrency tests):

```bash
./scripts/run_tests.sh
```

## WhatsApp bot

The WhatsApp ordering bot runs inside this backend (`src/bot/`). It is off unless
`BOT_ENABLED=true`. When it is on, startup also starts the outbox poller (order status
messages to customers), the WhatsApp sender and a one-minute signup expiry sweep. The
agent reaches retail data only through `src/bot/retail/port.py` (`RetailPort`), so it
can move back out into its own service later behind an HTTP adapter.

Routes (all return 503 while the bot is off):

- `GET` and `POST /whatsapp/webhook`: Meta's callback challenge and inbound messages.
  The POST checks `X-Hub-Signature-256` against the app secret.
- `POST /bot/messages` and `GET /bot/pending`: dev routes for chatting with the bot
  without WhatsApp, behind `Authorization: Bearer $BOT_INBOUND_TOKEN`.

### Environment (`store/backend/.env`, never commit it)

```dotenv
BOT_ENABLED=true
BOT_INBOUND_TOKEN=YOUR_RANDOM_DEV_TOKEN
BOT_POLL_SECONDS=5
BOT_MAX_CONCURRENT_TURNS=4      # each turn holds 2 DB connections; keep 2x below the pool
PUBLIC_BASE_URL=https://api.example.com
META_APP_ID=YOUR_META_APP_ID
META_ES_CONFIG_ID=YOUR_EMBEDDED_SIGNUP_V4_CONFIGURATION_ID
WHATSAPP_KEK_KEYS={"v1":"BASE64_ENCODED_32_BYTE_KEY"}
WHATSAPP_KEK_CURRENT=v1
WHATSAPP_OWNER_PAUSE_MINUTES=30
WHATSAPP_APP_SECRET=YOUR_META_APP_SECRET
WHATSAPP_VERIFY_TOKEN=YOUR_RANDOM_VERIFY_TOKEN
WHATSAPP_GRAPH_VERSION=v23.0
AGENT_LLM_PROVIDER=sarvam       # or anthropic
SARVAM_API_KEY=...              # or ANTHROPIC_API_KEY; without a key the plain parser is used
```

Use the HTTPS API origin for `PUBLIC_BASE_URL` and the Android API base URL. In the
deployment environment, set the app and configuration IDs, public URL, current key
version, Graph version and pause duration as variables. Store `WHATSAPP_KEK_KEYS`,
`WHATSAPP_APP_SECRET` and `WHATSAPP_VERIFY_TOKEN` as secrets. The key map is
single-line JSON. Generate each 32-byte wrapping key with a cryptographically secure
generator and store it outside PostgreSQL. Never log the signup fragment or OAuth query.

The sender reads per-store credentials from PostgreSQL. No route import is needed.
Run `python -m alembic upgrade head` before starting the new version. The revision
fails legacy pending outbound rows with `legacy_route_removed`. Downgrading leaves
those failures terminal. Conversation memory (LangGraph checkpoints) lives
in the same database. Its tables are created on startup outside Alembic.

### Try it without WhatsApp

```bash
.venv/bin/uvicorn src.main:app --port 8000
curl -H "Authorization: Bearer $BOT_INBOUND_TOKEN" -H 'content-type: application/json' \
  -d '{"store_id":"<store uuid>","phone":"+919811100001","kind":"text","text":"hi"}' \
  localhost:8000/bot/messages
```

Or use the browser playground (dev only, http://127.0.0.1:8077):

```bash
# Offline: real graph, scripts/bot/agent_playground/catalogue.json, fake orders
env -u PYTHONPATH .venv/bin/python -m scripts.bot.agent_playground
# Live: proxies to /bot/messages on the running backend and polls /bot/pending
BOT_INBOUND_TOKEN=... env -u PYTHONPATH .venv/bin/python -m scripts.bot.agent_playground \
  --live --store-id <store uuid>        # BOT_URL defaults to http://127.0.0.1:8000
```

### Connect and verify a WhatsApp Business app number

1. Configure Meta Embedded Signup v4 for Coexistence with the public API origin.
   Set the default callback to `<PUBLIC_BASE_URL>/whatsapp/webhook` with the matching
   verify token. Subscribe to `messages`, `smb_message_echoes`, `history`,
   `smb_app_state_sync` and `account_update`. The two mandatory sync requests run
   within 24 hours. Maneeo discards the contacts and history callbacks.
2. In a clean test environment, sign in once, then run
   `python -m src.admin seed-demo <firebase-uid>` to recreate the demo store.
   This command tops up an existing demo store. Use a fresh test account for a
   new store. No environment-variable numbers are imported.
3. In Android store settings, choose **WhatsApp Business → Connect**. Complete the
   browser flow, select the existing number if prompted and confirm on the phone
   in WhatsApp Business 2.24.17 or later. Return to Maneeo. Check the verified
   name and number. Retry interrupted setup from settings. A missed sync deadline
   requires a new signup.
4. From a different phone, send a message. Confirm **First reply delivered**
   appears after Meta reports delivery. Place an order with the bot, check the
   merchant notification, then accept it and confirm the shopper receives the update.
5. Reply as the owner in the Business app. Check the bot remains silent in that
   chat for the configured pause. Send a new message after the pause and check
   that only the new message gets a reply.
6. Disconnect in Maneeo. Pending sends fail. Also open **Settings → Account →
   Business Platform → Disconnect** in WhatsApp Business. To verify app-initiated
   removal separately, reconnect, disconnect from the Business app first and
   confirm the store shows disconnected. Record the live results separately
   from the mocked suite. This check requires a real test number and Meta setup.

Operator commands run in the backend environment.

```bash
python -m src.admin whatsapp-list
python -m src.admin whatsapp-retire <connection-uuid> --reason wrong_claim
```

For testing, `whatsapp-import` links a Cloud API number from your own WhatsApp
account to a store without Embedded Signup. It reads the access token from a hidden
prompt or standard input, never from the command line. Use a system user token with
`whatsapp_business_messaging` and `whatsapp_business_management`. The command checks
the number with Meta, subscribes the app to the account and stores the token
encrypted. Shops still connect through Embedded Signup.

```bash
docker compose exec api python -m src.admin whatsapp-import <store-uuid> <waba-id> <phone-number-id>
```

Retirement deletes the stored credential and releases the number. The sender
never moves an old order to a replacement number. Messages outside the 24-hour
customer service window fail. The live playground needs only a store UUID and
its own bearer token and collects exclusively playground messages.

### Tests

Bot tests live in `tests/bot/` and run with the rest of the suite. They never call
Sarvam or Anthropic (a suite-wide fixture forces the plain parser). The real-model
tests in `tests/bot/test_agent_llm_understand.py` make paid calls and run only with
`RUN_LLM_TESTS=1` and the provider key set.

## Trace a request

Every request gets a `request_id` (the app sends `X-Request-ID`; the backend
generates one when it is missing or invalid, and echoes it on the response). The
same id is on every log line and on the request's trace.

```bash
docker compose -f compose-testing.yml up -d postgres jaeger       # Jaeger UI: http://localhost:16686
ENVIRONMENT=development .venv/bin/uvicorn src.main:app --reload
```

1. Make the call (for example a checkout from the app, or `curl -H 'X-Request-ID: demo-1' ...`).
2. Open Jaeger, service `maneeo-backend`, tag `request_id=demo-1`. The trace shows the
   HTTP request, each service method (`CheckoutService.checkout`, ...) and every SQL
   statement, timed. Failed requests are red, with `error.code` on the failing span.
3. In the terminal, the same `request_id` finds the log lines:
   `request.completed` (status, duration, route, user, store), `request.rejected`
   (expected failures, with `error_code`), `request.failed` (crashes, with traceback) and
   `db.changes.committed` / `db.changes.rolled_back` (each row written: table, id, and
   changed columns as `[old, new]`).

Settings: `LOG_LEVEL`, `LOG_FORMAT` (`console` in development, `json` elsewhere),
`OTEL_ENABLED`, `OTEL_EXPORTER_OTLP_ENDPOINT`, `OTEL_TRACES_SAMPLER_RATIO`,
`LOG_REQUEST_BODIES` (development only; production refuses to start with it on and instead
logs only the top-level field names of small JSON bodies, as `request_fields`). In production
tracing is off unless `OTEL_EXPORTER_OTLP_ENDPOINT` is set explicitly.

Phone numbers, UPI details, tokens and join codes are masked in logs, traces and change
records. Image bytes and embeddings are never recorded. SQL spans carry statements with
placeholders only, never parameter values. To send traces to a hosted backend in
production, point `OTEL_EXPORTER_OTLP_ENDPOINT` at any OTLP-compatible collector.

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

## Deployment

The manual GitHub Actions deployment on `main` publishes the API and frontend to GHCR and deploys both images from the same commit. Nginx serves the API at `https://api.maneeo.shop` and the public site at `https://maneeo.shop`. Use `--dart-define=API_BASE_URL=https://api.maneeo.shop` when building the Android app for production.

For a manual VM rollout, set `MANEEO_IMAGE` and `MANEEO_FRONTEND_IMAGE` to the release images and `MANEEO_ENV_FILE` to the absolute path of the runtime file. Pass that file with `--env-file "$MANEEO_ENV_FILE"`. The API runtime settings include `ENVIRONMENT=production`, `DATABASE_URL`, `FIREBASE_PROJECT_ID`, and `CORS_ORIGINS=[]`.

Point `api.maneeo.shop`, `maneeo.shop` and `www.maneeo.shop` at the VPS and obtain a certificate for each before starting the updated proxy. `www.maneeo.shop` only redirects to `https://maneeo.shop`. On a fresh VM, run the following from the directory containing `compose.yml` after setting the release variables:

```sh
for host in api.maneeo.shop maneeo.shop www.maneeo.shop; do
  docker compose --env-file "$MANEEO_ENV_FILE" run --rm --no-deps -p 80:80 \
    --entrypoint certbot certbot certonly --standalone --cert-name "$host" -d "$host"
done
docker compose --env-file "$MANEEO_ENV_FILE" pull
docker compose --env-file "$MANEEO_ENV_FILE" up -d
```

If the existing Maneeo proxy already serves the API, its HTTP listener can serve the challenge for the new hostname. Use the same Compose project and its existing Certbot volumes:

```sh
docker compose --env-file "$MANEEO_ENV_FILE" run --rm --no-deps \
  --entrypoint certbot certbot certonly --webroot -w /var/www/certbot \
  --cert-name maneeo.shop -d maneeo.shop
```

Repeat it with `--cert-name www.maneeo.shop -d www.maneeo.shop` for the redirect host.

Use `compose-testing.yml` for local PostgreSQL and Jaeger.
