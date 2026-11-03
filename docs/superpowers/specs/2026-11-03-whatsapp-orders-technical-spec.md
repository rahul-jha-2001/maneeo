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

### conversations (release 2)
id, store_id, customer_phone varchar(16) (normalised like customers), customer_id
(nullable), thread_id varchar(80), last_message_at; unique (store_id, customer_phone).

### chat_messages (release 2)
id, store_id, conversation_id → conversations CASCADE, direction (`in`, `out`), kind
varchar(20), body text, payload jsonb, whatsapp_message_id varchar(100) nullable (unique
per store when not null), send_status (`pending`, `sent`, `failed`; null for `in`),
created_at. Index (conversation_id, created_at), partial index on send_status = pending.

### device_push_tokens (release 3)
id, store_id, user_id → users CASCADE, device_id uuid, fcm_token varchar(4096),
updated_at; unique (user_id, device_id).

LangGraph checkpoint tables (release 2) are created by `AsyncPostgresSaver.setup()`.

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
| POST `/{id}/pay` | orders.manage | same | `{method: "cash", amount_tendered_paise}` or `{method: "upi", upi_reference}` | OrderResponse; 422 `cash_received_too_low`, 400 `upi_not_configured` (as checkout) |
| POST `/{id}/return` | orders.manage | same | `{remark}` required | OrderResponse |

All transitions: 409 `order_invalid_transition`, 409 `version_conflict`, idempotent
replay returns the first response. Order actions are online-only.

Sync: `GET /api/v1/sync/stock` items gain `committed_base_quantity: int`. Accept,
cancel-from-accepted, pack and return bump `stock_revision`.

## 5. Internal service API (release 1, used by the bot in release 2)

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

Notification seam (release 1 no-op, release 2 writes the outbox):
```
async def order_status_changed(db, *, order: Order, event: OrderEvent) -> None
```

## 6. API (release 2: bot)

`POST /api/v1/agent/messages` (owner only, `store.manage`): `{phone, kind: text|reply,
text?, reply_id?}` → `{replies: Outgoing[]}`. Runs the agent with the store's real
catalogue (available stock) and Postgres checkpointer, stores both directions in
`chat_messages`. The WhatsApp webhook (release 4) calls the same `AgentGateway.handle`.

Outbox: order status messages are `chat_messages` rows with `direction = out`,
`send_status = pending`, written in the transition's transaction. Release 2 marks them
`sent` when the agent endpoint returns them to the caller of that conversation's next
request; release 4 replaces this with the WhatsApp sender.

Conversation reset: last_message_at older than 24 h → the next message starts a new
LangGraph thread (`thread_id = "{store_id}:{phone}:{n}"`).

## 7. API (release 3: app support)

`PUT /api/v1/devices/push-token` (any member): `{device_id, fcm_token}` upsert.
`DELETE /api/v1/devices/push-token/{device_id}` on logout.
New-order push: after `place` commits, send FCM to tokens of members with `orders.manage`
in the store; data payload `{type: "order_placed", order_id, number}`; failures logged.

## 8. Flows (sequence)

**Place (bot):** cart → Place order → fulfilment buttons → address text (delivery) →
summary (re-priced; changed prices old → new) → Confirm → `OrderService.place` → commit →
push → "Order #N placed".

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
revision → notify (bot reloads the order lines as the customer's cart in release 2) →
commit.

## 9. Testing

- Backend: pytest against `retail_db_test` (`DATABASE_URL=...retail_db_test`, `unset
  PYTHONPATH`); concurrency tests in the style of `tests/test_checkout_concurrency.py`.
- Existing checkout, billing and sync tests must keep passing (sync snapshot contract
  tests are updated for the new field).
