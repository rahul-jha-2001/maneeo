# Technical spec: WhatsApp orders

Date: 2026-11-03 · PRD: `2026-11-03-whatsapp-orders-prd.md` · Design:
`2026-11-03-whatsapp-orders-design.md`

Backend: FastAPI, SQLAlchemy 2 async, Postgres, Alembic (`backend/`). App: Flutter,
Android only (`app/`). Conventions follow the existing code: `/api/v1/...`, `X-Store-ID`
tenant header, `Idempotency-Key` on every write, `If-Match: "<version>"` on every change
to an existing resource, `ETag` on responses, errors as `AppException(code, message,
status_code, details)`.

## 1. Order state machine

| From | Action | To | Who | Side effects |
|---|---|---|---|---|
| (none) | place | placed | bot | order + lines + event; customer upsert |
| placed | accept | accepted | orders.manage | stock revision bump (committed changes) |
| placed | decline (remark) | declined | orders.manage | — |
| placed | cancel (remark) | cancelled | orders.manage | — |
| accepted | cancel (remark) | cancelled | orders.manage | stock revision bump |
| accepted | pack (lines) | packed | orders.pack | bill (awaiting_payment) + stock step; revision bump |
| packed | hand_over | out_for_delivery (delivery) / ready_for_pickup (pickup) | orders.manage | — |
| out_for_delivery, ready_for_pickup | pay (cash / upi) | completed | orders.manage | payment step; bill → completed |
| packed, out_for_delivery, ready_for_pickup | return (remark) | returned | orders.manage | ledger `return` entries; bill → cancelled; revision bump |

Any other action from a state is rejected with `409 order_invalid_transition`
(`details: {status, action}`). Every transition writes one `order_events` row and calls the
customer-notification seam in the same transaction.

**Committed** for a product = Σ `order_lines.base_quantity` over orders with status
`accepted`. **Available** = `products.stock_base_quantity` − committed. Never stored.

## 2. Tables

All ids are UUID primary keys; all tables carry `store_id → stores.id ON DELETE CASCADE`.

### orders (release 1)
| column | type | rules |
|---|---|---|
| id | uuid | pk |
| store_id | uuid | not null, index |
| number | integer | not null; unique (store_id, number); per-store sequence, max+1 under store lock |
| customer_id | uuid → customers.id | not null, RESTRICT |
| conversation_id | uuid | nullable (FK added in release 2) |
| status | varchar(20) | check in the 9 statuses |
| fulfilment | varchar(10) | check `pickup`, `delivery` |
| delivery_address | varchar(500) | check: not null when fulfilment = delivery |
| payment_method | varchar(10) | check `cod` |
| placed_total_paise | integer | ≥ 0 |
| bill_id | uuid → bills.id | nullable, unique, RESTRICT; set at pack |
| status_reason | varchar(500) | nullable; decline / cancel / return remark |
| version | integer | VersionMixin |
| created_at, updated_at | timestamptz | TimestampMixin |
Indexes: (store_id, status, created_at).

### order_lines (release 1)
| column | type | rules |
|---|---|---|
| id, store_id, order_id → orders CASCADE | uuid | |
| product_id → products RESTRICT, selling_option_id → selling_options RESTRICT | uuid | |
| product_name (255), selling_option_label (100) | varchar | snapshot |
| selling_option_kind | varchar(20) | check `measured`, `fixed` |
| product_base_unit | varchar(20) | check `piece`, `gram`, `millilitre` |
| base_units_per_input_unit | integer | > 0 |
| base_quantity | integer | > 0 (ordered) |
| unit_price_paise | integer | ≥ 0 (frozen at placing) |
| priced_base_quantity | integer | > 0 |
| line_total_paise | integer | ≥ 0 |
| packed_base_quantity | integer | nullable, ≥ 0 |
| confirmed_by | varchar(10) | nullable; check `scan`, `photo`, `manual` |
| position | integer | display order |
Indexes: (store_id, product_id), (order_id).

### order_events (release 1)
id, store_id, order_id → orders CASCADE, from_status (nullable for place), to_status,
action varchar(20), actor_user_id → users (nullable = customer/bot), remark varchar(500),
created_at. Index (order_id, created_at).

### bills (release 1, change)
`chk_bills_status`: `status IN ('draft', 'awaiting_payment', 'completed', 'cancelled')`.

### permissions (release 1, data)
New codes `orders.read`, `orders.manage`, `orders.pack`, granted to role `cashier`; owner
gets all through `ALL_PERMISSIONS`.

### bot_keys (release 2)
id uuid, store_id → stores CASCADE, key_prefix varchar(12) (the first 12 characters of
the key, shown in the app), key_hash char(64) (SHA-256 hex of the whole key; unique),
label varchar(60), created_by_user_id → users SET NULL, created_at, last_used_at
(nullable), revoked_at (nullable). Index (store_id). At most 2 keys per store are
unrevoked at once (rotation: create the new one, move the bot to it, revoke the old one).

### bot_outbox (release 2)
id bigint identity, store_id → stores CASCADE, order_id → orders CASCADE,
customer_phone varchar(16), kind varchar(30) (`order_status`), payload jsonb, created_at,
delivered_at (nullable). Partial index (store_id, id) where delivered_at is null.

`orders.conversation_id` stays a plain nullable uuid with no foreign key: it is the bot's
conversation id, which lives in the bot's database.

### device_push_tokens (release 3)
id, store_id, user_id → users CASCADE, device_id uuid, fcm_token varchar(4096),
updated_at; unique (user_id, device_id).

Conversations, chat messages and LangGraph checkpoints are not backend tables; they
live in the bot service's own database (§7).

## 3. Billing split (release 1)

`CheckoutService.checkout` keeps its API and behaviour. Its internals move to:
- `deduct_stock_for_bill(db, *, store_id, actor_user_id, bill) -> None`
  (`src/billing/stock_step.py`): lock products ascending UUID, check
  `stock_base_quantity ≥ required` (raises `InsufficientStockException` with
  `product_id, available, required`), snapshot cost onto lines, deduct, add ledger `sale`
  rows, `mark_sync_changed(db, store_id, "stock")`.
- `record_settlement(db, *, store_id, actor_user_id, bill, request, customer) ->
  BillSettlement` (`src/billing/payment_step.py`): method validations exactly as today
  (cash change, UPI profile and reference, credit customer and due date), create
  `bill_settlements`, set bill `completed`, `completed_at`, `total_paise`, version + 1.
Counter checkout calls both in one transaction. Orders call each separately.

## 4. API (release 1: staff, used by the app)

Prefix `/api/v1/orders`. Responses: `OrderResponse` with `ETag: "<version>"`.

`OrderResponse`: id, number, status, fulfilment, delivery_address, payment_method,
customer {id, phone_number, display_name}, placed_total_paise, bill_id, bill_total_paise
(null until packed), status_reason, version, created_at, updated_at,
lines[{id, product_id, product_name, selling_option_id, selling_option_label,
selling_option_kind, product_base_unit, base_units_per_input_unit, base_quantity,
unit_price_paise, priced_base_quantity, line_total_paise, packed_base_quantity,
confirmed_by, available_base_quantity}], events[{from_status, to_status, action,
actor_user_id, remark, created_at}].
`available_base_quantity` is the product's available stock now (can be negative), so the
app can show shortages before accepting.

| Method & path | Permission | Headers | Body | Result / errors |
|---|---|---|---|---|
| GET `` | orders.read | | query: `status` (repeatable), `limit` ≤ 100 (default 50), `cursor` | `{items: OrderSummary[], next_cursor}`; ordered by created_at ascending (oldest waiting first). OrderSummary = OrderResponse without lines/events plus `line_count` |
| GET `/{id}` | orders.read | | | OrderResponse; 404 `order_not_found` |
| POST `/{id}/accept` | orders.manage | If-Match, Idempotency-Key | `{}` | OrderResponse (+ `shortages: [{product_id, product_name, required, available}]`) |
| POST `/{id}/decline` | orders.manage | same | `{remark}` (1–500, required) | OrderResponse |
| POST `/{id}/cancel` | orders.manage | same | `{remark}` required | OrderResponse |
| POST `/{id}/pack` | orders.pack | same | `{lines: [{order_line_id, packed_base_quantity ≥ 0, confirmed_by: scan|photo|manual|null}]}` one entry per line; `confirmed_by` required when packed > 0 | OrderResponse; 422 `invalid_packed_quantity` (fixed over ordered or not whole packs; loose extra over available); 409 `nothing_packed` (all zero); 409 `insufficient_stock` (stock step) |
| POST `/{id}/hand-over` | orders.manage | same | `{}` | OrderResponse |
| POST `/{id}/pay` | orders.manage | same | `{method: "cash", amount_tendered_paise}` or `{method: "upi", upi_reference}` | OrderResponse; 400 `cash_received_too_low`, 400 `upi_not_configured` (as checkout) |
| POST `/{id}/return` | orders.manage | same | `{remark}` required | OrderResponse |

All transitions: 409 `order_invalid_transition`, 409 `version_conflict`, idempotent
replay returns the first response. Order actions are online-only.

Sync: `GET /api/v1/sync/stock` items gain `committed_base_quantity: int`. Accept,
cancel-from-accepted, pack and return bump `stock_revision`.

## 5. Internal service API (release 1, backend only)

These functions are called only inside the backend (by the order routers in §4 and
the bot routers in §6). The bot never imports or calls them directly.

```
OrderService.place(db, *, store_id, request: PlaceOrderRequest) -> Order
PlaceOrderRequest: customer_phone, customer_name, fulfilment, delivery_address | None,
  conversation_id | None, lines: [{product_id, selling_option_id, base_quantity}]
```
Prices are taken from the current selling options at placing (the bot's summary already
showed current prices). Rejects: empty lines (`empty_order`), inactive product or option
(`product_inactive` / `selling_option_inactive`), fixed quantity not whole packs
(`invalid_fixed_quantity`), delivery without address (`delivery_address_required`).

```
OrderService.open_orders_for(db, *, store_id, customer_phone) -> list[Order]
OrderService.recent_completed_for(db, *, store_id, customer_phone, limit=5) -> list[Order]
committed_by_product(db, *, store_id, product_ids=None) -> dict[UUID, int]
```

Notification seam (release 1 no-op, release 2 writes `bot_outbox`):
```
async def order_status_changed(db, *, order: Order, event: OrderEvent) -> None
```

## 6. API (release 2: bot)

The bot is a separate service (§7). It reaches the backend only through the HTTP
endpoints below, with a per-store key. It has no database access to the backend and does
not import backend code. These endpoints are an allowlist: anything the bot needs that
is not here is added here first.

### Keys

Format: `mbk_` + 43 characters (32 random bytes, URL-safe base64 without padding).
The backend stores only the SHA-256 hash and the first 12 characters. The plaintext is
returned once, at creation.

Key management (staff, owner only, `X-Store-ID` + Firebase token as usual):
- `POST /api/v1/bot-keys` `{label}` → 201 `{id, key, key_prefix, label, created_at}`.
  There is no Idempotency-Key, so the plaintext is never stored in an idempotency record.
  A retry creates another key. A third unrevoked key → 409 `bot_key_limit`.
- `GET /api/v1/bot-keys` → `{keys: [{id, key_prefix, label, created_at, last_used_at,
  revoked_at}]}`, never the key.
- `DELETE /api/v1/bot-keys/{id}` → 204. Sets `revoked_at` and is idempotent. A key from
  another store → 404 `bot_key_not_found`.

Bot authentication: header `X-Bot-Key: mbk_…`. The store comes from the key; `X-Store-ID`
is ignored.
- Missing header → 401 `bot_key_required`.
- Unknown or revoked key → 401 `invalid_bot_key`.
- `last_used_at` is written at most once every 5 minutes per key.

Separation:
- `/api/v1/bot/*` routes accept only `X-Bot-Key`. A staff Firebase token there gets 401
  `bot_key_required`.
- Every other route ignores `X-Bot-Key`. A bot key there gets the usual 401 (no
  `Authorization`).

### Endpoints (all `X-Bot-Key`, all scoped to the key's store)

| Method and path | Purpose |
|---|---|
| `GET /api/v1/bot/store` | `{store_id, name}` |
| `GET /api/v1/bot/catalogue` | Active products and active selling options, with available stock |
| `GET /api/v1/bot/customers/{phone}` | `{phone, name, last_delivery_address}` |
| `POST /api/v1/bot/orders` | Place an order |
| `GET /api/v1/bot/customers/{phone}/orders?state=open\|past` | Track order / Past orders |
| `GET /api/v1/bot/orders/{id}` | One order |
| `GET /api/v1/bot/outbox?limit=50` | Undelivered status events, oldest first |
| `POST /api/v1/bot/outbox/ack` | Mark events delivered |

**Catalogue.**
- Response: `{catalog_revision, stock_revision, products: [{id, name, base_unit,
  available_base_quantity, options: [{id, label, kind, price_paise,
  base_units_per_input_unit, priced_base_quantity}]}]}`.
- `available_base_quantity` = max(0, stock − committed).
- Only active products that have at least one active option are listed.
- `ETag: "c{catalog_revision}-s{stock_revision}"`. A matching `If-None-Match` → 304 with
  no body, so the bot can cache the catalogue per store.

**Customer.**
- The phone is normalised like everywhere else (`normalize_phone_number`). Invalid → 422.
- `name` is null when no customer exists or the stored name is the phone placeholder.
- `last_delivery_address` comes from that customer's newest delivery order (null if none).

**Place.**
- `Idempotency-Key` is required. The scope is `bot_order` / the store id, with no user.
- Body: `{customer_phone, customer_name | null, fulfilment, delivery_address | null,
  conversation_id | null, expected_total_paise, lines: [{product_id, selling_option_id,
  base_quantity}]}`.
- A null name places the order under the phone placeholder (§5 `place` upgrades it later).
- The backend prices the lines as `OrderService.place` does. If the total ≠
  `expected_total_paise`, it returns 409 `order_total_changed` with `details: {total_paise,
  lines: [{product_id, selling_option_id, unit_price_paise, priced_base_quantity,
  line_total_paise}]}` and writes nothing.
- Success → 201 `BotOrder`.
- The other errors are as §5 `place`: `empty_order`, `product_inactive`,
  `selling_option_inactive`, `invalid_fixed_quantity`, `delivery_address_required`.

**Orders.**
- `BotOrder` = `{id, number, status, fulfilment, delivery_address, status_reason,
  placed_total_paise, bill_total_paise | null, created_at, lines: [{product_id,
  selling_option_id, product_name, selling_option_label, base_quantity,
  packed_base_quantity, line_total_paise}]}`.
- `open` lists the customer's orders in open statuses, oldest first.
- `past` lists the last 5 completed orders, newest first.
- An order of another store → 404 `order_not_found`.

**Outbox.**
- `order_status_changed` writes one `bot_outbox` row in the transition's transaction for
  every transition except `placed` (the bot confirms placing itself).
- The payload is `{event: {from_status, to_status, remark}, order: BotOrder}`.
- The `GET` response is `{events: [{id, order_id, customer_phone, kind, payload,
  created_at}]}`. `limit` is 1–100, default 50.
- Ack takes `{ids: [int]}` → `{acked: n}`. It sets `delivered_at` only on undelivered rows
  of the key's store; other ids are ignored. Delivery is at least once: the bot dedupes by
  event id.

## 7. Bot service (release 2)

**Code layout.**
- A separate Python project, `bot/` at the repo root, with its own `pyproject.toml` and
  `uv.lock`. The package is `maneeo_bot`.
- `store/backend/src/agent/` moves to `bot/src/maneeo_bot/agent/`. Its tests, the playground,
  the eval and the datagen scripts move with it.
- The backend drops `langgraph`, `langgraph-checkpoint-postgres` and `langchain-sarvam`.
- A test in `bot/` fails if any module imports `src.` (the backend package).

**Database.** The bot has its own database (`maneeo_bot`; same Postgres server in
development, a different database), with its own Alembic.
- `conversations`: id uuid, store_id uuid (no FK; the store is in the backend),
  customer_phone varchar(16), thread_seq int default 1, last_message_at, created_at;
  unique (store_id, customer_phone). The thread id is `"{store_id}:{phone}:{thread_seq}"`.
- `chat_messages`: id uuid, store_id uuid, conversation_id → conversations CASCADE,
  direction (`in | out`), kind varchar(20), body text, payload jsonb,
  whatsapp_message_id varchar(100) (nullable), outbox_event_id bigint (nullable),
  send_status (`pending | sent | failed`, null for `in`), created_at. Indexes:
  - (conversation_id, created_at)
  - unique (store_id, outbox_event_id) where not null
  - unique (store_id, whatsapp_message_id) where not null
  - partial (store_id) where send_status = 'pending'
- LangGraph checkpoint tables, created by `AsyncPostgresSaver.setup()` at startup.

**Configuration (env).**
- `BOT_DATABASE_URL`
- `MANEEO_API_URL`
- `MANEEO_BOT_KEYS`: comma-separated keys. At startup each key calls `GET /bot/store` to
  learn its store.
- `BOT_INBOUND_TOKEN`
- The existing Sarvam variables.

The bot never logs a key.

**Backend client.** `ManeeoClient`, one per key, built on `httpx.AsyncClient` with a 5 s
timeout.
- GETs retry twice on connection errors and 5xx.
- `place_order` retries with the same Idempotency-Key.
- Errors map to `BotApiError(code, status, details)`. A 409 `order_total_changed` maps to
  `OrderTotalChanged(total_paise, lines)`.
- The catalogue is cached per store with `If-None-Match`.

**Inbound API** (until the WhatsApp webhook, release 4).
- `POST /messages`:
  - Header `Authorization: Bearer <BOT_INBOUND_TOKEN>`.
  - Body `{store_id, phone, kind: text|reply, text?, id?}` → `{replies: Outgoing[]}`.
  - An unknown store → 404.
  - The conversation is upserted. If it is idle for more than 24 h, `thread_seq` goes up
    by 1, so the next message starts fresh.
  - The incoming message is stored. The agent runs with the store's catalogue and the
    customer's name, and the replies are stored as `sent`.
- `GET /pending?store_id&phone` returns the outgoing messages still `pending` for that
  conversation and marks them `sent`. It is the development sender, which the playground
  polls; release 4 replaces it with the WhatsApp sender.
- The service binds to 127.0.0.1 by default.

**Outbox poller.** A background task polls every store every 5 s. For each event, in one
bot-database transaction:
- Render the status message (`status_messages.render(event)`, short Hinglish).
- Insert it as an outgoing `pending` `chat_messages` row; a conflict on `outbox_event_id`
  is a duplicate and is skipped.
- For `returned`, also start a new thread (`thread_seq` + 1), seeded with the order's
  lines as the cart at current catalogue prices; the message ends with the cart view.

After the commit, ack the ids. A failed poll is logged and retried on the next tick.

**Deployment.** A normal long-running service (uvicorn). Running it on AWS Lambda is
possible later and is not part of this release.

**Order step** (replaces the `fulfilment` stub):
- Pickup / Delivery buttons.
- For delivery, the address: a "Same address" button when `last_delivery_address`
  exists, otherwise typed text.
- The summary is re-priced from the catalogue. Changed prices show old → new. Lines whose
  product is gone or has zero available go back to the cart with a message. Confirm and
  Change buttons.
- Confirm calls `place_order` with the key saved in state when the summary was shown, so a
  retried Confirm never places twice.
- On `OrderTotalChanged` the bot shows the summary again. On success it says "Order #N
  placed. Shop confirm karegi." and the thread ends.
- Greeting "Track order" and "Past orders" call the orders endpoint and list the results.
- When adding to the cart, an amount above `available_base_quantity` is capped (design,
  "Committed stock rules").

## 8. API (release 3: app support)

`PUT /api/v1/devices/push-token` (any member): `{device_id, fcm_token}` upsert.
`DELETE /api/v1/devices/push-token/{device_id}` on logout.
New-order push: after `place` commits, send FCM to tokens of members with `orders.manage`
in the store; data payload `{type: "order_placed", order_id, number}`; failures logged.

## 9. Flows (sequence)

**Place (bot):** cart → Place order → fulfilment buttons → address text (delivery) →
summary (re-priced from `GET /bot/catalogue`; changed prices old → new) → Confirm →
`POST /bot/orders` with the summary's total and a key saved in the bot state → backend
`OrderService.place` → commit → push → bot says "Order #N placed". A 409
`order_total_changed` shows the summary again with the new prices.

**Status message:** order action commits a `bot_outbox` row → bot poller reads
`GET /bot/outbox` → bot writes the outgoing `chat_messages` row (unique on the event id)
and commits → `POST /bot/outbox/ack`.

**Accept:** app GET order (shows available per line) → POST accept → lock order → lock
products ascending → status accepted → event → stock revision → notify → commit.

**Pack:** app pick list → per line scan (barcode resolve must equal the line's product),
photo (visual match must equal it) or manual pick → weights/counts → POST pack → lock
order → validate quantities (fixed: whole packs, ≤ ordered; loose: extra ≤ available) →
create bill (`awaiting_payment`, creator = packer, next bill number, lines from packed
quantities at frozen prices, total) → `deduct_stock_for_bill` → order packed, bill_id →
event → revision → notify (final total, changed lines) → commit.

**Pay:** POST pay → lock order and bill → `record_settlement` (cash/upi) → bill completed
→ order completed → event → notify → commit.

**Return:** POST return → lock → ledger rows `type = 'return'`, positive delta, bill_id,
reason "Returned order #N" → stock added back → bill cancelled → order returned → event →
revision → notify (the outbox payload carries the lines; the bot starts a new thread with them as the cart) →
commit.

## 10. Testing

- Backend: pytest against `retail_db_test` (`DATABASE_URL=...retail_db_test`, `unset
  PYTHONPATH`); concurrency tests in the style of `tests/test_checkout_concurrency.py`.
- Bot API: separation tests:
  - a staff token is refused on `/bot/*`
  - a bot key is refused on staff routes
  - a revoked key is refused on its next request
  - one store's key cannot read another store's data
- Bot service (`bot/`): its own pytest run against `maneeo_bot_test`, with the backend
  faked by `httpx.MockTransport`; no paid LLM calls. A test fails if any bot module
  imports the backend package.
- Existing checkout, billing and sync tests must keep passing (sync snapshot contract
  tests are updated for the new field).
