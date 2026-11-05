# PRD: WhatsApp orders for Maneeo

Date: 2026-11-03 · Owner: Rahul Jha · Status: draft for review
Design: `2026-11-03-whatsapp-orders-design.md` · Technical spec:
`2026-11-03-whatsapp-orders-technical-spec.md`

## Problem

Kirana customers already order on WhatsApp by typing lists. The shop reads them by hand,
guesses quantities, packs, and bills separately, so stock and sales drift from reality and
orders get lost in chats. Maneeo's bot can now turn a chat into a cart; the shop still has
no way to receive, reserve, pack and bill that cart as a real order.

## Users

| User | Where | Needs |
|---|---|---|
| Customer | WhatsApp, talking to the store's bot | Order in their own words, know the total, know when it is ready or on the way |
| Owner | Maneeo app | See new orders immediately, accept or decline, trust stock numbers |
| Cashier (also packer) | Maneeo app | A pick list, confirm each item quickly, hand over, collect cash |

## Goals and success measures

1. A customer can go from "Hi" to a placed order without shop involvement.
   Measure: share of conversations with a cart that end in a placed order.
2. The shop learns about a new order within seconds. Measure: time from placed to first
   view in the app (push delivered).
3. Stock stays truthful: no unexplained negative surprises at packing.
   Measure: packing attempts that fail on stock; ledger has one `sale` entry set per order.
4. An order becomes a normal sale: it appears in bills and sales reports like a counter
   sale. Measure: every completed order has exactly one completed bill.

## Scope

In:
- Bot: Place order → pickup or delivery → address (delivery) → summary with current prices
  → Confirm. Track order and Past orders from the bot menu. Status messages to the customer
  at every step. After a refused order, the bot loads it back as the cart for changes.
- Order lifecycle: placed, accepted, declined, cancelled, packed, out_for_delivery,
  ready_for_pickup, completed, returned.
- Committed stock from acceptance until packing; warns and never blocks.
- Packing with barcode scan, photo match or manual pick; weighed loose items; unavailable
  items; bill from what was packed.
- Payment on delivery or pickup: cash or UPI reference.
- Chat history and bot state stored in the database.
- Push notifications for new orders.
- App: orders list (oldest waiting first), order detail, accept/decline/cancel, packing,
  hand over, paid, returned. Counter and stock adjustments warn about committed stock.

Out (later or never in this release):
- WhatsApp Cloud API webhook and real message sending (next release; messages are queued
  so a sender can plug in).
- Online prepayment, delivery fees, minimum order, delivery areas, rider assignment, live
  tracking, partial refusal at the door, reorder, customer self-cancel, order expiry.
- iOS.

## User stories and acceptance criteria

**C1. Place an order.** As a customer with a cart, I tap Place order, choose Pickup or
Delivery, give an address for delivery, see a summary with current prices and Cash on
delivery, and tap Confirm.
- Prices that changed since the item was added are shown old → new.
- An item that became unavailable is reported and I return to my cart.
- I get "Order #N placed" and the cart is empty afterwards.
- A returning customer is offered their last delivery address.

**C2. Know what is happening.** I get a message when my order is accepted, declined (with
the shop's reason), packed (with the final total and what changed), out for delivery or
ready for pickup, completed, cancelled or returned.

**C3. Track.** "Track order" lists my open orders with status; "Past orders" lists recent
completed ones.

**C4. Change after refusing.** If I refuse the order at the door, the bot asks what to
change with the order loaded as my cart, and I can place again.

**O1. Hear about orders.** As the owner, my phone gets a push for each new order with
number, total and pickup/delivery.

**O2. Accept or decline.** I see the lines, the customer, and any shortage against free
stock. I can accept (even when short, with the shortage shown) or decline with a reason.

**O3. Trust counter stock.** When the counter bills stock that is reserved for an accepted
order, the cashier sees a warning naming the order and can continue.

**K1. Pack.** As a cashier I open an accepted order as a pick list, confirm each line by
scan, photo or manual pick, enter weights for loose items, mark missing items unavailable,
and tap Packed. The bill is created from what I packed and stock is deducted once.
- Packs cannot exceed the ordered count; loose items may exceed the ordered amount only
  from free stock.
- If real stock is short, packing tells me which line, and I pack less.

**K2. Hand over and collect.** I mark the order out for delivery or ready for pickup, then
Paid with cash received (change shown) or a UPI reference. A refused order is marked
returned and stock goes back.

## Non-functional requirements

- Exactly-once stock deduction per order; every state change is idempotent (Idempotency-Key)
  and guarded by version (If-Match).
- No deadlocks between counter checkout and order actions (same product lock order).
- Store isolation: every row carries `store_id`; no cross-store reads.
- The bot reaches the backend only over HTTP, through the `/api/v1/bot/*` allowlist with
  a per-store key:
  - The backend stores only a hash of each key.
  - A revoked key stops working on its next request.
  - Bot keys do not work on staff endpoints, and staff logins do not work on bot
    endpoints.
- The bot keeps its chat history and state in its own database.
- Bot reply latency stays within the current parse latency (median ≈ 0.4 s plus database).
- Push failures never fail an order action.
- Hinglish, short customer messages; the bot is a bot, no chit-chat.

## Release plan

1. Backend order service (tables, states, committed stock, billing split, sync, API).
2. Bot, in two parts:
   - **2a:** backend bot API (per-store bot keys, the `/api/v1/bot/*` allowlist, the
     status outbox).
   - **2b:** bot service in `bot/` with its own database:
     - place, summary, Track/Past orders
     - status messages from the outbox
     - Postgres checkpointer and chat history
     - a token-protected test endpoint for driving it against a real store
3. App (orders, packing, warnings) and FCM push.
4. WhatsApp webhook and sender (separate release).

## Risks

- Stock counts in kirana stores are often wrong; warn-and-allow plus packing against real
  stock keeps orders flowing, at the cost of occasional short packs.
- Customers may not wait for acceptance; there is no expiry, so the app must make waiting
  orders obvious.
- Until the webhook ships, customers cannot really use it; release 2 is tested through the
  bot service's test endpoint and the playground.
