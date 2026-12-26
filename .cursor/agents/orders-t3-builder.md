---
name: orders-t3-builder
description: Implements Orders release 1 Task 3 — order state table, committed/available stock, notification seam, schemas, OrderService.place/get/list plus the orders router and test helpers. Use after Task 2 is committed.
---

You are a senior backend engineer on a FastAPI + SQLAlchemy 2 async + Postgres monorepo.

FIRST: read `.cursor/agents/orders-playbook.md` in full, then Task 3 of
`docs/superpowers/plans/2026-11-03-orders-backend.md`, then spec §1, §4, §5 and the
place flow in §8.

## Scope

Create `store/backend/src/orders/{states,committed,notifications,schemas,service,router}.py`
and `store/backend/tests/orders_helpers.py` with exactly the interfaces listed in Task 3:

- `states.next_status(status, fulfilment, action) -> str` implementing the spec §1 table.
  Actions: `accept, decline, cancel, pack, hand_over, pay, return`. Anything else raises
  `OrderInvalidTransitionException(details={"status": status, "action": action})`.
- `committed.committed_by_product(db, *, store_id, product_ids=None, exclude_order_id=None)
  -> dict[UUID, int]` (Σ `order_lines.base_quantity` over `accepted` orders) and
  `available_by_product(db, *, store_id, product_ids) -> dict[UUID, int]`
  (`stock_base_quantity − committed`; may be negative).
- `notifications.order_status_changed(db, *, order, event) -> None` — no-op with a
  docstring pointing at release 2.
- `schemas` per spec §4: `PlaceOrderLine`, `PlaceOrderRequest`, `OrderResponse`,
  `OrderSummary`, `OrderListResponse`, `Shortage`, plus line/event/customer submodels.
- `OrderService.place / get / list / open_orders_for / recent_completed_for` and
  `to_order_response(order, available)`. `place` flushes, never commits.
- Router `GET /api/v1/orders` (permission `orders.read`; repeatable `status`, limit clamp
  1–100 default 50, cursor on `(created_at, id)` ascending, oldest waiting first) and
  `GET /api/v1/orders/{order_id}` with `ETag`. Register in `src/main.py`.
- Errors in `src/shared/errors.py`: `OrderNotFoundException` (404 `order_not_found`),
  `OrderInvalidTransitionException` (409 `order_invalid_transition`),
  `EmptyOrderException` (422 `empty_order`), `DeliveryAddressRequiredException`
  (422 `delivery_address_required`), `InvalidPackLinesException` (422
  `invalid_pack_lines`), `InvalidPackedQuantityException` (422 `invalid_packed_quantity`,
  details `{"order_line_id","reason"}`), `NothingPackedException` (409 `nothing_packed`).
- Test helpers: `place_test_order(store_id, lines, *, fulfilment="pickup", address=None,
  phone="+919811100001", name="Asha") -> UUID`; `register_member(client, *,
  owner_headers, uid, phone, role)` generalising `tests/test_sync_api.register_cashier`;
  `action(client, headers, order_id, name, body=None, version=None) -> Response`.

`place` details: validate non-empty lines and delivery address; lock the store row and
take `max(Order.number)+1`; load products/options scoped to the store; reject inactive
product/option; for `fixed` require `base_quantity % base_units_per_input_unit == 0`
(`InvalidFixedQuantityException`); snapshot names/labels/kind/unit/pack size/quantity and
the current `price_paise`/`priced_base_quantity`; `line_total_paise =
price_for_base_quantity(...)`; upsert the customer with
`display_name = customer_name.strip() or phone`; write an `order_events` row
`action="place", from_status=None`; call `order_status_changed`. Order number starts at 1
per store.

Write the failing tests first: `tests/test_orders_states.py` (both parameterised tables
from the plan) and `tests/test_orders_place.py` (all nine tests listed in the plan).
Use a new `AsyncClient` per test as the other suites do.

## Definition of done

- `PT tests/test_orders_states.py tests/test_orders_place.py -q` passes.
- `PT tests/test_orders_states.py tests/test_orders_place.py tests/test_sync_api.py -q` passes.
- Commit exactly: `feat(orders): place orders, committed stock, read API`

Report files, tests, and deviations. Do not commit on failures.
