# WhatsApp orders: what is left (spec)

Date: 2026-11-15 · Owner: Rahul Jha · Status: draft for review

Extends `2026-11-03-whatsapp-orders-prd.md`, `2026-11-03-whatsapp-orders-design.md` and
`2026-11-03-whatsapp-orders-technical-spec.md`. Where this document is silent, those apply.

## Where things stand

Built and merged to `main` (7a2e43d):
- Orders backend (design step 1): place, accept, decline, cancel, pack into a bill, hand
  over, pay (cash or UPI), return; committed stock; `committed_base_quantity` in sync.
- Bot API (step 2a) and bot service (step 2b): ordering in Hinglish, checkout with buttons,
  Track order, Past orders, status messages queued as `pending` chat messages.

Left, in build order. Each part has its own plan:

| Part | What | Plan |
|---|---|---|
| A | Backend: push for new orders; read permission on order reads | `plans/2026-11-15-orders-push-backend.md` |
| B | Android app: orders for the shop | `plans/2026-11-15-app-orders.md` |
| C | Bot: real WhatsApp (webhook and sender), two small fixes | `plans/2026-11-15-whatsapp-gateway.md` |

Not in scope: online prepayment, delivery fees and areas, rider assignment, reorder,
customer self-cancel, order expiry, iOS, free typing at button steps (parked in
`docs/superpowers/deferred/2026-11-14-bot-free-typing.md`).

## Part A: backend

### A1. Order reads need `orders.read`
`GET /api/v1/orders` and `GET /api/v1/orders/{id}` already require `orders.read` (they did at
48a021a; owners have every permission). Without it: 403 `permission_denied`, as every other
permission check. This release only adds regression tests pinning it.

### A2. Device push tokens
Table `device_push_tokens` (technical spec §2): id, store_id → stores CASCADE,
user_id → users CASCADE, device_id uuid, fcm_token varchar(4096), updated_at;
unique (user_id, device_id). One row per user and device; the store is the one in
`X-Store-ID` when the token was registered, and is updated when the user switches store.

- `PUT /api/v1/devices/push-token`, any active member: body `{device_id, fcm_token,
  language}` (token 1–4096 characters; language `en`, `hi` or `or`, default `en`). The
  app sends its current language and registers again when the user changes it. Upsert on (user_id, device_id), setting store_id and
  fcm_token. 204.
- `DELETE /api/v1/devices/push-token/{device_id}`: deletes the caller's row. 204, also
  when there was no row.

### A3. New-order push
After `POST /api/v1/bot/orders` commits a new order (not on an idempotent replay), send
one FCM message to every token of active members of that store who have `orders.manage`
(owners included):
- notification text in the language the phone registered with (`language`: `en`, `hi`
  or `or`; Odia uses English until translated): English title `New order #{number}`,
  body `{money} · {Pickup|Delivery}`; Hindi `नया ऑर्डर #{number}`, `{money} · {दुकान से
  लेना|डिलीवरी}`. Money is `₹{rupees}` or `₹{rupees}.{paise:02}` of `placed_total_paise`.
- data `{type: "order_placed", order_id, number}` (all strings), Android priority high.
- Sent after the response is committed, in the background. A failure never fails the
  order; it is logged with the order id, never the token.
- A token FCM reports as unregistered or invalid is deleted.
- Sending sits behind a `PushSender` protocol with a fake in tests, like
  `FirebaseUserAdmin`. The real sender uses `firebase_admin.messaging` with the existing
  `ensure_firebase_app()`.

## Part B: Android app

All copy in `app_en.arb`, `app_hi.arb` and `app_or.arb`. Android only.

### B1. Orders workspace
A home card **Orders**, shown with `orders.read`, opens the orders workspace like the
other cards (`_openWorkspace`).
- Two tabs: **Waiting** (statuses placed, accepted, packed, out_for_delivery,
  ready_for_pickup) and **Done** (completed, declined, cancelled, returned).
- Each row: `#number`, customer name or phone, Pickup/Delivery, total (bill total when
  there is one, else placed total), status label, age ("12 min").
- Oldest first (the API's order). Pull to refresh; refresh on open and when a push
  arrives while the workspace is open. Paging with `next_cursor`.

### B2. Order detail and actions
Lines (name, option, amount, line total), customer name and phone, fulfilment and
address, totals, status history (events). Shortages (`shortages`) are shown on a placed
order: "{product}: {available} of {required} available".

Actions by status, each shown only with the permission the backend requires:

| Status | Actions | Permission |
|---|---|---|
| placed | Accept · Decline · Cancel | orders.manage |
| accepted | Pack (orders.pack) · Cancel (orders.manage) | as shown |
| packed | Hand over (delivery: "Out for delivery", pickup: "Ready for pickup") · Returned | orders.manage |
| out_for_delivery, ready_for_pickup | Paid (cash or UPI) · Returned | orders.manage |

These match `store/backend/src/orders/states.py`. Decline, Cancel and Returned ask for a
reason (`remark`, 1–500 characters after trimming).

Every action sends `If-Match: version` and a fresh `Idempotency-Key`, kept for retries of
the same tap. A `version_conflict` error (the app's existing `VersionConflictException`) reloads the order and shows "Order badal gaya,
dobara dekhiye" (each language). Accept with shortages asks once: "Kuch saman kam hai.
Phir bhi accept karein?".

### B3. Packing
A screen with one row per line. A line is confirmed by:
- **scan**: the scanned barcode belongs to the line's product (local catalogue);
- **photo**: the line's product is among the top 3 suggestions of the existing
  `ProductMatchRepository.match`;
- **manual**: a tap on "Mila" (found).
A measured (loose) line asks the packed weight (can exceed the ordered amount). A fixed
line confirms the ordered count; packed count may be lower, never higher. "Nahi mila"
marks a line unavailable (packed 0). **Packed** is enabled when every line is confirmed or
unavailable, and sends `POST /orders/{id}/pack` with `{order_line_id,
packed_base_quantity, confirmed_by}` per line.

### B4. Payment
Paid opens a sheet: cash (amount tendered ≥ bill total, change shown) or UPI (reference,
1–100 characters), sent as `POST /orders/{id}/pay`.

### B5. Counter warning
Sync already sends `committed_base_quantity` per product. The app stores it (drift schema
11). When a counter bill line would leave `stock - committed` below zero for a product,
billing shows "Is saman ka kuch hissa order ke liye rakha hai" on that line and lets the
cashier continue (warn, never block).

### B6. Push
`firebase_messaging` is added. After login and on store switch, the app requests the
Android 13+ notification permission once and registers its token with
`PUT /api/v1/devices/push-token` (device id from `DeviceIdentityStore`). On token refresh
it registers again. On sign-out it calls DELETE first. Tapping a push opens that order's
detail; a push while the app is open shows a snackbar with an Open action.

## Part C: bot

### C1. Two small fixes (button model unchanged)
- Address step: a message that ends with "?" or is only question words (`is_question`)
  is not stored. The bot replies "Pehle delivery address bhejiye." and asks again.
- Typed text at a button step that reads as no items gets "Neeche diye button dabaiye, ya
  item ka naam aur amount bhejiye." instead of "Samajh nahi aaya…".

### C2. WhatsApp Cloud API gateway (in the bot service)
- **Store mapping:** setting `WHATSAPP_NUMBERS`, comma-separated
  `{phone_number_id}:{store_id}`. A store must also have a bot key.
- **Webhook verify:** `GET /whatsapp/webhook` answers `hub.challenge` (text/plain) when
  `hub.mode=subscribe` and `hub.verify_token` equals `WHATSAPP_VERIFY_TOKEN`; else 403.
- **Webhook receive:** `POST /whatsapp/webhook` checks `X-Hub-Signature-256`
  (HMAC-SHA256 of the raw body with `WHATSAPP_APP_SECRET`, constant-time compare; else
  401), answers 200 at once, and handles each message in the background:
  - text → `Incoming("text", body)`; interactive `button_reply` / `list_reply` →
    `Incoming("reply", id=…)`; `message_id` is the wamid (redeliveries are dropped, as
    today).
  - other types (image, audio, location, sticker…) → one reply "Abhi sirf likha hua
    message aur buttons samajh aate hain."
  - `statuses` events (sent, delivered, read) are ignored.
- **Sender:** replies and status messages are stored `pending`, then sent with
  `POST https://graph.facebook.com/{WHATSAPP_GRAPH_VERSION}/{phone_number_id}/messages`
  (`Authorization: Bearer WHATSAPP_ACCESS_TOKEN`). Text → `type text`; Buttons →
  interactive `button` (≤ 3, title ≤ 20); ListMessage → interactive `list` (≤ 10 rows,
  title ≤ 24, button label ≤ 20). A message becomes `sent` only after a 2xx; after 3
  failed tries it is `failed`. One conversation's messages go in order.
- **24-hour window:** WhatsApp allows free-form messages only within 24 h of the
  customer's last message. A status message outside that window is sent as the approved
  utility template `WHATSAPP_STATUS_TEMPLATE` with one body parameter (the status text);
  if no template is configured it stays `failed` and is logged. Creating and getting the
  template approved in Meta Business Manager is an owner task.
- **Secrets:** `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_APP_SECRET`, `WHATSAPP_VERIFY_TOKEN` are
  `SecretStr`, never logged.
- `/messages` and `/pending` stay for the playground.

## Open risks
- Meta template approval can take days and may reject a generic template; status
  messages outside 24 h fail until then.
- `WHATSAPP_GRAPH_VERSION` must be checked against Meta's changelog when built; it is a
  setting, not a constant.
- The live end-to-end check (bot plan 2026-11-04, Task 9) still needs an owner login and
  a real bot key; Part C ends with it, on a WhatsApp test number.
