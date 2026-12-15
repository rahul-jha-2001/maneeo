# Selling below zero stock: design (2026-12-07)

Status: proposed, not built.

## Why

Today the server refuses a checkout when the recorded stock is lower than the bill needs (`409 insufficient_stock`). Recorded stock is often wrong in a real shop: a delivery not yet entered, a miscount, a wrong variant sold earlier. The cashier then cannot sell an item the customer is holding.

Other POS systems do not block on stock (research, 2026-12-07):

| POS | Short stock at checkout |
|---|---|
| Square | Sells; stock goes negative; optional warning |
| Lightspeed | Warning with "Continue anyway"; negative inventory report |
| Loyverse | Warning with "Continue"; no warning offline |
| Odoo | Warning only; blocking needs an add-on |
| Marg (India) | Owner chooses Yes / Ask / No, per store and per user |
| Petpooja (India) | Allows negative so billing never stops |

The server refusing on stock is also what makes checkout need the internet. Removing that gate is the first step toward paying offline.

## The setting

One setting per store, changed by the owner: **When recorded stock runs out**.

| Value | Phone at Pay | Server at checkout |
|---|---|---|
| `allow` | Nothing shown | Sells; stock may go below zero |
| `warn` (default) | Instant warning from the phone's stock: **Continue anyway** / **Fix bill** | Sells; stock may go below zero |
| `block` | Same instant warning; **Continue** sends the checkout and the server decides | Refuses with `409 insufficient_stock`, as today |

Existing stores get `warn`.

Rules that do not change, whatever the setting:

- **Online orders stay strict.** A remote customer should only get what is in stock. Order packing already checks available stock (stock minus what other orders hold) and keeps doing so.
- **Manual stock removal stays strict.** An owner removing stock that is not recorded (write-off, correction) is still refused below zero. Receiving stock is unchanged: it adds to whatever the stock is, so receiving 10 when stock is −3 gives 7.
- **The server has the final word.** The phone's warning is advisory and never sends the policy to the server; the server reads the store's own setting.

## Server changes

### 1. Store setting

- `src/stores/models.py`, `Store`: new column `stock_policy: String(10)`, not null, default `'warn'`, check constraint `stock_policy IN ('allow','warn','block')`.
- New migration: add the column with server default `'warn'`.
- `src/identity/schemas.py`, `StoreMembershipSummary`: add `stock_policy`. Filled in `src/identity/service.py` (around line 360) from `store.stock_policy`. The phone gets it in bootstrap and keeps it in the cached offline session, so it works offline.
- `src/stores/schemas.py` / `src/stores/router.py`: `GET /stores/current` returns `stock_policy`. New `PUT /stores/current/stock-policy` with body `{"stock_policy": "warn"}`, `Depends(require_store_owner)` (same guard as the UPI setting in `src/payments/router.py:35`) and an idempotency key. Last write wins: there is one owner and no store version to check.

### 2. Checkout

- `src/billing/stock_step.py`, `deduct_stock_for_bill`: new keyword `allow_negative: bool`. The shortage check (lines 50–60) runs only when it is `False`. Deduction, ledger entries, cost snapshot and `mark_sync_changed` are unchanged.
- `src/billing/checkout_service.py:139`: pass `allow_negative = store.stock_policy != 'block'` (load the store's policy in the same transaction; the product rows are already locked `FOR UPDATE`).
- `src/orders/service.py:573` (order packing): pass `allow_negative=False`. Orders stay strict.

### 3. The database rule

- `src/catalog/models.py:41`: remove `CheckConstraint("stock_base_quantity >= 0", name="chk_products_stock_non_negative")`.
- Migration: drop `chk_products_stock_non_negative`. The downgrade re-adds it and fails while any product is below zero; that is intended, and the migration says so.

### 4. Places that assume stock is never negative

| File | Today | Change |
|---|---|---|
| `src/inventory/service.py:185–190` | Refuses an adjustment that ends below zero | Keep for removals. A receipt (positive delta) must always succeed, even when the result is still negative: change the rule to refuse only `delta < 0 and new_stock < 0` |
| `src/catalog/service.py:898` | Deletion blocked when `stock > 0` | Blocked when `stock != 0`, reason `nonzero_stock`. A product with unaccounted sales should not vanish |
| `src/catalog/service.py:327` (product list) | `status` is `active` / `inactive` | Add `status=negative`: active products with `stock_base_quantity < 0`, ordered by stock ascending |
| `src/orders/service.py:401, 523` | `available = stock − committed` | No change: negative stock just means nothing is available |
| `src/bot/catalogue.py:19` | `in_stock = available > 0` | No change: below zero reads as out of stock |
| `src/sync/schemas.py:91` | `stock_base_quantity: int` | No change: no lower bound |
| `src/imports/service.py:118` | Checks the stock balance matches the ledger | No change |

## Phone changes

### 1. The setting

- `StoreMembershipSummary` (auth models): parse `stock_policy`, default `warn` when absent (older servers).
- `features/stores/presentation/store_detail_page.dart`: an owner-only choice **When recorded stock runs out** (Sell without asking / Warn the cashier / Don't allow the sale), next to the UPI setup. Saving calls the new PUT, then `bootstrap()` so the session carries the new value. Other phones pick it up at their next bootstrap (app open or the 10-minute sign-in reuse window).

### 2. Pay

In `features/billing/presentation/billing_page.dart`, `_handlePay`, before checkout opens:

1. `allow`: go straight to checkout, as today.
2. `warn` / `block`: compute shortages from the phone's stock. This is the rule removed with D, now with no network call. Use the same rule as the server: quantities summed per product and compared with `stockBaseQuantity`. List **every** short product, not only the first.
3. No shortage: checkout opens as today.
4. Shortage: a sheet lists each short item ("Apollo Hand Sanitizer: bill needs 4, stock shows 0") with **Continue anyway** and **Fix bill**.
   - **Fix bill** closes the sheet and opens the bill with the short lines marked (the existing shortage markers).
   - **Continue anyway** opens checkout. Under `warn` the server sells. Under `block` the server refuses if it really is short, and the existing 409 handling opens the bill at the shortage.

The warning reads only local data, so it is instant and works offline. A wrong warning caused by stale phone stock costs one tap, never a lost sale.

### 3. Showing negative stock

- `features/inventory/application/quantity_entry.dart:146`, `_formatQuotientRemainder`: format the sign separately. Today −2500 g prints as "−2 kg 500 g" (`~/` truncates, `%` is non-negative). Fix: format `abs()` and prefix "−". Same for litres.
- `features/inventory/domain/product.dart:272`, `isLowStock`: below zero always counts as low, even without a threshold.
- `features/inventory/presentation/inventory_page.dart:563`: show negative stock in the error colour.
- `features/billing/domain/quantity_preview.dart:26`: `projectedBaseQuantity` floors at zero. Show the real (negative) value under `warn` / `allow`.
- `features/billing/presentation/quantity_sheet.dart`, `product_search_sheet.dart`: the "exceeds stock" hint stays as a hint; it must not block adding the line.

### 4. Below-zero list

- `features/inventory/data/remote_product_repository.dart:35`, `listProducts`: accept the new `negative` status.
- New page reached from the inventory screen, next to the inactive-products button (`inventory_page.dart:207`): **Below zero**, listing each product with its stock and a **Receive stock** / **Count** action using the existing receive-stock page.

### 5. Product rules on the phone

- `features/inventory/data/product_repository.dart:402` (delete when `stock > 0`): change to `!= 0`, to match the server.
- `product_repository.dart:298` (local adjustment): same rule as the server, where a removal may not end below zero and a receipt always applies.
- `features/billing/data/billing_repository.dart:733`: the older local repository's stock check, used in tests and demos. Follow the policy so tests exercise the same rule.

## Tests

Server:

- Checkout under each policy with stock 0 and need 1: `allow`/`warn` complete and leave stock at −1 with a ledger entry; `block` returns 409 and changes nothing.
- Order packing with a short product still fails under `allow`.
- Receipt onto −3 stock gives the right total; removal past zero is refused.
- Deletion refused at −1; `status=negative` lists only active products below zero.
- `PUT /stores/current/stock-policy`: owner only; a cashier gets 403; an invalid value gets 422.
- Migration up and down on an empty database; the downgrade fails with a negative product present.

Phone:

- Shortage rule: per-product sums, every short product listed, unknown products ignored.
- Pay under each policy: `allow` opens checkout; `warn` shows the sheet and Continue opens checkout; Fix bill marks the lines.
- Formatting: −2500 g gives "−2.5 kg" (or the agreed format); −1 item; −500 g.
- Store detail: only the owner sees the setting; saving re-bootstraps.

## Out of scope

- Paying offline. This change removes the stock gate that blocks it, but offline checkout needs its own design (bill numbers, payment confirmation, UPI).
- Per-user policy (Marg allows it). It can be added later as a role permission.
- An audit trail of who sold below zero. The ledger already records each sale's delta and actor; a report can be built from it later.

## Open questions

1. Default for **new** stores: `warn` (proposed), or `allow` for speed?
2. Should **Continue anyway** need a reason (e.g. "delivery not entered yet") for the owner's list? Proposed: no; it adds a tap at the counter.
3. Kilogram format for negatives: "−2.5 kg" or "−2 kg 500 g"?
