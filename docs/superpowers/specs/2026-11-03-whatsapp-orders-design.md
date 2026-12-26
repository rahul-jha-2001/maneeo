# WhatsApp orders: from cart to completed order

Date: 2026-11-03
Status: design, approved flow (see "Calls I made" for the parts that were my decisions)

## Why

The WhatsApp agent can now build a cart (`store/backend/src/agent/`, merged at `ff13321`), but
"Place order" leads to a stub (`graph.py` `fulfilment` node). A kirana needs the cart to
become a real order the shop can accept, pack and hand over, with stock that stays
truthful for the counter while orders wait to be packed. The shop owner and cashier work
from the Flutter app; the customer only sees WhatsApp messages from the bot.

Success: a customer places an order in the bot, the shop's phones are notified, a
cashier accepts it, packs it by scanning, the bill and stock deduction happen exactly as
for a counter sale, cash is recorded at hand-over, and the customer is told at each step.

## Goals

- Order lifecycle: placed → accepted → packed → out_for_delivery / ready_for_pickup →
  completed, with declined, cancelled and returned exits.
- Committed (reserved) stock from acceptance until packing, visible to the counter and to
  the bot.
- Packing deducts stock and creates the bill through the existing billing path, from the
  quantities actually packed.
- Cash on delivery / at pickup, recorded through the existing settlement path.
- Chat history stored in the database; bot state survives restarts.
- Push notifications to shop phones for new orders.
- App screens: order list, order detail (accept / decline / hand over / paid), packing.

## Non-goals (this design)

- The WhatsApp Cloud API webhook and sending through Meta. It comes after this; outgoing
  customer messages are written so a sender can be plugged in later (see Customer messages).
- Online payment (UPI before delivery), delivery fees, minimum order value, delivery areas,
  rider assignment or live tracking.
- Reorder from past orders.
- The routing gate (Laya) from the earlier cart spec.
- iOS (the app is Android only).

## Anti-goals (a failure even if it works)

- Stock that is sold twice: the counter or another order taking goods already committed to
  an accepted order without anyone being told.
- Stock deducted twice, or never, for one order (packing must be exactly once, idempotent).
- A second, separate way of deducting stock or creating sales next to billing checkout.
- COD orders showing up in the credit (udhaar) book.
- The customer charged a price different from what the bot showed, without being told.
- Bot state or chat history lost on a server restart.

## What exists today (constraints)

- `products.stock_base_quantity` is the single stock number (check: `>= 0`). There is no
  reservation.
- `CheckoutService.checkout` (`store/backend/src/billing/checkout_service.py`) does, in one
  transaction: idempotency claim, lock the bill, lock product rows `FOR UPDATE` in
  ascending UUID order, check stock, snapshot cost, deduct stock with an
  `inventory_ledger_entries` row of type `sale` (needs `bill_id`), `mark_sync_changed(…,
  "stock")`, create `bill_settlements` (cash / upi / credit), mark the bill `completed`.
- `bills.status` is `draft | completed | cancelled`; `bills.creator_user_id` is a staff user
  and checkout requires the caller to be the creator. Bill numbers are per store (max+1
  under a store lock, `draft_commands.py`).
- `customers` is unique on (store_id, phone_number); `CustomerService.upsert_for_checkout`
  exists.
- The app bills offline and checks stock locally (`store/app/lib/features/billing/data/
  billing_repository.dart:733`) from the `/api/v1/sync/stock` snapshot, refreshed when
  `store_sync_state.stock_revision` advances.
- Roles: owner (all permissions), `cashier` (billing.*), `inventory`. Permissions are codes
  in `ROLE_PERMISSIONS` (`store/backend/src/stores/dependencies.py`).
- The agent's `CartLine` already carries what a bill line needs: product, selling option,
  kind, base unit, size, unit price, priced base quantity, base quantity.
- Barcode lookup (`store/backend/src/barcodes/`) and photo matching (`store/backend/src/visual/`) exist.
- No push notifications and no realtime channel exist yet. The agent uses an in-memory
  LangGraph checkpointer; `langgraph-checkpoint-postgres` is already a dependency.

## Decisions (the user's)

- States and flow as above. Stock is **committed when the order is accepted** and
  **deducted when it is packed**.
- Deduction goes through the billing path, so an order becomes a normal sale.
- **COD only** for now.
- **Push notifications** (FCM) tell the shop about new orders.
- **Chat history is kept in the database.**
- A staff member with the **cashier role** fills (packs) the order; the app shows the
  order's products; items with a barcode are confirmed by scanning, others by photo
  (embedding) match.
- Build the agent side properly first; the WhatsApp webhook comes after.
- Owner or cashier accepts or declines; a decline carries a remark for the customer.
- Committed stock **warns and allows**; it never blocks (see Committed stock rules).
- Refusal at the door is **whole-order only**. After a refusal the bot gets back to the
  customer, asks for the changes, and the customer places the order again.
- **The bot is a separate service behind HTTP.** It never calls backend functions or
  touches the backend database. It uses a short allowlist of `/api/v1/bot/*` endpoints,
  one per job, authenticated with a per-store key. Anything not on the list is not
  reachable. This keeps the bot from reaching the machine or the code, and lets it run as
  its own service later.
- **Chat history and bot state live in the bot's own database.**

## The flow

### 1. Chat and cart (customer ↔ bot)

Unchanged cart behaviour, plus:
- Every incoming and outgoing message is stored (`conversations`, `chat_messages`) in the
  bot's database.
- The LangGraph checkpointer is Postgres (`AsyncPostgresSaver`) in the bot's database,
  thread id `"{store_id}:{phone}:{n}"` (`n` goes up when a conversation is reset).
- The bot reads the catalogue from `GET /api/v1/bot/catalogue`, which gives **available**
  = stock − committed; it uses that when deciding "in stock".

### 2. Place order (customer taps Place order)

- The bot asks Pickup / Delivery (buttons). Delivery asks for the address as one typed
  message; a returning customer is offered their last address as a button.
- The bot shows a summary (lines, total, pickup/delivery, "Cash on delivery") with
  **Confirm** and **Change** buttons. The summary re-prices every line at current prices;
  any line whose price changed since it was added is shown with old and new price. Confirm creates the order; Change returns to the cart.
- Order created as `placed`: `orders` + `order_lines` (prices frozen from the cart),
  `order_events` row, customer upserted by phone. Number is per store (`#12`).
- Customer: "Order #12 placed. Shop confirm karegi." Shop phones: push "New order #12".
- Nothing is reserved at this point.
- A conversation idle for 24 hours is cleared: the next message starts fresh at the
  greeting with an empty cart (placed orders are unaffected).
- If a cart line's product is now unavailable (inactive or zero available), the bot says
  so and returns to the cart instead of placing.

### 3. Accept or decline (owner or cashier, app)

- **Accept**, one transaction: lock the order; lock its product rows `FOR UPDATE` in
  ascending UUID order (same order as checkout, so the two never deadlock); compute
  available for those products; status → `accepted`; `order_events`; bump the stock
  revision. From now on the order's `order_lines.base_quantity` count as committed.
- If available is short for any line, the app shows the shortage and the shop may still
  accept (warn and allow).
- **Decline**: remark required; status → `declined`; customer gets the remark.
- Customer: "Order #12 accept ho gaya" / "Order #12 decline: {remark}".

### 4. Pack (cashier, app)

- The order opens as a pick list. Each line is confirmed by barcode scan or photo match
  (the matched product must be the line's product; a mismatch is shown, not accepted).
  When neither works (no barcode, no embedding yet, damaged label), the packer can confirm
  the line manually from the product search the counter already uses. How each line was
  confirmed is stored (`scan | photo | manual`).
- Fixed packs: the count packed, at most the count ordered. Loose items: the weighed
  amount entered; it may exceed the ordered amount, and the extra must come from available
  stock (it may not use another order's committed stock), checked in the stock step. Any
  line can be marked unavailable (packed quantity 0).
- **Packed**, one idempotent transaction:
  1. write `order_lines.packed_base_quantity`;
  2. create a `bills` row (creator = the packer, next bill number) and `bill_lines` from the
     packed quantities at the **order's frozen prices**;
  3. run the **stock step** of checkout (split out, see Billing changes): lock products,
     check stock, snapshot cost, deduct, ledger `sale` rows with this `bill_id`;
  4. bill status → `awaiting_payment`; order status → `packed`, `orders.bill_id` set.
     The order stops counting as committed in the same transaction it is deducted, so
     stock is never both committed and deducted.
- If every line is unavailable, packing is refused; the shop cancels instead.
- Customer: "Order #12 pack ho gaya. Total ₹{bill total}." If the total differs from the
  placed total, the message lists what changed. The customer is not asked to re-confirm.

### 5. Hand over

- Delivery: `out_for_delivery`, customer gets "Order #12 nikal gaya". Pickup:
  `ready_for_pickup`, customer gets "Order #12 ready hai, aa kar le jaiye".

### 6. Payment collected

- "Paid" with cash (amount received, change computed as today) or UPI at the door (UPI
  reference, as counter UPI today): the **payment step** of checkout records
  `bill_settlements`; bill → `completed`;
  order → `completed`; customer gets "Shukriya! Order #12 complete."

### Exits

- `declined`: from `placed` only.
- `cancelled`: by the shop from `placed` or `accepted` (remark required); an accepted
  order's commitment is released by the status change itself. Customer is told.
- `returned`: from `packed`, `out_for_delivery` or `ready_for_pickup` when the customer
  refuses the whole order (no partial refusal). Stock goes back with a ledger entry
  referencing the bill, and the bill becomes `cancelled`. The bot then gets back to the
  customer: "Order #12 wapas aa gaya. Kya badalna hai?", with the returned order's lines
  loaded as their cart at current prices (the cart view with Place order). The customer
  changes what they want and places a new order through the normal flow.

### No expiry

Orders do not expire automatically in this version (no scheduled job exists). The app's
order list shows how long each `placed` or `accepted` order has been waiting and puts the
oldest first.

### Track order (bot menu)

The greeting's existing "Track order" button lists the customer's open orders with their
status. "Past orders" lists the last few completed orders (read-only).

## Committed stock rules (warn and allow)

Committed stock never blocks anything; it warns, and packing settles what is real.
- **Counter:** server checkout keeps checking only `stock_base_quantity` (unchanged, so the
  existing checkout tests stay as they are). The app warns when a bill line takes stock
  that is committed: "2 kg order #12 ke liye rakha hai", and the cashier can continue.
- **Accept:** shortages are shown; accepting is still allowed.
- **Stock adjustments:** the app warns when an adjustment drops stock below committed; it
  is still allowed.
- **Bot:** an amount above available is capped: "Sugar sirf 2 kg available hai" with
  buttons for the available amount and Skip. Zero available is "out of stock" as today.
- **Packing:** if real stock is short (the stock step's check fails for a line), the packer
  packs less or marks the line unavailable, and the customer gets the new total.

## Data

New backend tables (all carry `store_id`, scoped like every other table):

- **orders**: id, store_id, number (unique per store), customer_id → customers,
  conversation_id (the bot's conversation id; no foreign key), status, fulfilment (`pickup | delivery`),
  delivery_address (nullable, required for delivery), payment_method (`cod`),
  placed_total_paise, bill_id → bills (nullable until packed), status_reason (decline /
  cancel / return remark), version, created_at, updated_at. Index (store_id, status).
- **order_lines**: id, order_id, store_id, product_id, selling_option_id, product_name,
  selling_option_label, selling_option_kind, product_base_unit, base_units_per_input_unit,
  base_quantity (ordered, > 0), unit_price_paise, priced_base_quantity, line_total_paise,
  packed_base_quantity (nullable; ≥ 0), confirmed_by (`scan | photo | manual`, nullable
  until packed). Index (store_id, product_id).
- **order_events**: id, order_id, store_id, from_status, to_status, actor_user_id
  (nullable: null means the customer or the bot), remark, created_at.
- **bot_keys**: id, store_id, key_prefix, key_hash (SHA-256; the key itself is never
  stored), label, created_by_user_id, created_at, last_used_at, revoked_at.
- **bot_outbox**: id, store_id, order_id, customer_phone, kind, payload (the status
  change and the order), created_at, delivered_at.
- **device_push_tokens**: id, store_id, user_id, device_id, fcm_token, updated_at.
  Unique (user_id, device_id).

Bot database (owned by the bot service, not the backend):

- **conversations**: id, store_id, customer_phone, thread_seq, last_message_at.
  Unique (store_id, customer_phone).
- **chat_messages**: id, store_id, conversation_id, direction (`in | out`), kind, body,
  payload (JSON: buttons / list rows / reply id), whatsapp_message_id (for later dedupe),
  outbox_event_id (dedupe of backend events), send_status (`pending | sent | failed`,
  outgoing only), created_at.
- LangGraph's own checkpoint tables (created by the library's setup).

Committed stock is **computed**, not stored: for a product, the sum of
`order_lines.base_quantity` over orders in `accepted`. Available = stock − committed.

Changed:
- `bills.status` gains `awaiting_payment` (stock deducted, not yet paid).
  `billing/service.py:98` and anything reading `completed` must handle it.
- `/api/v1/sync/stock` returns `committed_base_quantity` per product; every order
  transition that changes committed or stock bumps `stock_revision`.
- The app's local stock check uses stock − committed.
- New permissions `orders.read`, `orders.manage` (accept, decline, cancel, hand over,
  paid, returned) and `orders.pack`; the owner has all, `cashier` gets all three.

## Billing changes

Split `CheckoutService.checkout` internally into a **stock step** (lock products, check,
snapshot cost, deduct, ledger, mark stock changed) and a **payment step** (settlement,
customer, complete the bill). Counter checkout calls both in one transaction, so its
behaviour, idempotency and API do not change. Order packing calls the stock step; order
"paid" calls the payment step. The existing checkout tests must pass unchanged.

The creator check (`creator_user_id == caller`) and offline draft guards apply to counter
drafts; order bills are created and settled server-side by whoever packs / collects.

## Customer messages

The backend never writes chat text; the wording belongs to the bot. Each order status
change writes a `bot_outbox` row in the same transaction as the change (an outbox). The
bot polls `GET /api/v1/bot/outbox`, writes the Hinglish message to its own
`chat_messages` as `pending`, commits, and then acks the events. Delivery is at least
once; the bot drops duplicates by event id. For now the playground shows pending
messages and marks them sent; the WhatsApp work later plugs in the real sender.

## Bot boundary

- The bot service lives in `bot/` (its own project and dependencies). The agent code
  moves there from `store/backend/src/agent/`.
- It talks to the backend only through `/api/v1/bot/*`:
  - store
  - catalogue with available stock
  - customer lookup
  - place order (with an idempotency key)
  - open and past orders
  - one order
  - outbox read and ack
- Each store has its own bot key (`X-Bot-Key`):
  - The owner creates it in the app and sees it once. The backend keeps only a hash.
  - Up to two keys can be live at once, so a key can be rotated without downtime.
  - Revoking a key cuts the bot off for that store immediately.
- Bot keys work only on `/api/v1/bot/*`, and staff logins do not work there.
- The backend never calls the bot. The bot pulls (catalogue, outbox), so the backend does
  not need to know where the bot runs.
- The bot service is also the part that talks to WhatsApp (release 4). For now it runs
  as a normal service; running it on AWS Lambda can come later.

## Push notifications

FCM. The app registers its token per user and device after login
(`device_push_tokens`). A new order sends "New order #N, ₹total, pickup/delivery" to all
devices of users with `orders.manage` in that store. Push is sent after commit; a failed
push never fails the order.

## Concurrency and idempotency

- Accept, pack, paid, cancel and return are each one transaction, guarded by the order's
  `version` (If-Match, like bills) and the existing scoped idempotency key.
- Accept and the stock step lock product rows in ascending UUID order.
- Order numbers per store are allocated under a store lock, as bill numbers are.

## Build order

1. Order service and data: tables, states, committed stock, sync change, billing split.
2. Bot, in two parts:
   - **2a, backend bot API:** bot keys, `/api/v1/bot/*`, outbox.
   - **2b, bot service:** move the agent to `bot/`, its own database (chat history,
     checkpoints), HTTP client, order step (pickup/delivery, address, summary, place),
     Track order / Past orders, outbox poller.

   Until the webhook exists, the bot service has its own token-protected `POST /messages`
   endpoint that takes a store, a phone number and a message and returns the replies. The
   playground calls it against a real store, and the webhook later feeds the same
   handler.
3. App: order list and detail, accept/decline/cancel, packing screen (scan / photo /
   weigh), hand over, paid; counter uses available stock; FCM push.
4. Later, separately: WhatsApp webhook and sender.

## Left to the builder

- Exact message wording, screen layout and button titles.
- API shapes and endpoint paths (follow the existing `/api/v1/...` conventions).
- How the app polls or refreshes the order list (push plus a revision like sync).
- The ledger entry type for a return (`addition` with a reason, or a new `return` type).
- How many past orders "Past orders" shows.

## Calls I made (not the user's)

- Customer confirms an order summary (Confirm / Change) before it is placed.
- Delivery address is one typed message; a returning customer gets the last one offered.
- Bill lines use the order's frozen prices, not prices at packing time.
- The customer is told about a changed total at packing but not asked to re-confirm.
- A bill gets a new `awaiting_payment` status between packing and cash.
- `returned` exit with stock going back and the bill cancelled.
- Only the shop can cancel; the customer cannot cancel from the bot in this version.
- Track order and Past orders become real (read-only).
- Committed stock is computed from order lines, not stored as a column.
- Order actions in the app are online-only (they lock rows on the server).
- Outgoing status messages go through a backend `bot_outbox` of events; the bot renders
  the words.
- Packing can confirm a line manually from product search; the method is recorded.
- Loose items may be packed over the ordered amount from available stock; packs are capped
  at the ordered count.
- The Confirm summary re-prices at current prices and shows changes; idle conversations
  clear after 24 hours.
- No automatic expiry of placed or accepted orders; the app shows waiting time instead.
- Until the webhook, the bot service's token-protected `POST /messages` drives the bot
  against a real store.
- Bot keys go in an `X-Bot-Key` header (not `Authorization`), so the two kinds of caller
  can never be mixed up. Keys are SHA-256 hashed (they are long random secrets, so a slow
  hash adds nothing).
- Key creation has no idempotency replay, so the plaintext key is never stored.
- Placing an order sends the total the customer saw. If prices moved since the summary,
  the backend refuses (409) and the bot shows the new summary.
- The bot finds its stores from its keys (`GET /bot/store`); no store list is configured.
- The bot's database is a separate database on the same Postgres server in development.
- UPI at the door is allowed as a way to pay a COD order (existing UPI settlement).
- After a refusal, the returned order's lines are loaded as the customer's cart at current
  prices.

