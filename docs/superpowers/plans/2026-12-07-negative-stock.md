# Selling below zero stock: implementation plan

Spec: `docs/superpowers/specs/2026-12-07-negative-stock-design.md` (the authority; read the section each task names).

## Global Constraints

- Store setting `stock_policy`, values exactly `allow`, `warn`, `block`; default `warn` for existing and new stores.
- Online order packing and manual stock removal stay strict whatever the policy. A stock receipt (positive delta) always applies, even if the result is still below zero.
- The server reads the store's own policy; the phone never sends the policy with a checkout.
- "Continue anyway" asks for no reason.
- Negative quantities are written with the sign in front of the whole amount, in the same style as positive ones: −2300 g → "−2 kg 300 g", −500 g → "−500 g", −1 item → "−1". Use the ASCII hyphen-minus `-` if the existing formatter output uses ASCII digits/separators; never let `~/` and `%` on a negative number produce a wrong remainder.
- Backend: Python/FastAPI/SQLAlchemy async, Alembic migrations in `store/backend/alembic/versions`. Run tests with:
  `cd backend && DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 env -u PYTHONPATH .venv/bin/pytest -p asyncio -p anyio -q <paths>`
- Phone: Flutter, Android only. Flutter binary is `/home/rahul/some-shit/.tooling/flutter/bin/flutter`. Run `flutter test <paths>` and `flutter analyze` from `app/`. Two tests in `test/features/home/presentation/home_page_test.dart` already fail on main (card colours, privacy policy page); ignore those two only.
- New user-visible phone strings go in `store/app/lib/l10n/app_en.arb`, `app_hi.arb`, `app_or.arb` (write real Hindi and Odia), then regenerate with `flutter gen-l10n`. Never run `tool/build_arb.py`.
- Do not build an APK, do not run Gradle, do not push, do not touch git remotes.
- Follow existing patterns in each file (guards, idempotency keys, error mapping, Riverpod providers). No new packages.

## Task 1: Server store setting

Spec section "Server changes → 1. Store setting".

- Add `stock_policy` to `Store` (`store/backend/src/stores/models.py`): `String(10)`, not null, default `'warn'`, check constraint `stock_policy IN ('allow','warn','block')` named `chk_stores_stock_policy`.
- New Alembic migration (find the current head with the existing `down_revision` chain) adding the column with `server_default='warn'` and the check constraint; downgrade drops both.
- `StoreMembershipSummary` (`store/backend/src/identity/schemas.py`) gains `stock_policy: Literal['allow','warn','block']`, filled in `store/backend/src/identity/service.py` from the store row.
- `GET /api/v1/stores/current` (store detail response) returns `stock_policy`.
- New `PUT /api/v1/stores/current/stock-policy`, body `{"stock_policy": "<value>"}`, guarded by `require_store_owner` (as in `store/backend/src/payments/router.py`), requires an idempotency key via `require_idempotency_key`; replaying the same key returns the same result. Last write wins. Returns the updated store detail.
- Tests: bootstrap/membership summary includes `stock_policy` = `warn` for a new store; PUT by owner changes it and GET reflects it; a cashier gets 403; an invalid value gets 422.

## Task 2: Server checkout may go below zero

Spec sections "Server changes → 2. Checkout" and "3. The database rule".

- `deduct_stock_for_bill` in `store/backend/src/billing/stock_step.py`: new required keyword `allow_negative: bool`; the shortage check runs only when it is `False`. Everything else unchanged.
- `store/backend/src/billing/checkout_service.py`: pass `allow_negative = store.stock_policy != 'block'`, reading the policy inside the same transaction.
- `store/backend/src/orders/service.py` order packing: pass `allow_negative=False`.
- Remove `chk_products_stock_non_negative` from `store/backend/src/catalog/models.py`; new migration drops it; downgrade re-adds it with a comment that it fails while any product is below zero.
- Tests: checkout with stock 0 and need 1 under `allow` and `warn` completes, stock becomes −1 and a ledger entry exists; under `block` it returns 409 `insufficient_stock` and changes nothing; order packing with a short product still fails under `allow`.

## Task 3: Server stock rules that assumed non-negative

Spec section "Server changes → 4".

- `store/backend/src/inventory/service.py` adjustment: refuse only when `delta < 0 and new_stock < 0`; a receipt onto −3 stock of 10 gives 7.
- `store/backend/src/catalog/service.py` deletion: blocked when stock `!= 0` (reason `nonzero_stock`; keep the existing error type/shape, only widen the condition and reason).
- Product list `status` filter: add `negative` = active products with `stock_base_quantity < 0`, ordered by stock ascending. Update the router's accepted values.
- Tests for each: receipt onto −3, removal past zero refused, deletion refused at −1, `status=negative` lists only active products below zero in ascending order.

## Task 4: Phone reads the setting and the owner can change it

Spec section "Phone changes → 1. The setting".

- `store/app/lib/features/auth/domain/auth_models.dart` `StoreMembershipSummary`: add `stockPolicy` as an enum `StockPolicy { allow, warn, block }`, parsed from `stock_policy`, default `warn` when absent or unknown; include it in any JSON round trip used by the cached offline session so it survives offline restarts.
- A provider exposing the current store's `StockPolicy` from the ready session (default `warn` when no session).
- `store/app/lib/features/stores/presentation/store_detail_page.dart`: owner-only control titled "When recorded stock runs out" with options "Sell without asking" (allow), "Warn the cashier" (warn), "Don't allow the sale" (block), next to the UPI setup. Saving calls `PUT /api/v1/stores/current/stock-policy` with an idempotency key through the existing stores API client pattern, then re-runs session `bootstrap()`. Show the existing error snackbar pattern on failure.
- Tests: parsing (present, absent, unknown); only the owner sees the control; saving calls the API then bootstrap.

## Task 5: Phone shows negative stock correctly

Spec section "Phone changes → 3. Showing negative stock".

- Fix `_formatQuotientRemainder` in `store/app/lib/features/inventory/application/quantity_entry.dart` (format `abs()`, prefix the sign), for kg and litres alike.
- `isLowStock` in `store/app/lib/features/inventory/domain/product.dart`: below zero is always low.
- `store/app/lib/features/inventory/presentation/inventory_page.dart`: negative stock shown in the theme's error colour.
- `store/app/lib/features/billing/domain/quantity_preview.dart`: projected stock is not floored at zero.
- `quantity_sheet.dart` and `product_search_sheet.dart`: an "exceeds stock" hint never blocks adding the line.
- Tests: −2300 g, −500 g, −1 item, −1500 ml formats; isLowStock at −1 without threshold; projection below zero.

## Task 6: Phone warns at Pay

Spec section "Phone changes → 2. Pay".

- A pure function (new file under `store/app/lib/features/billing/domain/`) that takes the bill lines and the phone's stock per product and returns every short product: quantities summed per product, compared with `stockBaseQuantity`, unknown products ignored.
- The workspace controller exposes the shortage list reading only local (Drift) data, with no network call.
- `_handlePay` in `store/app/lib/features/billing/presentation/billing_page.dart`: `allow` → checkout as today; `warn`/`block` with no shortage → checkout as today; with a shortage → a bottom sheet listing each short item ("<name>: bill needs <qty>, stock shows <qty>", quantities formatted with the Task 5 formatter) with "Continue anyway" (opens checkout) and "Fix bill" (closes the sheet and marks the short lines using the existing shortage markers). Under `block` the existing 409 handling stays as is.
- Keep the existing `sendWaitingChangesNow()` call in `_handlePay`.
- Tests: shortage rule (per-product sums, all short products, unknown ignored); widget tests for allow, warn+Continue, Fix bill marking.

## Task 7: Below-zero list and phone product rules

Spec sections "Phone changes → 4" and "5".

- `store/app/lib/features/inventory/data/remote_product_repository.dart` `listProducts` accepts the `negative` status.
- New "Below zero" page reached from the inventory screen next to the inactive-products button; lists each product with its stock (Task 5 formatting, error colour) and a "Receive stock" action opening the existing receive-stock page for that product.
- `store/app/lib/features/inventory/data/product_repository.dart`: deletion blocked when stock `!= 0`; local adjustment follows the server rule (removal may not end below zero; receipt always applies).
- `store/app/lib/features/billing/data/billing_repository.dart` local stock check follows the store policy (only `block` refuses).
- Tests for each rule and that the page lists what the repository returns.
